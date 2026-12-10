// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import ApplicationServices
import Carbon.HIToolbox
import Foundation

/// SwiftUI, disk access and audio startup never wait on this observation
/// callback (or vice versa). The only data to leave its thread is a bounded
/// batch of sample selectors. A stalled UI drops audio, never input.
final class TypingSoundEventTap {
    enum State { case started, unavailable, retired }

    private let modifiers: Bool
    private let mouse: Bool
    private let deliver: (TypingSoundEventTap, [TypingSoundInput.Sample]) -> Void
    private let ready: (TypingSoundEventTap, State) -> Void
    private let lock = NSLock()
    private var stopped = false
    private var port: CFMachPort?
    private var runLoop: CFRunLoop?
    private var input = TypingSoundInput()
    private var pending: [TypingSoundInput.Sample] = []
    private var drainScheduled = false

    init(modifiers: Bool, mouse: Bool,
         deliver: @escaping (TypingSoundEventTap, [TypingSoundInput.Sample]) -> Void,
         ready: @escaping (TypingSoundEventTap, State) -> Void) {
        self.modifiers = modifiers
        self.mouse = mouse
        self.deliver = deliver
        self.ready = ready
    }

    func start() {
        let thread = Thread { self.run() }
        thread.name = "Tina Typing Sounds"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        let (port, runLoop) = lock.withLock { () -> (CFMachPort?, CFRunLoop?) in
            stopped = true
            input.reset()
            pending.removeAll()
            return (self.port, self.runLoop)
        }
        // Invalidation may synchronize with an in-flight callback. Never
        // hold the callback's lock while handing the port back.
        if let port { CFMachPortInvalidate(port) }
        guard let loop = runLoop else { return }
        // A run can be about to enter CFRunLoopRun rather than in it yet.
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { CFRunLoopStop(loop) }
        CFRunLoopWakeUp(loop)
    }

    private func run() {
        let loop = CFRunLoopGetCurrent()
        let keyboard: [CGEventType] = modifiers ? [.keyDown, .keyUp, .flagsChanged] : [.keyDown, .keyUp]
        let clicks: [CGEventType] = mouse ? [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp] : []
        let mask = (keyboard + clicks).reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        // Use the existing AX client path rather than a .listenOnly tap,
        // which macOS gates separately. The callback structurally has no
        // ability to replace or suppress the event passed through below.
        let resources = lock.withLock { () -> (CFMachPort, CFRunLoopSource)? in
            guard !stopped, permitted,
                  let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                               options: .defaultTap, eventsOfInterest: mask,
                                               callback: { _, type, event, context in
                TypingSoundInput.observing(event) { unchanged in
                    if let context {
                        Unmanaged<TypingSoundEventTap>.fromOpaque(context).takeUnretainedValue()
                            .observe(type, event: unchanged)
                    }
                }
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
            guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
                CFMachPortInvalidate(port)
                return nil
            }
            self.port = port
            runLoop = loop
            CFRunLoopAddSource(loop, source, .commonModes)
            return (port, source)
        }
        DispatchQueue.main.async { self.ready(self, resources == nil ? .unavailable : .started) }
        guard let (port, source) = resources else {
            if permitted { AppLog.eventTapInstallFailed("typing-sounds") }
            return
        }
        CFRunLoopRun()
        CFRunLoopRemoveSource(loop, source, .commonModes)
        CFMachPortInvalidate(port)
        let endedUnexpectedly = lock.withLock {
            self.port = nil
            runLoop = nil
            return !stopped
        }
        if endedUnexpectedly { DispatchQueue.main.async { self.ready(self, .unavailable) } }
    }

    private var permitted: Bool {
        SessionActivity.shared.isActive && !IsSecureEventInputEnabled() && AXIsProcessTrusted()
    }

    private func observe(_ type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let shouldRetire = lock.withLock {
                input.reset()
                pending.removeAll()
                guard !stopped, let port else { return false }
                // Re-arms happen on this tap's own thread, never after stop.
                guard permitted else { return true }
                CGEvent.tapEnable(tap: port, enable: true)
                return false
            }
            if shouldRetire {
                stop()
                DispatchQueue.main.async { self.ready(self, .retired) }
            }
            return
        }
        // The per-event secure-input read also protects mouse clicks and closes
        // the gap before the notification-driven teardown reaches the main loop.
        guard !IsSecureEventInputEnabled(), SessionActivity.shared.isActive else {
            lock.withLock {
                input.reset()
                pending.removeAll()
            }
            return
        }
        guard !OwnKeyEvent.isPosted(event) else { return }
        let isKeyboard = type == .keyDown || type == .keyUp || type == .flagsChanged
        lock.withLock {
            guard !stopped,
                  let sample = input.sample(type: type,
                                            keyCode: isKeyboard ? Int(event.getIntegerValueField(.keyboardEventKeycode)) : 0,
                                            flags: isKeyboard ? event.flags : [],
                                            repeated: type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                                            modifiers: modifiers, mouse: mouse)
            else { return }
            guard pending.count < 24 else { return }
            pending.append(sample)
            if !drainScheduled {
                drainScheduled = true
                DispatchQueue.main.async { self.drain() }
            }
        }
    }

    private func drain() {
        let batch = lock.withLock {
            let batch = pending
            pending.removeAll(keepingCapacity: true)
            drainScheduled = false
            return batch
        }
        if !batch.isEmpty { deliver(self, batch) }
    }
}
