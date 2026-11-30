// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Actual persistence methods with synthetic storage and process-only preferences.
enum CaptionPersistenceTests {
    enum UserDefaults {
        static let standard = Preferences()
        final class Preferences {
            var autoSave = true
            func bool(forKey key: String) -> Bool { autoSave }
        }
    }
    class Fixture {
        enum Phase { case idle, listening, stopping }
        var phase = Phase.listening
        var restartAfterStop = false
        var startToken = 0
        var tap: Int?
        var recognizer: Int?
        var notice: String?
        var session: CaptionSession?
        var sessionStartedAt: Date?
        var persistedSegmentCount = 0
        var failedSessions: [UUID: CaptionSession] = [:]
        var recentSessions: [CaptionSession] = []
        var sessionStore: CaptionSessionStore
        let strings = FeatureStrings.captions(.enUS)
        init(directory: URL) { sessionStore = CaptionSessionStore(directory: directory) }
        func commitLiveLine() {}
        func teardown(endingWith phase: Phase) { self.phase = phase }
    }

    static func run(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("caption-persistence-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let blocked = root.appendingPathComponent("not-a-directory")
            try Data("blocked".utf8).write(to: blocked)
            let service = Service(directory: blocked)
            let finished = CaptionSession(
                localeIdentifier: "en-US",
                segments: (0..<6).map {
                    CaptionSegment(start: Double($0), end: Double($0 + 1), text: "confirmed \($0)")
                })
            service.session = finished
            service.persistIncrementally(finished)
            suite.expect(service.persistedSegmentCount == 0, "failed checkpoint does not advance saved count")
            service.stop()
            suite.expect(service.session == nil, "stopped session is no longer active")
            suite.expect(
                service.recentSessions.first?.segments == finished.segments,
                "failed completed transcript stays available for copy and export")
            suite.expect(service.notice != nil, "Stop preserves a visible save failure")
            suite.expect(service.needsSaveRetry(finished), "failed session offers an explicit retry")
            service.retrySave(finished)
            suite.expect(
                service.needsSaveRetry(finished) && service.notice != nil,
                "failed retry keeps transcript and notice")
            service.refreshRecent()
            suite.expect(service.recentSessions.count == 1, "refresh does not discard failed transcript")

            service.notice = "unrelated recognition failure"
            service.refreshRecent()
            suite.expect(
                service.notice == "unrelated recognition failure",
                "refresh preserves an unrelated failure notice")
            let discard = Service(directory: blocked)
            discard.failedSessions[finished.id] = finished
            discard.refreshRecent()
            discard.delete(finished)
            suite.expect(
                discard.failedSessions.isEmpty && discard.recentSessions.isEmpty,
                "delete discards retained text even while storage is broken")
            suite.expect(discard.notice != nil, "failed disk deletion remains visible")
            discard.failedSessions[finished.id] = finished
            discard.refreshRecent()
            discard.clearHistory()
            suite.expect(
                discard.failedSessions.isEmpty && discard.recentSessions.isEmpty,
                "clear discards retained text even while storage is broken")
            suite.expect(discard.notice != nil, "failed disk clear remains visible")

            // A stale checkpoint on disk must not obscure the unsaved tail.
            let writable = root.appendingPathComponent("recovered")
            service.sessionStore = CaptionSessionStore(directory: writable)
            var stale = finished
            stale.segments.removeLast()
            _ = try service.sessionStore.save(stale)
            service.refreshRecent()
            suite.expect(
                service.recentSessions.count == 1 && service.recentSessions.first?.segments.count == 6,
                "failed overlay replaces stale disk snapshot by UUID")
            let exported = service.export(service.recentSessions.first ?? finished, as: .plainText)
            suite.expect(exported != nil, "retained session exports after choosing writable storage")
            suite.expect(
                (try? String(contentsOf: exported ?? blocked, encoding: .utf8))?.contains("confirmed 5") == true,
                "recovery export includes the unsaved tail")

            service.retrySave(stale)
            suite.expect(
                !service.needsSaveRetry(finished) && service.failedSessions.isEmpty,
                "successful explicit retry removes recovery state")
            suite.expect(
                service.recentSessions.count == 1 && service.recentSessions.first?.segments.count == 6,
                "retry saves retained latest transcript, not a stale caller snapshot")
            suite.expect(service.notice == nil, "successful retry clears failure notice")
            service.retrySave(stale)
            suite.expect(
                service.sessionStore.loadAll().first?.segments.count == 6,
                "retry without failure state cannot overwrite saved content")
            service.failedSessions[finished.id] = finished
            service.delete(finished)
            suite.expect(
                service.failedSessions.isEmpty && service.recentSessions.isEmpty,
                "delete removes both disk and retained versions")
            _ = try service.sessionStore.save(finished)
            service.failedSessions[finished.id] = finished
            service.clearHistory()
            suite.expect(
                service.failedSessions.isEmpty && service.recentSessions.isEmpty,
                "clear history removes retained recovery copies")

            let checkpoint = Service(directory: blocked)
            checkpoint.persistIncrementally(finished)
            checkpoint.sessionStore = CaptionSessionStore(directory: writable)
            checkpoint.persistIncrementally(finished)
            suite.expect(checkpoint.persistedSegmentCount == 6, "same-count checkpoint retries after storage recovers")
            let normal = Service(directory: root.appendingPathComponent("normal"))
            normal.session = finished
            normal.notice = "old warning"
            normal.stop()
            suite.expect(
                normal.session == nil && normal.failedSessions.isEmpty && normal.notice == nil,
                "normal Stop finishes without recovery state or stale warning")
            suite.expect(
                normal.recentSessions.first?.segments == finished.segments,
                "normal Stop saves confirmed transcript")

            let recognitionFailure = Service(directory: blocked)
            recognitionFailure.session = finished
            recognitionFailure.notice = "recognition unavailable"
            recognitionFailure.finalizeSession()
            suite.expect(
                recognitionFailure.notice == "recognition unavailable",
                "failed final save preserves the recognition error which ended the session")
            suite.expect(
                recognitionFailure.needsSaveRetry(finished),
                "recognition failure still retains the unsaved transcript for retry")

            let crowded = Service(directory: root.appendingPathComponent("crowded"))
            var ordinary = finished
            ordinary.id = UUID()
            ordinary.startedAt = Date(timeIntervalSince1970: 1_000)
            _ = try crowded.sessionStore.save(ordinary)
            for index in 0..<10 {
                var pending = finished
                pending.id = UUID()
                pending.startedAt = Date(timeIntervalSince1970: Double(2_000 + index))
                _ = try crowded.sessionStore.save(pending)
                crowded.failedSessions[pending.id] = pending
            }
            crowded.refreshRecent()
            suite.expect(
                crowded.recentSessions.contains { $0.id == ordinary.id },
                "stale checkpoints for recovery entries do not consume the normal history limit")
            suite.expect(
                crowded.recentSessions.count == 11, "all recovery entries and ordinary history stay accessible")

            UserDefaults.standard.autoSave = false
            defer { UserDefaults.standard.autoSave = true }
            let privateSession = Service(directory: root.appendingPathComponent("private"))
            privateSession.session = finished
            privateSession.stop()
            suite.expect(
                privateSession.recentSessions.isEmpty && privateSession.failedSessions.isEmpty,
                "auto-save off does not retain completed private sessions")
            suite.expect(
                !FileManager.default.fileExists(atPath: privateSession.sessionStore.directory.path),
                "auto-save off creates no directory or file")
        } catch {
            suite.expect(false, "synthetic persistence setup: \(error)")
        }
    }
}
