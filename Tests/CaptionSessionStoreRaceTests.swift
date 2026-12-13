// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// Deterministic external-entry interleavings using only disposable real folders.
enum CaptionSessionStoreRaceTests {
    static func run(_ suite: TestSuite) {
        withFolder(suite) { root in
            try lateCreator(suite, root: root.appendingPathComponent("create"))
            for operation in ["update", "delete", "clear"] {
                for kind in ["file", "directory", "symlink"] {
                    try replacement(
                        suite, root: root.appendingPathComponent("\(operation)-\(kind)"),
                        operation: operation, kind: kind, occupyRestore: false)
                }
                for kind in ["file", "directory", "symlink"] {
                    try replacement(
                        suite, root: root.appendingPathComponent("\(operation)-\(kind)-restore-conflict"),
                        operation: operation, kind: kind, occupyRestore: true)
                }
            }
            try updatePublicationConflict(suite, root: root.appendingPathComponent("update-publish"))
            try movedDirectory(suite, root: root.appendingPathComponent("moved"))
            try unsafeNamespace(suite, root: root.appendingPathComponent("unsafe"))
            try cooperatingStores(suite, root: root.appendingPathComponent("cooperating"))
            try crashRecovery(suite, root: root.appendingPathComponent("crashes"))
        }
    }

    private static func withFolder(_ suite: TestSuite, _ body: (URL) throws -> Void) {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("caption-store-races-\(UUID())")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            try body(root)
        } catch {
            suite.expect(false, "synthetic caption race fixture failed: \(error)")
        }
    }

    private static func session(text: String = "Complete old checkpoint") -> CaptionSession {
        CaptionSession(
            id: UUID(uuidString: "11223344-1111-4111-8111-111111111111")!,
            startedAt: Date(timeIntervalSince1970: 1_759_999_000),
            endedAt: Date(timeIntervalSince1970: 1_759_999_010), localeIdentifier: "en-US",
            segments: [CaptionSegment(start: 0, end: 1, text: text)])
    }

    private static func lateCreator(_ suite: TestSuite, root: URL) throws {
        var injected = false
        let marker = Data("unrelated document created immediately before publication".utf8)
        let value = session()
        let destination = root.appendingPathComponent(CaptionSessionStore(directory: root).fileName(for: value))
        let store = CaptionSessionStore(
            directory: root,
            fileIOHook: { event in
                guard event.operation == .publish, event.moment == .before, !injected else { return }
                injected = true
                do { try marker.write(to: destination) } catch { suite.expect(false, "late-create fixture: \(error)") }
            })
        var failed = false
        do { try store.save(value) } catch { failed = true }
        suite.expect(injected && failed, "late publication collision executes and fails closed")
        suite.expect(
            (try? Data(contentsOf: destination)) == marker,
            "exclusive publication never overwrites the late creator")
    }

    private static func replacement(
        _ suite: TestSuite, root: URL, operation: String,
        kind: String, occupyRestore: Bool
    ) throws {
        let value = session()
        let destination = try CaptionSessionStore(directory: root).save(value)!
        let target = root.appendingPathComponent("user-target.txt")
        let marker = Data("unrelated replacement entry".utf8)
        let second = Data("second occupant must also survive".utf8)
        try marker.write(to: target)
        var injected = false
        var restoredConflict = false
        let store = CaptionSessionStore(
            directory: root,
            fileIOHook: { event in
                do {
                    if event.operation == .capture, event.moment == .before, !injected {
                        injected = true
                        try FileManager.default.removeItem(at: destination)  // This fixture owns the original file.
                        switch kind {
                        case "directory":
                            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
                            try marker.write(to: destination.appendingPathComponent("precious.txt"))
                        case "symlink":
                            try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: target)
                        default: try marker.write(to: destination)
                        }
                    }
                    if occupyRestore, event.operation == .restore, event.moment == .before, !restoredConflict {
                        restoredConflict = true
                        try second.write(to: destination)
                    }
                } catch { suite.expect(false, "\(operation)/\(kind) scheduling: \(error)") }
            })
        var failure: Error?
        do {
            switch operation {
            case "update": try store.save(session(text: "Complete new checkpoint"))
            case "clear": try store.deleteAll()
            default: try store.delete(value)
            }
        } catch { failure = error }
        let label = "\(operation)/\(kind)/restoreConflict=\(occupyRestore)"
        suite.expect(injected && failure != nil, "\(label) detects the substituted identity")
        if occupyRestore {
            suite.expect(
                restoredConflict && (try? Data(contentsOf: destination)) == second,
                "\(label) never overwrites the second occupant during restoration")
            let preserved = (failure as? CaptionSessionFileIO.Failure)?.recoveryURL
            let preservedData = kind == "directory" ? preserved?.appendingPathComponent("precious.txt") : preserved
            suite.expect(
                preservedData != nil && (try? Data(contentsOf: preservedData!)) == marker,
                "\(label) returns the actual preserved original replacement path")
            suite.expect(store.loadAll().isEmpty, "unverified displaced entries never become recovery history")
            suite.expect(
                preserved != nil
                    && !FileManager.default.fileExists(
                        atPath: preserved!.deletingLastPathComponent().appendingPathComponent("payload").path),
                "handled failure removes only Tina's pending payload, not the foreign capture")
        } else {
            let protected = kind == "directory" ? destination.appendingPathComponent("precious.txt") : destination
            suite.expect(
                (try? Data(contentsOf: protected)) == marker,
                "\(label) restores and preserves replacement bytes/children/link target")
            if kind == "symlink" {
                suite.expect(
                    (try? FileManager.default.destinationOfSymbolicLink(atPath: destination.path)) != nil,
                    "\(label) preserves the link itself rather than following it")
            }
        }
        suite.expect((try? Data(contentsOf: target)) == marker, "\(label) leaves independent user target untouched")
    }

    private static func updatePublicationConflict(_ suite: TestSuite, root: URL) throws {
        let old = session()
        let destination = try CaptionSessionStore(directory: root).save(old)!
        let oldBytes = try Data(contentsOf: destination)
        let marker = Data("late occupant after verified capture".utf8)
        var injected = false
        let store = CaptionSessionStore(
            directory: root,
            fileIOHook: { event in
                guard event.operation == .publish, event.moment == .before, !injected else { return }
                injected = true
                do { try marker.write(to: destination) } catch { suite.expect(false, "update late creator: \(error)") }
            })
        var failure: Error?
        do { try store.save(session(text: "Complete new checkpoint")) } catch { failure = error }
        let preserved = (failure as? CaptionSessionFileIO.Failure)?.recoveryURL
        suite.expect(
            injected && failure != nil, "verified update still fails closed if publication name becomes occupied")
        suite.expect((try? Data(contentsOf: destination)) == marker, "update and rollback never clobber late occupant")
        suite.expect(
            preserved != nil && (try? Data(contentsOf: preserved!)) == oldBytes,
            "failed update leaves the complete prior checkpoint at its reported recovery path")
        suite.expect(
            store.loadAll().first?.segments == old.segments, "the verified prior checkpoint remains discoverable")
        try FileManager.default.removeItem(at: destination)  // Remove only this fixture's injected marker.
        let resumed = try store.save(session(text: "Complete new checkpoint"))
        suite.expect(
            resumed == destination && store.loadAll().first?.spokenText == "Complete new checkpoint",
            "retry restores the original pathname then saves the complete replacement")
    }

    private static func movedDirectory(_ suite: TestSuite, root: URL) throws {
        let value = session()
        let selected = root.appendingPathComponent("selected")
        let moved = root.appendingPathComponent("renamed")
        let destination = try CaptionSessionStore(directory: selected).save(value)!
        let marker = Data("unrelated entry in replacement directory".utf8)
        var injected = false
        let store = CaptionSessionStore(
            directory: selected,
            fileIOHook: { event in
                guard event.operation == .capture, event.moment == .before, !injected else { return }
                injected = true
                do {
                    try FileManager.default.moveItem(at: selected, to: moved)
                    try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: false)
                    try marker.write(to: destination)
                } catch { suite.expect(false, "directory-move fixture: \(error)") }
            })
        let saved = try store.save(session(text: "Complete new checkpoint"))
        suite.expect(
            injected && (try? Data(contentsOf: destination)) == marker,
            "pinned directory operations cannot be redirected to a replacement parent")
        suite.expect(
            saved?.deletingLastPathComponent().resolvingSymlinksInPath() == moved.resolvingSymlinksInPath(),
            "successful save reports the pinned directory's actual moved location")
    }

    private static func cooperatingStores(_ suite: TestSuite, root: URL) throws {
        let old = session()
        try CaptionSessionStore(directory: root).save(old)
        var contended = false
        var observedLiveCapture = false
        var injected = false
        let first = CaptionSessionStore(
            directory: root,
            fileIOHook: { event in
                guard event.operation == .capture, event.moment == .after, event.result == 0, !injected else { return }
                injected = true
                let second = CaptionSessionStore(directory: root)
                do { try second.save(session(text: "Second competing writer")) } catch let error
                    as CaptionSessionFileIO.Failure
                { contended = error.code == EWOULDBLOCK } catch {
                    suite.expect(false, "unexpected contention error: \(error)")
                }
                observedLiveCapture = !second.loadAll().isEmpty
            })
        try first.save(session(text: "First complete replacement"))
        suite.expect(injected && contended, "independent store writer fails closed while another transaction is live")
        suite.expect(!observedLiveCapture, "a live capture is not mistaken for recoverable crashed history")
        let second = CaptionSessionStore(directory: root)
        suite.expect(
            second.loadAll().first?.spokenText == "First complete replacement",
            "contending store cannot remove the live writer's payload")
        try second.save(session(text: "Second writer after release"))
        suite.expect(
            second.loadAll().first?.spokenText == "Second writer after release",
            "operation lock releases for subsequent independent writers")
    }

    private static func unsafeNamespace(_ suite: TestSuite, root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let anchor = root.appendingPathComponent(CaptionSessionFileIO.namespaceName)
        let marker = Data("reserved-name unrelated user file".utf8)
        try marker.write(to: anchor)
        let owned = session()
        try CaptionSessionStore.encoder().encode(owned).write(
            to: root.appendingPathComponent(CaptionSessionStore(directory: root).fileName(for: owned)))
        suite.expect(
            CaptionSessionStore(directory: root).loadAll().map(\.id) == [owned.id],
            "unsafe reserved namespace does not hide valid public history")
        var failed = false
        do { try CaptionSessionStore(directory: root).save(session()) } catch { failed = true }
        suite.expect(
            failed && (try? Data(contentsOf: anchor)) == marker,
            "a reserved-name collision fails closed and preserves unrelated contents")
        try FileManager.default.removeItem(at: anchor)
        try FileManager.default.createDirectory(at: anchor, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: anchor.path)
        failed = false
        do { try CaptionSessionStore(directory: root).save(session()) } catch { failed = true }
        suite.expect(
            failed && (try? FileManager.default.contentsOfDirectory(atPath: anchor.path))?.isEmpty == true,
            "nonprivate transaction namespace rejects staging before writing transcript bytes")
    }

    private static func crashRecovery(_ suite: TestSuite, root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let executable = root.appendingPathComponent("caption-crash-probe")
        let compile = try process(
            URL(fileURLWithPath: "/usr/bin/xcrun"),
            arguments: [
                "swiftc", "-Onone", "-target", "arm64-apple-macosx14.0",
                repository.appendingPathComponent("Sources/Tina/Services/Captions/CaptionSupport.swift").path,
                repository.appendingPathComponent("Sources/Tina/Services/Captions/CaptionTranslationSupport.swift").path,
                repository.appendingPathComponent("Sources/Tina/Services/Captions/CaptionSessionFileIO.swift").path,
                repository.appendingPathComponent("Tests/Fixtures/CaptionSessionStoreCrashProbe.swift").path,
                "-o", executable.path,
            ])
        suite.expect(compile.status == 0, "crash-probe production-source compilation: \(compile.output)")
        guard compile.status == 0 else { return }
        for phase in ["capture", "publish"] {
            for legacy in [false, true] {
                let folder = root.appendingPathComponent("\(phase)-legacy=\(legacy)")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let old = session()
                let store = CaptionSessionStore(directory: folder)
                let original: URL
                if legacy {
                    original = folder.appendingPathComponent("caption-2025-10-08-213640-11223344.json")
                    try CaptionSessionStore.encoder().encode(old).write(to: original)
                } else {
                    original = try store.save(old)!
                }
                let killed = try process(executable, arguments: [folder.path, phase])
                suite.expect(
                    killed.status == 77, "\(phase)/\(legacy) interrupts immediately after actual atomic rename")
                let reopened = CaptionSessionStore(directory: folder)
                let expected = phase == "capture" ? "Complete old checkpoint" : "Complete new checkpoint"
                suite.expect(
                    reopened.loadAll().count == 1 && reopened.loadAll().first?.spokenText == expected,
                    "\(phase)/\(legacy) recovers complete \(expected) despite equal timestamp/count")
                let saved = try reopened.save(session(text: "Explicit retry after restart"))
                suite.expect(
                    saved == original && reopened.loadAll().first?.spokenText == "Explicit retry after restart",
                    "\(phase)/\(legacy) restart retry preserves original normal/legacy URL")
                if phase == "capture" { try reopened.delete(old) } else { try reopened.deleteAll() }
                suite.expect(
                    CaptionSessionStore(directory: folder).loadAll().isEmpty,
                    "\(phase)/\(legacy) explicit delete/clear cannot resurrect a prior checkpoint")
            }
        }
        for legacy in [false, true] {
            for equalMetadata in [false, true] {
                try consecutiveCrashes(
                    suite, root: root, executable: executable, legacy: legacy,
                    equalMetadata: equalMetadata)
            }
        }
        try retirementBarrier(suite, root: root, executable: executable)
        try unreadableRemoval(suite, root: root, executable: executable)
        let incompatible = root.appendingPathComponent("incompatible-legacy")
        try FileManager.default.createDirectory(at: incompatible, withIntermediateDirectories: true)
        let legacy = incompatible.appendingPathComponent("caption-2025-10-08-213640-11223344.json")
        let old = session()
        try CaptionSessionStore.encoder().encode(old).write(to: legacy)
        let interrupted = try process(executable, arguments: [incompatible.path, "capture"])
        suite.expect(interrupted.status == 77, "incompatible legacy fixture has a recoverable old checkpoint")
        let store = CaptionSessionStore(directory: incompatible)
        let occupied = incompatible.appendingPathComponent(store.fileName(for: old))
        let marker = Data("unrelated canonical occupant".utf8)
        try marker.write(to: occupied)
        var changed = session(text: "incompatible timestamp")
        changed.startedAt = old.startedAt.addingTimeInterval(7 * 24 * 3600)
        let unrelated = incompatible.appendingPathComponent("unrelated.txt")
        let unrelatedBytes = Data("unrelated neighboring document".utf8)
        try unrelatedBytes.write(to: unrelated)
        for attempt in 1...3 {
            var failed = false
            do { try CaptionSessionStore(directory: incompatible).save(changed) } catch { failed = true }
            suite.expect(
                failed && (try? Data(contentsOf: occupied)) == marker
                    && (try? Data(contentsOf: unrelated)) == unrelatedBytes,
                "incompatible legacy retry \(attempt) preserves both unrelated occupants")
            suite.expect(
                CaptionSessionStore(directory: incompatible).loadAll() == [old],
                "failed publication \(attempt) never retires the sole incompatible legacy recovery checkpoint")
        }

        let many = root.appendingPathComponent("bounded-descriptors")
        try FileManager.default.createDirectory(at: many, withIntermediateDirectories: true)
        for _ in 0..<96 {
            var value = session()
            value.id = UUID()
            try CaptionSessionStore.encoder().encode(value).write(
                to: many.appendingPathComponent(CaptionSessionStore(directory: many).fileName(for: value)))
        }
        let bounded = try process(executable, arguments: [many.path, "limited-history"])
        suite.expect(
            bounded.status == 0,
            "96-file load/update/clear succeeds with64 FD softlimit: \(bounded.output)")
        for operation in ["delete", "clear"] {
            let folder = root.appendingPathComponent("published-then-\(operation)")
            let value = session()
            try CaptionSessionStore(directory: folder).save(value)
            let killed = try process(executable, arguments: [folder.path, "publish"])
            suite.expect(killed.status == 77, "\(operation) fixture leaves published and prior copies")
            let reopened = CaptionSessionStore(directory: folder)
            if operation == "delete" { try reopened.delete(value) } else { try reopened.deleteAll() }
            suite.expect(
                CaptionSessionStore(directory: folder).loadAll().isEmpty,
                "\(operation) retires hidden prior checkpoints even without an intervening retry")
        }
        let retiredFolder = root.appendingPathComponent("interrupted-retirement")
        try CaptionSessionStore(directory: retiredFolder).save(session())
        let captureExit = try process(executable, arguments: [retiredFolder.path, "capture"])
        let retireExit = try process(executable, arguments: [retiredFolder.path, "retire"])
        suite.expect(
            captureExit.status == 77 && retireExit.status == 77,
            "real process interruption occurs after atomic recovery retirement")
        suite.expect(
            CaptionSessionStore(directory: retiredFolder).loadAll().isEmpty,
            "retired checkpoint cannot reappear after interrupted cleanup")
        try CaptionSessionStore(directory: retiredFolder).deleteAll()
        let retiredItems = FileManager.default.enumerator(at: retiredFolder, includingPropertiesForKeys: nil)!
            .allObjects.compactMap { $0 as? URL }.filter { $0.lastPathComponent == "captured" }
        suite.expect(retiredItems.isEmpty, "explicit clear finishes physical removal after interrupted retirement")
        let malformed = root.appendingPathComponent("unverified-recovery")
        try CaptionSessionStore(directory: malformed).save(session())
        let killed = try process(executable, arguments: [malformed.path, "capture"])
        suite.expect(killed.status == 77, "unverified recovery fixture captures a complete checkpoint")
        let anchor = malformed.appendingPathComponent(CaptionSessionFileIO.namespaceName)
        let transaction = try FileManager.default.contentsOfDirectory(at: anchor, includingPropertiesForKeys: nil)
            .first!
        let manifestURL = transaction.appendingPathComponent("manifest.json")
        var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as! [String: Any]
        manifest["sessionID"] = UUID().uuidString
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL)
        let captured = transaction.appendingPathComponent("captured")
        let bytes = try Data(contentsOf: captured)
        let reopened = CaptionSessionStore(directory: malformed)
        suite.expect(reopened.loadAll().isEmpty, "foreign manifest identity never grants recovery ownership")
        try reopened.deleteAll()
        suite.expect(
            (try? Data(contentsOf: captured)) == bytes,
            "clear never removes unauthenticated transaction contents")
        for operation in ["delete", "clear"] {
            let folder = root.appendingPathComponent("interrupted-\(operation)")
            let value = session()
            try CaptionSessionStore(directory: folder).save(value)
            let killed = try process(executable, arguments: [folder.path, operation])
            suite.expect(killed.status == 77, "\(operation) interrupts after captured removal intent")
            suite.expect(
                CaptionSessionStore(directory: folder).loadAll().isEmpty,
                "\(operation) quarantine is never adopted as an interrupted update")
            try CaptionSessionStore(directory: folder).deleteAll()
            let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)!
            let remaining = enumerator.allObjects.compactMap { $0 as? URL }.filter {
                $0.lastPathComponent == "captured"
            }
            suite.expect(remaining.isEmpty, "explicit clear retries physical removal of verified delete quarantine")
        }
    }

    private static func retirementBarrier(_ suite: TestSuite, root: URL, executable: URL) throws {
        for failureMode in ["process-exit", "retire-conflict", "unreadable"] {
            // Permission denial is not meaningful when the runner is root.
            if failureMode == "unreadable" && geteuid() == 0 { continue }
            let folder = root.appendingPathComponent("barrier-\(failureMode)")
            let store = CaptionSessionStore(directory: folder)
            let original = try store.save(session())!
            let firstExit = try process(executable, arguments: [folder.path, "publish"])
            suite.expect(firstExit.status == 77, "\(failureMode) fixture leaves a public checkpoint and predecessor")
            let publicBytes = try Data(contentsOf: original)
            let anchor = folder.appendingPathComponent(CaptionSessionFileIO.namespaceName)
            let stage = try FileManager.default.contentsOfDirectory(at: anchor, includingPropertiesForKeys: nil).first!
            let captured = stage.appendingPathComponent("captured")
            let priorBytes = try Data(contentsOf: captured)
            let retired = stage.appendingPathComponent("retired.json")
            if failureMode == "process-exit" {
                let stopped = try process(executable, arguments: [folder.path, "update-retire"])
                suite.expect(stopped.status == 77, "next update exits after retiring its predecessor, before capture")
                suite.expect(
                    (try? Data(contentsOf: original)) == publicBytes,
                    "interrupted retirement leaves the authoritative public checkpoint unchanged")
                suite.expect(
                    CaptionSessionStore(directory: folder).loadAll().first?.spokenText == "Complete new checkpoint",
                    "retirement interruption cannot roll history back to the predecessor")
            } else {
                var capturedPublic = false
                var injected = false
                let marker = Data("unrelated retirement destination occupant".utf8)
                if failureMode == "unreadable" {
                    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: captured.path)
                }
                defer {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: captured.path)
                }
                let guarded = CaptionSessionStore(
                    directory: folder,
                    fileIOHook: { event in
                        if event.operation == .capture { capturedPublic = true }
                        guard failureMode == "retire-conflict", event.operation == .retire,
                            event.moment == .before, !injected
                        else { return }
                        injected = true
                        do { try marker.write(to: retired) } catch {
                            suite.expect(false, "retirement conflict fixture: \(error)")
                        }
                    })
                for attempt in 1...2 {
                    var failed = false
                    do { try guarded.save(session(text: "Not committed")) } catch { failed = true }
                    suite.expect(
                        failed && !capturedPublic && (try? Data(contentsOf: original)) == publicBytes,
                        "\(failureMode) attempt\(attempt) aborts before recapturing the public checkpoint")
                    // Keep the same unresolved marker across retries: the
                    // second scan must not silently treat its predecessor as absent.
                    if failureMode == "retire-conflict" {
                        suite.expect(
                            injected && (try? Data(contentsOf: retired)) == marker,
                            "exclusive retirement preserves the unrelated marker")
                    }
                }
                if failureMode == "retire-conflict" { try FileManager.default.removeItem(at: retired) }
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: captured.path)
                suite.expect(
                    (try? Data(contentsOf: captured)) == priorBytes,
                    "uncertain or failed retirement preserves the previous checkpoint bytes")
            }
            try CaptionSessionStore(directory: folder).save(session(text: "Safe retry"))
            suite.expect(
                CaptionSessionStore(directory: folder).loadAll().first?.spokenText == "Safe retry",
                "retry succeeds after the retirement interruption or error is resolved")
        }
    }

    private static func unreadableRemoval(_ suite: TestSuite, root: URL, executable: URL) throws {
        guard geteuid() != 0 else { return }  // Root can read mode-000 files.
        for operation in ["delete", "clear"] {
            for legacy in [false, true] {
                for recovery in [false, true] {
                    let label = "\(operation) legacy=\(legacy) recovery=\(recovery)"
                    let folder = root.appendingPathComponent(label)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                    let old = session()
                    let store = CaptionSessionStore(directory: folder)
                    let original: URL
                    if legacy {
                        original = folder.appendingPathComponent("caption-2025-10-08-213640-11223344.json")
                        try CaptionSessionStore.encoder().encode(old).write(to: original)
                    } else {
                        original = try store.save(old)!
                    }
                    let unreadable: URL
                    if recovery {
                        let exited = try process(executable, arguments: [folder.path, "publish"])
                        suite.expect(exited.status == 77, "\(label) leaves a public copy and an older checkpoint")
                        let anchor = folder.appendingPathComponent(CaptionSessionFileIO.namespaceName)
                        let stage = try FileManager.default.contentsOfDirectory(
                            at: anchor, includingPropertiesForKeys: nil
                        ).first!
                        unreadable = stage.appendingPathComponent("captured")
                    } else {
                        unreadable = original
                    }
                    let unrelated = folder.appendingPathComponent("caption-unrelated.json")
                    let unrelatedBytes = Data("unrelated text".utf8)
                    try unrelatedBytes.write(to: unrelated)
                    let originalBytes = try Data(contentsOf: original)
                    let unreadableBytes = try Data(contentsOf: unreadable)
                    let fm = FileManager.default
                    func remove() throws {
                        if operation == "delete" { try store.delete(old) } else { try store.deleteAll() }
                    }
                    try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: unrelated.path)
                    defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: unrelated.path) }
                    try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: unreadable.path)
                    defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: unreadable.path) }
                    var failedClosed = false
                    do { try remove() } catch let failure as CaptionSessionFileIO.Failure {
                        failedClosed = failure.code == EACCES
                    }
                    suite.expect(failedClosed, "\(label) reports read denial instead of successful removal")
                    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: unreadable.path)
                    suite.expect(
                        (try? Data(contentsOf: original)) == originalBytes
                            && (try? Data(contentsOf: unreadable)) == unreadableBytes,
                        "\(label) preserves the public file and unreadable checkpoint on failure")
                    try remove()
                    suite.expect(
                        CaptionSessionStore(directory: folder).loadAll().isEmpty,
                        "\(label) succeeds after access returns without resurrecting history")
                    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: unrelated.path)
                    suite.expect(
                        (try? Data(contentsOf: unrelated)) == unrelatedBytes,
                        "\(label) leaves unrelated files untouched")
                }
            }
        }
        let store = CaptionSessionStore(directory: root.appendingPathComponent("unreadable-prefix-neighbor"))
        let requested = session()
        let target = try store.save(requested)!
        var neighbor = session(text: "Different full identity")
        neighbor.id = UUID(uuidString: "11223344-2222-4222-8222-222222222222")!
        let neighborURL = try store.save(neighbor)!
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: neighborURL.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: neighborURL.path) }
        try store.delete(requested)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: neighborURL.path)
        suite.expect(
            !fm.fileExists(atPath: target.path) && store.loadAll() == [neighbor],
            "an unreadable same-prefix public filename with a different full ID cannot block or join Delete")
    }

    private static func consecutiveCrashes(
        _ suite: TestSuite, root: URL, executable: URL, legacy: Bool, equalMetadata: Bool
    ) throws {
        let label = "consecutive-legacy=\(legacy)-equalMetadata=\(equalMetadata)"
        let folder = root.appendingPathComponent(label)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let store = CaptionSessionStore(directory: folder)
        var first = session(text: "First line")
        first.endedAt = first.startedAt.addingTimeInterval(20)
        first.segments += [
            CaptionSegment(start: 1, end: 2, text: "Second line"),
            CaptionSegment(start: 2, end: 3, text: "Third line"),
        ]
        var second = first
        var third = first
        if equalMetadata {
            // Keep IDs, timestamps and counts equal; bytes and order still differ.
            second.segments.reverse()
            third.segments.swapAt(0, 1)
        } else {
            // The freshly published checkpoints must beat larger, later-dated captures.
            second.endedAt = first.startedAt.addingTimeInterval(10)
            second.segments = [CaptionSegment(start: 0, end: 1, text: "Complete new checkpoint")]
            third.endedAt = first.startedAt.addingTimeInterval(5)
            third.segments = [CaptionSegment(start: 0, end: 1, text: "Complete newest checkpoint")]
        }
        let original: URL
        if legacy {
            original = folder.appendingPathComponent("caption-2025-10-08-213640-11223344.json")
            try CaptionSessionStore.encoder().encode(first).write(to: original)
        } else {
            original = try store.save(first)!
        }
        let snapshot = root.appendingPathComponent("\(label)-next.json")
        func crash(_ phase: String, with value: CaptionSession, cycle: Int) throws {
            try CaptionSessionStore.encoder().encode(value).write(to: snapshot)
            let result = try process(executable, arguments: [folder.path, phase, snapshot.path])
            suite.expect(result.status == 77, "\(label) cycle \(cycle) exits after \(phase): \(result.output)")
        }
        for (index, published) in [second, third].enumerated() {
            let cycle = index + 1
            try crash("publish", with: published, cycle: cycle)
            let disk = try CaptionSessionStore.decoder().decode(CaptionSession.self, from: Data(contentsOf: original))
            suite.expect(disk == published, "\(label) cycle \(cycle) publishes complete bytes at the original URL")

            // Do not open history between child exits: the prior publication
            // must already win when its successor captures it and then dies.
            try crash("capture", with: first, cycle: cycle)
            suite.expect(
                !FileManager.default.fileExists(atPath: original.path),
                "\(label) cycle \(cycle) dies after capture, before publishing the next payload")
            let recovered = CaptionSessionStore(directory: folder).loadAll()
            suite.expect(
                recovered == [published],
                "\(label) cycle \(cycle) recovers the exact latest publication, not its predecessor")
        }
        let retry = session(text: "Retry after consecutive crashes")
        let retried = try CaptionSessionStore(directory: folder).save(retry)
        suite.expect(
            retried == original && CaptionSessionStore(directory: folder).loadAll() == [retry],
            "\(label) retry uses the original URL and leaves only the new checkpoint discoverable")
        try CaptionSessionStore(directory: folder).delete(retry)
        suite.expect(
            CaptionSessionStore(directory: folder).loadAll().isEmpty,
            "\(label) explicit delete cannot resurrect older checkpoints")
    }

    private static func process(_ executable: URL, arguments: [String]) throws -> (status: Int32, output: String) {
        let child = Process()
        child.executableURL = executable
        child.arguments = arguments
        let output = Pipe()
        child.standardOutput = output
        child.standardError = output
        try child.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        child.waitUntilExit()
        return (child.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
