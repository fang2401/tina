// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Owns one scalar-only subscription to the app's existing Now Playing
/// adapter. There is no Notch preference, surface, automation, capture, or
/// metadata delivered to this feature. Unknown state fails quiet.
final class TypingSoundMedia {
    private struct Reply: Decodable { let playing: Bool? }
    private var process: Process?
    private var output: Pipe?
    private var input: Pipe?
    private var generation = UUID()
    private var subscribed = false
    private var retry: DispatchWorkItem?
    private var attempts = 0
    var onChange: ((Bool?) -> Void)?

    func setEnabled(_ enabled: Bool) {
        guard subscribed != enabled else { return }
        subscribed = enabled
        if enabled {
            attempts = 0
            launch()
        } else {
            close()
        }
    }

    private func launch() {
        guard subscribed,
              let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl"),
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("libTinaNowPlaying.dylib")
        else { return }
        let process = Process()
        let output = Pipe()
        let input = Pipe()
        generation = UUID()
        let expected = generation
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path, "watch_playback"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let reader = TypingSoundMediaPipe { [weak self] line in
            let playing = (try? JSONDecoder().decode(Reply.self, from: line))?.playing
            DispatchQueue.main.async {
                guard let self, self.generation == expected else { return }
                self.onChange?(playing)
            }
        }
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            else { reader.append(data) }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.generation == expected else { return }
                self.close()
                self.onChange?(nil)
                guard self.subscribed, self.attempts < 2 else { return }
                self.attempts += 1
                let work = DispatchWorkItem { [weak self] in self?.launch() }
                self.retry = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(self.attempts), execute: work)
            }
        }
        do {
            try process.run()
            self.process = process
            self.output = output
            self.input = input
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            onChange?(nil)
        }
    }

    private func close() {
        generation = UUID()
        retry?.cancel()
        retry = nil
        output?.fileHandleForReading.readabilityHandler = nil
        try? input?.fileHandleForWriting.close()
        if let process, process.isRunning { process.terminate() }
        process = nil
        output = nil
        input = nil
    }
}

private final class TypingSoundMediaPipe {
    private var bytes = Data()
    private let lock = NSLock()
    private let receive: (Data) -> Void

    init(receive: @escaping (Data) -> Void) { self.receive = receive }

    func append(_ data: Data) {
        lock.withLock {
            // Scalar JSON messages remain tiny. Fail quiet on malformed or
            // unexpectedly large adapter output; never retain arbitrary data.
            guard data.count <= 4096, bytes.count + data.count <= 4096 else {
                bytes.removeAll()
                receive(Data())
                return
            }
            bytes.append(data)
            while let newline = bytes.firstIndex(of: 0x0A) {
                receive(Data(bytes[..<newline]))
                bytes.removeSubrange(...newline)
            }
        }
    }
}
