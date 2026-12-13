// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

/// A picker may finish before Vision, or deliver several pins before a failure.
/// Only settle once both the import and every submitted output have finished.
final class ScreenshotWorkspaceBatch {
    private var completion: ((String) -> Void)?
    private var pending = 0
    private var waiter: CheckedContinuation<Void, Never>?

    private(set) var stopped = false

    @MainActor
    func waitForOutput() async {
        if pending > 0 { await withCheckedContinuation { waiter = $0 } }
    }

    private var closed = false
    private var result: String?

    init(_ completion: ((String) -> Void)?) { self.completion = completion }

    func submit() -> (String) -> Void {
        pending += 1
        var delivered = false
        return { status in
            guard !delivered else { return }
            delivered = true
            self.pending -= 1
            if status == "cancelled" || status == "denied" { self.stopped = true }
            self.record(status)
            if self.pending == 0 {
                self.waiter?.resume()
                self.waiter = nil
            }
        }
    }

    func record(_ status: String) {
        if result == nil || result == "success" || status == "denied" ||
            (status == "failed" && result == "cancelled") { result = status }
        if closed && pending == 0 { finish() }
    }

    func close() {
        closed = true
        if pending == 0 { finish() }
    }

    func cancel() {
        stopped = true
        result = "cancelled"
        waiter?.resume()
        waiter = nil
        finish()
    }

    private func finish() {
        let callback = completion
        completion = nil
        callback?(result ?? "cancelled")
    }
}
