// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import CoreAudio
import Foundation

struct TypingSoundOutputDevice: Equatable {
    let uid: String
    let name: String
}

enum TypingSoundOutputRoute: Equatable {
    case system(AudioObjectID)
    case explicit(AudioObjectID)

    var device: AudioObjectID {
        switch self {
        case .system(let device), .explicit(let device): return device
        }
    }

    static func resolve(_ uid: String?, defaultDevice: () -> AudioObjectID?,
                        explicitDevice: (String) -> AudioObjectID?) -> Self? {
        if let uid { return explicitDevice(uid).map(Self.explicit) }
        return defaultDevice().map(Self.system)
    }
}

protocol TypingSoundOutputGraph: AnyObject {
    func play(_ sample: AVAudioPCMBuffer, volume: Float) -> Bool
    func pause()
    func stop()
}

/// Audio-only, confined to the main run loop. The input callback must not call
/// this directly; neither audio decoding nor HAL calls belong in the event tap.
final class TypingSoundPlayback {
    static let outputDevicesDidChange = Notification.Name("TinaTypingSoundOutputDevicesDidChange")
    static let idleInterval: TimeInterval = 10
    typealias GraphFactory = (TypingSoundOutputRoute, @escaping () -> Void) -> TypingSoundOutputGraph?

    private let resolveRoute: (String?) -> TypingSoundOutputRoute?
    private let makeGraph: GraphFactory
    private let loadSamples: ([URL]) -> [URL: AVAudioPCMBuffer]
    private let uptime: () -> TimeInterval
    private let observeHardware: Bool

    private var configured = false
    private var deviceUID: String?
    private var sampleURLs: [URL] = []
    private var samples: [URL: AVAudioPCMBuffer] = [:]
    private var graph: TypingSoundOutputGraph?
    private var graphRoute: TypingSoundOutputRoute?
    private var graphGeneration: UInt = 0
    private var hardwareGeneration: UInt = 0
    private var lastPlayed: TimeInterval?
    private var idleTimer: DispatchSourceTimer?
    private var deviceObserver: TypingSoundDeviceObserver?

    init(resolveRoute: @escaping (String?) -> TypingSoundOutputRoute? = TypingSoundHAL.route,
         makeGraph: @escaping GraphFactory = { TypingSoundEngine(route: $0, onChange: $1) },
         loadSamples: @escaping ([URL]) -> [URL: AVAudioPCMBuffer] = TypingSoundPCM.load,
         uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         observeHardware: Bool = true) {
        self.resolveRoute = resolveRoute
        self.makeGraph = makeGraph
        self.loadSamples = loadSamples
        self.uptime = uptime
        self.observeHardware = observeHardware
    }

    deinit {
        idleTimer?.cancel()
        graph?.stop()
    }

    static func outputDevices() -> [TypingSoundOutputDevice] { TypingSoundHAL.outputDevices() }

    var isOutputAvailable: Bool { configured && resolveRoute(deviceUID) != nil }

    func configure(deviceUID: String?, sampleURLs: [URL]) {
        let urls = Set(sampleURLs).sorted { $0.path < $1.path }
        let changedAssets = !configured || urls != self.sampleURLs
        if changedAssets || deviceUID != self.deviceUID { silence() }
        if changedAssets {
            self.sampleURLs = urls
            samples = loadSamples(urls)
        }
        self.deviceUID = deviceUID
        configured = true
        if observeHardware, deviceObserver == nil {
            let generation = hardwareGeneration
            deviceObserver = TypingSoundDeviceObserver { [weak self] in
                guard let self, self.hardwareGeneration == generation else { return }
                if let current = self.graphRoute, self.resolveRoute(self.deviceUID) != current { self.silence() }
                NotificationCenter.default.post(name: Self.outputDevicesDidChange, object: self)
            }
        }
    }

    func play(url: URL, volume: Float) {
        guard configured, let sample = samples[url], volume.isFinite, volume > 0 else { return }
        // Check the current output before every accepted sample: a device may
        // already be gone even though the change callback is still queued.
        guard let route = resolveRoute(deviceUID) else {
            silence()
            return
        }
        if graphRoute != route { silence() }

        if graph == nil {
            let generation = graphGeneration
            graph = makeGraph(route) { [weak self] in
                guard let self, self.graphGeneration == generation else { return }
                self.silence()
            }
            if graph != nil { graphRoute = route }
        }

        // The same call that wakes the engine presents the first sample once.
        guard graph?.play(sample, volume: min(volume, 1)) == true else {
            silence()
            return
        }
        lastPlayed = uptime()
        scheduleIdle(after: Self.idleInterval)
    }

    /// Temporary gates (secure input, excluded app, media) flush output but
    /// keep the bounded PCM cache available for the next eligible event.
    func silence() {
        graphGeneration &+= 1
        lastPlayed = nil
        idleTimer?.schedule(deadline: .distantFuture)
        graph?.stop()
        graph = nil
        graphRoute = nil
    }

    func stop() {
        configured = false
        hardwareGeneration &+= 1
        deviceObserver = nil
        silence()
        idleTimer?.cancel()
        idleTimer = nil
        deviceUID = nil
        sampleURLs = []
        samples = [:]
    }

    /// Used by the real timer; public within this module so tests can inject a
    /// monotonic clock and exercise the actual boundary without sleeping.
    func checkIdle() {
        guard let lastPlayed else { return }
        let remaining = Self.idleInterval - (uptime() - lastPlayed)
        if remaining > 0 {
            scheduleIdle(after: remaining)
        } else {
            self.lastPlayed = nil
            graph?.pause()
        }
    }

    private func scheduleIdle(after interval: TimeInterval) {
        if idleTimer == nil {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.setEventHandler { [weak self] in self?.checkIdle() }
            timer.activate()
            idleTimer = timer
        }
        idleTimer?.schedule(deadline: .now() + interval)
    }
}

/// Canonical PCM lets every voice play any clip without rebuilding graph
/// formats. Import validation may reject assets earlier; these caps also apply
/// to already-installed assets before anything reaches the audio graph.
enum TypingSoundPCM {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    static let maximumSamples = 512
    // Two selected packs plus the built-in fallback, bounded even when the
    // store contents are changed independently of import validation.
    static let maximumFrames = 6_000_000 // 24 MB of decoded mono float PCM

    static func load(_ urls: [URL]) -> [URL: AVAudioPCMBuffer] {
        var loaded: [URL: AVAudioPCMBuffer] = [:]
        var remaining = maximumFrames
        for url in urls.prefix(maximumSamples) where remaining > 0 {
            guard let buffer = decode(url, limit: remaining) else { continue }
            loaded[url] = buffer
            remaining -= Int(buffer.frameCapacity)
        }
        return loaded
    }

    static func decode(_ url: URL, limit: Int = maximumFrames) -> AVAudioPCMBuffer? {
        guard url.isFileURL, limit > 0,
              let input = try? TypingSoundPack.decodeSample(at: url)
        else { return nil }
        let inputFormat = input.format
        let capacity = Int(ceil(Double(input.frameLength) * format.sampleRate / inputFormat.sampleRate))
        guard capacity <= limit else { return nil }

        let converted: AVAudioPCMBuffer
        if inputFormat == format {
            converted = input
        } else {
            guard let converter = AVAudioConverter(from: inputFormat, to: format),
                  let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity)),
                  let inputChannels = input.floatChannelData,
                  let chunk = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: input.frameLength),
                  let chunkChannels = chunk.floatChannelData
            else { return nil }
            converter.downmix = true
            converter.primeMethod = .none
            var provided = 0
            let length = Int(input.frameLength)
            let result = converter.convert(to: output, error: nil) { requested, status in
                let count = min(Int(requested), length - provided)
                guard count > 0 else {
                    status.pointee = .endOfStream
                    return nil
                }
                // PCM has one frame per packet. Respect the converter's
                // requested amount rather than replaying or dropping frames.
                chunk.frameLength = AVAudioFrameCount(count)
                for channel in 0..<Int(inputFormat.channelCount) {
                    chunkChannels[channel].update(from: inputChannels[channel] + provided, count: count)
                }
                provided += count
                status.pointee = .haveData
                return chunk
            }
            guard result != .error, output.frameLength > 0 else { return nil }
            converted = output
        }
        guard let channel = converted.floatChannelData?[0] else { return nil }
        for frame in 0..<Int(converted.frameLength) {
            guard channel[frame].isFinite else { return nil }
            channel[frame] = min(1, max(-1, channel[frame]))
        }
        return converted
    }
}

private final class TypingSoundEngine: TypingSoundOutputGraph {
    private static let voiceCount = 8
    private let engine = AVAudioEngine()
    private let route: TypingSoundOutputRoute
    private let voices = (0..<voiceCount).map { _ in AVAudioPlayerNode() }
    private var nextVoice = 0
    private var observer: NSObjectProtocol?

    init?(route: TypingSoundOutputRoute, onChange: @escaping () -> Void) {
        self.route = route
        let output = engine.outputNode
        if case .explicit(let device) = route {
            do { try output.auAudioUnit.setDeviceID(device) } catch { return nil }
        }
        // Fail closed even if a driver reports success but actually binds a
        // different output. Access the mixer only with a valid I/O format.
        let format = output.outputFormat(forBus: 0)
        guard output.auAudioUnit.deviceID == route.device, format.channelCount > 0,
              format.sampleRate.isFinite, format.sampleRate > 0 else { return nil }
        let mixer = engine.mainMixerNode
        // Independent short clicks can overlap. Cap the total of all voices.
        mixer.outputVolume = 1 / Float(Self.voiceCount)
        for voice in voices {
            engine.attach(voice)
            engine.connect(voice, to: mixer, format: TypingSoundPCM.format)
        }
        engine.prepare()
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { _ in
            // Apple posts on an internal audio queue: teardown there can deadlock.
            DispatchQueue.main.async { onChange() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func play(_ sample: AVAudioPCMBuffer, volume: Float) -> Bool {
        let output = engine.outputNode.auAudioUnit
        guard output.deviceID == route.device else { return false }
        if !engine.isRunning {
            do { try engine.start() } catch { return false }
        }
        guard output.deviceID == route.device else { return false }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        // Bound outstanding audio to one sample per voice.
        voice.stop()
        voice.volume = volume
        voice.scheduleBuffer(sample)
        voice.play()
        return true
    }

    func pause() {
        engine.pause()
        voices.forEach { $0.stop() }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine.stop()
        voices.forEach { $0.stop() }
    }
}

private enum TypingSoundHAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func route(_ uid: String?) -> TypingSoundOutputRoute? {
        TypingSoundOutputRoute.resolve(uid, defaultDevice: {
            var id = AudioObjectID(kAudioObjectUnknown)
            return read(system, kAudioHardwarePropertyDefaultOutputDevice, &id) && canPlay(id) ? id : nil
        }, explicitDevice: { uid in
            guard !uid.isEmpty else { return nil }
            var key = address(kAudioHardwarePropertyTranslateUIDToDevice)
            var qualifier = uid as CFString
            var id = AudioObjectID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioObjectID>.size)
            let result = withUnsafePointer(to: &qualifier) {
                AudioObjectGetPropertyData(system, &key, UInt32(MemoryLayout<CFString>.size), $0, &size, &id)
            }
            return result == noErr && canPlay(id) && deviceUID(id) == uid ? id : nil
        })
    }

    static func outputDevices() -> [TypingSoundOutputDevice] {
        var key = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr,
              size > 0, size <= 4096 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id -> TypingSoundOutputDevice? in
            guard canPlay(id), let uid = deviceUID(id), !uid.isEmpty else { return nil }
            var hidden: UInt32 = 0
            guard !read(id, kAudioDevicePropertyIsHidden, &hidden) || hidden == 0 else { return nil }
            let name = string(id, kAudioObjectPropertyName) ?? uid
            return TypingSoundOutputDevice(uid: uid, name: name)
        }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.uid < $1.uid : order == .orderedAscending
        }
    }

    private static func canPlay(_ device: AudioObjectID) -> Bool {
        var alive: UInt32 = 0
        var streams = address(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeOutput)
        var size: UInt32 = 0
        return device != kAudioObjectUnknown
            && read(device, kAudioDevicePropertyDeviceIsAlive, &alive) && alive == 1
            && AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr && size > 0
    }

    private static func deviceUID(_ device: AudioObjectID) -> String? {
        string(device, kAudioDevicePropertyDeviceUID)
    }

    private static func string(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var value: Unmanaged<CFString>?
        guard read(device, selector, &value), let value else { return nil }
        return value.takeRetainedValue() as String
    }

    private static func read<T>(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                _ value: inout T) -> Bool {
        var key = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(device, &key, 0, nil, &size, $0) == noErr
        }
    }
}

private final class TypingSoundDeviceObserver {
    private var selectors: [AudioObjectPropertySelector] = []
    private let listener: AudioObjectPropertyListenerBlock

    init(_ onChange: @escaping () -> Void) {
        listener = { _, _ in onChange() }
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = TypingSoundHAL.address(selector)
            if AudioObjectAddPropertyListenerBlock(TypingSoundHAL.system, &address, .main, listener) == noErr {
                selectors.append(selector)
            }
        }
    }

    deinit {
        for selector in selectors {
            var address = TypingSoundHAL.address(selector)
            AudioObjectRemovePropertyListenerBlock(TypingSoundHAL.system, &address, .main, listener)
        }
    }
}
