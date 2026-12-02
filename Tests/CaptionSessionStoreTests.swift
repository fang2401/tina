// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Real local files only, under disposable folders; no user caption data or preferences.
enum CaptionSessionStoreTests {
    static func run(_ suite: TestSuite) {
        ownership(suite)
        legacyIdentity(suite)
        stableIdentity(suite)
        occupiedDestination(suite)
        legacyPrefixNeighbors(suite)
        changedLegacyStart(suite)
        exportPrefixNeighbors(suite)
        damagedTiming(suite)
        repeatedExports(suite)
        competingExports(suite)
    }

    private static func withFolder(_ suite: TestSuite, _ body: (URL) throws -> Void) {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("caption-store-safety-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            try body(root)
        } catch {
            suite.expect(false, "caption store fixture failed: \(error)")
        }
    }

    private static func session(_ id: String = "12345678-1111-4111-8111-111111111111") -> CaptionSession {
        CaptionSession(
            id: UUID(uuidString: id)!, startedAt: Date(timeIntervalSince1970: 1_759_999_000),
            localeIdentifier: "en-US", segments: [CaptionSegment(start: 0, end: 1, text: "Keep me")])
    }

    private static func legacyName(_ session: CaptionSession, offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: offset)
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "caption-\(formatter.string(from: session.startedAt))-\(session.id.uuidString.prefix(8)).json"
    }

    private static func ownership(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let owned = session()
            let ownedURL = try store.save(owned)!
            let encoded = try CaptionSessionStore.encoder().encode(owned)
            let names = [
                "unrelated-user-document.json", "exported-copy.json", "\(ownedURL.lastPathComponent).copy.json",
                "caption-99999999-9999-4999-8999-999999999999.json", "caption-2025-99-99-999999-12345678.json",
                "caption-2000-01-01-000000-12345678.json", "caption-2025-10-09-085320-99999999.json",
            ]
            for name in names { try encoded.write(to: root.appendingPathComponent(name)) }
            let empty = CaptionSession(id: UUID(), localeIdentifier: "en-US")
            let emptyURL = root.appendingPathComponent(store.fileName(for: empty))
            let emptyBytes = try CaptionSessionStore.encoder().encode(empty)
            try emptyBytes.write(to: emptyURL)
            let broken = root.appendingPathComponent("caption-AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA.json")
            try Data("{unrelated malformed data".utf8).write(to: broken)
            let folder = root.appendingPathComponent("caption-BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB.json")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let child = folder.appendingPathComponent("precious.json")
            try encoded.write(to: child)
            // The link has a plausible managed name; following it would load another owner's data.
            let link = root.appendingPathComponent(legacyName(owned, offset: 14 * 3600))
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: child)
            let exported = try store.export(owned, as: .markdown)!
            let exportedBytes = try Data(contentsOf: exported)
            suite.expect(
                store.loadAll().map(\.id) == [owned.id],
                "only owned regular compatible session files enter history")
            try store.deleteAll()
            suite.expect(!FileManager.default.fileExists(atPath: ownedURL.path), "clear removes the owned session")
            for name in names {
                suite.expect(
                    (try? Data(contentsOf: root.appendingPathComponent(name))) == encoded,
                    "clear preserves unowned/look-alike JSON bytes: \(name)")
            }
            suite.expect(
                (try? Data(contentsOf: broken)) == Data("{unrelated malformed data".utf8),
                "clear preserves invalid managed-looking JSON")
            suite.expect((try? Data(contentsOf: child)) == encoded, "clear never recursively removes a JSON directory")
            suite.expect(
                (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil,
                "clear preserves managed-looking symbolic links")
            suite.expect((try? Data(contentsOf: exported)) == exportedBytes, "clear preserves explicit exports")
            suite.expect(store.loadAll().isEmpty, "unowned regular files and links never reappear as sessions")
            suite.expect(
                (try? Data(contentsOf: emptyURL)) == emptyBytes,
                "an app-named empty payload is not a compatible saved session and is preserved")
        }
    }

    private static func legacyIdentity(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            var original = session()
            // Both names came from genuine historical saves in different time zones.
            let legacy = root.appendingPathComponent(legacyName(original, offset: -11 * 3600))
            try CaptionSessionStore.encoder().encode(original).write(to: legacy)
            suite.expect(
                store.loadAll().map(\.id) == [original.id], "legacy file loads independently of current timezone")
            original.segments.append(CaptionSegment(start: 1, end: 2, text: "New tail"))
            original.endedAt = original.startedAt.addingTimeInterval(2)
            let saved = try store.save(original)
            suite.expect(saved == legacy, "updating a legacy ID reuses its verified actual URL, not today's timezone")
            suite.expect(
                store.loadAll().count == 1 && store.loadAll().first?.segments == original.segments,
                "legacy update preserves the complete transcript without a second session")
            let duplicates = try FileManager.default.contentsOfDirectory(atPath: root.path)
                .filter { $0 != CaptionSessionFileIO.namespaceName }
            suite.expect(
                duplicates == [legacy.lastPathComponent], "legacy save does not eagerly migrate or duplicate files")
            let otherZone = root.appendingPathComponent(legacyName(original, offset: 14 * 3600))
            var older = original
            older.segments.removeLast()
            older.endedAt = original.startedAt.addingTimeInterval(1)
            try CaptionSessionStore.encoder().encode(older).write(to: otherZone)
            suite.expect(
                store.loadAll().count == 1 && store.loadAll().first?.segments == original.segments,
                "historical timezone duplicates show one full-ID session, selecting its latest snapshot")
            try store.delete(original)
            suite.expect(store.loadAll().isEmpty, "delete resolves all genuine legacy URLs by full ID across timezones")
            suite.expect(
                !FileManager.default.fileExists(atPath: legacy.path)
                    && !FileManager.default.fileExists(atPath: otherZone.path),
                "delete removes both known legacy identities rather than recomputing a local filename")
        }
    }

    private static func stableIdentity(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let first = session()
            var second = session("12345678-2222-4222-8222-222222222222")
            second.segments = [CaptionSegment(start: 0, end: 1, text: "Different session")]
            let firstURL = try store.save(first)!
            let secondURL = try store.save(second)!
            suite.expect(firstURL != secondURL, "same-prefix UUIDs at the same instant cannot collide")
            suite.expect(
                firstURL.lastPathComponent == "caption-\(first.id.uuidString).json",
                "new session filename uses only its stable full UUID, never local time")
            suite.expect(
                Set(store.loadAll().map(\.id)) == Set([first.id, second.id]),
                "same-prefix sessions retain separate full identities")
            var updated = second
            updated.segments.append(CaptionSegment(start: 1, end: 2, text: "Another line"))
            let updatedURL = try store.save(updated)
            suite.expect(updatedURL == secondURL, "normal update reuses stable full-ID file")
            try store.delete(first)
            suite.expect(store.loadAll().map(\.id) == [second.id], "delete never touches a same-prefix UUID neighbor")
            suite.expect(
                store.loadAll().first?.segments == updated.segments, "neighbor transcript bytes remain complete")
        }
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let first = session()
            let other = session("12345678-2222-4222-8222-222222222222")
            let legacy = root.appendingPathComponent(legacyName(first, offset: 0))
            let bytes = try CaptionSessionStore.encoder().encode(first)
            try bytes.write(to: legacy)
            let otherURL = try store.save(other)!
            suite.expect(
                otherURL != legacy && (try? Data(contentsOf: legacy)) == bytes,
                "a new same-prefix ID cannot overwrite another ID's legacy file")
            try store.delete(other)
            suite.expect(store.loadAll().map(\.id) == [first.id], "full decoded ID isolates legacy deletion")
        }
    }

    private static func legacyPrefixNeighbors(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let first = session()
            let second = session("12345678-2222-4222-8222-222222222222")
            let firstURL = root.appendingPathComponent(legacyName(first, offset: 0))
            let secondURL = root.appendingPathComponent(legacyName(second, offset: 3600))
            try CaptionSessionStore.encoder().encode(first).write(to: firstURL)
            let secondBytes = try CaptionSessionStore.encoder().encode(second)
            try secondBytes.write(to: secondURL)
            suite.expect(
                Set(store.loadAll().map(\.id)) == Set([first.id, second.id]),
                "two legacy files sharing a short ID remain distinct full identities")
            try store.delete(first)
            suite.expect(store.loadAll().map(\.id) == [second.id], "legacy deletion matches the full decoded UUID")
            suite.expect(
                (try? Data(contentsOf: secondURL)) == secondBytes,
                "legacy same-prefix neighbor is preserved byte for byte")
        }
    }

    private static func changedLegacyStart(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            var value = session()
            let legacy = root.appendingPathComponent(legacyName(value, offset: 0))
            let previous = try CaptionSessionStore.encoder().encode(value)
            try previous.write(to: legacy)
            value.startedAt = value.startedAt.addingTimeInterval(86_400)
            value.endedAt = value.startedAt.addingTimeInterval(1)
            let updated = try store.save(value)
            suite.expect(
                updated?.lastPathComponent == store.fileName(for: value),
                "a changed start date saves to stable identity rather than invalidating a legacy name")
            suite.expect(
                (try? Data(contentsOf: legacy)) == previous, "an incompatible legacy name is never overwritten")
            suite.expect(store.loadAll().first?.startedAt == value.startedAt, "updated session stays discoverable")
        }
    }

    private static func exportPrefixNeighbors(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let first = session()
            var second = session("12345678-2222-4222-8222-222222222222")
            second.segments = [CaptionSegment(start: 0, end: 1, text: "Independent transcript")]
            for format in CaptionExportFormat.allCases {
                let firstURL = try store.export(first, as: format)!
                let firstBytes = try Data(contentsOf: firstURL)
                let secondURL = try store.export(second, as: format)!
                suite.expect(
                    firstURL != secondURL,
                    "\(format.rawValue) exports distinguish full UUIDs despite matching short ID and start")
                suite.expect(
                    (try? Data(contentsOf: firstURL)) == firstBytes,
                    "\(format.rawValue) preserves the first session's exported bytes")
                suite.expect(
                    try String(contentsOf: secondURL, encoding: .utf8)
                        == CaptionSupport.export(second, as: format),
                    "\(format.rawValue) keeps the existing export format and complete second transcript")
            }
        }
    }

    private static func damagedTiming(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let good = session()
            _ = try store.save(good)
            let bad = session("12345678-2222-4222-8222-222222222222")
            let damaged = root.appendingPathComponent(store.fileName(for: bad))
            for (start, end) in [("0", "1e300"), ("-1", "2"), ("3", "2")] {
                let damagedBytes = Data("""
                    {"id":"\(bad.id)","startedAt":"2025-10-09T00:00:00Z","localeIdentifier":"en-US",
                     "segments":[{"id":"\(UUID())","start":\(start),"end":\(end),"text":"Damaged timing"}]}
                    """.utf8)
                try damagedBytes.write(to: damaged, options: .atomic)
                var invalidTiming = false
                suite.expect(store.loadAll { invalidTiming = true } == [good], "history ignores invalid cue timing")
                suite.expect(invalidTiming, "history reports invalid cue timing")
                suite.expect(try Data(contentsOf: damaged) == damagedBytes, "history preserves the damaged file")
            }
            let foreign = root.appendingPathComponent("caption-\(UUID()).json")
            try FileManager.default.moveItem(at: damaged, to: foreign)
            var invalidTiming = false
            suite.expect(store.loadAll { invalidTiming = true } == [good] && !invalidTiming,
                         "history does not report foreign files as damaged managed sessions")
        }
    }

    private static func repeatedExports(_ suite: TestSuite) {
        withFolder(suite) { root in
            let store = CaptionSessionStore(directory: root)
            let value = session()
            let edited = Data("User edits".utf8)
            for format in CaptionExportFormat.allCases {
                let first = try store.export(value, as: format)!
                try edited.write(to: first)
                let second = try store.export(value, as: format)!
                suite.expect(first != second, "re-export creates an independent file (\(format))")
                suite.expect(try Data(contentsOf: first) == edited, "re-export preserves user edits (\(format))")
                suite.expect(
                    try String(contentsOf: second, encoding: .utf8) == CaptionSupport.export(value, as: format),
                    "the new file contains the complete export (\(format))")
            }
        }
    }

    private static func competingExports(_ suite: TestSuite) {
        withFolder(suite) { root in
            let first = session()
            var second = first
            second.segments[0].text = "Other complete transcript"
            var competingURL: URL?
            let competingStore = CaptionSessionStore(directory: root)
            let store = CaptionSessionStore(directory: root, fileIOHook: { event in
                guard event.operation == .publish, event.moment == .before, competingURL == nil else { return }
                competingURL = try? competingStore.export(second, as: .markdown)
            })
            let publishedURL = try store.export(first, as: .markdown)!
            let winner = try String(contentsOf: competingURL ?? publishedURL, encoding: .utf8)
            let retried = try String(contentsOf: publishedURL, encoding: .utf8)
            suite.expect(competingURL == store.exportURL(for: first, as: .markdown)
                         && publishedURL != competingURL, "an intervening export wins the preferred name")
            suite.expect(winner.contains("Other complete transcript") && retried.contains("Keep me"),
                         "competing exports each publish a complete transcript")
        }
    }

    private static func occupiedDestination(_ suite: TestSuite) {
        for kind in ["invalid JSON", "different identity", "directory", "symlink", "dangling symlink"] {
            withFolder(suite) { root in
                let store = CaptionSessionStore(directory: root)
                let value = session()
                let destination = root.appendingPathComponent(store.fileName(for: value))
                let target = root.appendingPathComponent("user-data.txt")
                let protected = Data("private unrelated content".utf8)
                try protected.write(to: target)
                switch kind {
                case "directory":
                    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                case "symlink": try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: target)
                case "dangling symlink":
                    try FileManager.default.createSymbolicLink(
                        at: destination,
                        withDestinationURL: root.appendingPathComponent("missing"))
                case "different identity":
                    try CaptionSessionStore.encoder().encode(session("87654321-1111-4111-8111-111111111111"))
                        .write(to: destination)
                default: try protected.write(to: destination)
                }
                let originalBytes = try? Data(contentsOf: destination)
                do {
                    _ = try store.save(value)
                    suite.expect(false, "save must reject an occupied unowned destination: \(kind)")
                } catch {
                    suite.expect(true, "occupied \(kind) rejected without overwriting")
                }
                try store.delete(value)
                suite.expect(
                    (try? FileManager.default.attributesOfItem(atPath: destination.path)) != nil,
                    "delete preserves an unowned destination: \(kind)")
                suite.expect(
                    (try? Data(contentsOf: destination)) == originalBytes,
                    "unowned destination content is unchanged: \(kind)")
                suite.expect((try? Data(contentsOf: target)) == protected, "save/delete never alters a linked target")
            }
        }
    }
}
