// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreMedia
import Foundation

/// Production service methods with controlled tap/recognizer boundaries.
/// No permission prompt, window, audio device or Speech engine is opened.
enum CaptionLifecycleTests {
    enum AppFeature {
        static var captions = Feature()
        static var screenRecorder = Feature()
        struct Feature { var isAvailable = true }
    }
    enum UserDefaults {
        static let standard = Foundation.UserDefaults(suiteName: "com.tina.tests.caption-lifecycle")!
    }
    enum SFSpeechRecognizer {
        enum Authorization { case authorized, notDetermined, denied, restricted }
        static var authorization = Authorization.authorized
        static func authorizationStatus() -> Authorization { authorization }
    }
    final class Permissions {
        func requestMicrophone(_ completion: @escaping (Bool) -> Void) { completion(false) }
        static let shared = Permissions()
        enum State { case granted, denied }
        var completion: ((State) -> Void)?
        var screenRecording = true
        var accessibility = true
        func requestScreenRecording() {}
        func requestAccessibility() {}
        func requestSpeechRecognition(_ completion: @escaping (State) -> Void) {
            self.completion = completion
        }
    }
    class RecorderFixture {
        var isTerminating = false
        var isRecording = false
        var hasActiveCapture = false
        var isFinishing = false
        var session: Int?
        var countdown: Int?
        var isAwaitingMicrophone = false
        var isPreparingRecording = false
        func reportNoSpace() {}
    }
    typealias CaptionService = Service
    enum QuickToolHUD { static func show(icon: String, message: String) {} }
    enum FeatureStrings {
        struct Strings { let recorderConflict = "conflict" }
        static func captions(_ language: Int) -> Strings { Strings() }
    }
    struct L10n { static let shared = L10n(); let language = 0 }
    enum RecorderSupport { static func canStart(freeBytes: Int) -> Bool { true } }
    struct RecorderTakeStore {
        static let shared = RecorderTakeStore()
        func freeBytes() -> Int { 1 }
    }
    final class CaptionRecognizer: @unchecked Sendable {
        enum Failure { case denied, unavailable, onDeviceUnavailable, failed(String) }
        var onPartial: ((String) -> Void)?
        var onFinal: (([CaptionSegment]) -> Void)?
        var onFailure: ((Failure) -> Void)?
        var onPhraseRankingFailure: (() -> Void)?
        var supportsOnDeviceRecognition = true
        var starts = 0
        var stops = 0
        static var usesSystemSpeech = true
        static var modelReady = true
        init?(locale: Locale, sessionStartedAt: Date, sessionID: UUID) {}
        func start() { starts += 1 }
        var stopPartial: [CaptionSegment] = []
        func accept(_ segments: [CaptionSegment]) {
            DispatchQueue.main.async { self.onFinal?(segments) }
        }
        func stop(afterFinals completion: (() -> Void)? = nil) {
            stops += 1
            if let completion {
                if !stopPartial.isEmpty { accept(stopPartial) }
                DispatchQueue.main.async { completion() }
            }
        }
        func append(_ buffer: Int) {}
    }
    final class RecorderSystemAudioTap: @unchecked Sendable {
        @MainActor static var pending: [CheckedContinuation<RecorderSystemAudioTap?, Never>] = []
        var onSample: ((Int) -> Void)?
        var onReaderLost: (() -> Void)?
        var starts = 0
        var stops = 0
        var boundAtStart = false
        var holdStart = false
        var startCompletion: CheckedContinuation<Bool, Never>?
        var holdStop = false
        var stopCompletion: CheckedContinuation<Void, Never>?
        @MainActor static func make(hearing: Int?) async -> RecorderSystemAudioTap? {
            await withCheckedContinuation { pending.append($0) }
        }
        @MainActor func start(synchronizingTo clock: CMClock) async -> Bool {
            starts += 1
            boundAtStart = onSample != nil
            if holdStart { return await withCheckedContinuation { startCompletion = $0 } }
            return true
        }
        @MainActor func stop() async {
            stops += 1
            if holdStop { await withCheckedContinuation { stopCompletion = $0 } }
        }
    }
    struct CaptionPrivacy {
        static let shared = CaptionPrivacy()
        func sync(enabled: Bool) {}
    }
    struct CaptionAudioSource: Equatable {
        var computer = true
        var microphone = false
        struct App: Equatable { var isTerminated = false; var processIdentifier = 1 }
        var app: App?
        var device: AVCaptureDevice?
    }
    struct AVCaptureDevice: Equatable {
        enum Media { case audio }
        static func authorizationStatus(for media: Media) -> SFSpeechRecognizer.Authorization { .authorized }
        static func `default`(for media: Media) -> Self? { Self() }
        let uniqueID = "mic"
        let isConnected = true
    }
    final class RecorderMicrophoneCapture {
        var selectedDevice: AVCaptureDevice?
        var onSample: ((Int) -> Void)?
        var onUnavailable: (() -> Void)?
        func start(synchronizingTo clock: CMClock) async -> Bool { true }
        func stop() async {}
    }
    class InputFixture: @unchecked Sendable {
        var tap: RecorderSystemAudioTap?
        var mic: RecorderMicrophoneCapture?
        var microphoneID: String? { mic?.selectedDevice?.uniqueID }
        var onBuffer: ((Int) -> Void)?
        var onLost: (() -> Void)?
        var onWriteError: ((URL) -> Void)?
        var failed = false
        func lost() { failed = true; onLost?() }
        var onMeter: ((Float, Float, Double) -> Void)?
        var hasSystemSound = false
        func receive(_ sample: Int, microphone: Bool) {
            if !microphone && sample != 0 { hasSystemSound = true }
            onBuffer?(sample)
        }
        var failedRecording: URL?
        var failOnDrain: URL?
        func record(to file: Recording?) {
            if file == nil, let failOnDrain { failedRecording = failOnDrain }
        }
        func activate() {}
        func suspend() {}
    }
    final class RecorderAudioHostTime: @unchecked Sendable { var value: UInt64 = 0 }
    enum RecorderAudioProbe { static func containsSound(_ sample: Int) -> Bool { false } }
    enum CaptionAudioBuffer { static func pcmBuffer(from sample: Int) -> Int? { sample } }
    final class Overlay {
        func setActive(_ active: Bool) {}
        var shows = 0
        func show(service: Service) { shows += 1 }
        func hide() {}
    }
    struct Recording { let url: URL }
    struct CaptionAudioLibrary {
        static let shared = CaptionAudioLibrary()
        func create(session: CaptionSession, offset: TimeInterval, source: String) throws -> Recording {
            Recording(url: URL(fileURLWithPath: "/tmp/\(session.id).caf"))
        }
        func finished() {}
    }
    class Fixture: @unchecked Sendable {
        var phase = Service.Phase.idle
        var sessionNotice: String?
        var recordingNotice: String?
        var startToken = 0
        var startTask: Task<Void, Never>?
        var restartAfterStop = false
        var tap: CaptionAudioInput?
        var isPaused = false
        var switching = false
        var waitingForSystemSound = false
        var soundTimeout: Duration = .milliseconds(200)
        var isPausing = false
        var isTransitioning: Bool { isPausing || switching || phase == .starting || phase == .stopping }
        var elapsed = 0.0
        var source = CaptionAudioSource()
        var queuedSource: CaptionAudioSource?
        var pausedMicrophoneID: String?
        var recording: Recording?
        var preparedInput: CaptionAudioInput?
        var needsMicrophoneAccess = false
        var terminating = false
        var liveSegments: [CaptionSegment] = []
        var liveIsFinal = true
        var liveChangeStart = 0
        var liveTextRevision: UInt64 = 0
        lazy var sessionStore = CaptionSessionStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        func storageNotice(_ error: Error, fallback: String) -> String { fallback }
        var recordingDuration = 0.0
        var isRecordingAudio = false
        var systemLevel: Float = 0
        var microphoneLevel: Float = 0
        var audioSourceLabel = "System"
        let strings = CaptionFeatureStrings.enUS
        func confirm(_ text: String) -> Bool { true }
        let captionControls = CaptionControlStrings.enUS
        var recognizer: CaptionRecognizer?
        var session: CaptionSession?
        var sessionStartedAt: Date?
        var localeIdentifier = ""
        var persistedSegmentCount = 0
        var liveText = "" { didSet { liveTextRevision &+= 1 } }
        var silenceTimer: Timer?
        let lastSoundHost = RecorderAudioHostTime()
        let overlay = Overlay()
        var finished: [CaptionSession] = []
        var isListening: Bool { phase == .listening || phase == .starting }
        func resolvedLocale() -> Locale { Locale(identifier: "en-US") }
        func startSilenceTimer() {}
        func persistIncrementally(_ session: CaptionSession) {}
        func finalizeSession() {
            if let session { finished.append(session) }
            session = nil
        }
        func message(for failure: Service.Failure) -> String { String(describing: failure) }
        func registerHotkey() {}
        func unregisterHotkey() {}
    }

    static func run(_ suite: TestSuite) {
        var finished = false
        Task { @MainActor in await exercise(suite); finished = true }
        let deadline = Date().addingTimeInterval(15)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.005))
        }
        suite.expect(finished, "caption lifecycle scenarios complete without hardware")
    }

    @MainActor private static func waitFor(_ predicate: () -> Bool) async -> Bool {
        for _ in 0..<500 {
            if predicate() { return true }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return predicate()
    }

    @MainActor private static func exercise(_ suite: TestSuite) async {
        let before = CaptionAudioInput.recordingRange(slot: 1, start: 333, end: 410)
        let after = CaptionAudioInput.recordingRange(slot: 1, start: 410, end: 710)
        suite.expect(before == 333..<410 && after == 410..<640 && !before.overlaps(after),
                     "rapid recording restart does not leak samples across the cutoff")
        suite.expect(CaptionAudioInput.recordingRange(slot: 0, start: 333, end: 410).isEmpty
                     && CaptionAudioInput.recordingRange(slot: 2, start: 333, end: 410).isEmpty,
                     "audio outside the recording interval is excluded")
        UserDefaults.standard.set(true, forKey: DefaultsKey.captionsEnabled)
        defer { UserDefaults.standard.removePersistentDomain(forName: "com.tina.tests.caption-lifecycle") }

        let gate = ScreenRecorderService.shared
        for phase in [Service.Phase.starting, .listening, .stopping] {
            Service.shared.phase = phase
            suite.expect(!gate.prepareForSelection(), "recorder entry excludes captions in \(phase)")
        }
        Service.shared.phase = .idle
        gate.isTerminating = true
        suite.expect(!gate.prepareForSelection(), "idle captions cannot let a recording start during termination")
        gate.isTerminating = false
        suite.expect(gate.prepareForSelection(), "recorder remains available when captions are idle")

        // Ordinary startup proves the callback is present when the tap snapshots it.
        let service = Service()
        service.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else {
            suite.expect(false, "startup reaches the tap factory"); return
        }
        let first = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: first)
        guard await waitFor({ service.phase == .listening }) else {
            suite.expect(false, "ordinary caption startup succeeds"); return
        }
        suite.expect(first.boundAtStart, "sample handler is bound before the audio reader starts")
        let oldPartial = service.recognizer!.onPartial!
        let oldFinal = service.recognizer!.onFinal!
        let oldFailure = service.recognizer!.onFailure!
        let oldReaderLost = first.onReaderLost!
        oldPartial("unfinished")
        first.holdStop = true
        service.stop()
        _ = await waitFor { first.stopCompletion != nil }
        suite.expect(service.phase == .stopping, "stop stays busy until audio teardown completes")
        service.start()
        await Task.yield()
        suite.expect(RecorderSystemAudioTap.pending.isEmpty,
                     "a new start cannot acquire audio while the old tap is stopping")
        first.stopCompletion?.resume()
        _ = await waitFor { service.phase == .idle }
        service.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else {
            suite.expect(false, "restart after teardown reaches factory"); return
        }
        let second = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: second)
        _ = await waitFor { service.phase == .listening }
        oldPartial("stale")
        oldFinal([.init(start: 0, end: 1, text: "stale final")])
        oldFailure(.unavailable)
        oldReaderLost()
        try? await Task.sleep(nanoseconds: 10_000_000)
        suite.expect(service.phase == .listening && service.liveText.isEmpty
                        && service.session?.segments.isEmpty == true,
                     "old partial, final, failure and reader-loss cannot mutate the replacement")
        service.recognizer?.onPartial?("current")
        suite.expect(service.liveText == "current", "current recognizer callbacks still work")
        service.selectAudio(CaptionAudioSource(app: .init()))
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        let silentSwitch = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: silentSwitch)
        guard await waitFor({ service.waitingForSystemSound }) else { return }
        service.recognizer?.accept([.init(start: 0, end: 1, text: "queued before failure")])
        service.recognizer?.onFailure?(.unavailable)
        _ = await waitFor { service.phase == .failed(.speechUnavailable) }
        suite.expect(service.finished.last?.segments.isEmpty == true,
                     "failure rejects queued callbacks and discards the speculative partial")
        suite.expect(!service.isTransitioning && !service.waitingForSystemSound &&
                     service.queuedSource == nil && silentSwitch.stops == 1,
                     "failure during silent preflight clears the switch and releases its candidate")
        service.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: .init())
        guard await waitFor({ service.phase == .listening }) else { return }
        service.toggleAudioRecording()
        suite.expect(service.isRecordingAudio && service.recording != nil,
                     "next session can start recording after a failed source check")
        service.stop()
        _ = await waitFor { service.phase == .idle }

        for returnsTap in [false, true] {
            let cancelled = Service()
            cancelled.start()
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            cancelled.stop()
            let late = RecorderSystemAudioTap()
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: returnsTap ? late : nil)
            _ = await waitFor { cancelled.phase != .stopping }
            suite.expect(cancelled.phase == .idle && cancelled.notice == nil,
                         "cancelled factory completion never reports a failure")
            suite.expect(late.starts == 0 && late.stops == (returnsTap ? 1 : 0),
                         "cancelled successful creation is disposed without starting audio")
        }

        for uninstall in [false, true] {
            let disabled = Service()
            disabled.start()
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            if uninstall { AppFeature.captions.isAvailable = false }
            else { UserDefaults.standard.set(false, forKey: DefaultsKey.captionsEnabled) }
            let late = RecorderSystemAudioTap()
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: late)
            _ = await waitFor { late.stops == 1 }
            suite.expect(late.starts == 0 && disabled.phase != .listening,
                         "disabled or uninstalled feature rejects startup before preference sync")
            disabled.stop()
            _ = await waitFor { disabled.phase == .idle }
            AppFeature.captions.isAvailable = true
            UserDefaults.standard.set(true, forKey: DefaultsKey.captionsEnabled)
        }

        let starting = Service()
        starting.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        let slow = RecorderSystemAudioTap()
        slow.holdStart = true
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: slow)
        guard await waitFor({ slow.startCompletion != nil }) else { return }
        starting.stop()
        suite.expect(starting.phase == .stopping, "stop waits for an in-flight audio start")
        slow.startCompletion?.resume(returning: true)
        _ = await waitFor { starting.phase == .idle }
        suite.expect(slow.stops == 1 && starting.overlay.shows == 0,
                     "a cancelled in-flight reader is released without showing captions")

        let conflictDuringStart = Service()
        conflictDuringStart.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        ScreenRecorderService.shared.hasActiveCapture = true
        let conflictedTap = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: conflictedTap)
        _ = await waitFor { conflictDuringStart.phase == .failed(.recorderRunning) }
        suite.expect(conflictedTap.starts == 0 && conflictedTap.stops == 1,
                     "recorder becoming active during creation prevents caption reader start")
        ScreenRecorderService.shared.hasActiveCapture = false

        let permission = Service()
        SFSpeechRecognizer.authorization = .notDetermined
        permission.start()
        let reply = Permissions.shared.completion
        permission.stop()
        reply?(.granted)
        suite.expect(RecorderSystemAudioTap.pending.isEmpty,
                     "cancelled permission reply cannot begin audio capture")
        SFSpeechRecognizer.authorization = .authorized

        ScreenRecorderService.shared.hasActiveCapture = true
        let conflict = Service()
        conflict.start()
        suite.expect(conflict.phase == .failed(.recorderRunning)
                        && RecorderSystemAudioTap.pending.isEmpty,
                     "recorder preparation and finalization exclude caption startup")
        ScreenRecorderService.shared.hasActiveCapture = false

        for cancelRestart in [false, true] {
            let language = Service()
            language.start()
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            let languageTap = RecorderSystemAudioTap()
            languageTap.holdStop = true
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: languageTap)
            _ = await waitFor { language.phase == .listening }
            language.setLocale(Locale(identifier: "fr-FR"))
            _ = await waitFor { languageTap.stopCompletion != nil }
            if cancelRestart { language.stop() }
            languageTap.stopCompletion?.resume()
            if cancelRestart {
                _ = await waitFor { language.phase == .idle }
                suite.expect(RecorderSystemAudioTap.pending.isEmpty,
                             "explicit stop cancels a deferred language restart")
            } else {
                guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else {
                    suite.expect(false, "language change restarts after draining"); return
                }
                suite.expect(languageTap.stops == 1 && language.phase == .starting,
                             "language restart waits for complete tap release")
                language.stop()
                RecorderSystemAudioTap.pending.removeFirst().resume(returning: nil)
                _ = await waitFor { language.phase == .idle }
            }
        }

        let queuedFinals = Service.shared
        queuedFinals.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        let drainingTap = RecorderSystemAudioTap()
        drainingTap.holdStop = true
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: drainingTap)
        _ = await waitFor { queuedFinals.phase == .listening }
        let drainingRecognizer = queuedFinals.recognizer!
        drainingRecognizer.onFinal?([.init(start: 0, end: 1, text: "first final")])
        drainingRecognizer.onPartial?("stale partial")
        drainingRecognizer.accept([.init(start: 1, end: 2, text: "second final")])
        drainingRecognizer.stopPartial = [.init(start: 2, end: 3, text: "remaining partial")]
        queuedFinals.stop()
        suite.expect(!gate.prepareForSelection(), "recorder waits while Stop drains accepted finals")
        queuedFinals.stop()
        _ = await waitFor { drainingTap.stopCompletion != nil }
        suite.expect(!gate.prepareForSelection(), "recorder waits through audio teardown")
        drainingTap.stopCompletion?.resume()
        _ = await waitFor { queuedFinals.phase == .idle }
        suite.expect(gate.prepareForSelection(), "recorder is available after audio teardown")
        suite.expect(queuedFinals.finished.map { $0.segments.map(\.text) }
                        == [["first final", "second final", "remaining partial"]],
                     "explicit Stop drains accepted finals and then flushes the remaining partial exactly once")
        suite.expect(drainingRecognizer.stops == 1, "repeated Stop requests share one drain")

        for stopDuringCleanup in [false, true] {
            let switching = Service()
            switching.start()
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: .init())
            guard await waitFor({ switching.phase == .listening }) else { return }
            let identity = switching.session?.id
            switching.selectAudio(CaptionAudioSource(app: .init()))
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            let candidate = RecorderSystemAudioTap()
            candidate.holdStop = true
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: candidate)
            guard await waitFor({ switching.waitingForSystemSound }) else { return }
            CaptionRecognizer.usesSystemSpeech = false
            CaptionRecognizer.modelReady = false
            candidate.onSample?(1)
            let releasing = await waitFor { candidate.stopCompletion != nil }
            CaptionRecognizer.usesSystemSpeech = true
            CaptionRecognizer.modelReady = true
            suite.expect(releasing && switching.preparedInput == nil && switching.isTransitioning,
                         "model failure after preflight detaches the candidate and blocks retry during release")
            guard releasing else { return }
            if stopDuringCleanup {
                switching.stop()
                suite.expect(switching.phase == .stopping, "Stop waits for pending candidate cleanup")
            }
            candidate.stopCompletion?.resume()
            let settled = await waitFor { !switching.isTransitioning }
            suite.expect(settled && candidate.stops == 1, "failed switch releases the candidate exactly once")
            if !stopDuringCleanup {
                suite.expect(switching.isPaused && switching.session?.id == identity,
                             "failed switch leaves the session available for retry")
                switching.selectAudio(CaptionAudioSource())
                switching.togglePause()
                let fresh = await waitFor { !RecorderSystemAudioTap.pending.isEmpty }
                suite.expect(fresh, "retry opens the selected input instead of reusing the failed candidate")
                guard fresh else { return }
                RecorderSystemAudioTap.pending.removeFirst().resume(returning: .init())
                _ = await waitFor { switching.phase == .listening }
                switching.stop()
            }
            let stopped = await waitFor { switching.phase == .idle }
            suite.expect(stopped && candidate.stops == 1, "cleanup cannot revive a stopped session")
        }

        let paused = Service()
        paused.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        let beforePause = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: beforePause)
        guard await waitFor({ paused.phase == .listening }) else { return }
        let identity = paused.session?.id
        let originalInput = paused.tap
        let originalClip = URL(fileURLWithPath: "/tmp/source-check.caf")
        paused.recording = Recording(url: originalClip)
        paused.isRecordingAudio = true
        for cancel in [false, true] {
            paused.selectAudio(CaptionAudioSource(app: .init()))
            guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
            let silent = RecorderSystemAudioTap()
            RecorderSystemAudioTap.pending.removeFirst().resume(returning: silent)
            guard await waitFor({ paused.waitingForSystemSound }) else { return }
            silent.onSample?(0)
            if cancel { paused.cancelSourceCheck() }
            let done = await waitFor { !paused.isTransitioning }
            suite.expect(done && silent.stops == 1 && paused.tap === originalInput &&
                         paused.recording?.url == originalClip && paused.source.app == nil,
                         "silent candidate times out or cancels without stopping capture or recording")
        }
        paused.selectAudio(CaptionAudioSource(app: .init()))
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        let audible = RecorderSystemAudioTap()
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: audible)
        guard await waitFor({ paused.waitingForSystemSound }) else { return }
        audible.onSample?(1)
        let switched = await waitFor { paused.source.app != nil && paused.phase == .listening && !paused.isPaused }
        suite.expect(switched && paused.recording == nil && paused.tap !== originalInput,
                     "the new source is committed only after an audible sample")
        let previous = paused.recognizer
        paused.togglePause()
        let released = await waitFor { paused.isPaused }
        suite.expect(released && beforePause.stops == 1 && paused.tap == nil,
                     "pause releases the capture device before reporting paused")
        previous?.onFinal?([.init(start: 0, end: 1, text: "late")])
        paused.togglePause()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: .init())
        let resumed = await waitFor { !paused.isPaused && paused.phase == .listening }
        suite.expect(resumed && identity != nil && paused.session?.id == identity
                     && paused.session?.segments.isEmpty == true,
                     "resume keeps the same session and rejects late audio from before the pause")
        paused.togglePause()
        guard await waitFor({ paused.isPaused }) else { return }
        paused.recording = Recording(url: URL(fileURLWithPath: "/tmp/paused.caf"))
        paused.isRecordingAudio = true
        paused.selectAudio(CaptionAudioSource(app: .init(processIdentifier: 2)))
        suite.expect(!paused.isRecordingAudio && paused.recording == nil,
                     "confirming a source change while paused closes the old clip")
        paused.source.app?.isTerminated = true
        paused.togglePause()
        let unavailable = await waitFor { paused.isPaused && paused.phase == .listening }
        suite.expect(unavailable && paused.source.app?.isTerminated == true &&
                     paused.tap == nil && RecorderSystemAudioTap.pending.isEmpty,
                     "a failed resume cannot silently restore all-app audio")
        paused.stop()
        _ = await waitFor { paused.phase == .idle }

        let finalized = Service()
        finalized.start()
        guard await waitFor({ !RecorderSystemAudioTap.pending.isEmpty }) else { return }
        RecorderSystemAudioTap.pending.removeFirst().resume(returning: .init())
        _ = await waitFor { finalized.phase == .listening }
        finalized.recognizer?.onPartial?("confirmed")
        var cue = CaptionSegment(start: 0, end: 1, text: "confirmed")
        cue.speaker = "Sam"
        let partialRevision = finalized.liveTextRevision
        finalized.recognizer?.onFinal?([cue])
        suite.expect(finalized.liveSpeaker == "Sam" && finalized.liveTextRevision != partialRevision,
                     "identical final updates the revision and reveals the speaker")
        guard let sessionID = finalized.session?.id else {
            suite.expect(false, "active session to verify translation cache")
            return
        }
        let pair = CaptionTranslationPair(source: "en", targetPreference: "fr", systemLanguage: nil)
        func cache(_ id: UUID, _ revision: UInt64, _ segment: CaptionSegment, _ value: String) {
            let request = CaptionTranslationRequest(sessionID: id, revision: revision,
                                                    original: cue.text, pair: pair, mode: .bilingual)!
            finalized.cacheFinalTranslation(value, segment: segment, request: request)
        }
        let revision = finalized.liveTextRevision
        cache(UUID(), revision, cue, "wrong session")
        cache(sessionID, partialRevision, cue, "wrong revision")
        var changed = cue
        changed.text = "corrected"
        cache(sessionID, revision, changed, "wrong text")
        cache(sessionID, revision, cue, " ")
        suite.expect(finalized.session?.segments.first?.translations == nil,
                     "cache rejects stale sessions, revisions, altered text and blank translations")
        cache(sessionID, revision, cue, " confirmé ")
        suite.expect(finalized.session?.segments.first?.translations == ["fr": "confirmé"],
                     "matching final translation is normalized and indexed by target")
        finalized.recognizer?.onPartial?("next")
        suite.expect(finalized.liveSpeaker == nil, "a partial never inherits the previous speaker")
        let failedURL = URL(fileURLWithPath: "/tmp/clip.caf")
        finalized.recording = Recording(url: failedURL)
        finalized.isRecordingAudio = true
        finalized.tap?.failOnDrain = failedURL
        finalized.finishRecording()
        suite.expect(finalized.notice == finalized.clipError,
                     "final drain reports a failed write even before the delayed error callback")
        let nextURL = URL(fileURLWithPath: "/tmp/next.caf")
        finalized.recording = Recording(url: nextURL)
        finalized.isRecordingAudio = true
        finalized.tap?.onWriteError?(failedURL)
        await Task.yield()
        suite.expect(finalized.recording?.url == nextURL && finalized.notice == finalized.clipError,
                     "stale failure cannot stop a new recording or lose the warning")
        finalized.stop()
        _ = await waitFor { finalized.phase == .idle }
        suite.expect(finalized.notice == finalized.clipError, "recording error survives session finalization")
        suite.expect(finalized.finished.last?.segments.count == 1
                        && finalized.finished.last?.segments.first?.end == 1,
                     "stopping after a final does not append or extend the displayed final")
    }
}
