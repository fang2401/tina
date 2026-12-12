// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import AppKit

struct CaptionAudioSource: Equatable {
    var computer = true
    var microphone = false
    var app: NSRunningApplication?
    var device: AVCaptureDevice?

    var label: String {
        [computer ? (app?.localizedName ?? captionAudioText("系统声音", "System audio")) : nil,
         microphone ? (device?.localizedName ?? captionAudioText("麦克风", "Microphone")) : nil]
            .compactMap { $0 }.joined(separator: " + ")
    }
}

/// The tap and AVCapture callbacks share a host clock. Bucket samples into
/// 20-ms frames and allow 100 ms for either device's callback jitter.
final class CaptionAudioInput: @unchecked Sendable {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    private let queue = DispatchQueue(label: "com.tina.captions.audio", qos: .userInitiated)
    private var tap: RecorderSystemAudioTap?
    private var mic: RecorderMicrophoneCapture?
    private var converters: [Bool: AVAudioConverter] = [:]
    private var frames: [Int: [Float]] = [:]
    private var next = 0
    private var active = false
    private var origin = 0.0
    private var timer: DispatchSourceTimer?
    private var ticks = 0
    private var systemPeak: Float = 0
    private var micPeak: Float = 0
    private var file: AVAudioFile?
    private var recordingFrames = 0
    var microphoneID: String? { mic?.selectedDevice?.uniqueID }
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    var onLost: (() -> Void)?
    var onWriteError: (() -> Void)?
    var onMeter: ((Float, Float, Double) -> Void)?

    func prepare(_ source: CaptionAudioSource, canContinue: @escaping @MainActor () -> Bool) async -> Bool {
        let clock = CMClockGetHostTimeClock()
        if source.computer {
            guard source.app?.isTerminated != true,
                  let tap = await RecorderSystemAudioTap.make(hearing: source.app?.processIdentifier)
            else { return false }
            self.tap = tap
            guard await canContinue(), source.app?.isTerminated != true else { return false }
            tap.onSample = { [weak self] in self?.receive($0, microphone: false) }
            tap.onReaderLost = { [weak self] in self?.onLost?() }
            guard await tap.start(synchronizingTo: clock) else { return false }
        }
        if source.microphone {
            guard await canContinue(), let device = source.device ?? AVCaptureDevice.default(for: .audio),
                  device.isConnected else { return false }
            let mic = RecorderMicrophoneCapture()
            self.mic = mic
            mic.selectedDevice = device
            mic.onSample = { [weak self] in self?.receive($0, microphone: true) }
            mic.onUnavailable = { [weak self] in self?.onLost?() }
            guard await mic.start(synchronizingTo: clock) else { return false }
        }
        return true
    }

    func activate() {
        queue.sync {
            origin = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            active = true
            let clock = DispatchSource.makeTimerSource(queue: queue)
            clock.schedule(deadline: .now() + .milliseconds(120), repeating: .milliseconds(20))
            clock.setEventHandler { [weak self] in self?.drainReadyFrames() }
            timer = clock
            clock.resume()
        }
    }

    func record(to file: AVAudioFile?) {
        queue.sync {
            self.file = file
            recordingFrames = Int(file?.length ?? 0)
        }
    }

    func suspend() {
        queue.sync {
            timer?.cancel()
            timer = nil
            let last = frames.keys.max() ?? -1
            while active && next <= last { emit() }
            active = false
            file = nil
        }
    }

    func stop() async {
        suspend()
        await tap?.stop()
        await mic?.stop()
    }

    private func receive(_ sample: CMSampleBuffer, microphone: Bool) {
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        guard time.isFinite, let pcm = CaptionAudioBuffer.pcmBuffer(from: sample) else { return }
        queue.async { [weak self] in
            guard let self, self.active, time >= self.origin else { return }
            self.mix(pcm, start: Int(((time - self.origin) * 16_000).rounded()), microphone: microphone)
        }
    }

    private func mix(_ pcm: AVAudioPCMBuffer, start: Int, microphone: Bool) {
        if converters[microphone]?.inputFormat != pcm.format {
            converters[microphone] = AVAudioConverter(from: pcm.format, to: Self.format)
        }
        let capacity = AVAudioFrameCount(ceil(Double(pcm.frameLength) * 16_000 / pcm.format.sampleRate)) + 64
        guard let converter = converters[microphone],
              let mono = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: capacity) else { return }
        var supplied = false
        let status = converter.convert(to: mono, error: nil) { _, output in
            if supplied { output.pointee = .noDataNow; return nil }
            supplied = true
            output.pointee = .haveData
            return pcm
        }
        guard status != .error, let data = mono.floatChannelData?[0] else { return }
        var peak: Float = 0
        for i in 0..<Int(mono.frameLength) {
            let position = start + i
            let slot = position / 320
            guard slot >= next, slot < next + 50 else { continue }
            peak = max(peak, abs(data[i]))
            frames[slot, default: Array(repeating: 0, count: 320)][position % 320] += data[i]
        }
        if microphone { micPeak = max(peak, micPeak) }
        else { systemPeak = max(peak, systemPeak) }
    }

    private func drainReadyFrames() {
        guard active else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        let due = Int((now - origin - 0.1) * 50)
        guard due - next < 50 else {
            // An extended stall must not insert a burst of stale audio after wake.
            timer?.cancel()
            frames.removeAll()
            onLost?()
            return
        }
        for _ in 0..<max(0, due - next) { emit() }
    }

    private func emit() {
        guard active, let pcm = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: 320),
              let data = pcm.floatChannelData?[0] else { return }
        let values = frames.removeValue(forKey: next)
        next += 1
        pcm.frameLength = 320
        for i in 0..<320 { data[i] = min(1, max(-1, values?[i] ?? 0)) }
        onBuffer?(pcm)
        if let file {
            do { try file.write(from: pcm); recordingFrames += 320 }
            catch { self.file = nil; onWriteError?() }
        }
        ticks += 1
        if ticks.isMultiple(of: 5) {
            onMeter?(systemPeak, micPeak, Double(recordingFrames) / 16_000)
            systemPeak = 0
            micPeak = 0
        }
    }
}
