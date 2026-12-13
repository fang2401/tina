// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Session-only acoustic clustering. Do not keep voice features in the transcript.
/// A robust median over voiced frames limits the influence of consonants and pauses.
final class CaptionSpeakers: @unchecked Sendable {
    private static let lock = NSLock()
    private static var current: (UUID, CaptionSpeakers)?

    static func session(_ id: UUID, label: String) -> CaptionSpeakers {
        lock.withLock {
            if let current, current.0 == id { return current.1 }
            let speakers = CaptionSpeakers(label: label)
            current = (id, speakers)
            return speakers
        }
    }

    static func forget(_ id: UUID) {
        lock.withLock {
            if current?.0 == id { current = nil }
        }
    }

    // Keep generated names stable across recognizer restarts within a session.
    private let label: String
    private init(label: String) { self.label = label }

    private var centers: [[Double]] = []

    /// Input is 16 kHz mono. Very short or unvoiced turns stay unattributed.
    func speaker(_ samples: [Float]) -> String? {
        let frames = stride(from: 0, to: samples.count - 640, by: 640).compactMap {
            Self.voice(Array(samples[$0..<($0 + 640)]))
        }
        guard frames.count >= 5 else { return nil }
        let voice = (0..<3).map { i in frames.map { $0[i] }.sorted()[frames.count / 2] }
        let ranked = centers.indices.map { index in
            (index, zip(centers[index], voice).reduce(0.0) { $0 + abs($1.0 - $1.1) })
        }.sorted { $0.1 < $1.1 }
        if let (index, distance) = ranked.first, distance < 0.36 {
            if ranked.count > 1, ranked[1].1 - distance < 0.05 { return nil }
            centers[index] = zip(centers[index], voice).map { $0 * 0.85 + $1 * 0.15 }
            return "\(label) \(index + 1)"
        }
        guard centers.count < 12 else { return nil }
        centers.append(voice)
        return "\(label) \(centers.count)"
    }

    private static func voice(_ frame: [Float]) -> [Double]? {
        // Normalized autocorrelation in the 75–355 Hz range, downsampled by two.
        let x = stride(from: 0, to: frame.count, by: 2).map { Double(frame[$0] + frame[$0 + 1]) / 2 }
        let energy = x.reduce(0.0) { $0 + $1 * $1 }
        guard energy > 0.001 else { return nil }
        var best = 0.45
        var period = 0
        for lag in 23...106 {
            var cross = 0.0
            var power = 0.0
            for i in lag..<x.count {
                let a = x[i], b = x[i - lag]
                cross += a * b
                power += a * a + b * b
            }
            let value = 2 * cross / power - Double(lag) * 0.001
            if value > best { period = lag; best = value }
        }
        guard period > 0 else { return nil }
        var high = 0.0
        var mid = 0.0
        for i in 3..<x.count {
            high += abs(x[i] - x[i - 1])
            mid += abs(x[i] - x[i - 3])
        }
        let scale = sqrt(energy * Double(x.count))
        return [log2(8000 / Double(period)), high / scale * 0.4, mid / scale * 0.25]
    }
}
