// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import CoreMedia
import Foundation
import Speech

/// Copies the tap's interleaved PCM into a buffer Speech can consume. The tap
/// reuses its memory as soon as the audio callback returns, so the copy has to
/// happen before the callback ends.
enum CaptionAudioBuffer {
    static func pcmBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              var stream = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
              stream.mFormatID == kAudioFormatLinearPCM,
              stream.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              let format = AVAudioFormat(streamDescription: &stream)
        else { return nil }
        let frames = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(frames))
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        return status == noErr ? buffer : nil
    }
}

/// One recognizer session. Speech is confined to its own serial queue; state
/// reaches the UI on the main queue. A request is rotated before the system
/// engine's own limit, and the partial line it had is committed first so a
/// rotation never swallows the end of a sentence.
final class CaptionRecognizer: @unchecked Sendable {
    enum Failure: Error, Equatable {
        case denied
        case unavailable
        case onDeviceUnavailable
        case failed(String)
    }

    var onPartial: ((String) -> Void)?
    var onFinal: (([CaptionSegment]) -> Void)?
    var onFailure: ((Failure) -> Void)?
    var onPhraseRankingFailure: (() -> Void)?

    static let mixedLocale = Locale(identifier: "mul")
    static var usesSystemSpeech: Bool { !UserDefaults.standard.bool(forKey: "captionsUseWhisper") }
    static var modelReady: Bool {
        FileManager.default.isExecutableFile(atPath: CaptionWhisper.executable.path)
            && FileManager.default.fileExists(atPath: CaptionWhisper.model.path)
    }
    static func forgetSpeakers(sessionID: UUID) { CaptionSpeakers.forget(sessionID) }

    private let recognizer: SFSpeechRecognizer?
    private let speakers: CaptionSpeakers
    let locale: Locale
    private var samples: [Float] = []
    private var sampleStart: TimeInterval = 0
    private var silenceFrames = 0
    private var chunkHasSpeech = false
    private let backlog = DispatchSemaphore(value: 300)
    private var overloaded = false
    private let sessionStartedAt: Date
    private let queue = DispatchQueue(label: "com.tina.captions.recognizer", qos: .userInitiated)
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var requestStartedAt = Date()
    private var requestBase: TimeInterval = 0
    private var committedEnd: TimeInterval = 0
    private var currentPartial = ""
    private var finalDeduplicator = CaptionFinalDeduplicator()
    private var consecutiveRestarts = 0
    private var stopped = false
    private var rotationTimer: DispatchSourceTimer?

    init?(locale: Locale, sessionStartedAt: Date, sessionID: UUID = UUID()) {
        if Self.usesSystemSpeech {
            guard let apple = SFSpeechRecognizer(locale: locale), apple.isAvailable else { return nil }
            recognizer = apple
        } else {
            guard Self.modelReady else { return nil }
            recognizer = nil
        }
        speakers = CaptionSpeakers.session(sessionID, label: captionControls.speaker)
        self.locale = locale
        self.sessionStartedAt = sessionStartedAt
    }

    var supportsOnDeviceRecognition: Bool {
        recognizer?.supportsOnDeviceRecognition ?? true
    }

    // MARK: - Lifecycle

    func start() {
        queue.async { [self] in
            guard !stopped else { return }
            if recognizer == nil {
                do { try CaptionWhisper.verify(CaptionWhisper.model) }
                catch { failOffline(error) }
                return
            }
            beginRequest()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.rotateIfNeeded() }
            rotationTimer = timer
            timer.resume()
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard backlog.wait(timeout: .now()) == .success else {
            queue.async { [weak self] in
                guard let self, !self.overloaded, !self.stopped else { return }
                self.overloaded = true
                self.failOffline(CocoaError(.executableLoad))
            }
            return
        }
        let timestamp = elapsed()
        queue.async { [self] in
            defer { backlog.signal() }
            guard !stopped else { return }
            if let request {
                if distinguish { collect(buffer, at: timestamp) }
                else { samples.removeAll() }
                request.append(buffer)
            } else if recognizer == nil {
                collect(buffer, at: timestamp)
                if samples.count >= 80_000 || (samples.count >= 8_000 && silenceFrames >= 6_400) {
                    flushOffline()
                }
            }
        }
    }

    private var distinguish: Bool {
        UserDefaults.standard.bool(forKey: "captionsDistinguishSpeakers")
    }

    private func collect(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let incoming = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        if samples.isEmpty { sampleStart = max(0, time - Double(incoming.count) / 16000) }
        samples.append(contentsOf: incoming)
        if recognizer != nil {
            if samples.count > 960_000 {
                samples.removeFirst(160_000)
                sampleStart += 10
            }
        } else if incoming.contains(where: { abs($0) > 0.012 }) {
            chunkHasSpeech = true
            silenceFrames = 0
        } else {
            silenceFrames += incoming.count
        }
    }

    private func failOffline(_ error: Error) {
        stopped = true
        rotationTimer?.cancel()
        endCurrentRequest()
        DispatchQueue.main.async { [weak self] in self?.onFailure?(.failed(error.localizedDescription)) }
    }

    private func flushOffline() {
        defer {
            samples.removeAll(keepingCapacity: true)
            silenceFrames = 0
            chunkHasSpeech = false
        }
        guard chunkHasSpeech, samples.count > 1500 else { return }
        let mixed = locale == Self.mixedLocale
        let lang = mixed ? "auto" : locale.language.languageCode?.identifier ?? "auto"
        do {
            let phrases = CaptionPhrases.active(locale.identifier)
            var text = try CaptionWhisper.run(samples, language: lang, mixed: mixed)
            if mixed, !stopped {
                text = CaptionPhrases.rank(text, phrases: phrases, decode: {
                    try CaptionWhisper.run(samples, language: lang)
                }, onFailure: {
                    DispatchQueue.main.async { [weak self] in self?.onPhraseRankingFailure?() }
                })
            }
            let end = sampleStart + Double(samples.count) / 16000
            if let line = CaptionSupport.fallbackSegment(text: text, start: max(sampleStart, committedEnd), end: end) {
                deliver([line])
            }
        } catch { failOffline(error) }
    }

    private func deliver(_ lines: [CaptionSegment]) {
        var parts = lines
        if distinguish {
            for i in parts.indices {
                let lo = max(0, Int((parts[i].start - sampleStart) * 16000))
                let hi = min(samples.count, Int((parts[i].end - sampleStart) * 16000))
                if lo < hi { parts[i].speaker = speakers.speaker(Array(samples[lo..<hi])) }
            }
        }
        committedEnd = max(committedEnd, lines.last?.end ?? 0)
        DispatchQueue.main.async { [weak self, parts] in self?.onFinal?(parts) }
    }

    func rotateIfNeeded() {
        guard !stopped else { return }
        guard CaptionSupport.shouldRotate(requestStartedAt: requestStartedAt) else { return }
        flushPartial()
        endCurrentRequest()
        beginRequest()
    }

    /// Stop is ordered behind accepted results on the recognizer queue. A
    /// completion opts into flushing the remaining partial and is delivered on
    /// main after every final already queued there. It never waits for Speech.
    func stop(afterFinals completion: (() -> Void)? = nil) {
        queue.async { [self] in
            if !stopped {
                stopped = true
                rotationTimer?.cancel()
                rotationTimer = nil
                if completion != nil {
                    if recognizer == nil { flushOffline() } else { flushPartial() }
                }
                endCurrentRequest()
            }
            if let completion { DispatchQueue.main.async { completion() } }
        }
    }

    // MARK: - Requests

    private func beginRequest() {
        guard !stopped, let recognizer else { return }
        requestStartedAt = Date()
        requestBase = elapsed()
        currentPartial = ""
        finalDeduplicator = CaptionFinalDeduplicator()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.contextualStrings = CaptionPhrases.active(locale.identifier)
        // The issue's promise: the Mac's sound is recognized here and never
        // uploaded. A language without an on-device model is refused when the
        // service checks `supportsOnDeviceRecognition`, not silently sent to
        // a server.
        request.requiresOnDeviceRecognition = true
        if #available(macOS 13.0, *) {
            request.addsPunctuation = true
        }
        self.request = request
        let generation = ObjectIdentifier(request)
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            self?.queue.async {
                self?.handle(result: result, error: error, generation: generation)
            }
        }
    }

    private func endCurrentRequest() {
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }

    private func elapsed() -> TimeInterval {
        max(0, Date().timeIntervalSince(sessionStartedAt))
    }

    // MARK: - Results

    private func handle(result: SFSpeechRecognitionResult?, error: Error?,
                        generation: ObjectIdentifier) {
        guard !stopped, let request, ObjectIdentifier(request) == generation else { return }
        if let result {
            consecutiveRestarts = 0
            let text = CaptionSupport.normalizedText(result.bestTranscription.formattedString)
            if result.isFinal {
                commit(result: result, text: text)
            } else {
                currentPartial = text
                DispatchQueue.main.async { [weak self] in self?.onPartial?(text) }
            }
        }
        guard let error else { return }
        handle(error: error, generation: generation)
    }

    private func commit(result: SFSpeechRecognitionResult, text: String) {
        let pieces = result.bestTranscription.segments.map {
            CaptionSpeechSegment(timestamp: $0.timestamp, duration: $0.duration,
                                 text: $0.substring)
        }
        currentPartial = ""
        guard let newPieces = finalDeduplicator.newFinalPieces(text: text, pieces: pieces) else { return }
        var segments = CaptionSupport.segments(from: newPieces, base: requestBase,
                                               measuredFrom: committedEnd)
        if segments.isEmpty,
           let fallback = CaptionSupport.fallbackSegment(
               text: text,
               start: max(committedEnd, requestBase),
               end: max(committedEnd + 0.5, elapsed())) {
            segments = [fallback]
        }
        guard !segments.isEmpty else { return }
        deliver(segments)
    }

    /// The partial line is the only complete copy once a request is about to
    /// be closed, so it becomes a final line instead of vanishing with the
    /// request.
    private func flushPartial() {
        let text = CaptionSupport.normalizedText(currentPartial)
        currentPartial = ""
        guard finalDeduplicator.acceptPartial(text: text) else { return }
        let start = max(committedEnd, requestBase)
        let end = max(start + 0.5, elapsed())
        guard let segment = CaptionSupport.fallbackSegment(text: text, start: start, end: end)
        else { return }
        deliver([segment])
    }

    // MARK: - Failures

    private func handle(error: Error, generation: ObjectIdentifier) {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            currentPartial = ""
            DispatchQueue.main.async { [weak self] in self?.onFailure?(.denied) }
            return
        }
        let nsError = error as NSError
        let isEngineError = nsError.domain == "kAFAssistantErrorDomain"
        // 1101/216 are requests we closed; rotation already handled them.
        if isEngineError, [1101, 216].contains(nsError.code) { return }
        // Discard the failed hypothesis so Stop during a retry cannot persist
        // it, and clear the displayed line.
        currentPartial = ""
        DispatchQueue.main.async { [weak self] in self?.onPartial?("") }
        // 1110: no speech was recognized; 203: the engine asks for a retry.
        if isEngineError, [203, 1110].contains(nsError.code) {
            if !stopped, request != nil {
                scheduleRestart(generation: generation)
            }
            return
        }
        consecutiveRestarts += 1
        if consecutiveRestarts <= 3, !stopped, request != nil {
            scheduleRestart(generation: generation)
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.onFailure?(.failed(error.localizedDescription))
        }
    }

    private func scheduleRestart(generation: ObjectIdentifier) {
        // Retain the scheduled request so its identifier cannot be reused.
        let request = self.request
        queue.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, !self.stopped, let request, self.request === request,
                  ObjectIdentifier(request) == generation else { return }
            self.endCurrentRequest()
            self.beginRequest()
        }
    }
}
