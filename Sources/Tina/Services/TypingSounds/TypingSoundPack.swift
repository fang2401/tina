// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFAudio
import AudioToolbox
import Darwin
import Foundation

struct TypingSoundPack: Identifiable, Sendable {
    enum Category: String, Decodable, Sendable { case keyboard, mouse }

    static let bundledID = "tina-keyboard"
    static let bundledMouseID = "tina-mouse"

    let id: String
    let name: String
    let brand: String
    let author: String
    let category: Category
    let licenseType: String
    /// Attribution only. Never opened or fetched by the importer.
    let licenseURL: String
    let sampleURLs: [URL]
    fileprivate let supportsKeyUp: Bool
    fileprivate let mappings: [String: TypingSoundPackManifest.Samples]
    fileprivate let directory: URL

    var isBuiltIn: Bool { id == Self.bundledID || id == Self.bundledMouseID }

    func sampleURL(for key: String, categoryKey: String? = nil, released: Bool) -> URL? {
        guard !released || supportsKeyUp else { return nil }
        // Only a keyboard pack has a default fallback. A mouse pack missing a
        // button mapping never plays the other button's sample.
        let keys = [key, categoryKey, category == .keyboard ? "default" : nil].compactMap { $0 }
        for key in keys {
            guard let samples = mappings[key] else { continue }
            let choices = released ? samples.up : samples.down
            if let name = choices.randomElement() {
                return directory.appendingPathComponent(name, isDirectory: false)
            }
        }
        return nil
    }

    /// Decode both during import (from the staged copy) and during playback
    /// preload, keeping allocation bounded even if an installed file changed.
    static func decodeSample(at url: URL) throws -> AVAudioPCMBuffer {
        let extensionType: AudioFileTypeID
        switch url.pathExtension {
        case "wav": extensionType = kAudioFileWAVEType
        case "mp3": extensionType = kAudioFileMP3Type
        default: throw TypingSoundPackStore.Failure.invalidAudio
        }
        var audioFile: AudioFileID?
        guard AudioFileOpenURL(url as CFURL, .readPermission, 0, &audioFile) == noErr,
              let audioFile else { throw TypingSoundPackStore.Failure.invalidAudio }
        defer { AudioFileClose(audioFile) }
        var actualType: AudioFileTypeID = 0
        var propertySize = UInt32(MemoryLayout<AudioFileTypeID>.size)
        guard AudioFileGetProperty(audioFile, kAudioFilePropertyFileFormat, &propertySize, &actualType) == noErr,
              actualType == extensionType,
              let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        else { throw TypingSoundPackStore.Failure.invalidAudio }
        let format = file.processingFormat
        let rate = format.sampleRate
        let frames = file.length
        guard (8_000...96_000).contains(rate), (1...2).contains(format.channelCount),
              frames > 0, Double(frames) <= rate * 2,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else { throw TypingSoundPackStore.Failure.invalidAudio }
        do {
            try file.read(into: buffer)
        } catch {
            throw TypingSoundPackStore.Failure.invalidAudio
        }
        guard buffer.frameLength == buffer.frameCapacity else { throw TypingSoundPackStore.Failure.invalidAudio }
        return buffer
    }
}

private struct TypingSoundPackManifest: Decodable {
    struct Metadata: Decodable {
        let name: String
        let brand: String
        let author: String
        let category: TypingSoundPack.Category?
        let supportsKeyUp: Bool?
    }

    struct License: Decodable {
        let type: String
        let url: String
    }

    struct Samples: Decodable, Sendable {
        let down: [String]
        let up: [String]
    }

    let id: UUID
    let metadata: Metadata
    let license: License
    let sounds: [String: Samples]

    var category: TypingSoundPack.Category { metadata.category ?? .keyboard }
    var storageID: String { id.uuidString.lowercased() }

    func validatedSampleNames() throws -> [String] {
        let labels = [metadata.name, metadata.brand, metadata.author, license.type]
        guard labels.allSatisfy({ Self.validText($0, limit: 160) }),
              Self.validText(license.url, limit: 1_024),
              (1...128).contains(sounds.count),
              sounds.keys.allSatisfy({ Self.validText($0, limit: 64) })
        else { throw TypingSoundPackStore.Failure.invalidManifest }

        let playable = (category == .keyboard ? ["default"] : ["left", "right"]).contains {
            sounds[$0]?.down.isEmpty == false
        }
        guard playable else { throw TypingSoundPackStore.Failure.invalidManifest }

        // Swift String equality normalizes Unicode; exact filesystem
        // references must be checked even when only normalization differs.
        var fileNames: [Data: String] = [:]
        var referenceCount = 0
        for samples in sounds.values {
            guard samples.down.count <= 16, samples.up.count <= 16 else {
                throw TypingSoundPackStore.Failure.limitsExceeded
            }
            for name in samples.down + samples.up {
                guard Self.validFilename(name) else { throw TypingSoundPackStore.Failure.unsafeFile }
                fileNames[Data(name.utf8)] = name
                referenceCount += 1
                guard fileNames.count <= 128, referenceCount <= 768 else {
                    throw TypingSoundPackStore.Failure.limitsExceeded
                }
            }
        }
        return fileNames.values.sorted()
    }

    private static func validText(_ text: String, limit: Int) -> Bool {
        (1...limit).contains(text.utf8.count) && !text.trimmingCharacters(in: .whitespaces).isEmpty
            && text.rangeOfCharacter(from: .controlCharacters) == nil
    }

    private static func validFilename(_ name: String) -> Bool {
        guard validText(name, limit: 200), !name.hasPrefix("."),
              name.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:")) == nil else { return false }
        return name.hasSuffix(".wav") || name.hasSuffix(".mp3")
    }
}

struct TypingSoundPackStore: Sendable {
    enum Failure: Error, Equatable {
        case invalidManifest, unsafeFile, limitsExceeded, invalidAudio, alreadyImported, cannotStore, notRemovable
    }

    private static let configName = "config.json"
    private static let manifestLimit = 64 * 1_024
    private static let fileLimit = 2 * 1_024 * 1_024
    private static let packLimit = 24 * 1_024 * 1_024
    private static let playbackFrameLimit = 2_000_000 // mono Float32 at 48 kHz
    private static let storedPackLimit = 32
    private static let storeLock = NSLock()

    static var defaultRoot: URL {
        let fallback = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/Application Support/com.tina.utils", isDirectory: true)
        return (PrivateFileStore.containerURL ?? fallback)
            .appendingPathComponent("TypingSoundPacks", isDirectory: true)
    }

    static var defaultBuiltInRoot: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("TypingSounds", isDirectory: true)
    }

    let root: URL
    private let builtInRoot: URL?

    init(root: URL = Self.defaultRoot, builtInRoot: URL? = Self.defaultBuiltInRoot) {
        self.root = root
        self.builtInRoot = builtInRoot
    }

    func builtInPack(for category: TypingSoundPack.Category) -> TypingSoundPack? {
        let folder = category == .keyboard ? "Keyboard" : "Mouse"
        let id = category == .keyboard ? TypingSoundPack.bundledID : TypingSoundPack.bundledMouseID
        guard let url = builtInRoot?.appendingPathComponent(folder, isDirectory: true),
              let pack = loadPack(at: url, builtInID: id), pack.category == category else { return nil }
        return pack
    }

    /// Look up one selected pack without scanning unrelated imports.
    func pack(id: String, for category: TypingSoundPack.Category) -> TypingSoundPack? {
        let builtInID = category == .keyboard ? TypingSoundPack.bundledID : TypingSoundPack.bundledMouseID
        if id.isEmpty || id == builtInID { return builtInPack(for: category) }
        guard Self.isStorageID(id), let directory = try? OpenDirectory(root),
              let pack = loadPack(at: root.appendingPathComponent(id, isDirectory: true), parent: directory),
              pack.category == category else { return nil }
        return pack
    }

    func packs() -> [TypingSoundPack] {
        let builtIn = [builtInPack(for: .keyboard), builtInPack(for: .mouse)].compactMap { $0 }
        guard let directory = try? OpenDirectory(root) else { return builtIn }
        // Imports publish only by rename, so readers never need to wait for
        // decoding or listing in-progress staging folders.
        let imported = storedIDs(in: directory).compactMap {
            loadPack(at: root.appendingPathComponent($0, isDirectory: true), parent: directory)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return builtIn + imported
    }

    func importPack(from folder: URL) throws -> TypingSoundPack {
        // Never reopen the selected folder by path after capturing its descriptor.
        let source = try OpenDirectory(folder)
        let manifestData = try source.readFile(named: Self.configName, limit: Self.manifestLimit)
        let manifest = try Self.decodeManifest(manifestData)
        let names = try manifest.validatedSampleNames()
        let id = manifest.storageID

        return try Self.storeLock.withLock {
            let store = try prepareStore()
            let ids = storedIDs(in: store)
            guard !ids.contains(id) else { throw Failure.alreadyImported }
            guard ids.count < Self.storedPackLimit else { throw Failure.limitsExceeded }

            let stageName = ".import-\(UUID().uuidString)"
            guard mkdirat(store.fd, stageName, 0o700) == 0 else { throw Failure.cannotStore }
            let stage = root.appendingPathComponent(stageName, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: stage) }

            try Self.write(manifestData, to: stage.appendingPathComponent(Self.configName))
            var encodedBytes = 0
            var pcmBytes = 0
            var playbackFrames = 0
            for name in names {
                let data = try source.readFile(named: name, limit: Self.fileLimit)
                encodedBytes += data.count
                guard encodedBytes <= Self.packLimit else { throw Failure.limitsExceeded }
                let destination = stage.appendingPathComponent(name, isDirectory: false)
                try Self.write(data, to: destination)
                let pcm = try TypingSoundPack.decodeSample(at: destination)
                pcmBytes += Int(pcm.frameLength) * Int(pcm.format.channelCount) * MemoryLayout<Float>.size
                playbackFrames += Int(ceil(Double(pcm.frameLength) * 48_000 / pcm.format.sampleRate))
                guard pcmBytes <= Self.packLimit, playbackFrames <= Self.playbackFrameLimit else {
                    throw Failure.limitsExceeded
                }
            }

            // Same-directory rename makes the full pack visible at once. The
            // exclusive flag also prevents competing app instances replacing it.
            guard renameatx_np(store.fd, stageName, store.fd, id, UInt32(RENAME_EXCL)) == 0 else {
                throw errno == EEXIST ? Failure.alreadyImported : Failure.cannotStore
            }
            return Self.pack(manifest, names: names, at: root.appendingPathComponent(id, isDirectory: true), id: id)
        }
    }

    func removePack(id: String) throws {
        try Self.storeLock.withLock {
            guard Self.isStorageID(id), let store = try? OpenDirectory(root),
                  let item = try? OpenDirectory(parent: store, name: id),
                  let bytes = try? item.readFile(named: Self.configName, limit: Self.manifestLimit),
                  let manifest = try? Self.decodeManifest(bytes), manifest.storageID == id
            else { throw Failure.notRemovable }
            // Move the entire owned entry out of the visible namespace before
            // deleting. A symlink or directory substitution is not traversed.
            let removed = ".removed-\(UUID().uuidString)"
            guard renameatx_np(store.fd, id, store.fd, removed, UInt32(RENAME_EXCL)) == 0 else {
                throw Failure.cannotStore
            }
            do {
                try FileManager.default.removeItem(at: root.appendingPathComponent(removed, isDirectory: true))
            } catch {
                throw Failure.cannotStore
            }
        }
    }

    private func loadPack(at url: URL, parent: OpenDirectory? = nil, builtInID: String? = nil) -> TypingSoundPack? {
        let opened: OpenDirectory?
        if let parent {
            opened = try? OpenDirectory(parent: parent, name: url.lastPathComponent)
        } else {
            opened = try? OpenDirectory(url)
        }
        guard let directory = opened else { return nil }
        guard let data = try? directory.readFile(named: Self.configName, limit: Self.manifestLimit),
              let manifest = try? Self.decodeManifest(data),
              builtInID != nil || url.lastPathComponent == manifest.storageID,
              let names = try? manifest.validatedSampleNames()
        else { return nil }

        var total = 0
        for name in names {
            guard let size = try? directory.fileSize(named: name, limit: Self.fileLimit) else { return nil }
            total += size
            if total > Self.packLimit { return nil }
        }
        return Self.pack(manifest, names: names, at: url, id: builtInID ?? manifest.storageID)
    }

    private static func decodeManifest(_ data: Data) throws -> TypingSoundPackManifest {
        guard let manifest = try? JSONDecoder().decode(TypingSoundPackManifest.self, from: data) else {
            throw Failure.invalidManifest
        }
        return manifest
    }

    private func prepareStore() throws -> OpenDirectory {
        guard root.isFileURL else { throw Failure.cannotStore }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let directory = try OpenDirectory(root)
            var info = stat()
            guard fstat(directory.fd, &info) == 0, info.st_uid == geteuid(),
                  fchmod(directory.fd, 0o700) == 0 else { throw Failure.cannotStore }
            return directory
        } catch {
            throw Failure.cannotStore
        }
    }

    private static func pack(_ manifest: TypingSoundPackManifest, names: [String], at url: URL,
                             id: String) -> TypingSoundPack {
        TypingSoundPack(id: id, name: manifest.metadata.name, brand: manifest.metadata.brand,
                        author: manifest.metadata.author, category: manifest.category,
                        licenseType: manifest.license.type, licenseURL: manifest.license.url,
                        sampleURLs: names.map { url.appendingPathComponent($0, isDirectory: false) },
                        supportsKeyUp: manifest.metadata.supportsKeyUp ?? false, mappings: manifest.sounds,
                        directory: url)
    }

    private static func write(_ bytes: Data, to url: URL) throws {
        // Without overwriting, alternate case names on a case-insensitive
        // destination cannot silently change an earlier staged sample.
        do {
            try bytes.write(to: url, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            throw Failure.cannotStore
        }
    }

    private func storedIDs(in directory: OpenDirectory) -> [String] {
        // The descriptor was opened with no-follow; use it to read the app's
        // bounded private namespace, not a user-selected import directory.
        let streamFD = dup(directory.fd)
        guard streamFD >= 0 else { return [] }
        guard let stream = fdopendir(streamFD) else {
            close(streamFD)
            return []
        }
        defer { closedir(stream) }
        var ids: [String] = []
        while let entry = readdir(stream), ids.count <= Self.storedPackLimit {
            let length = Int(entry.pointee.d_namlen)
            guard length == 36 else { continue }
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix(length), as: UTF8.self) }
            if Self.isStorageID(name) { ids.append(name) }
        }
        return ids
    }

    private static func isStorageID(_ name: String) -> Bool {
        UUID(uuidString: name)?.uuidString.lowercased() == name
    }

    private final class OpenDirectory {
        let fd: Int32

        init(_ url: URL) throws {
            guard url.isFileURL else { throw Failure.unsafeFile }
            fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { throw Failure.unsafeFile }
        }

        init(parent: OpenDirectory, name: String) throws {
            fd = openat(parent.fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { throw Failure.unsafeFile }
        }

        deinit { close(fd) }

        func fileSize(named name: String, limit: Int) throws -> Int {
            let (file, info) = try openFile(named: name, limit: limit)
            close(file)
            return Int(info.st_size)
        }

        func readFile(named name: String, limit: Int) throws -> Data {
            let (file, initial) = try openFile(named: name, limit: limit)
            defer { close(file) }
            var data = Data(count: Int(initial.st_size))
            let complete = data.withUnsafeMutableBytes { bytes -> Bool in
                guard let base = bytes.baseAddress else { return false }
                var offset = 0
                while offset < bytes.count {
                    let count = read(file, base.advanced(by: offset), bytes.count - offset)
                    if count < 0 && errno == EINTR { continue }
                    guard count > 0 else { return false }
                    offset += count
                }
                return true
            }
            var final = stat()
            guard complete, fstat(file, &final) == 0, final.st_size == initial.st_size,
                  final.st_mtimespec.tv_sec == initial.st_mtimespec.tv_sec,
                  final.st_mtimespec.tv_nsec == initial.st_mtimespec.tv_nsec,
                  final.st_ctimespec.tv_sec == initial.st_ctimespec.tv_sec,
                  final.st_ctimespec.tv_nsec == initial.st_ctimespec.tv_nsec
            else { throw Failure.unsafeFile }
            return data
        }

        private func openFile(named name: String, limit: Int) throws -> (Int32, stat) {
            let file = openat(fd, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard file >= 0 else { throw Failure.unsafeFile }
            do {
                var info = stat()
                guard fstat(file, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
                      info.st_nlink == 1, info.st_size > 0,
                      Self.hasExactFilename(name, file: file), try !Self.isFinderAlias(file)
                else { throw Failure.unsafeFile }
                guard info.st_size <= limit else { throw Failure.limitsExceeded }
                return (file, info)
            } catch {
                close(file)
                throw error
            }
        }

        private static func hasExactFilename(_ name: String, file: Int32) -> Bool {
            // openat can match the wrong case on case-insensitive volumes.
            // Ask the opened descriptor for its real name, not an earlier scan
            // of the directory that could have raced with an entry replacement.
            var attributes = attrlist()
            attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
            attributes.commonattr = UInt32(ATTR_CMN_NAME)
            var storage = [UInt8](repeating: 0, count: 512)
            return storage.withUnsafeMutableBytes { bytes in
                guard fgetattrlist(file, &attributes, bytes.baseAddress, bytes.count, 0) == 0 else { return false }
                // The buffer begins with its length followed by attrreference_t.
                let end = Int(bytes.loadUnaligned(as: UInt32.self))
                let referenceOffset = MemoryLayout<UInt32>.size
                let reference = bytes.loadUnaligned(fromByteOffset: referenceOffset, as: attrreference_t.self)
                let start = referenceOffset + Int(reference.attr_dataoffset)
                let length = Int(reference.attr_length)
                guard start >= referenceOffset + MemoryLayout<attrreference_t>.size,
                      end <= bytes.count, length > 0, start + length <= end,
                      bytes[start + length - 1] == 0
                else { return false }
                return bytes[start..<(start + length - 1)].elementsEqual(name.utf8)
            }
        }

        private static func isFinderAlias(_ file: Int32) throws -> Bool {
            var bytes = [UInt8](repeating: 0, count: 32)
            let length = bytes.withUnsafeMutableBytes {
                fgetxattr(file, "com.apple.FinderInfo", $0.baseAddress, $0.count, 0, 0)
            }
            if length < 0 {
                if errno == ENOATTR || errno == ENOTSUP { return false }
                throw Failure.unsafeFile
            }
            // Finder's big-endian kIsAlias flag lives in bytes 8–9.
            guard length == bytes.count else { throw Failure.unsafeFile }
            return bytes[8] & 0x80 != 0
        }
    }
}
