// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CryptoKit
import Foundation

enum CaptionWhisper {
    static let model = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Tina/CaptionModels/ggml-base.bin")
    static let bytes: Int64 = 147_951_465
    static let digest = "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe"
    static let executable = URL(fileURLWithPath: "/opt/homebrew/bin/whisper-cli")

    static func verify(_ file: URL) throws {
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false, values.fileSize == Int(bytes)
        else { throw CocoaError(.fileReadCorruptFile) }
        let hash = SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe))
        guard hash.map({ String(format: "%02x", $0) }).joined() == digest else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    /// Input is in-memory mono WAV. No audio file or transcript is written by whisper-cli.
    static func run(_ samples: [Float], language: String, mixed: Bool = false, file: URL = model) throws -> String {
        let process = Process()
        process.executableURL = executable
        var args = ["-m", file.path, "-l", language, "-nt", "-np", "-otxt", "-of", "-", "-t", "4"]
        // Process arguments are visible to other processes. Only use a fixed bilingual hint.
        if mixed { args += ["--prompt", "中英文混合 English and Chinese."] }
        process.arguments = args + ["-"]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let pcm = samples.map { Int16(max(-1, min(1, $0.isFinite ? $0 : 0)) * 32767) }
        let size = UInt32(pcm.count * 2)
        // RIFF / WAVE / fmt (mono PCM, 16 kHz, signed 16 bit) / data.
        let header: [UInt32] = [0x46464952, 36 + size, 0x45564157, 0x20746d66, 16,
                                0x00010001, 16000, 32000, 0x00100002, 0x61746164, size]
        var data = header.withUnsafeBytes { Data($0) }
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }
        try process.run()
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: deadline)
        defer { deadline.cancel() }
        let writer = input.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        do {
            try writer.write(contentsOf: data)
            try writer.close()
        } catch {
            try? writer.close()
            if process.isRunning { process.terminate() }
            throw error
        }
        let result = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
        return String(decoding: result, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum CaptionPhrases {
    static func rank(_ primary: String, phrases: [String], decode: () throws -> String,
                     onFailure: () -> Void) -> String {
        guard !primary.isEmpty, !phrases.isEmpty else { return primary }
        do {
            return prefer(primary, over: try decode(), phrases: phrases)
        } catch {
            onFailure()
            return primary
        }
    }

    /// Rank two complete local decodes. Never substitute words or send the user's
    /// vocabulary through argv. Reject unrelated guesses and changed numbers.
    static func prefer(_ primary: String, over alternative: String, phrases: [String]) -> String {
        guard !primary.isEmpty, !alternative.isEmpty, !phrases.isEmpty,
              primary.filter(\.isNumber) == alternative.filter(\.isNumber) else { return primary }
        let left = primary.lowercased().filter { $0.isLetter || $0.isNumber }
        let right = alternative.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !left.isEmpty, !right.isEmpty, max(left.count, right.count) <= 512 else { return primary }
        let edits = left.difference(from: right).count
        guard edits <= max(left.count, right.count) / 2 else { return primary }
        let terms = phrases.filter { $0.count >= 2 }.map { $0.lowercased() }
        let first = Set(terms.filter { primary.lowercased().contains($0) })
        let second = Set(terms.filter { alternative.lowercased().contains($0) })
        return second.isStrictSuperset(of: first) ? alternative : primary
    }

    static func key(_ language: String) -> String { "captionsPhrases." + language }
    static func enabled(_ language: String) -> String { key(language) + ".enabled" }

    static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.components(separatedBy: .newlines).compactMap {
            let phrase = $0.trimmingCharacters(in: .whitespaces)
            guard !phrase.isEmpty, seen.insert(phrase.lowercased()).inserted else { return nil }
            return phrase
        }
    }

    static func valid(_ phrases: [String]) -> Bool {
        phrases.count <= 50 && phrases.allSatisfy { $0.count <= 60 && !$0.contains("\0") }
    }

    static func active(_ language: String) -> [String] {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: enabled(language)) else { return [] }
        let phrases = parse(defaults.string(forKey: key(language)) ?? "")
        let muted = defaults.stringArray(forKey: key(language) + ".muted") ?? []
        return valid(phrases) ? phrases.filter { !muted.contains($0) } : []
    }
}
