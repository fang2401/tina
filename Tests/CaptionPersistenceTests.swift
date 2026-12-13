// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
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
    enum CaptionRecognizer { static func forgetSpeakers(sessionID: UUID) { CaptionSpeakers.forget(sessionID) } }
    final class CaptionAudioLibrary {
        static let shared = CaptionAudioLibrary()
        struct Clip { let sessionID: UUID }
        var clips: [Clip] = []
        var loadError: String?
        var directoryError: String?
        func refresh() {}
        func delete(sessionID: UUID) throws { clips.removeAll { $0.sessionID == sessionID } }
    }
    struct Input { func suspend() {} }
    class Fixture {
        var isPausing = false
        var switching = false
        var waitingForSystemSound = false
        func cancelSourceCheck() {}
        var queuedSource: Int?
        func confirm(_ text: String) -> Bool { true }
        let captionControls = CaptionControlStrings.enUS
        enum Phase { case idle, listening, stopping }
        var phase = Phase.listening
        var restartAfterStop = false
        var startToken = 0
        var tap: Input?
        var recognizer: CaptionLifecycleTests.CaptionRecognizer?
        var notice: String?
        var session: CaptionSession?
        var sessionStartedAt: Date?
        var persistedSegmentCount = 0
        var failedSessions: [UUID: CaptionSession] = [:]
        var recentSessions: [CaptionSession] = []
        var sessionStore: CaptionSessionStore
        let strings = FeatureStrings.captions(.enUS)
        init(directory: URL) { sessionStore = CaptionSessionStore(directory: directory) }
        func teardown(endingWith phase: Phase) { self.phase = phase }
    }

    private static func liveReview(_ suite: TestSuite, directory: URL) throws {
        let service = Service(directory: directory)
        let cue = CaptionSegment(start: 0, end: 1, text: "Hello")
        var live = CaptionSession(localeIdentifier: "en", segments: [cue])
        service.session = live
        var snapshot = live
        snapshot.segments[0].translations = ["fr": "Bonjour", "es": "Hola"]
        var checkpoint = live
        checkpoint.endedAt = Date()
        try service.sessionStore.save(checkpoint)
        service.refreshRecent()
        suite.expect(service.finalizedReview(for: snapshot) == nil, "a live checkpoint stays read-only")

        live.segments[0].translations = ["es": "¡Hola!"]
        live.segments.append(CaptionSegment(start: 1, end: 2, text: "Goodbye"))
        service.session = live
        service.finalizeSession()
        guard let original = service.finalizedReview(for: snapshot) else {
            suite.expect(false, "stopping makes the final saved version available to the open review")
            return
        }
        var edited = original.mergingReviewTranslations(from: snapshot)
        edited.segments[0].speaker = "Lee"
        try service.saveReviewedSession(edited, replacing: original)
        suite.expect(edited.endedAt != nil && edited.spokenText == "Hello Goodbye" &&
                     edited.segments[0].translations == ["fr": "Bonjour", "es": "¡Hola!"] &&
                     service.sessionStore.loadAll() == [edited],
                     "live review saves corrections and translations without losing late changes")
        suite.expect(service.finalizedReview(for: original) == nil, "an existing review keeps its edit base")
        do {
            try service.saveReviewedSession(original, replacing: original)
            suite.expect(false, "stale edits must still fail after stopping")
        } catch {
            suite.expect(service.sessionStore.loadAll() == [edited], "stale edits cannot undo corrections")
        }
        service.delete(edited)
        suite.expect(service.finalizedReview(for: snapshot) == nil, "deleted history stays deleted")
    }

    static func run(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("caption-persistence-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try liveReview(suite, directory: root.appendingPathComponent("review"))
            let messageService = Service(directory: root)
            for clear in [false, true] {
                let service = Service(directory: root.appendingPathComponent("damaged-audio-\(clear)"))
                let saved = CaptionSession(localeIdentifier: "en-US", segments: [
                    CaptionSegment(start: 0, end: 1, text: "recorded")
                ])
                _ = try service.sessionStore.save(saved)
                let library = CaptionAudioLibrary.shared
                let unrelated = UUID()
                library.clips = [.init(sessionID: saved.id), .init(sessionID: unrelated)]
                defer {
                    library.clips = []
                    library.loadError = nil
                    library.directoryError = nil
                }
                func remove() {
                    if clear { service.clearHistory() } else { service.delete(saved) }
                }
                library.directoryError = "unreadable recordings"
                library.loadError = library.directoryError
                remove()
                suite.expect(service.sessionStore.loadAll().count == 1 && library.clips.count == 2,
                             "an unreadable audio directory blocks destructive operations (clear=\(clear))")
                library.directoryError = nil
                library.loadError = "damaged metadata"
                remove()
                suite.expect(service.sessionStore.loadAll().isEmpty &&
                             library.clips.map(\.sessionID) == [unrelated] &&
                             service.notice == library.loadError,
                             "damaged clips stay visible without blocking valid deletions (clear=\(clear))")
            }
            let preserved = root.appendingPathComponent("preserved item")
            let preservation = CaptionSessionFileIO.Failure(
                operation: "restore", code: 17, recoveryURL: preserved, recoveryLocationUnavailable: false)
            suite.expect(
                messageService.storageNotice(preservation, fallback: "Could not save")
                    == "Could not save\n\(messageService.strings.preservedItem)\n\(preserved.path)",
                "storage notice exposes the exact preserved-item path without hiding the failure")
            let unresolved = CaptionSessionFileIO.Failure(
                operation: "resolve", code: 2, recoveryURL: nil, recoveryLocationUnavailable: true)
            suite.expect(
                messageService.storageNotice(unresolved, fallback: "Could not delete")
                    == "Could not delete\n\(messageService.strings.recoveryLocationUnavailable)",
                "unresolved recovery location is explicit and does not invent a stale path")
            let conflictFolder = root.appendingPathComponent("conflict")
            let old = CaptionSession(
                localeIdentifier: "en-US", segments: [CaptionSegment(start: 0, end: 1, text: "old")])
            let original = try CaptionSessionStore(directory: conflictFolder).save(old)!
            let originalBytes = try Data(contentsOf: original)
            var injected = false
            let conflicted = Service(directory: conflictFolder)
            conflicted.sessionStore = CaptionSessionStore(
                directory: conflictFolder,
                fileIOHook: { event in
                    guard event.operation == .publish, event.moment == .before, !injected else { return }
                    injected = true
                    do { try Data("foreign occupant".utf8).write(to: original) } catch {
                        suite.expect(false, "notice fixture: \(error)")
                    }
                })
            var latest = old
            latest.segments.append(CaptionSegment(start: 1, end: 2, text: "unsaved tail"))
            conflicted.failedSessions[latest.id] = latest
            conflicted.retrySave(latest)
            let reportedPath = conflicted.notice?.components(separatedBy: "\n").last
            suite.expect(
                injected && conflicted.notice?.contains(conflicted.strings.preservedItem) == true,
                "actual retry failure exposes the localized preserved-item label")
            suite.expect(
                reportedPath != nil && (try? Data(contentsOf: URL(fileURLWithPath: reportedPath!))) == originalBytes,
                "actual retry failure reports a readable complete previous checkpoint")
            suite.expect(
                conflicted.failedSessions[latest.id]?.segments == latest.segments,
                "preservation notice does not discard the unsaved latest transcript")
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
            try unreadableHistoryNotice(suite, root: root, session: finished)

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
            let exported = try service.exportRequest(service.recentSessions.first ?? finished, as: .plainText)
                .publish(to: .saveFolder)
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

    private static func unreadableHistoryNotice(_ suite: TestSuite, root: URL, session: CaptionSession) throws {
        guard geteuid() != 0 else { return }
        for clear in [false, true] {
            let service = Service(directory: root.appendingPathComponent("unreadable-\(clear)"))
            let url = try service.sessionStore.save(session)!
            let fm = FileManager.default
            try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
            defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path) }
            func remove() {
                if clear { service.clearHistory() } else { service.delete(session) }
            }
            remove()
            suite.expect(
                service.notice == service.strings.historyDeleteFailed,
                "unreadable history (clear=\(clear)) shows a localized failure notice")
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            remove()
            suite.expect(
                service.notice == nil && service.sessionStore.loadAll().isEmpty,
                "retry (clear=\(clear)) clears both the notice and accessible history")
        }
    }
}
