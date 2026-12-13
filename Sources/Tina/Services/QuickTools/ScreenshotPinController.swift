// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox

final class ScreenshotPinController: NSObject {
    static let shared = ScreenshotPinController()
    private(set) var pins: [ScreenshotPinWindow] = []
    private var closed: [[ScreenshotPinWindow]] = []
    var groups = [0: ""]
    var order = [0]
    var active = 0
    var previous = 0
    var solo: Set<UUID>?
    var selected = Set<UUID>()
    var snap: CGFloat = 10
    var thumbnail: CGFloat = 120
    var shortSide = false
    var locked = false
    var persistenceEnabled = false
    var restored = false
    var session = ScreenshotPinSession()
    var generation = UUID()
    private var watching = false
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var alphaTimer: Timer?
    private var serial = 0
    private var manager: NSMenu?

    private override init() { super.init() }

    var protectedWindowIDs: Set<CGWindowID> {
        var ids = Set(pins.compactMap { $0.isVisible && $0.windowNumber > 0 ? CGWindowID($0.windowNumber) : nil })
        for pin in pins {
            if let editor = pin.editor { ids.formUnion(editor.protectedWindowIDs) }
        }
        return ids
    }

    func watch() {
        guard !watching else { return }
        watching = true
        locked =
            (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let center = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            center.addObserver(
                self, selector: #selector(lockChanged(_:)), name: Notification.Name(name), object: nil,
                suspensionBehavior: .deliverImmediately)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(refresh), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    @objc private func lockChanged(_ note: Notification) {
        locked = note.name.rawValue == "com.apple.screenIsLocked"
        refresh()
        if !locked { restoreIfNeeded() }
    }

    @discardableResult func pin(image: CGImage, scale: CGFloat, refreshOrigin: ScreenshotRefreshOrigin? = nil) -> Bool {
        pin(input: ScreenshotPinInput(image: image, scale: scale), refreshOrigin: refreshOrigin)
    }

    // Standalone editors can pass the document alongside their guarded export.
    func pin(editor: ScreenshotEditorController, withBackdrop: Bool) -> Bool {
        guard !locked, AppFeature.screenshot.isAvailable,
            let export = editor.model.exportImage(withBackdrop: withBackdrop),
            let document = PinDocument(editor.model, withBackdrop: withBackdrop)
        else { return false }
        return pin(input: ScreenshotPinInput(image: export.image, scale: export.scale),
                   refreshOrigin: editor.refreshOrigin, document: document)
    }

    @discardableResult func pin(input: ScreenshotPinInput, refreshOrigin: ScreenshotRefreshOrigin? = nil,
                                document: PinDocument? = nil, group: Int? = nil, position: Int? = nil) -> Bool {
        guard AppFeature.screenshot.isAvailable else { return false }
        watch()
        guard !locked, groups[group ?? active] != nil, !NSScreen.screens.isEmpty,
              let image = prepare(input) else { return false }
        if let document, !fits(document.pixels + [image], replacing: nil) {
            pinWarning(pinText(.memory))
            return false
        }
        let screen = NSScreen.pointerVisibleFrame
        let size = CGSize(width: CGFloat(image.width) / input.scale, height: CGFloat(image.height) / input.scale)
        let ratio = min(1, screen.width * 0.65 / size.width, screen.height * 0.65 / size.height)
        let offset = CGFloat(pins.count % 5) * 20
        var rect = CGRect(
            origin: .zero, size: CGSize(width: max(1, size.width * ratio), height: max(1, size.height * ratio)))
        if let position {
            guard let origin = ScreenshotPinLayout.position(position, size: rect.size, in: screen) else { return false }
            rect.origin = origin
        } else {
            rect.origin = CGPoint(x: screen.midX - rect.midX + offset, y: screen.midY - rect.midY - offset)
        }
        let prior = (active, previous, solo, selected)
        if let group, group != active { switchGroup(group) }
        let pin = add(input, image, ScreenshotPinLayout(group: active, rect: rect, scale: input.scale), refreshOrigin: refreshOrigin)
        pin.document = document
        pin.edited = document != nil
        refresh()
        guard pins.contains(pin), AppFeature.screenshot.isAvailable, pin.windowNumber > 0,
            pin.layout.presented(locked: locked, visible: pin.isVisible, onActiveSpace: pin.isOnActiveSpace,
                                 screens: NSScreen.screens.map(\.visibleFrame))
        else {
            pin.dispose()
            pins.removeAll { $0 === pin }
            (active, previous, solo, selected) = prior
            refresh()
            return false
        }
        return true
    }

    @discardableResult func add(_ input: ScreenshotPinInput, _ image: CGImage, _ layout: ScreenshotPinLayout, refreshOrigin: ScreenshotRefreshOrigin? = nil) -> ScreenshotPinWindow {
        serial += 1
        let pin = ScreenshotPinWindow(input, image, layout, serial)
        pin.refreshOrigin = refreshOrigin
        pins.append(pin)
        solo?.insert(pin.id)
        return pin
    }

    func prepare(_ input: ScreenshotPinInput, replacing pin: ScreenshotPinWindow? = nil) -> CGImage? {
        guard (0.01...100).contains(input.scale),
            let cost = ScreenshotPinPixels.cost(input.image.width, input.image.height),
            fits([], replacing: pin, extra: cost), let image = ScreenshotPinPixels.raster(input.image)
        else {
            pinWarning(pinText(.memory))
            return nil
        }
        return image
    }

    private func evictOldest() {
        let removed = closed.removeFirst()
        solo?.subtract(removed.map(\.id))
    }

    func fits(_ images: [CGImage], replacing pin: ScreenshotPinWindow?, extra: Int = 0) -> Bool {
        while true {
            let retained = (pins + closed.flatMap { $0 }).filter { $0 !== pin }.flatMap(\.pixels)
            if ScreenshotPinPixels.bytes(retained + images) + extra <= ScreenshotPinPixels.limit { return true }
            if closed.isEmpty { return false }
            evictOldest()
        }
    }

    var visible: [ScreenshotPinWindow] { pins.filter { $0.layout.visible(id: $0.id, active: active, solo: solo) } }
    var chosen: [ScreenshotPinWindow] { visible.filter { !$0.editing && selected.contains($0.id) } }
    var canUndo: Bool { !closed.isEmpty }

    @objc func refresh() {
        let screens = NSScreen.screens.map(\.visibleFrame)
        for pin in pins {
            let show =
                !locked && pin.layout.visible(id: pin.id, active: active, solo: solo)
                && pin.layout.reachable(on: screens)
            pin.apply(show)
        }
        let live = pins.filter { $0.isVisible && $0.isOnActiveSpace }
        if live.contains(where: { $0.layout.through }) {
            if globalMonitor == nil && localMonitor == nil {
                globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] in
                    self?.escape($0)
                }
                localMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] in
                    self?.escape($0)
                    return $0
                }
            }
        } else {
            for token in [globalMonitor, localMonitor].compactMap({ $0 }) { NSEvent.removeMonitor(token) }
            globalMonitor = nil
            localMonitor = nil
        }
        if live.contains(where: { $0.layout.background == 0 && !$0.layout.through }) {
            if alphaTimer == nil {
                alphaTimer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in
                    self?.pins.filter { $0.isVisible && $0.layout.background == 0 && !$0.layout.through }.forEach {
                        $0.updateHit()
                    }
                }
            }
        } else {
            alphaTimer?.invalidate()
            alphaTimer = nil
        }
    }

    private func escape(_ event: NSEvent) {
        guard event.modifierFlags.contains(.option) else { return }
        for pin in pins where !pin.editing && pin.isVisible && pin.isOnActiveSpace && pin.frame.contains(NSEvent.mouseLocation) {
            pin.layout.through = false
        }
        refresh()
    }

    let throughKey = QuickToolHotkey(id: 0x5049_4E54)
    let shortcut = GlobalShortcut(keyCode: Int64(kVK_ANSI_P), modifiers: [.control, .option, .command])

    func toggleThroughShortcut() {
        if throughKey.isRegistered {
            throughKey.unregister()
            return
        }
        guard SymbolicHotKeys.liveEntries()?.contains(where: { $0.enabled && $0.shortcut == shortcut }) == false
        else {
            pinWarning(pinText(.failed))
            return
        }
        throughKey.onPress = { [weak self] in
            guard AppFeature.screenshot.isAvailable, ScreenshotTrigger.allowed else { return }
            self?.toggleClickThrough()
        }
        if !throughKey.sync(enabled: true, shortcut: shortcut, storageKey: "screenshotPin.clickThrough") {
            pinWarning(pinText(.failed))
        }
    }

    func toggleClickThrough() {
        guard
            let pin = NSApp.orderedWindows.compactMap({ $0 as? ScreenshotPinWindow }).first(where: {
                $0.isVisible && $0.isOnActiveSpace && $0.frame.contains(NSEvent.mouseLocation)
            })
        else {
            unlockAll()
            return
        }
        guard !pin.editing else { return }
        pin.layout.through.toggle()
        refresh()
    }

    func unlockAll() {
        pins.filter { !$0.editing }.forEach { $0.layout.through = false }
        refresh()
    }

    func toggleVisibility() {
        let restore = pins.contains { $0.layout.suspended }
        for pin in restore ? pins : visible { pin.layout.suspended = !restore }
        refresh()
    }

    func remove(_ targets: [ScreenshotPinWindow], destroy: Bool = false, scope: String = "", batch: Bool = false) {
        guard !targets.isEmpty else { return }
        let label = destroy ? pinText(.destroy) : L10n.shared.s.menuClose
        if destroy || batch || targets.count > 1 || targets.contains(where: \.editing) {
            guard pinPrompt("\(label) · \(scope) × \(targets.count)", accept: label) != nil else { return }
        }
        guard !locked, targets.allSatisfy({ pins.contains($0) }) else { return }
        for pin in targets {
            pin.dispose()
            pin.revision = UUID()
            selected.remove(pin.id)
            pins.removeAll { $0 === pin }
        }
        if !destroy {
            closed.append(targets)
            if closed.count > 8 { evictOldest() }
        } else {
            solo?.subtract(targets.map(\.id))
        }
        refresh()
    }

    func undoClose() {
        guard AppFeature.screenshot.isAvailable, let targets = closed.popLast() else { return }
        for pin in targets where groups[pin.layout.group] == nil { pin.layout.group = 0 }
        pins += targets
        refresh()
    }

    func closeAll() {
        throughKey.unregister()
        generation = UUID()
        manager?.cancelTracking()
        manager = nil
        pins.forEach { $0.dispose() }
        pins.removeAll()
        closed.removeAll()
        selected.removeAll()
        solo = nil
        active = 0
        previous = 0
        groups = [0: ""]
        order = [0]
        refresh()
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        watching = false
        restored = false
        persistenceEnabled = false
    }

    func showManager() {
        guard AppFeature.screenshot.isAvailable else { return }
        watch()
        guard !locked else { return }
        let menu: NSMenu
        if pins.contains(where: \.editing) {
            // Keep the normal mutation commands locked, including during suspension.
            menu = NSMenu()
            menu.pinAction("\(pinText(.hidden)) ⇄ \(pinText(.show))") { self.toggleVisibility() }
            let screens = NSScreen.screens.map(\.visibleFrame)
            for pin in pins where pin.editing && !pin.layout.reachable(on: screens) {
                menu.pinAction(pinText(.find) + " · " + pin.label) {
                    guard pin.editing, self.pins.contains(pin) else { return }
                    let area = NSScreen.pointerVisibleFrame
                    let rect = pin.layout.rect
                    pin.place(rect.offsetBy(dx: area.midX - rect.midX, dy: area.midY - rect.midY))
                    pin.layout.suspended = false
                    self.refresh()
                }
            }
        } else {
            menu = managerMenu()
        }
        manager = menu
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        manager = nil
    }
}
