// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Main-thread coordinator. Only the blocking ServiceManagement read runs on the worker.
final class ChargeLimitAccess {
    enum State: Equatable, Sendable {
        case notRegistered, requiresApproval, enabled, unavailable
    }

    enum Reason: Equatable {
        case refresh, sync, authorize, registered, registrationFailed
    }

    private let queue = DispatchQueue(label: "com.tina.charge-limit.access", qos: .utility)
    private let read: @Sendable () -> State
    private var pending: Reason?
    private var generation = 0

    init(read: @escaping @Sendable () -> State) {
        self.read = read
    }

    func cancel() {
        generation += 1
        pending = nil
    }

    func check(_ reason: Reason, completion: @escaping (State, Reason) -> Void) {
        // A settings appearance and a preference change can share a read.
        // Never let a timer replace a registration result or a user action.
        if let pending {
            if reason == .authorize || (reason == .sync && pending == .refresh) {
                self.pending = reason
            }
            return
        }
        pending = reason
        let ticket = generation
        queue.async { [read, weak self] in
            let state = read()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket, let reason = self.pending else { return }
                self.pending = nil
                completion(state, reason)
            }
        }
    }

    func keepAlive(state: State, connected: Bool, hasError: Bool,
                   apply: () -> Void, refresh: () -> Void) {
        guard pending == nil else { return }
        if state == .enabled && connected && !hasError {
            apply()
        } else {
            refresh()
        }
    }
}
