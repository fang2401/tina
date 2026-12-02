// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// Directory-relative session transactions. The private namespace is controlled
/// by Tina, not a defense against deliberate same-user staging tampering or
/// writes through another process's already-open file descriptor. Updates have
/// a public-name gap; recovery covers process interruption, not power loss.
final class CaptionSessionFileIO {
    enum RenameOperation { case capture, publish, restore, retire }
    enum RenameMoment { case before, after }
    struct RenameEvent {
        let operation: RenameOperation
        let moment: RenameMoment
        let sourceDirectoryFD: Int32
        let sourceName: String
        let destinationDirectoryFD: Int32
        let destinationName: String
        let result: Int32?
    }
    typealias RenameHook = (RenameEvent) -> Void

    struct Failure: Error {
        let operation: String
        let code: Int32
        let recoveryURL: URL?
        let recoveryLocationUnavailable: Bool
    }

    struct Identity: Codable, Equatable {
        let device: Int32
        let inode: UInt64
        let birthSeconds: Int64
        let birthNanoseconds: Int64

        init(_ value: stat) {
            device = value.st_dev
            inode = value.st_ino
            birthSeconds = Int64(value.st_birthtimespec.tv_sec)
            birthNanoseconds = Int64(value.st_birthtimespec.tv_nsec)
        }
    }

    final class Entry {
        let fd: Int32
        let identity: Identity
        let data: Data
        init(fd: Int32, identity: Identity, data: Data) {
            self.fd = fd
            self.identity = identity
            self.data = data
        }
        deinit { close(fd) }
    }

    fileprivate enum Kind: String, Codable { case create, update, delete }
    fileprivate struct Manifest: Codable {
        let version: Int
        let transaction: String
        let kind: Kind
        let originalName: String
        let sessionID: UUID
        let expected: Identity?
    }

    struct Recovery {
        fileprivate let namespace: CaptionSessionFileIO
        fileprivate let stage: CaptionSessionFileIO
        fileprivate let stageName: String
        fileprivate let manifest: Manifest
        fileprivate let manifestName: String
        let entry: Entry
        var originalName: String { manifest.originalName }
        var sessionID: UUID { manifest.sessionID }
        var transactionName: String { stageName }
    }

    static let namespaceName = ".tina-caption-transactions"
    private static let stagePrefix = ".tina-caption-transaction-"
    let fd: Int32
    private let hook: RenameHook?
    private var lockedNamespace: CaptionSessionFileIO?

    init(directory: URL, hook: RenameHook? = nil) throws {
        let descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw Self.failure("open directory", errno) }
        fd = descriptor
        self.hook = hook
    }

    private init(fd: Int32, hook: RenameHook?) {
        self.fd = fd
        self.hook = hook
    }
    deinit { close(fd) }

    static func validBasename(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.utf8.contains(0)
    }

    private static func failure(
        _ operation: String, _ code: Int32,
        recovery: CaptionSessionFileIO? = nil, name: String = "captured"
    ) -> Failure {
        let url = recovery?.currentURL()?.appendingPathComponent(name)
        return Failure(
            operation: operation, code: code, recoveryURL: url,
            recoveryLocationUnavailable: recovery != nil && url == nil)
    }

    /// F_GETPATH follows the pinned directory's current location after a move.
    /// Failure is explicit; an old URL spelling is never substituted.
    func currentURL() -> URL? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &buffer) == 0 else { return nil }
        return URL(fileURLWithPath: String(cString: buffer), isDirectory: true)
    }

    func url(for name: String, preferredDirectory: URL? = nil) throws -> URL {
        // Preserve the caller's equivalent /var versus /private/var spelling
        // only while it still resolves to this exact pinned directory.
        if let preferredDirectory {
            let candidate = open(preferredDirectory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if candidate >= 0 {
                defer { close(candidate) }
                var requested = stat()
                var pinned = stat()
                if fstat(candidate, &requested) == 0, fstat(fd, &pinned) == 0,
                    Identity(requested) == Identity(pinned)
                {
                    return preferredDirectory.appendingPathComponent(name)
                }
            }
        }
        guard let directory = currentURL() else {
            throw Failure(
                operation: "resolve directory", code: errno, recoveryURL: nil,
                recoveryLocationUnavailable: true)
        }
        return directory.appendingPathComponent(name)
    }

    func names() throws -> [String] {
        // A fresh open file description avoids sharing readdir's offset.
        let copy = openat(fd, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard copy >= 0 else { throw Self.failure("open enumeration", errno) }
        guard let stream = fdopendir(copy) else {
            let error = errno
            close(copy)
            throw Self.failure("enumerate directory", error)
        }
        defer { closedir(stream) }
        var result: [String] = []
        while true {
            errno = 0
            guard let value = readdir(stream) else {
                guard errno == 0 else { throw Self.failure("read directory", errno) }
                break
            }
            let name = withUnsafePointer(to: &value.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
            }
            if Self.validBasename(name) { result.append(name) }
        }
        return result.sorted()
    }

    /// Identity and decoded bytes come from this same held regular descriptor.
    func openEntry(_ name: String, maximumBytes: Int? = nil) throws -> Entry {
        guard Self.validBasename(name) else { throw Self.failure("invalid basename", EINVAL) }
        let candidate = openat(fd, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard candidate >= 0 else { throw Self.failure("open candidate", errno) }
        var retained = false
        defer { if !retained { close(candidate) } }
        var attributes = stat()
        guard fstat(candidate, &attributes) == 0 else { throw Self.failure("stat candidate", errno) }
        guard attributes.st_mode & S_IFMT == S_IFREG, attributes.st_size >= 0 else {
            throw Self.failure("invalid regular file", EINVAL)
        }
        if let maximumBytes, attributes.st_size > maximumBytes {
            throw Self.failure("file too large", EFBIG)
        }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            let count = read(candidate, &buffer, buffer.count)
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                throw Self.failure("read candidate", errno)
            }
            if let maximumBytes, count > maximumBytes || data.count > maximumBytes - count {
                throw Self.failure("file too large", EFBIG)
            }
            data.append(contentsOf: buffer.prefix(count))
        }
        retained = true
        return Entry(fd: candidate, identity: Identity(attributes), data: data)
    }

    /// A mode bit check alone is insufficient on macOS: inherited ACL grants
    /// and ownership-ignoring volumes could expose the controlled namespace.
    private func isPrivateDirectory() -> Bool {
        guard let security = filesec_init() else { return false }
        defer { filesec_free(security) }
        var attributes = stat()
        var volume = statfs()
        var hasACL: Int32 = 0
        return fstatx_np(fd, &attributes, security) == 0
            && attributes.st_mode & S_IFMT == S_IFDIR
            && attributes.st_uid == geteuid() && attributes.st_mode & 0o7777 == 0o700
            && filesec_query_property(security, FILESEC_ACL, &hasACL) == 0 && hasACL == 0
            && fstatfs(fd, &volume) == 0 && volume.f_flags & UInt32(MNT_IGNORE_OWNERSHIP) == 0
    }

    /// This reserved anchor is persistent: its entry in the public parent is
    /// NEVER removed. All transaction cleanup takes place under its pinned,
    /// verified private FD, not a mutable name in a user-selected public folder.
    private func namespace(create: Bool) throws -> CaptionSessionFileIO? {
        if let lockedNamespace { return lockedNamespace }
        if create, mkdirat(fd, Self.namespaceName, 0o700) != 0, errno != EEXIST {
            throw Self.failure("create private namespace", errno)
        }
        let anchorFD = openat(fd, Self.namespaceName, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard anchorFD >= 0 else {
            if !create, errno == ENOENT { return nil }
            throw Self.failure("open private namespace", errno)
        }
        let anchor = CaptionSessionFileIO(fd: anchorFD, hook: hook)
        guard anchor.isPrivateDirectory() else { throw Self.failure("unsafe private namespace", EPERM) }
        return anchor
    }

    /// Cooperating instances must not mistake a live capture for a crash.
    /// Nonblocking acquisition fails closed instead of blocking the main thread.
    /// The independently opened anchor FD owns the lock until this IO dies;
    /// pin and reuse that same namespace throughout discovery and mutation.
    func lockNamespace(create: Bool) throws -> Bool {
        if lockedNamespace != nil { return true }
        guard let anchor = try namespace(create: create) else { return false }
        while flock(anchor.fd, LOCK_EX | LOCK_NB) != 0 {
            let error = errno
            if error == EINTR { continue }
            throw Self.failure("lock private namespace", error)
        }
        lockedNamespace = anchor
        return true
    }

    private func makeStage() throws -> (name: String, io: CaptionSessionFileIO, namespace: CaptionSessionFileIO) {
        guard let anchor = try namespace(create: true) else { throw Self.failure("private namespace", ENOENT) }
        let name = Self.stagePrefix + UUID().uuidString
        guard mkdirat(anchor.fd, name, 0o700) == 0 else { throw Self.failure("create stage", errno) }
        let stageFD = openat(anchor.fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard stageFD >= 0 else {
            let error = errno
            _ = unlinkat(anchor.fd, name, AT_REMOVEDIR)
            throw Self.failure("open stage", error)
        }
        let stage = CaptionSessionFileIO(fd: stageFD, hook: hook)
        guard stage.isPrivateDirectory() else { throw Self.failure("unsafe stage", EPERM) }
        return (name, stage, anchor)
    }

    private func write(_ data: Data, name: String) throws {
        let output = openat(fd, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard output >= 0 else { throw Self.failure("create staged file", errno) }
        defer { close(output) }
        try data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = Darwin.write(output, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw Self.failure("write staged file", errno) }
                offset += count
            }
        }
        guard fsync(output) == 0 else { throw Self.failure("flush staged file", errno) }
    }

    private func rename(
        _ operation: RenameOperation, from source: CaptionSessionFileIO, name: String,
        to destination: CaptionSessionFileIO, as newName: String
    ) throws {
        hook?(
            RenameEvent(
                operation: operation, moment: .before, sourceDirectoryFD: source.fd,
                sourceName: name, destinationDirectoryFD: destination.fd,
                destinationName: newName, result: nil))
        let result = renameatx_np(source.fd, name, destination.fd, newName, UInt32(RENAME_EXCL))
        let error = errno
        hook?(
            RenameEvent(
                operation: operation, moment: .after, sourceDirectoryFD: source.fd,
                sourceName: name, destinationDirectoryFD: destination.fd,
                destinationName: newName, result: result))
        guard result == 0 else { throw Self.failure("\(operation)", error) }
    }

    private func matches(_ name: String, identity: Identity) -> Bool {
        var attributes = stat()
        return fstatat(fd, name, &attributes, AT_SYMLINK_NOFOLLOW) == 0
            && attributes.st_mode & S_IFMT == S_IFREG && Identity(attributes) == identity
    }

    /// Cleanup names are created by this transaction, inside its controlled
    /// namespace. rmdir never removes unknown contents or captured directories.
    private func cleanStage(_ stage: CaptionSessionFileIO, name: String) {
        _ = unlinkat(stage.fd, "payload", 0)
        _ = unlinkat(stage.fd, "manifest.json", 0)
        _ = unlinkat(fd, name, AT_REMOVEDIR)
    }

    private func restore(_ stage: CaptionSessionFileIO, originalName: String) throws {
        do { try rename(.restore, from: stage, name: "captured", to: self, as: originalName) } catch let error
            as Failure
        {
            throw Self.failure("restore preserved entry", error.code, recovery: stage)
        }
    }

    func publish(_ data: Data, name: String, sessionID: UUID, replacing entry: Entry? = nil) throws {
        try transaction(data: data, name: name, sessionID: sessionID, replacing: entry)
    }

    func publishExport(_ data: Data, preferredName: String) throws -> String {
        guard Self.validBasename(preferredName) else { throw Self.failure("invalid basename", EINVAL) }
        let stage = try makeStage()
        defer { stage.namespace.cleanStage(stage.io, name: stage.name) }
        try stage.io.write(data, name: "payload")
        let stem = (preferredName as NSString).deletingPathExtension
        let fileExtension = (preferredName as NSString).pathExtension
        for copy in 1...1_000 {
            let name = copy == 1 ? preferredName : "\(stem) (\(copy)).\(fileExtension)"
            do {
                try rename(.publish, from: stage.io, name: "payload", to: self, as: name)
                return name
            } catch let failure as Failure where failure.code == EEXIST {
                continue
            }
        }
        throw Self.failure("find unused export name", EEXIST)
    }

    func remove(_ name: String, sessionID: UUID, entry: Entry) throws {
        try transaction(data: nil, name: name, sessionID: sessionID, replacing: entry)
    }

    private func transaction(data: Data?, name: String, sessionID: UUID, replacing entry: Entry?) throws {
        // Keep the inode pinned even if ARC would otherwise shorten the Entry
        // lifetime after reading its immutable identity fields.
        defer { withExtendedLifetime(entry) {} }
        guard Self.validBasename(name) else { throw Self.failure("invalid basename", EINVAL) }
        let stage = try makeStage()
        var preserve = false
        defer {
            if preserve {
                // Only our staged new payload, never the displaced foreign
                // entry, is discarded on a handled failure. The caller retains
                // the unsaved transcript and the preserved-item path.
                _ = unlinkat(stage.io.fd, "payload", 0)
            } else {
                stage.namespace.cleanStage(stage.io, name: stage.name)
            }
        }
        let manifest = Manifest(
            version: 1, transaction: stage.name,
            kind: data == nil ? .delete : (entry == nil ? .create : .update),
            originalName: name, sessionID: sessionID, expected: entry?.identity)
        try stage.io.write(try JSONEncoder().encode(manifest), name: "manifest.json")
        if let data { try stage.io.write(data, name: "payload") }
        if let entry {
            try rename(.capture, from: self, name: name, to: stage.io, as: "captured")
            guard stage.io.matches("captured", identity: entry.identity) else {
                preserve = true
                try restore(stage.io, originalName: name)
                preserve = false
                throw Self.failure("captured identity changed", ESTALE)
            }
        }
        if data != nil {
            do { try rename(.publish, from: stage.io, name: "payload", to: self, as: name) } catch {
                if entry != nil {
                    preserve = true
                    try restore(stage.io, originalName: name)
                    preserve = false
                }
                throw error
            }
        }
        if entry != nil {
            guard unlinkat(stage.io.fd, "captured", 0) == 0 else {
                preserve = true
                throw Self.failure("remove verified capture", errno, recovery: stage.io)
            }
        }
    }

    /// A destructive operation may skip known absences and invalid structures,
    /// but cannot treat an indeterminate I/O failure as an absent checkpoint.
    func candidateEntry(_ name: String, maximumBytes: Int? = nil, strict: Bool) throws -> Entry? {
        do { return try openEntry(name, maximumBytes: maximumBytes) } catch let failure as Failure {
            let absentLeaf = failure.operation == "open candidate" && [ENOENT, ELOOP].contains(failure.code)
            let rejectedStructure =
                (failure.operation == "invalid regular file" && failure.code == EINVAL)
                || (failure.operation == "file too large" && failure.code == EFBIG)
            if strict && !absentLeaf && !rejectedStructure { throw failure }
            return nil
        }
    }

    /// Visit one held checkpoint at a time so history size does not consume
    /// one descriptor per session. Callers retain only a selected mutation target.
    func forEachRecovery(
        forCleanup: Bool = false, strict: Bool = false,
        validate: (String, Data) -> UUID?, body: (Recovery) throws -> Void
    ) throws {
        guard let anchor = try namespace(create: false) else { return }
        for name in try anchor.names() where name.hasPrefix(Self.stagePrefix) {
            guard UUID(uuidString: String(name.dropFirst(Self.stagePrefix.count))) != nil else { continue }
            let stageFD = openat(anchor.fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard stageFD >= 0 else {
                let error = errno
                if strict && ![ENOENT, ELOOP, ENOTDIR].contains(error) {
                    throw Self.failure("open recovery stage", error)
                }
                continue
            }
            let stage = CaptionSessionFileIO(fd: stageFD, hook: hook)
            guard stage.isPrivateDirectory() else {
                if strict { throw Self.failure("indeterminate recovery stage", EPERM) }
                continue
            }
            let active = try stage.candidateEntry("manifest.json", maximumBytes: 16 * 1024, strict: strict)
            let retired = try stage.candidateEntry("retired.json", maximumBytes: 16 * 1024, strict: strict)
            // Two competing markers are not a transaction state we create.
            // A strict retry must keep blocking until that conflict is resolved,
            // rather than letting its predecessor disappear from the barrier.
            if strict && active != nil && retired != nil {
                throw Self.failure("conflicting recovery markers", EEXIST)
            }
            guard !(active != nil && retired != nil), let marker = active ?? (forCleanup ? retired : nil),
                let manifest = try? JSONDecoder().decode(Manifest.self, from: marker.data),
                manifest.version == 1, manifest.transaction == name,
                manifest.kind == .update || (forCleanup && manifest.kind == .delete),
                Self.validBasename(manifest.originalName), let expected = manifest.expected,
                let captured = try stage.candidateEntry("captured", strict: strict), captured.identity == expected,
                validate(manifest.originalName, captured.data) == manifest.sessionID
            else { continue }
            try body(
                Recovery(
                    namespace: anchor, stage: stage, stageName: name, manifest: manifest,
                    manifestName: active != nil ? "manifest.json" : "retired.json", entry: captured))
        }
    }

    /// Retire eligibility atomically before removing the controlled checkpoint.
    /// Interrupted cleanup retains a verified marker for explicit delete/clear,
    /// but history never adopts a retired checkpoint or a delete quarantine.
    func retire(_ recovery: Recovery) throws {
        if recovery.manifestName == "manifest.json" {
            do {
                try rename(.retire, from: recovery.stage, name: "manifest.json", to: recovery.stage, as: "retired.json")
            } catch let error as Failure {
                throw Self.failure("retire recovery", error.code, recovery: recovery.stage)
            }
        }
        guard unlinkat(recovery.stage.fd, "captured", 0) == 0 else {
            throw Self.failure("remove retired recovery", errno, recovery: recovery.stage)
        }
        _ = unlinkat(recovery.stage.fd, "retired.json", 0)
        recovery.namespace.cleanStage(recovery.stage, name: recovery.stageName)
    }

    func restore(_ recovery: Recovery) throws {
        try restore(recovery.stage, originalName: recovery.originalName)
        recovery.namespace.cleanStage(recovery.stage, name: recovery.stageName)
    }
}
