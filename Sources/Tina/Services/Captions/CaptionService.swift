// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import AVFoundation
import Carbon.HIToolbox
import Combine
import CoreMedia
import Foundation
import Speech

/// Turns the Mac's own sound into on-screen captions. The audio comes from
/// the recorder's process tap, so it hears every app's mix without capturing
/// the screen; recognition is Speech with on-device recognition required.
///
/// The service owns four lifetimes: the tap, the recognizer request, the
/// caption bar and the session file. Starting creates all four, stopping
/// releases them together, and a feature uninstall follows the same path.
/// Main-thread confined: the audio callback touches only the atomic sound
/// stamp, and async tap startup/teardown resume on the main actor before
/// mutating anything. `@unchecked Sendable` states that confinement for the
/// startup Task's capture checks.
final class CaptionService: ObservableObject, @unchecked Sendable {
    static let shared = CaptionService()

    enum Phase: Equatable {
        case idle
        case starting
        case listening
        case stopping
        case failed(Failure)
    }

    enum Failure: Equatable {
        case osTooOld
        case speechDenied
        case onDeviceUnavailable
        case speechUnavailable
        case recorderRunning
        case audioUnavailable
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// The newest partial or final line. Empty while silent, which is what
    /// fades the bar after `CaptionSupport.silenceFadeSeconds`.
    @Published private(set) var liveText = "" {
        didSet {
            if liveText != oldValue { liveTextRevision &+= 1 }
        }
    }
    // A repeated line can return after another line or silence; equal text
    // alone cannot tell an old translation response from the current one.
    private(set) var liveTextRevision: UInt64 = 0
    @Published private(set) var session: CaptionSession?
    @Published private(set) var recentSessions: [CaptionSession] = []
    @Published private(set) var localeIdentifier = ""
    /// A one-shot explanation for the panel: an export failure, an unsupported
    /// language, or a recognition error. Never a silent failure.
    @Published private var sessionNotice: String?
    @Published private var recordingNotice: String?
    private(set) var notice: String? {
        get {
            if let recordingNotice, let sessionNotice { return recordingNotice + "\n" + sessionNotice }
            return recordingNotice ?? sessionNotice
        }
        set { sessionNotice = newValue }
    }
    @Published private(set) var registrationFailed = false

    var isListening: Bool {
        phase == .listening || phase == .starting
    }

    var isBusy: Bool {
        phase == .starting || phase == .stopping
    }

    private let overlay = CaptionOverlayController()
    private let lastSoundHost = RecorderAudioHostTime()
    @Published private(set) var isPaused = false
    @Published private(set) var isPausing = false
    @Published private(set) var liveIsFinal = true
    private(set) var liveSegments: [CaptionSegment] = []
    var liveSpeaker: String? {
        guard liveIsFinal, !liveText.isEmpty else { return nil }
        var names: [String] = []
        for segment in liveSegments {
            if let speaker = segment.speaker, names.last != speaker { names.append(speaker) }
        }
        return names.isEmpty ? nil : names.joined(separator: " → ")
    }
    @Published private(set) var liveChangeStart = 0
    @Published private(set) var source = CaptionAudioSource()
    @Published private(set) var recordingDuration: TimeInterval = 0
    @Published private(set) var isRecordingAudio = false
    @Published private(set) var systemLevel: Float = 0
    @Published private(set) var microphoneLevel: Float = 0
    var audioSourceLabel: String { source.label }
    private var pausedMicrophoneID: String?
    var isTransitioning: Bool { isPausing || isBusy || switching }
    @Published private var switching = false
    @Published private(set) var waitingForSystemSound = false
    private let soundTimeout: Duration = .seconds(15)
    var terminating = false
    @Published private(set) var needsMicrophoneAccess = false

    func finishBeforeTermination(_ completion: @escaping () -> Void) {
        guard isListening || isBusy else { completion(); return }
        let timer = Timer(timeInterval: 0.03, repeats: true) { [self] timer in
            guard !isListening && !isBusy else { return }
            timer.invalidate()
            completion()
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
    }
    private var recording: AVAudioFile?
    private var tap: CaptionAudioInput?
    private var elapsed: TimeInterval = 0
    private var queuedSource: CaptionAudioSource?
    private var preparedInput: CaptionAudioInput?
    private var recognizer: CaptionRecognizer?
    private var sessionStartedAt: Date?
    private var silenceTimer: Timer?
    private var persistedSegmentCount = 0
    private var failedSessions: [UUID: CaptionSession] = [:]
    /// Invalidates a start that is still waiting for permission or for the
    /// audio tap when the user stops it. Without this, the late continuation
    /// would install a tap nobody asked for.
    private var startToken = 0
    private var startTask: Task<Void, Never>?
    private var restartAfterStop = false
    private var customDirectory: URL?
    private var customDirectoryAccess = false
    private lazy var sessionStore = resolveSessionStore()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var registeredShortcut: GlobalShortcut?

    private var strings: CaptionFeatureStrings {
        FeatureStrings.captions(L10n.shared.language)
    }

    private init() {
        // Speech is not touched until Settings or Start asks for the list;
        // merely installing the feature must not enumerate every locale or
        // bring the recorder service to life.
        localeIdentifier = UserDefaults.standard.string(forKey: DefaultsKey.captionsLocale) ?? ""
        if localeIdentifier.isEmpty {
            localeIdentifier = Locale.preferredLanguages.first ?? "en-US"
        }
        resolveCustomDirectory()
        recentSessions = sessionStore.loadAll(limit: 10)
    }

    /// Resolves the saved system language against the on-device list. Called
    /// when the settings page appears, and again when listening starts.
    func prepareLocales() {
        let resolved = resolvedLocale().identifier
        if localeIdentifier != resolved { localeIdentifier = resolved }
    }

    // MARK: - Availability

    /// Called whenever the hub availability or a caption preference changes.
    func syncWithPreferences() {
        CaptionPrivacy.shared.sync(enabled: AppFeature.captions.isAvailable)
        let defaults = UserDefaults.standard
        guard AppFeature.captions.isAvailable,
              defaults.bool(forKey: DefaultsKey.captionsEnabled) else {
            restartAfterStop = false
            if isListening || phase == .stopping { stop() }
            unregisterHotkey()
            return
        }
        if defaults.bool(forKey: DefaultsKey.captionsShortcutEnabled) {
            registerHotkey()
        } else {
            unregisterHotkey()
        }
    }

    // MARK: - Listening

    func toggle() {
        if isListening {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard !terminating, AppFeature.captions.isAvailable, !isListening, phase != .stopping else { return }
        guard UserDefaults.standard.bool(forKey: DefaultsKey.captionsEnabled) else {
            // The master switch lives in Settings; starting from the panel is
            // still one click, so it turns that switch on rather than doing
            // nothing.
            UserDefaults.standard.set(true, forKey: DefaultsKey.captionsEnabled)
            start()
            return
        }
        guard #available(macOS 14.4, *) else {
            fail(.osTooOld)
            return
        }
        guard !ScreenRecorderService.shared.hasActiveCapture else {
            fail(.recorderRunning)
            return
        }
        notice = nil
        phase = .starting
        startToken += 1
        let token = startToken
        authorize(token)
    }

    private func authorize(_ token: Int) {
        needsMicrophoneAccess = false
        if source.microphone, AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            Permissions.shared.requestMicrophone { [weak self] granted in
                guard let self, self.canContinueStart(token: token) else { return }
                if granted { self.authorize(token) }
                else {
                    self.startFailed(.audioUnavailable)
                    self.needsMicrophoneAccess = true
                    self.notice = self.captionMicError
                }
            }
            return
        }
        if !CaptionRecognizer.usesSystemSpeech {
            guard CaptionRecognizer.modelReady else { startFailed(.onDeviceUnavailable); return }
            beginListening(token: token)
            return
        }
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            beginListening(token: token)
        case .notDetermined:
            phase = .starting
            Permissions.shared.requestSpeechRecognition { [weak self] state in
                guard let self, self.canContinueStart(token: token) else { return }
                if state == .granted {
                    self.beginListening(token: token)
                } else {
                    self.fail(.speechDenied)
                }
            }
        case .denied, .restricted:
            fail(.speechDenied)
        @unknown default:
            fail(.speechUnavailable)
        }
    }

    private func beginListening(token: Int) {
        guard canContinueStart(token: token) else { return }
        let started = Date().addingTimeInterval(-elapsed)
        let locale = resolvedLocale()
        let newSession = session ?? CaptionSession(startedAt: Date(), localeIdentifier: locale.identifier)
        guard let recognizer = CaptionRecognizer(locale: locale, sessionStartedAt: started, sessionID: newSession.id) else {
            fail(.speechUnavailable)
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            fail(.onDeviceUnavailable)
            return
        }
        let prepared = preparedInput
        preparedInput = nil
        let tap = prepared ?? CaptionAudioInput()
        bind(recognizer: recognizer, tap: tap, token: token)
        startTask = Task { @MainActor [weak self] in
            guard let self, self.canContinueStart(token: token) else {
                if prepared != nil { await tap.stop() }
                return
            }
            let ready = if prepared == nil {
                await tap.prepare(self.source) { self.canContinueStart(token: token) }
            } else { true }
            guard self.canContinueStart(token: token), ready, !tap.failed else {
                await tap.stop()
                if self.canContinueStart(token: token) { self.startFailed(.audioUnavailable) }
                return
            }
            self.tap = tap
            self.recognizer = recognizer
            self.session = newSession
            self.sessionStartedAt = Date().addingTimeInterval(-self.elapsed)
            self.isPaused = false
            self.localeIdentifier = locale.identifier
            if self.elapsed == 0 { self.persistedSegmentCount = 0 }
            self.liveText = ""
            self.phase = .listening
            self.lastSoundHost.value = mach_absolute_time()
            recognizer.start()
            tap.record(to: self.recording)
            tap.activate()
            self.startSilenceTimer()
            self.overlay.show(service: self)
            self.notice = nil
        }
    }

    /// Recheck preferences at every suspension boundary, even before their
    /// notification has reached syncWithPreferences.
    private func canContinueStart(token: Int) -> Bool {
        guard startToken == token, phase == .starting else { return false }
        guard AppFeature.captions.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.captionsEnabled) else {
            stop()
            return false
        }
        guard !ScreenRecorderService.shared.hasActiveCapture else {
            fail(.recorderRunning)
            return false
        }
        return true
    }

    private func startFailed(_ failure: Failure) {
        guard session != nil else { fail(failure); return }
        notice = message(for: failure)
        isPaused = true
        guard let candidate = preparedInput else {
            phase = .listening
            return
        }
        // Authorization or model checks can fail before beginListening takes
        // ownership. Keep retry blocked and let Stop join the same cleanup.
        preparedInput = nil
        let token = startToken
        startTask = Task { @MainActor [weak self] in
            await candidate.stop()
            guard let self, self.startToken == token, self.phase == .starting else { return }
            self.startTask = nil
            self.phase = .listening
        }
    }

    private func bind(recognizer: CaptionRecognizer, tap: CaptionAudioInput, token: Int) {
        tap.onBuffer = { recognizer.append($0) }
        tap.onLost = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.startToken == token else { return }
                if self.phase == .listening { self.pauseAudio() }
                self.notice = self.strings.audioUnavailable
            }
        }
        tap.onWriteError = { [weak self] url in
            DispatchQueue.main.async {
                guard let self, self.recording?.url == url else { return }
                self.finishRecording()
                self.recordingNotice = self.clipError
            }
        }
        tap.onMeter = { [weak self] system, microphone, duration in
            DispatchQueue.main.async {
                guard let self, self.startToken == token, !self.isPaused else { return }
                self.systemLevel = system
                self.microphoneLevel = microphone
                if max(system, microphone) > 0.002 { self.lastSoundHost.value = mach_absolute_time() }
                if self.isRecordingAudio { self.recordingDuration = duration }
            }
        }
        recognizer.onPhraseRankingFailure = { [weak self] in
            guard let self, self.startToken == token, self.phase == .listening,
                  !self.isPaused, !self.isPausing, self.notice == nil else { return }
            self.notice = self.phraseError
        }
        recognizer.onPartial = { [weak self] text in
            guard let self, self.startToken == token, self.phase == .listening else { return }
            self.show(text)
        }
        recognizer.onFinal = { [weak self] segments in
            guard let self, self.startToken == token,
                  self.phase == .listening || self.phase == .stopping,
                  var current = self.session else { return }
            let tagged = segments.map { segment in
                var value = segment
                value.source = self.audioSourceLabel
                return value
            }
            let previous = current.segments.last
            var first = current.segments.count
            current.segments = CaptionSupport.appending(tagged, to: current.segments)
            if let previous, current.segments[first - 1].text != previous.text {
                first -= 1
                current.segments[first].translations = nil
            }
            self.liveSegments = Array(current.segments.dropFirst(first))
            self.session = current
            guard self.phase == .listening else { return }
            let text = self.liveSegments.map(\.text).joined(separator: " ")
            self.show(text, final: true)
            self.persistIncrementally(current)
        }
        recognizer.onFailure = { [weak self] failure in
            guard let self, self.startToken == token, self.phase == .listening, !self.isPausing else { return }
            switch failure {
            case .denied: self.fail(.speechDenied)
            case .unavailable: self.fail(.speechUnavailable)
            case .onDeviceUnavailable: self.fail(.onDeviceUnavailable)
            case .failed(let message): self.fail(.failed(message))
            }
        }
    }

    private func show(_ text: String, final: Bool = false) {
        let normalized = CaptionSupport.normalizedText(text)
        if !final { liveSegments.removeAll() }
        // Identical words can settle or recur under a different segment ID.
        if final, liveText == normalized { liveTextRevision &+= 1 }
        liveChangeStart = final || liveIsFinal ? 0 : zip(liveText, normalized).prefix { $0 == $1 }.count
        liveIsFinal = final
        if liveText != normalized { liveText = normalized }
        overlay.setActive(!normalized.isEmpty)
    }

    func cacheFinalTranslation(_ translation: String, segment: CaptionSegment, request: CaptionTranslationRequest) {
        guard phase == .listening, var current = session, current.id == request.sessionID,
              liveTextRevision == request.revision, liveIsFinal,
              let index = current.segments.lastIndex(where: { $0.id == segment.id }),
              current.segments[index].text == segment.text else { return }
        let value = CaptionSupport.normalizedText(translation)
        guard !value.isEmpty, current.segments[index].translations?[request.pair.target] != value else { return }
        var translations = current.segments[index].translations ?? [:]
        translations[request.pair.target] = value
        current.segments[index].translations = translations
        session = current
        // The normal checkpoint ran before its final translation was available.
        if current.segments.count == persistedSegmentCount,
           UserDefaults.standard.bool(forKey: DefaultsKey.captionsAutoSave) {
            current.endedAt = Date()
            do {
                _ = try sessionStore.save(current)
            } catch {
                notice = storageNotice(error, fallback: strings.saveFailed)
            }
        }
    }

    private var phraseError: String {
        captionControls.phraseFailure
    }

    private var captionMicError: String {
        captionControls.microphoneFailure
    }

    private var clipError: String {
        captionControls.writeFailure
    }

    func toggleAudioRecording() {
        guard phase == .listening, !isTransitioning, let session else { return }
        if isRecordingAudio { finishRecording(); return }
        guard !isPaused else { return }
        do {
            let offset = Date().timeIntervalSince(sessionStartedAt ?? Date())
            recording = try CaptionAudioLibrary.shared.create(session: session, offset: offset, source: audioSourceLabel)
            tap?.record(to: recording)
            isRecordingAudio = true
        } catch { recordingNotice = clipError }
    }

    private func finishRecording() {
        guard isRecordingAudio else { return }
        tap?.record(to: nil)
        if let recording, tap?.failedRecording == recording.url { recordingNotice = clipError }
        recording = nil
        isRecordingAudio = false
        recordingDuration = 0
        CaptionAudioLibrary.shared.finished()
    }

    private func confirm(_ message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: captionControls.proceed)
        alert.addButton(withTitle: captionControls.cancel)
        return alert.runModal() == .alertFirstButtonReturn
    }

    func selectAudio(_ target: CaptionAudioSource) {
        guard !isTransitioning, source != target, target.computer || target.microphone else { return }
        guard phase == .listening else { source = target; return }
        guard target.app?.isTerminated != true, target.device?.isConnected != false else {
            notice = strings.audioUnavailable
            return
        }
        if target.microphone, AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            switching = true
            let token = startToken
            Permissions.shared.requestMicrophone { [weak self] granted in
                guard let self, self.startToken == token else { return }
                self.switching = false
                if granted { self.selectAudio(target) }
                else { self.needsMicrophoneAccess = true; self.notice = self.captionMicError }
            }
            return
        }
        if isRecordingAudio {
            guard confirm(captionControls.switchSource),
                  phase == .listening, !isTransitioning else { return }
        }
        if isPaused {
            finishRecording()
            source = target
            return
        }
        switching = true
        let token = startToken
        let verifySound = target.computer && (!source.computer || target.app != source.app)
        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let candidate = CaptionAudioInput()
            let valid: @MainActor () -> Bool = {
                self.startToken == token && self.phase == .listening && self.switching &&
                    !self.isPausing && !self.terminating && AppFeature.captions.isAvailable &&
                    UserDefaults.standard.bool(forKey: DefaultsKey.captionsEnabled)
            }
            guard valid(), await candidate.prepare(target, canContinue: valid),
                  valid(), !candidate.failed, target.app?.isTerminated != true,
                  target.device?.isConnected != false else {
                await candidate.stop()
                if valid() {
                    self.switching = false
                    self.notice = target.microphone ? self.captionMicError : self.strings.audioUnavailable
                }
                return
            }
            if verifySound {
                self.waitingForSystemSound = true
                let deadline = ContinuousClock.now.advanced(by: self.soundTimeout)
                while valid(), !Task.isCancelled, !candidate.failed,
                      target.app?.isTerminated != true, target.device?.isConnected != false,
                      !candidate.hasSystemSound, ContinuousClock.now < deadline {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { break }
                }
                guard valid(), !Task.isCancelled, !candidate.failed, candidate.hasSystemSound,
                      target.app?.isTerminated != true, target.device?.isConnected != false else {
                    await candidate.stop()
                    if valid() {
                        self.switching = false
                        self.waitingForSystemSound = false
                        if !Task.isCancelled { self.notice = self.noSoundMessage }
                    }
                    return
                }
                self.waitingForSystemSound = false
            }
            self.needsMicrophoneAccess = false
            self.preparedInput = candidate
            self.queuedSource = target
            self.pauseAudio()
        }
    }

    private var noSoundMessage: String {
        captionControls.noSound
    }

    func cancelSourceCheck() {
        if waitingForSystemSound { startTask?.cancel() }
    }

    func togglePause() {
        guard phase == .listening, !isTransitioning || waitingForSystemSound else { return }
        if isPaused { resumeAudio() } else { pauseAudio() }
    }

    private func resumeAudio() {
        guard isPaused, phase == .listening else { return }
        if isRecordingAudio, source.microphone, source.device == nil,
           pausedMicrophoneID != AVCaptureDevice.default(for: .audio)?.uniqueID {
            guard confirm(captionControls.microphoneChanged),
                  isPaused, phase == .listening else { return }
            finishRecording()
        }
        phase = .starting
        startToken += 1
        authorize(startToken)
    }

    private func pauseAudio() {
        guard phase == .listening, !isPausing, !isPaused, let tap, let recognizer else { return }
        isPausing = true
        cancelSourceCheck()
        waitingForSystemSound = false
        pausedMicrophoneID = tap.microphoneID
        switching = false
        silenceTimer?.invalidate()
        elapsed = Date().timeIntervalSince(sessionStartedAt ?? Date())
        tap.suspend()
        if let recording, tap.failedRecording == recording.url { finishRecording() }
        let pending = startTask
        recognizer.stop { [weak self] in
            Task { @MainActor in
                await pending?.value
                await tap.stop()
                guard let self else { return }
                self.tap = nil
                self.recognizer = nil
                self.startTask = nil
                self.startToken += 1
                self.isPausing = false
                self.systemLevel = 0
                self.microphoneLevel = 0
                if self.phase == .stopping {
                    self.teardown(endingWith: .idle)
                    self.finalizeSession()
                    return
                }
                self.isPaused = true
                self.overlay.setActive(true)
                if let next = self.queuedSource {
                    self.queuedSource = nil
                    self.finishRecording()
                    self.source = next
                    self.resumeAudio()
                }
            }
        }
    }

    func stop() {
        cancelSourceCheck()
        waitingForSystemSound = false
        queuedSource = nil
        switching = false
        restartAfterStop = false
        guard phase != .stopping else { return }
        guard phase != .idle || tap != nil || recognizer != nil else { return }
        phase = .stopping
        if isPausing { return }
        tap?.suspend()
        let token = startToken
        let finish = { [weak self] in
            guard let self, self.startToken == token else { return }
            self.startToken += 1
            self.recognizer = nil
            self.teardown(endingWith: .idle)
            self.notice = nil
            self.finalizeSession()
        }
        if let recognizer {
            recognizer.stop(afterFinals: finish)
        } else {
            // Invalidate permission or tap startup synchronously.
            finish()
        }
    }

    private func fail(_ failure: Failure) {
        AppLog.error(.audio, "live_captions_failed failure=\(String(describing: failure))")
        startToken += 1
        phase = .stopping
        // Failed recognition must not turn speculative words into a final.
        teardown(endingWith: .failed(failure))
        notice = message(for: failure)
        finalizeSession()
    }

    private func teardown(endingWith terminalPhase: Phase) {
        // A failed start token also invalidates the candidate's own cleanup.
        cancelSourceCheck()
        waitingForSystemSound = false
        queuedSource = nil
        switching = false
        silenceTimer?.invalidate()
        silenceTimer = nil
        recognizer?.stop()
        recognizer = nil
        let pendingStart = startTask
        startTask = nil
        tap?.suspend()
        finishRecording()
        isPaused = false
        elapsed = 0
        let stoppingTap = tap
        let candidate = preparedInput
        preparedInput = nil
        tap = nil
        overlay.hide()
        if !liveText.isEmpty { liveText = "" }
        guard pendingStart != nil || stoppingTap != nil || candidate != nil else {
            phase = terminalPhase
            return
        }
        let token = startToken
        Task { @MainActor [weak self] in
            // A cancelled creation/start owns its local tap until it returns.
            // Do not advertise idle or permit recorder capture before then.
            await pendingStart?.value
            await candidate?.stop()
            await stoppingTap?.stop()
            guard let self, self.startToken == token else { return }
            self.phase = terminalPhase
            if self.restartAfterStop {
                self.restartAfterStop = false
                if AppFeature.captions.isAvailable,
                   UserDefaults.standard.bool(forKey: DefaultsKey.captionsEnabled) {
                    self.start()
                }
            }
        }
    }

    private func finalizeSession() {
        guard var finished = session else { return }
        CaptionRecognizer.forgetSpeakers(sessionID: finished.id)
        finished.endedAt = Date()
        session = nil
        sessionStartedAt = nil
        persistedSegmentCount = 0
        if finished.hasContent,
           UserDefaults.standard.bool(forKey: DefaultsKey.captionsAutoSave) {
            do {
                _ = try sessionStore.save(finished)
            } catch {
                failedSessions[finished.id] = finished
                notice = storageNotice(error, fallback: notice ?? strings.saveFailed)
            }
        }
        refreshRecent()
    }

    /// Long meetings should survive a crash, not only a clean stop. The file
    /// is rewritten as finalized lines arrive, at a coarse interval.
    private func persistIncrementally(_ current: CaptionSession) {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.captionsAutoSave),
              current.segments.count >= persistedSegmentCount + 5 else { return }
        var copy = current
        copy.endedAt = Date()
        do {
            _ = try sessionStore.save(copy)
            persistedSegmentCount = current.segments.count
        } catch {
            notice = storageNotice(error, fallback: strings.saveFailed)
        }
    }

    // MARK: - Silence

    private func startSilenceTimer() {
        silenceTimer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, self.phase == .listening else { return }
            if self.source.app?.isTerminated == true || self.source.device?.isConnected == false ||
                (self.source.microphone && AVCaptureDevice.authorizationStatus(for: .audio) != .authorized) {
                self.notice = self.strings.audioUnavailable
                self.pauseAudio()
                return
            }
            if self.source.microphone, self.source.device == nil,
               self.tap?.microphoneID != AVCaptureDevice.default(for: .audio)?.uniqueID {
                self.notice = self.strings.audioUnavailable
                if !self.isRecordingAudio, AVCaptureDevice.default(for: .audio) != nil {
                    self.queuedSource = self.source
                }
                self.pauseAudio()
                return
            }
            guard Self.hostSeconds(since: self.lastSoundHost.value) >= CaptionSupport.silenceFadeSeconds
            else { return }
            if !self.liveText.isEmpty { self.liveText = "" }
            self.overlay.setActive(false)
        }
        RunLoop.main.add(timer, forMode: .common)
        silenceTimer = timer
    }

    private static func hostSeconds(since stamp: UInt64) -> Double {
        guard stamp != 0 else { return 0 }
        let now = mach_absolute_time()
        let ticks = now >= stamp ? now - stamp : 0
        var info = mach_timebase_info()
        guard mach_timebase_info(&info) == KERN_SUCCESS, info.denom != 0 else { return 0 }
        return Double(ticks) * Double(info.numer) / Double(info.denom) / 1_000_000_000
    }

    // MARK: - Language

    /// Locales this Mac can recognize without a network. Computed once; the
    /// list only changes with a macOS update.
    static var availableLocales: [Locale] {
        CaptionRecognizer.usesSystemSpeech ? systemLocales : [CaptionRecognizer.mixedLocale]
    }

    private static let systemLocales: [Locale] = {
        SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
            .sorted {
                Locale.current.localizedString(forIdentifier: $0.identifier) ?? $0.identifier
                    < Locale.current.localizedString(forIdentifier: $1.identifier) ?? $1.identifier
            }
    }()

    func resolvedLocale() -> Locale {
        let saved = UserDefaults.standard.string(forKey: DefaultsKey.captionsLocale) ?? ""
        if !saved.isEmpty,
           let match = Self.availableLocales.first(where: { $0.identifier == saved }) {
            return match
        }
        let system = Locale.preferredLanguages.first ?? "en-US"
        if let exact = Self.availableLocales.first(where: {
            $0.identifier.caseInsensitiveCompare(system) == .orderedSame
        }) {
            return exact
        }
        let language = Locale(identifier: system).language.languageCode?.identifier
            ?? system.split(separator: "-").first.map(String.init) ?? "en"
        if let byLanguage = Self.availableLocales.first(where: {
            $0.language.languageCode?.identifier == language
        }) {
            return byLanguage
        }
        return Self.availableLocales.first ?? Locale(identifier: "en-US")
    }

    func setLocale(_ locale: Locale) {
        guard !isTransitioning, locale.identifier != localeIdentifier else { return }
        if isListening && !confirm(captionControls.changeLanguage) { return }
        let resume = !isPaused
        UserDefaults.standard.set(locale.identifier, forKey: DefaultsKey.captionsLocale)
        localeIdentifier = locale.identifier
        if isListening {
            stop()
            guard resume else { return }
            if phase == .stopping {
                restartAfterStop = true
            } else if phase == .idle {
                // Permission-only startup has no asynchronous resources to drain.
                start()
            }
        }
    }

    func localeName(_ locale: Locale) -> String {
        if locale == CaptionRecognizer.mixedLocale { return captionControls.mixedLanguage }
        return Locale.current.localizedString(forIdentifier: locale.identifier)
            ?? locale.identifier
    }

    // MARK: - Sessions

    // An incremental checkpoint also has an end date. Wait until listening
    // ends and the final version has been read back from disk.
    func finalizedReview(for snapshot: CaptionSession) -> CaptionSession? {
        guard snapshot.endedAt == nil, session?.id != snapshot.id, !needsSaveRetry(snapshot) else { return nil }
        return recentSessions.first { $0.id == snapshot.id && $0.endedAt != nil }
    }

    @MainActor func saveReviewedSession(_ edited: CaptionSession, replacing original: CaptionSession) throws {
        guard edited.id == original.id, session?.id != edited.id, edited.hasContent,
              failedSessions[edited.id] == nil, recentSessions.contains(original) else {
            throw CocoaError(.fileWriteFileExists)
        }
        try sessionStore.save(edited, replacing: original)
        refreshRecent()
    }

    func refreshRecent() {
        let failed = failedSessions.values.sorted { $0.startedAt > $1.startedAt }
        var invalidTiming = false
        let loaded = sessionStore.loadAll { invalidTiming = true }
            .filter { failedSessions[$0.id] == nil }.prefix(10)
        let combined = failed + loaded
        if combined != recentSessions { recentSessions = combined }
        if !failed.isEmpty, notice == nil { notice = strings.saveFailed }
        if invalidTiming, notice == nil { notice = strings.historyTimingInvalid }
        if !invalidTiming, notice == strings.historyTimingInvalid { notice = nil }
    }

    private func storageNotice(_ error: Error, fallback: String) -> String {
        guard let failure = error as? CaptionSessionFileIO.Failure else { return fallback }
        if let url = failure.recoveryURL {
            return "\(fallback)\n\(strings.preservedItem)\n\(url.path)"
        }
        if failure.recoveryLocationUnavailable {
            return "\(fallback)\n\(strings.recoveryLocationUnavailable)"
        }
        return fallback
    }

    func needsSaveRetry(_ session: CaptionSession) -> Bool {
        failedSessions[session.id] != nil
    }

    func retrySave(_ session: CaptionSession) {
        guard let retained = failedSessions[session.id] else { return }
        do {
            _ = try sessionStore.save(retained)
            failedSessions.removeValue(forKey: retained.id)
            notice = nil
            refreshRecent()
        } catch {
            notice = storageNotice(error, fallback: strings.saveFailed)
        }
    }

    func exportRequest(_ session: CaptionSession, as format: CaptionExportFormat) -> CaptionExportRequest {
        CaptionExportRequest(session: session, format: format, saveStore: sessionStore,
                             defaultStore: CaptionSessionStore())
    }

    func copyAllText(_ session: CaptionSession) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(session.spokenText, forType: .string)
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func delete(_ session: CaptionSession) {
        guard self.session?.id != session.id else { return }
        let library = CaptionAudioLibrary.shared
        library.refresh()
        if let error = library.directoryError { notice = error; return }
        let count = library.clips.filter { $0.sessionID == session.id }.count
        if count > 0 && !confirm(captionControls.deleteSession.replacingOccurrences(of: "%d", with: String(count))) { return }
        failedSessions.removeValue(forKey: session.id)
        do {
            try sessionStore.delete(session)
            try library.delete(sessionID: session.id)
            notice = library.loadError
        } catch {
            notice = storageNotice(error, fallback: strings.historyDeleteFailed)
        }
        refreshRecent()
    }

    func clearHistory() {
        guard session == nil else { return }
        let ids = Set(sessionStore.loadAll().map(\.id)).union(failedSessions.keys)
        let library = CaptionAudioLibrary.shared
        library.refresh()
        if let error = library.directoryError { notice = error; return }
        let count = library.clips.filter { ids.contains($0.sessionID) }.count
        if count > 0 && !confirm(captionControls.deleteHistory.replacingOccurrences(of: "%d", with: String(count))) { return }
        failedSessions.removeAll()
        do {
            try sessionStore.deleteAll()
            for id in ids { try library.delete(sessionID: id) }
            notice = library.loadError
        } catch {
            notice = storageNotice(error, fallback: strings.historyDeleteFailed)
        }
        refreshRecent()
    }

    var folderPath: String {
        customDirectory?.path ?? sessionStore.directory.path
    }

    var isUsingCustomFolder: Bool { customDirectory != nil }

    func setFolder(_ url: URL) {
        stopCustomDirectoryAccess()
        customDirectory = url
        UserDefaults.standard.set(url.path, forKey: DefaultsKey.captionsFolderPath)
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope],
                                                includingResourceValuesForKeys: nil,
                                                relativeTo: nil) {
            UserDefaults.standard.set(bookmark, forKey: DefaultsKey.captionsFolderBookmark)
        }
        customDirectoryAccess = url.startAccessingSecurityScopedResource()
        sessionStore = CaptionSessionStore(directory: url)
        refreshRecent()
    }

    func resetFolder() {
        stopCustomDirectoryAccess()
        customDirectory = nil
        UserDefaults.standard.removeObject(forKey: DefaultsKey.captionsFolderBookmark)
        UserDefaults.standard.removeObject(forKey: DefaultsKey.captionsFolderPath)
        sessionStore = CaptionSessionStore()
        refreshRecent()
    }

    private func resolveCustomDirectory() {
        guard let data = UserDefaults.standard.data(forKey: DefaultsKey.captionsFolderBookmark) else {
            return
        }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data,
                                 options: [.withSecurityScope],
                                 relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return }
        customDirectory = url
        customDirectoryAccess = url.startAccessingSecurityScopedResource()
        if stale,
           let refreshed = try? url.bookmarkData(options: [.withSecurityScope],
                                                  includingResourceValuesForKeys: nil,
                                                  relativeTo: nil) {
            UserDefaults.standard.set(refreshed, forKey: DefaultsKey.captionsFolderBookmark)
        }
    }

    private func resolveSessionStore() -> CaptionSessionStore {
        if let customDirectory { return CaptionSessionStore(directory: customDirectory) }
        return CaptionSessionStore()
    }

    private func stopCustomDirectoryAccess() {
        guard customDirectoryAccess, let customDirectory else {
            customDirectoryAccess = false
            return
        }
        customDirectory.stopAccessingSecurityScopedResource()
        customDirectoryAccess = false
    }

    // MARK: - Messages

    func message(for failure: Failure) -> String {
        switch failure {
        case .osTooOld: return strings.unsupportedOS
        case .speechDenied: return strings.speechDenied
        case .onDeviceUnavailable: return strings.onDeviceUnavailable
        case .speechUnavailable: return strings.speechUnavailable + " " + strings.dictationHint
        case .recorderRunning: return strings.recorderConflict
        case .audioUnavailable: return strings.audioUnavailable
        case .failed(let message): return message.isEmpty ? strings.speechUnavailable : message
        }
    }

    func clearNotice() {
        recordingNotice = nil
        if notice != nil { notice = nil }
    }

    /// The panel and Settings both offer this, so the saved place is reset in
    /// one helper rather than by writing the defaults in two views.
    func resetOverlayPosition() {
        overlay.resetPosition()
    }

    // MARK: - Shortcut

    private func registerHotkey() {
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.captionsShortcut,
                                            fallback: .captionsDefault)
        if hotKeyRef != nil, registeredShortcut == shortcut { return }
        unregisterHotkey()
        if eventHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                if let event {
                    GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                      EventParamType(typeEventHotKeyID), nil,
                                      MemoryLayout<EventHotKeyID>.size, nil, &id)
                }
                guard id.signature == 0x5655_4341, id.id == 9
                else { return OSStatus(eventNotHandledErr) }
                let service = Unmanaged<CaptionService>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { service.toggle() }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        }
        let id = EventHotKeyID(signature: 0x5655_4341, id: 9) // 'VUCA'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.carbonKeyCode, shortcut.carbonModifiers, id,
                                         GetEventDispatcherTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRef = ref
            registeredShortcut = shortcut
            registrationFailed = false
            SystemShortcutTakeover.claim(DefaultsKey.captionsShortcut, shortcut: shortcut)
            ShortcutRegistrationAudit.shared.report(key: DefaultsKey.captionsShortcut, failed: false)
        } else {
            hotKeyRef = nil
            registeredShortcut = nil
            registrationFailed = true
            ShortcutRegistrationAudit.shared.report(key: DefaultsKey.captionsShortcut, failed: true) { [weak self] in
                self?.syncWithPreferences()
            }
        }
    }

    /// Lets the shortcut field record the combination this feature uses.
    func suspendShortcut() {
        unregisterHotkey()
    }

    private func unregisterHotkey() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            SystemShortcutTakeover.release(DefaultsKey.captionsShortcut)
        }
        hotKeyRef = nil
        registeredShortcut = nil
        registrationFailed = false
        ShortcutRegistrationAudit.shared.clear(key: DefaultsKey.captionsShortcut)
    }
}
