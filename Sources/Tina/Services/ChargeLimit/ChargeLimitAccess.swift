// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Main-thread coordinator. Only the blocking ServiceManagement read runs on the worker.
final class ChargeLimitAccess {
    enum State: Equatable, Sendable {
        case notRegistered, requiresApproval, enabled, unavailable
    }

    enum Reason: Hashable, Sendable {
        case refresh, sync, authorize, registered, registrationFailed
    }

    /// What the service should do with one status result. Pure so every
    /// coalesced request combination is covered without ServiceManagement.
    struct Plan: Equatable {
        var replaceRegistration = false
        var applyLimit = false
        var startTimer = false
        var register = false
        var openLoginItems = false
        var error: ChargeLimitErrorCode?
    }

    private let queue = DispatchQueue(label: "com.tina.charge-limit.access", qos: .utility)
    private let read: @Sendable () -> State
    private var pending: Set<Reason>?
    private var generation = 0

    init(read: @escaping @Sendable () -> State) {
        self.read = read
    }

    func cancel() {
        generation += 1
        pending = nil
    }

    func check(_ reason: Reason, completion: @escaping (State, Set<Reason>) -> Void) {
        // A settings appearance and a preference change can share a read.
        // Keep every coalesced intent: a user action must not drop the
        // version check a sync asked for, and a registration result must not
        // be replaced by a timer.
        if var pending {
            pending.insert(reason)
            self.pending = pending
            return
        }
        pending = [reason]
        let ticket = generation
        queue.async { [read, weak self] in
            let state = read()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket, let reasons = self.pending else { return }
                self.pending = nil
                completion(state, reasons)
            }
        }
    }

    static func plan(for state: State, reasons: Set<Reason>) -> Plan {
        var plan = Plan()
        let wantsAuthorization = reasons.contains(.authorize)
        let wantsSync = reasons.contains(.sync)
        switch state {
        case .enabled:
            plan.replaceRegistration = wantsSync
            plan.applyLimit = true
            plan.startTimer = true
        case .requiresApproval:
            plan.openLoginItems = wantsAuthorization
            plan.startTimer = true
        case .notRegistered:
            if wantsAuthorization || (wantsSync && !reasons.contains(.registered)) {
                plan.register = true
            } else if reasons.contains(.registered) {
                plan.startTimer = true
            }
        case .unavailable:
            break
        }
        if reasons.contains(.registrationFailed) && state != .enabled {
            if !plan.register { plan.error = .controlFailed }
        } else if state == .unavailable {
            plan.error = .unsupportedHardware
        }
        return plan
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
