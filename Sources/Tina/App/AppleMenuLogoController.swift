// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine

/// Draws above the system Apple glyph without claiming its mouse or keyboard input.
final class AppleMenuLogoController {
    static let shared = AppleMenuLogoController()

    private var preferences: AnyCancellable?
    private var observations = Set<AnyCancellable>()
    private var barCheck: Timer?
    private var style = AppleMenuLogoStyle.system
    private var windows: [CGDirectDisplayID: NSPanel] = [:]
    private var artwork: NSImage?
    private var color = AppleMenuLogoStyle.defaultColor
    private var emoji = AppleMenuLogoStyle.defaultEmoji
    private var frontmostPID: pid_t?
    private var lastBattery: BatteryInfo?
    private var nextBatterySample = Date.distantPast

    func start() {
        guard preferences == nil else { return }
        preferences = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.readStyle() }
        readStyle()
    }

    func stop() {
        preferences = nil
        style = .system
        stopDrawing()
    }

    private func readStyle() {
        let defaults = UserDefaults.standard
        if let previous = AppleMenuLogoStyle.legacyColor(defaults.string(forKey: DefaultsKey.appleMenuLogoStyle)) {
            defaults.set(previous, forKey: DefaultsKey.appleMenuLogoColor)
            defaults.set(AppleMenuLogoStyle.customColor.rawValue, forKey: DefaultsKey.appleMenuLogoStyle)
        }
        let choice = AppleMenuLogoStyle(preference: defaults.string(forKey: DefaultsKey.appleMenuLogoStyle))
        let nextColor = AppleMenuLogoStyle.normalizedColor(defaults.string(forKey: DefaultsKey.appleMenuLogoColor))
        let nextEmoji = AppleMenuLogoStyle.sanitizedEmoji(defaults.string(forKey: DefaultsKey.appleMenuLogoEmoji))
        let artworkChanged = (choice == .customColor && color != nextColor)
            || (choice == .customEmoji && emoji != nextEmoji)
        color = nextColor
        emoji = nextEmoji
        if choice == style {
            if artworkChanged { refreshArtwork(force: true) }
            return
        }
        style = choice
        stopDrawing()
        guard style != .system else { return }
        refreshArtwork(force: true)
        let workspace = NSWorkspace.shared.notificationCenter
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .merge(with: workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshPlacement() }
            .store(in: &observations)
        workspace.publisher(for: NSWorkspace.screensDidSleepNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.removeWindows() }
            .store(in: &observations)
        workspace.publisher(for: NSWorkspace.screensDidWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshPlacement() }
            .store(in: &observations)
        if style == .frontApp {
            workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.refreshArtwork()
                    self?.refreshPlacement()
                }
                .store(in: &observations)
        }
        if style == .customImage {
            NotificationCenter.default.publisher(for: AppleMenuLogoImageStore.didChangeNotification)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.refreshArtwork(force: true)
                    self?.refreshPlacement()
                }
                .store(in: &observations)
        }
        // The menu bar can hide without a Space or display change.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refreshPlacement() }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        barCheck = timer
        refreshPlacement()
    }

    private func stopDrawing() {
        barCheck?.invalidate()
        barCheck = nil
        observations.removeAll()
        artwork = nil
        removeWindows()
    }

    private func removeWindows() {
        windows.values.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    private func refreshArtwork(force: Bool = false) {
        let next: NSImage?
        switch style {
        case .frontApp:
            let app = NSWorkspace.shared.frontmostApplication
            guard force || app?.processIdentifier != frontmostPID else { return }
            frontmostPID = app?.processIdentifier
            next = (app?.icon).flatMap(AppleMenuLogoArtwork.picture)
        case .battery:
            guard force || Date() >= nextBatterySample else { return }
            nextBatterySample = Date().addingTimeInterval(5)
            let battery = SystemInfo.batterySnapshot()
            guard force || battery != lastBattery else { return }
            lastBattery = battery
            next = AppleMenuLogoArtwork.battery(percent: battery?.percent, charging: battery?.isCharging == true)
        case .customEmoji:
            next = AppleMenuLogoArtwork.emoji(emoji)
        case .customImage:
            next = AppleMenuLogoImageStore.preview().flatMap(AppleMenuLogoArtwork.picture)
        default:
            next = AppleMenuLogoArtwork.preset(style, color: color)
        }
        artwork = next
        if let next {
            for panel in windows.values {
                (panel.contentView as? NSImageView)?.image = next
            }
        } else {
            removeWindows()
        }
    }

    private func refreshPlacement() {
        let hidden = NSApp.currentSystemPresentationOptions.intersection([.autoHideMenuBar, .hideMenuBar])
        guard hidden.isEmpty, SessionActivity.shared.isActive,
              !KeepAwakeAutomationSupport.isScreenLocked(
                sessionDictionary: CGSessionCopyCurrentDictionary() as? [String: Any]) else {
            removeWindows()
            return
        }

        if style == .battery { refreshArtwork() }
        guard let artwork else { return }
        let menuBarLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        let menuBars = NotchAppFullscreen.onScreenWindows()?.filter {
            $0.layer == menuBarLayer && $0.alpha >= 0.99
        }.map(\.bounds) ?? []
        var currentDisplays = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  CGDisplayIsAsleep(id) == 0,
                  let frame = AppleMenuLogoLayout.frame(screen: screen.frame, quartzScreen: CGDisplayBounds(id),
                                                        visible: screen.visibleFrame,
                                                        notchLeftArea: screen.auxiliaryTopLeftArea,
                                                        menuBars: menuBars) else { continue }
            currentDisplays.insert(id)
            if let panel = windows[id] {
                if panel.frame != frame { panel.setFrame(frame, display: true) }
            } else {
                let panel = Self.makePanel(frame: frame, artwork: artwork)
                windows[id] = panel
                panel.orderFrontRegardless()
            }
        }
        for id in windows.keys where !currentDisplays.contains(id) {
            windows.removeValue(forKey: id)?.orderOut(nil)
        }
    }

    static func makePanel(frame: CGRect, artwork: NSImage) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
        let imageView = NSImageView(frame: CGRect(origin: .zero, size: frame.size))
        imageView.image = artwork
        imageView.imageScaling = .scaleNone
        imageView.autoresizingMask = [.width, .height]
        imageView.setAccessibilityElement(false)
        panel.contentView = imageView
        return panel
    }

}
