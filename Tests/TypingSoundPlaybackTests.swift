// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import CoreAudio
import Foundation

enum TypingSoundPlaybackTests {
    static func run(_ suite: TestSuite) {
        var defaultLookups = 0
        let defaultDevice = { () -> AudioObjectID? in
            defaultLookups += 1
            return 21
        }
        let explicitDevice: (String) -> AudioObjectID? = { $0 == "dac" ? 31 : nil }
        suite.expect(TypingSoundOutputRoute.resolve("dac", defaultDevice: defaultDevice,
                                                    explicitDevice: explicitDevice) == .explicit(31),
                     "explicit routes resolve the selected UID")
        suite.expect(TypingSoundOutputRoute.resolve("missing", defaultDevice: defaultDevice,
                                                    explicitDevice: explicitDevice) == nil && defaultLookups == 0,
                     "a missing explicit route does not even ask for system output")
        suite.expect(TypingSoundOutputRoute.resolve(nil, defaultDevice: defaultDevice,
                                                    explicitDevice: explicitDevice) == .system(21) && defaultLookups == 1,
                     "system-following route does not pin a UID")

        let press = URL(fileURLWithPath: "/synthetic-press.wav")
        let release = URL(fileURLWithPath: "/synthetic-release.wav")
        let sample = AVAudioPCMBuffer(pcmFormat: TypingSoundPCM.format, frameCapacity: 2)!
        sample.frameLength = 2
        var graphs: [RecordingGraph] = []
        var now: TimeInterval = 0
        var explicitID: AudioObjectID? = 31
        var defaultID: AudioObjectID? = 21
        var decoded: [[URL]] = []
        let playback = TypingSoundPlayback(resolveRoute: { uid in
            uid == nil ? defaultID.map(TypingSoundOutputRoute.system)
                       : explicitID.map(TypingSoundOutputRoute.explicit)
        }, makeGraph: { route, onChange in
            let graph = RecordingGraph(route, onChange: onChange)
            graphs.append(graph)
            return graph
        }, loadSamples: { urls in
            decoded.append(urls)
            return Dictionary(uniqueKeysWithValues: urls.map { ($0, sample) })
        }, uptime: { now }, observeHardware: false)

        playback.play(url: press, volume: 1)
        suite.expect(graphs.isEmpty, "disabled playback does not allocate an output graph")
        playback.configure(deviceUID: "dac", sampleURLs: [release, press, release])
        playback.configure(deviceUID: "dac", sampleURLs: [press, release])
        suite.expect(decoded == [[press, release]] && graphs.isEmpty,
                     "configure preloads each clip once and does not open output")
        playback.play(url: press, volume: .nan)
        playback.play(url: press, volume: 0)
        playback.play(url: URL(fileURLWithPath: "/not-loaded.wav"), volume: 1)
        suite.expect(graphs.isEmpty, "muted, invalid and unprepared samples do not wake audio")

        playback.play(url: press, volume: 1.25)
        guard let first = graphs.last else { suite.expect(false, "first graph was not created"); return }
        suite.expect(first.route == .explicit(31) && first.volumes == [1], "first sample plays once, clamped")
        now = 9.999
        playback.checkIdle()
        suite.expect(first.pauses == 0, "ten seconds is a strict idle boundary")
        now = 10
        playback.checkIdle()
        playback.checkIdle()
        suite.expect(first.pauses == 1 && first.volumes == [1], "idle suspends once with no replay")
        playback.play(url: release, volume: 0.42)
        suite.expect(first.volumes == [1, 0.42] && graphs.count == 1, "first post-idle sample plays once")
        now = 15
        playback.play(url: press, volume: 0.25)
        now = 20
        playback.checkIdle()
        suite.expect(first.pauses == 1, "recent sound postpones suspension")
        now = 25
        playback.checkIdle()
        suite.expect(first.pauses == 2, "reused graph suspends after another ten seconds")

        explicitID = nil
        playback.play(url: press, volume: 1)
        suite.expect(first.stops == 1 && graphs.count == 1 && !playback.isOutputAvailable,
                     "disconnect stops output, without a fallback graph")
        explicitID = 33
        playback.play(url: press, volume: 0.7)
        guard let second = graphs.last else { suite.expect(false, "reconnected graph missing"); return }
        first.onChange()
        suite.expect(second.route == .explicit(33) && second.volumes == [0.7] && second.stops == 0,
                     "reconnected UID resolves again and stale callback cannot stop its successor")
        second.onChange()
        suite.expect(second.stops == 1, "active configuration change invalidates the graph")

        playback.configure(deviceUID: nil, sampleURLs: [press, release])
        playback.play(url: press, volume: 1)
        suite.expect(graphs.last?.route == .system(21) && decoded.count == 1,
                     "returning to system output creates an unpinned graph, reusing PCM")
        defaultID = 22
        playback.play(url: release, volume: 0.6)
        guard let system = graphs.last else { suite.expect(false, "changed system output missing"); return }
        suite.expect(system.route == .system(22) && system.volumes == [0.6],
                     "new default output receives the current sample once")
        system.allowsPlay = false
        playback.play(url: press, volume: 1)
        suite.expect(system.stops == 1 && system.volumes == [0.6], "route/start failure discards that graph")
        playback.play(url: press, volume: 1)
        playback.silence()
        suite.expect(graphs.last?.stops == 1 && decoded.count == 1, "temporary mute flushes, retaining PCM")
        playback.play(url: press, volume: 1)
        let old = graphs.last
        playback.stop()
        let count = graphs.count
        old?.onChange()
        now = 100
        playback.checkIdle()
        playback.play(url: release, volume: 1)
        suite.expect(old?.stops == 1 && graphs.count == count && !playback.isOutputAvailable,
                     "stop prevents stale route callbacks and deadlines from resuming sound")
        playback.configure(deviceUID: nil, sampleURLs: [press, release])
        suite.expect(decoded.count == 2, "a new enabled lifetime reloads the PCM cache")
        verifyPCM(suite)
    }

    private static func verifyPCM(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            let stereo = root.appendingPathComponent("stereo.wav")
            try makeWAV(stereo, rate: 44_100, channels: 2, frames: 55_125)
            let converted = TypingSoundPCM.decode(stereo)
            suite.expect(converted?.format == TypingSoundPCM.format && converted?.frameLength == 60_000,
                         "stereo 44.1 kHz WAV becomes full-length 48 kHz mono PCM")
            if let data = converted?.floatChannelData?[0], let length = converted?.frameLength, length >= 59_000 {
                suite.expect(data[2_000] > 0.15 && data[55_000] < -0.15,
                             "converter preserves ordered samples across input chunks")
            } else {
                suite.expect(false, "converted PCM was unavailable")
            }
            suite.expect(TypingSoundPCM.decode(stereo, limit: 59_999) == nil, "enforce remaining PCM frame budget")
            let mono = root.appendingPathComponent("mono.wav")
            try makeWAV(mono, rate: 48_000, channels: 1, frames: 4_800)
            suite.expect(TypingSoundPCM.decode(mono)?.frameLength == 4_800, "canonical PCM retains every frame")
            let invalid = root.appendingPathComponent("invalid.wav")
            try Data("not a WAV".utf8).write(to: invalid)
            suite.expect(Set(TypingSoundPCM.load([invalid, mono]).keys) == [mono],
                         "preload rejects corrupt clips without losing valid clips")
        } catch {
            suite.expect(false, "synthetic WAV fixture failed: \(error)")
        }
    }

    private static func makeWAV(_ url: URL, rate: Double, channels: AVAudioChannelCount,
                                frames: AVAudioFrameCount) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate,
            AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(channels) {
            for index in 0..<Int(frames) {
                buffer.floatChannelData![channel][index] = index < Int(frames) / 2 ? 0.3 : -0.3
            }
        }
        try file.write(from: buffer)
    }

    private final class RecordingGraph: TypingSoundOutputGraph {
        let route: TypingSoundOutputRoute
        let onChange: () -> Void
        var volumes: [Float] = []
        var pauses = 0
        var stops = 0
        var allowsPlay = true

        init(_ route: TypingSoundOutputRoute, onChange: @escaping () -> Void) {
            self.route = route
            self.onChange = onChange
        }

        func play(_ sample: AVAudioPCMBuffer, volume: Float) -> Bool {
            guard allowsPlay else { return false }
            volumes.append(volume)
            return true
        }

        func pause() { pauses += 1 }
        func stop() { stops += 1 }
    }
}
