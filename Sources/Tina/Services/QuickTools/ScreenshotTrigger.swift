// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

final class ScreenshotTrigger: ObservableObject {
    @Published private(set) var failures: Set<UUID> = []
    @Published private(set) var dragFailed = false
    private weak var owner: ScreenshotAutomation?
    private var hotkeys: [QuickToolHotkey] = []
    private var observer: NSObjectProtocol?
    private var timer: Timer?
    private var visit = ScreenshotTriggerVisit()
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var down: CGEvent?
    private var start: CGPoint?
    private var dragDisplay: ScreenshotTriggerRegion?
    private var outline: NSPanel?
    private var cancelled = false

    static var locked: Bool {
        guard let state = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        return state["CGSSessionScreenIsLocked"] as? Bool == true || state["kCGSessionOnConsoleKey"] as? Bool == false
    }

    static var allowed: Bool { permits(workspace: nil) }

    static func permits(workspace: String?) -> Bool {
        !ShortcutCapture.isCapturing && NSApp.modalWindow == nil
            && !ScreenshotService.shared.hasActiveCapture
            && !ScreenshotSelectionController.isSessionOnScreen && !locked
            && (!ScreenshotWhiteboard.shared.isActive || workspace == "finish")
            && !["com.apple.SecurityAgent", "com.apple.UserNotificationCenter", "com.apple.loginwindow",
                 "com.apple.CoreServicesUIAgent"].contains(front ?? "")
    }

    private static var front: String? { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }

    func sync(_ owner: ScreenshotAutomation) {
        // A hot corner can change the shortcut configuration while the
        // pointer is still inside it. Only a fresh visit may fire again.
        let sameOwner = self.owner === owner
        stop(resetVisit: !sameOwner)
        self.owner = owner
        let config = owner.config
        if config.shortcuts && config.presets.contains(where: { $0.valid && !$0.shortcut.isEmpty }) {
            register()
            observer = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.register() }
        }
        if config.corners {
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.tick() }
        }
        if config.drag, config.preset(config.dragPreset) != nil, (1...15).contains(config.dragFlags) {
            installDrag()
        }
    }

    func stop(resetVisit: Bool = true) {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
        timer?.invalidate()
        timer = nil
        if resetVisit { visit = ScreenshotTriggerVisit() }
        hotkeys.forEach { $0.onPress = nil; $0.unregister() }
        hotkeys.removeAll()
        failures = []
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        MainHandledTap.retire(tap, source: tapSource)
        tapSource = nil
        tap = nil
        dragFailed = false
        resetDrag()
        owner = nil
    }

    private func register() {
        hotkeys.forEach { $0.onPress = nil; $0.unregister() }
        hotkeys.removeAll()
        failures = []
        guard let owner, owner.config.shortcuts, !ShortcutCapture.isCapturing else { return }
        for (index, plan) in owner.config.presets.enumerated() where plan.valid && !plan.shortcut.isEmpty {
            guard owner.config.shortcutEnabled(plan, app: Self.front) else { continue }
            // The shared check falls back to the symbolic-hotkeys plist when
            // the private live table is unavailable or empty, and compares the
            // function-key requirement; a private copy here failed closed and
            // rejected every preset on such systems.
            guard let shortcut = GlobalShortcut(storageValue: plan.shortcut), shortcut.isValid,
                  !shortcut.conflictsWithSystemShortcut
            else { failures.insert(plan.id); continue }
            let key = QuickToolHotkey(id: 0x53500000 + UInt32(index))
            key.onPress = { [weak owner] in
                guard let owner, owner.config.preset(plan.id) == plan,
                      owner.config.shortcutEnabled(plan, app: Self.front) else { return }
                owner.run(plan)
            }
            if !key.sync(enabled: true, shortcut: shortcut, storageKey: "screenshotPreset." + plan.id.uuidString) {
                failures.insert(plan.id)
            }
            hotkeys.append(key)
        }
    }

    static let corners = ["tl", "tr", "bl", "br"]
    private func tick() {
        guard let owner else { return }
        let p = NSEvent.mouseLocation
        var target: String?
        for screen in NSScreen.screens where screen.frame.contains(p) {
            let f = screen.frame
            guard min(p.x - f.minX, f.maxX - p.x) <= 2,
                  min(p.y - f.minY, f.maxY - p.y) <= 2 else { continue }
            target = ScreenshotTriggerRegion.key(screen) + (p.y > f.midY ? "t" : "b") + (p.x < f.midX ? "l" : "r")
        }
        let config = owner.config
        let valid = target != nil && start == nil && owner.available
            && GlobalShortcutModifiers(cgFlags: CGEventSource.flagsState(.combinedSessionState)).rawValue == config.cornerFlags
            && !ScreenshotPreset.excluded(config.cornerExcluded, app: Self.front)
        guard visit.enter(target, at: ProcessInfo.processInfo.systemUptime, dwell: config.dwell, allowed: valid),
              let target, let plan = config.preset(owner.local.corners[target]) else { return }
        owner.run(plan)
    }

    private func installDrag() {
        let events: [CGEventType] = [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .keyDown]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard AXIsProcessTrusted(), let port = MainHandledTap.create(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { proxy, type, event, data in
                guard let data, let proxy else { return .passUnretained(event) }
                let trigger = Unmanaged<ScreenshotTrigger>.fromOpaque(data).takeUnretainedValue()
                return trigger.consume(proxy, type, event) ? nil : .passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { dragFailed = true; return }
        tap = port
        tapSource = CFMachPortCreateRunLoopSource(nil, port, 0)
        MainHandledTap.serve(tapSource)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func resetDrag() {
        down = nil
        start = nil
        dragDisplay = nil
        cancelled = false
        outline?.orderOut(nil)
        outline = nil
    }

    private func consume(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            resetDrag()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let owner else { return false }
        if type == .keyDown {
            guard start != nil, event.getIntegerValueField(.keyboardEventKeycode) == 53 else { return false }
            cancelled = true
            outline?.orderOut(nil)
            return true
        }
        let config = owner.config
        let point = event.unflippedLocation
        if type == .leftMouseDown {
            resetDrag()
            guard GlobalShortcutModifiers(cgFlags: event.flags).rawValue == config.dragFlags,
                  !ScreenshotPreset.excluded(config.dragExcluded, app: Self.front),
                  owner.available, CGPreflightScreenCaptureAccess(), let copy = event.copy() else { return false }
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return false }
            dragDisplay = .init(screen: screen, rect: .zero)
            start = point
            down = copy
            return true
        }
        guard let start else { return false }
        defer { if type == .leftMouseUp { resetDrag() } }
        if cancelled { return true }
        let rect = CGRect(x: min(start.x, point.x), y: min(start.y, point.y),
                          width: abs(point.x - start.x), height: abs(point.y - start.y))
        if outline == nil && (hypot(rect.width, rect.height) < 6 ||
            GlobalShortcutModifiers(cgFlags: event.flags).rawValue != config.dragFlags) {
            if type == .leftMouseUp || GlobalShortcutModifiers(cgFlags: event.flags).rawValue != config.dragFlags {
                if let down { _ = MainHandledTap.post(down, through: proxy) }
                resetDrag()
                return false
            }
            return true
        }
        if type == .leftMouseUp {
            outline?.orderOut(nil)
            if let screen = dragDisplay?.screen, screen.frame.contains(rect),
               !rect.isEmpty, let plan = config.preset(config.dragPreset) {
                owner.run(plan, region: .init(screen: screen, rect: rect))
            }
        } else {
            if outline == nil {
                let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
                panel.level = .screenSaver
                panel.ignoresMouseEvents = true
                panel.isOpaque = false
                panel.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.25)
                panel.orderFrontRegardless()
                outline = panel
            }
            outline?.setFrame(rect, display: true)
        }
        return true
    }
}
