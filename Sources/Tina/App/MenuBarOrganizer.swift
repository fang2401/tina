// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine

/// Manages only Tina's own status items. macOS handles native Command-drag
/// placement and decides which items fit on each menu bar.
final class MenuBarOrganizer: NSObject, ObservableObject {
    static let shared = MenuBarOrganizer()

    @Published private(set) var mode: MenuBarOrganizerMode = .all
    @Published private(set) var issue: MenuBarOrganizerIssue?
    @Published private(set) var isEnabled = false
    var protectedButton: (() -> NSStatusBarButton?)?

    private let defaults = UserDefaults.standard
    private let hotkey = QuickToolHotkey(id: 84)
    private var control: NSStatusItem?
    private var hiddenDivider: NSStatusItem?
    private var alwaysHiddenDivider: NSStatusItem?
    private var observers = Set<AnyCancellable>()
    private var safetyTimer: Timer?
    private var running = false

    private static let dividerWidth: CGFloat = 24

    func start() {
        guard !running else { return }
        running = true
        hotkey.onPress = { [weak self] in self?.toggleHidden() }
        let center = NotificationCenter.default
        center.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncWithPreferences() }
            .store(in: &observers)
        center.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.showAll()
                self?.syncWithPreferences()
            }
            .store(in: &observers)
        syncWithPreferences()
    }

    func stop() {
        guard running else { return }
        running = false
        observers.removeAll()
        hotkey.unregister()
        // Keep the compact items installed until AppKit tears down on quit,
        // so it can preserve their native autosave positions.
        showAll()
    }

    func toggleHidden() {
        setHiding(mode.toggled)
    }

    func hideBoth() {
        setHiding(.normalHidden)
    }

    func showAll() {
        guard mode != .all else { return }
        apply(.all)
    }

    func syncWithPreferences() {
        guard running else { return }
        let wantsOrganizer = AppFeature.menuBarOrganizer.isAvailable && defaults.bool(forKey: DefaultsKey.menuBarOrganizerEnabled)
        setInstalled(wantsOrganizer && MenuBarOrganizerLayout.supportsNativeLayout)

        let role = GlobalShortcutRole.menuBarOrganizer
        if isEnabled, !ShortcutCapture.isCapturing,
           role.requiredEnableKeys.allSatisfy({ defaults.bool(forKey: $0) }),
           let shortcut = role.assignedShortcut() {
            hotkey.sync(enabled: true, shortcut: shortcut, storageKey: role.storageKey)
        } else if hotkey.isRegistered || ShortcutRegistrationAudit.shared.isFailed(role.storageKey) {
            hotkey.unregister()
        }
    }

    private func setInstalled(_ install: Bool) {
        if install != isEnabled {
            if install {
                // New items normally append to the left. Autosave preserves
                // the user's Command-drag placement on later launches.
                control = makeItem("Control", length: NSStatusItem.squareLength)
                hiddenDivider = makeItem("Hidden", length: Self.dividerWidth)
                alwaysHiddenDivider = makeItem("AlwaysHidden", length: Self.dividerWidth)
                control?.button?.target = self
                control?.button?.action = #selector(controlClicked)
            } else {
                showAll()
                let items = [alwaysHiddenDivider, hiddenDivider, control].compactMap { $0 }
                alwaysHiddenDivider = nil
                hiddenDivider = nil
                control = nil
                items.forEach(NSStatusBar.system.removeStatusItem)
                issue = nil
            }
            isEnabled = install
        }
        if install { updateLabels() }
    }

    private func makeItem(_ suffix: String, length: CGFloat) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: length)
        item.autosaveName = "TinaMenuBarOrganizer.\(suffix)"
        item.behavior = []
        item.isVisible = true
        return item
    }

    @objc private func controlClicked() {
        if NSApp.currentEvent?.modifierFlags.contains(.option) == true {
            showAll()
        } else {
            toggleHidden()
        }
    }

    private func setHiding(_ nextMode: MenuBarOrganizerMode) {
        guard running, isEnabled, mode != nextMode else { return }
        guard layout()?.canKeep(mode) == true else {
            restoreForPlacement()
            return
        }
        issue = nil
        apply(nextMode)
    }

    private func apply(_ newMode: MenuBarOrganizerMode) {
        let width = newMode == .all ? 0 : MenuBarOrganizerLayout.hidingWidth(screenWidths: NSScreen.screens.map { $0.frame.width })
        hiddenDivider?.length = newMode == .normalHidden ? width : Self.dividerWidth
        alwaysHiddenDivider?.length = newMode == .alwaysHidden ? width : Self.dividerWidth
        mode = newMode
        updateLabels()
        safetyTimer?.invalidate()
        safetyTimer = nil
        guard newMode != .all else { return }
        // Wait for AppKit placement to settle before checking the new layout.
        let timer = Timer(fire: Date(timeIntervalSinceNow: 0.25), interval: 1, repeats: true) { [weak self] _ in
            self?.validateHiding()
        }
        RunLoop.main.add(timer, forMode: .common)
        safetyTimer = timer
    }

    private func updateLabels() {
        let text = MenuBarOrganizerStrings(L10n.shared.language)
        let collapsed = mode == .normalHidden
        let action = collapsed ? text.showHidden : text.hideHidden
        control?.button?.image = NSImage(systemSymbolName: collapsed ? "chevron.left" : "chevron.right",
                                         accessibilityDescription: action)
        control?.button?.toolTip = action
        control?.button?.setAccessibilityLabel(action)
        hiddenDivider?.button?.title = collapsed ? "" : "│"
        hiddenDivider?.button?.setAccessibilityLabel(text.hiddenDivider)
        alwaysHiddenDivider?.button?.title = mode == .alwaysHidden ? "" : "║"
        alwaysHiddenDivider?.button?.setAccessibilityLabel(text.alwaysHiddenDivider)
    }

    private func validateHiding() {
        guard running, mode != .all else { return }
        if layout()?.canKeep(mode) != true { restoreForPlacement() }
    }

    private func restoreForPlacement() {
        showAll()
        // On macOS 26, a user can disable all of Tina’s status items in
        // System Settings. Placement provides a noninteractive preflight.
        let reason: MenuBarOrganizerIssue
        if #available(macOS 26, *), layout()?.hasVisibleControl != true {
            reason = .checkSystemAllowance
        } else {
            reason = .placement
        }
        if issue != reason { issue = reason }
    }

    private func layout() -> MenuBarOrganizerLayout? {
        guard let controlFrame = control?.button?.window?.frame,
              let dividerFrame = hiddenDivider?.button?.window?.frame,
              let screen = NSScreen.screens.first(where: {
                  $0.frame.contains(NSPoint(x: controlFrame.midX, y: controlFrame.midY))
              }) else { return nil }
        let protectedFrame: CGRect?
        if let button = protectedButton?() {
            guard let window = button.window else { return nil }
            protectedFrame = window.frame
        } else {
            protectedFrame = nil
        }
        // The status-item window can extend slightly below the visible strip.
        // On a notched display, still constrain slots to the right of the notch.
        let area = screen.auxiliaryTopRightArea ?? CGRect(
            x: screen.frame.minX, y: screen.frame.maxY - NSStatusBar.system.thickness - 2,
            width: screen.frame.width, height: NSStatusBar.system.thickness + 2)
        return MenuBarOrganizerLayout(area: area, displayMinX: screen.frame.minX,
                                      control: controlFrame, hiddenDivider: dividerFrame,
                                      alwaysHiddenDivider: alwaysHiddenDivider?.button?.window?.frame,
                                      protectedItem: protectedFrame)
    }
}
