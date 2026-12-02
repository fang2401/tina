// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// Launched only against disposable test folders. A real process exit omits
/// defer/rollback, modelling application termination between atomic operations.
@main
struct CaptionSessionStoreCrashProbe {
    static func main() throws {
        guard (3...4).contains(CommandLine.arguments.count) else { exit(2) }
        if CommandLine.arguments[2] == "limited-history" {
            var limit = rlimit()
            guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { exit(4) }
            limit.rlim_cur = 64
            guard setrlimit(RLIMIT_NOFILE, &limit) == 0 else { exit(5) }
            let store = CaptionSessionStore(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
            let loaded = store.loadAll()
            guard loaded.count == 96, var value = loaded.first else { exit(6) }
            value.segments[0].text = "updated under FD pressure"
            try store.save(value)
            guard store.loadAll().contains(where: { $0.spokenText == "updated under FD pressure" }) else { exit(7) }
            try store.deleteAll()
            guard store.loadAll().isEmpty else { exit(8) }
            exit(0)
        }
        let phase = CommandLine.arguments[2]
        let store = CaptionSessionStore(
            directory: URL(fileURLWithPath: CommandLine.arguments[1]),
            fileIOHook: { event in
                guard event.moment == .after, event.result == 0 else { return }
                if phase == "retire" || phase == "update-retire" {
                    if event.operation == .retire { _exit(77) }
                    return
                }
                let capture = phase == "capture" || phase == "delete" || phase == "clear"
                if capture && event.operation == .capture || !capture && event.operation == .publish { _exit(77) }
            })
        let replacement: CaptionSession
        if CommandLine.arguments.count == 4 {
            let snapshot = URL(fileURLWithPath: CommandLine.arguments[3])
            replacement = try CaptionSessionStore.decoder().decode(
                CaptionSession.self, from: Data(contentsOf: snapshot))
        } else {
            replacement = CaptionSession(
                id: UUID(uuidString: "11223344-1111-4111-8111-111111111111")!,
                startedAt: Date(timeIntervalSince1970: 1_759_999_000),
                endedAt: Date(timeIntervalSince1970: 1_759_999_010), localeIdentifier: "en-US",
                segments: [CaptionSegment(start: 0, end: 1, text: "Complete new checkpoint")])
        }
        if phase == "delete" {
            try store.delete(replacement)
        } else if phase == "clear" || phase == "retire" {
            try store.deleteAll()
        } else {
            try store.save(replacement)
        }
        exit(3)  // The expected interleaving did not execute.
    }
}
