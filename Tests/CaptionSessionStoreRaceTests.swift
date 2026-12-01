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
        var failed = false
        do { try store.save(changed) } catch { failed = true }
        suite.expect(
            failed && (try? Data(contentsOf: occupied)) == marker,
            "incompatible legacy retry never overwrites a canonical occupant")
        suite.expect(
            store.loadAll().first?.segments == old.segments,
            "failed publication never retires the only incompatible legacy recovery checkpoint")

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
