// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

enum CaptionRecognizerLifecycleTests {
    enum SFSpeechRecognizer {
        enum Authorization { case authorized, denied }
        static func authorizationStatus() -> Authorization { .authorized }
    }
    class Fixture: @unchecked Sendable {
        let recognizer: NSObject? = NSObject()
        func flushOffline() { onFlush?() }
        enum Failure { case denied, failed(String) }
        let queue = DispatchQueue(label: "test.captions.retry")
        var stopped = false
        var request: NSObject? = NSObject()
        var rotationTimer: DispatchSourceTimer?
        var consecutiveRestarts = 0
        var currentPartial = "speculative"
        var onPartial: ((String) -> Void)?
        var onFailure: ((Failure) -> Void)?
        var flushed = 0
        var starts = 0
        var ends = 0
        var onFlush: (() -> Void)?
        func flushPartial() {
            if !currentPartial.isEmpty {
                flushed += 1
                currentPartial = ""
                DispatchQueue.main.async { self.onFlush?() }
            }
        }
        func endCurrentRequest() { ends += 1; request = nil }
        func beginRequest() { starts += 1; request = NSObject() }
    }

    static func run(_ suite: TestSuite) {
        let stale = Recognizer()
        stale.queue.sync {
            stale.scheduleRestart(generation: ObjectIdentifier(stale.request!))
            stale.request = NSObject() // timer rotation wins the race
        }
        let duplicate = Recognizer()
        duplicate.queue.sync {
            let generation = ObjectIdentifier(duplicate.request!)
            duplicate.scheduleRestart(generation: generation)
            duplicate.scheduleRestart(generation: generation)
        }
        let stopped = Recognizer()
        stopped.queue.sync {
            stopped.scheduleRestart(generation: ObjectIdentifier(stopped.request!))
            stopped.stopped = true
        }
        let failed = Recognizer()
        var cleared = false
        failed.onPartial = { cleared = $0.isEmpty }
        failed.queue.sync {
            failed.handle(error: NSError(domain: "kAFAssistantErrorDomain", code: 203),
                          generation: ObjectIdentifier(failed.request!))
        }
        let draining = Recognizer()
        var events: [String] = []
        draining.onFlush = { events.append("partial") }
        draining.queue.async {
            DispatchQueue.main.async { events.append("final") }
        }
        draining.stop { events.append("complete") }
        let cancelled = Recognizer()
        cancelled.stop()
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
        suite.expect(events == ["final", "partial", "complete"],
                     "recognizer completes Stop after delivering queued finals and the partial on main")
        suite.expect(cancelled.queue.sync { cancelled.stopped && cancelled.ends == 1 && cancelled.flushed == 0 },
                     "recognizer cancellation does not flush speculative speech")
        suite.expect(stale.queue.sync { stale.starts == 0 && stale.ends == 0 },
                     "a delayed retry cannot replace an already rotated request")
        suite.expect(duplicate.queue.sync { duplicate.starts == 1 && duplicate.ends == 1 },
                     "duplicate errors schedule only one replacement for their request")
        suite.expect(stopped.queue.sync { stopped.starts == 0 && stopped.ends == 0 },
                     "stop invalidates a delayed retry")
        suite.expect(failed.queue.sync { failed.flushed == 0 && failed.currentPartial.isEmpty }
                        && cleared,
                     "a failed request clears speculative text instead of finalizing it")
        suite.expect(failed.queue.sync { failed.starts == 1 },
                     "the current failed request can still restart normally")
    }
}
