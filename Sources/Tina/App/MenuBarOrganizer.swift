// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreGraphics

/// Manages only Tina's own status items. macOS handles native Command-drag
/// placement and decides which items fit on each menu bar.
@MainActor
final class MenuBarOrganizer: NSObject, ObservableObject {
    static let shared = MenuBarOrganizer()

    @Published private(set) var mode: MenuBarOrganizerMode = .all
    @Published private(set) var issue: MenuBarOrganizerIssue?
    @Published private(set) var isEnabled = false
    @Published private(set) var savedLayout = MenuBarOrganizerSavedLayout()
    @Published private(set) var liveItemIDs: Set<String> = []
    @Published private(set) var itemPreviews: [String: MenuBarOrganizerItemPreview] = [:]
    @Published private(set) var layoutBackdrop: MenuBarOrganizerBackdrop?
    @Published private(set) var layoutGlyphLuminance: Double?
    @Published private(set) var isApplyingLayout = false
    @Published private(set) var isRefreshingLayout = false
    @Published private(set) var layoutNotice: MenuBarOrganizerLayoutNotice?
    var protectedButton: (() -> NSStatusBarButton?)?

    private let defaults = UserDefaults.standard
    private let hotkey = QuickToolHotkey(id: 84)
    private var control: NSStatusItem?
    private var hiddenDivider: NSStatusItem?
    private var alwaysHiddenDivider: NSStatusItem?
    private var observers = Set<AnyCancellable>()
    private var safetyTimer: Timer?
    private var running = false
    private let floatingBar = MenuBarOrganizerFloatingBar()
    private var floatingWork: Task<Void, Never>?
    private var floatingDeadline: Task<Void, Never>?
    private var temporaryItem: MenuBarOrganizerTemporaryItem?
    private var showAllAfterTemporaryItem = false
    private var finishTermination: (() -> Void)?
    private var terminationTimer: Timer?
    private var floatingRequest: FloatingRequest?
    private let layoutApplier = MenuBarOrganizerLayoutApplier()
    private var layoutTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var lastStoredLayoutRaw: String?

    private struct FloatingRequest: Equatable {
        let displayID: CGDirectDisplayID
        let anchor: CGRect
        let controlID: CGWindowID
        let rightArea: CGRect
        let displayBounds: CGRect
        let section: MenuBarOrganizerFloatingItems.Section
    }

    private static let dividerWidth: CGFloat = 24

    func start() {
        guard !running else { return }
        running = true
        hotkey.onPress = { [weak self] in self?.toggleHiddenFromControl(source: "user_hotkey") }
        let center = NotificationCenter.default
        center.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncWithPreferences() }
            .store(in: &observers)
        center.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.showAll(reason: "screen_params_changed")
                self?.syncWithPreferences()
            }
            .store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.showAll(reason: "system_wake")
                self?.syncWithPreferences()
            }
            .store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification))
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.closeFloatingBar()
                self?.temporaryItem?.cancelActivation()
            }
            .store(in: &observers)
        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsLocked"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.closeFloatingBar()
                self?.temporaryItem?.cancelActivation()
            }
            .store(in: &observers)
        syncWithPreferences()
    }

    func stop() {
        guard running else { return }
        running = false
        observers.removeAll()
        hotkey.unregister()
        cancelLayoutWork()
        // Keep the compact items installed until AppKit tears down on quit,
        // so it can preserve their native autosave positions.
        showAll(reason: "organizer_stop")
    }

    func toggleHidden(reason: String = "manual") {
        setHiding(mode.toggled, reason: reason)
    }

    func hideBoth(reason: String = "manual") {
        setHiding(.normalHidden, reason: reason)
    }

    func showAll(reason: String = "manual", detail: String? = nil) {
        closeFloatingBar()
        if let temporaryItem {
            temporaryItem.cancelActivation()
            showAllAfterTemporaryItem = true
            AppLog.notice(.menubar, "organizer_show_all_deferred reason=\(reason) mode=\(mode.logName)")
            return
        }
        guard mode != .all else { return }
        apply(.all, reason: reason, detail: detail)
    }

    /// Reinstalls the organizer's own status items after Tina's main status
    /// item was recreated, so macOS appends the dividers to the left of a
    /// newly created Tina icon instead of stranding Tina in the hidden area.
    func reinstallAfterProtectedItemRecovery(resetPositions: Bool) {
        guard running, isEnabled else { return }
        showAll(reason: "reinstall_after_recovery", detail: "resetPositions=\(resetPositions)")
        let items = [alwaysHiddenDivider, hiddenDivider, control].compactMap { $0 }
        alwaysHiddenDivider = nil
        hiddenDivider = nil
        control = nil
        items.forEach(NSStatusBar.system.removeStatusItem)
        if resetPositions {
            for suffix in ["Control", "Hidden", "AlwaysHidden"] {
                let name = "TinaMenuBarOrganizer.\(suffix)"
                defaults.removeObject(forKey: StatusItemPlacementSupport.preferredPositionKey(for: name))
                defaults.removeObject(forKey: "NSStatusItem Visible \(name)")
                defaults.removeObject(forKey: "NSStatusItem VisibleCC \(name)")
            }
        }
        control = makeItem("Control", length: NSStatusItem.squareLength)
        hiddenDivider = makeItem("Hidden", length: Self.dividerWidth)
        alwaysHiddenDivider = makeItem("AlwaysHidden", length: Self.dividerWidth)
        control?.button?.target = self
        control?.button?.action = #selector(controlClicked)
        issue = nil
        updateLabels()
    }

    func syncWithPreferences() {
        guard running else { return }
        reloadSavedLayoutIfNeeded()
        let wantsOrganizer = AppFeature.menuBarOrganizer.isAvailable && defaults.bool(forKey: DefaultsKey.menuBarOrganizerEnabled)
        let shouldInstall = wantsOrganizer && MenuBarOrganizerLayout.supportsNativeLayout
        if let temporaryItem, !shouldInstall || !defaults.bool(forKey: DefaultsKey.menuBarOrganizerFloatingBar) {
            temporaryItem.cancelActivation()
        }
        if temporaryItem == nil || shouldInstall { setInstalled(shouldInstall) }
        if !defaults.bool(forKey: DefaultsKey.menuBarOrganizerFloatingBar) { closeFloatingBar() }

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
                isEnabled = true
                updateLabels()
                scheduleAutoRestoreSavedLayout()
                return
            } else {
                cancelLayoutWork()
                snapshotBeforeDisablingIfValid()
                showAll(reason: "organizer_disable")
                let items = [alwaysHiddenDivider, hiddenDivider, control].compactMap { $0 }
                alwaysHiddenDivider = nil
                hiddenDivider = nil
                control = nil
                items.forEach(NSStatusBar.system.removeStatusItem)
                issue = nil
                layoutNotice = nil
                liveItemIDs = []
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
            showAll(reason: "user_option_click")
        } else {
            toggleHiddenFromControl(source: "user_control_click")
        }
    }

    private func toggleHiddenFromControl(source: String = "user_control_click") {
        if temporaryItem != nil { return }
        if floatingRequest != nil {
            closeFloatingBar()
            return
        }
        guard mode == .normalHidden, defaults.bool(forKey: DefaultsKey.menuBarOrganizerFloatingBar),
              Self.isInteractiveSession, MenuBarOrganizerFloatingItems.allowed, let (screen, request) = makeFloatingRequest() else {
            toggleHidden(reason: source)
            return
        }
        floatingRequest = request
        floatingDeadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self, self.floatingRequest == request else { return }
            self.toggleHidden(reason: "floating_deadline_timeout")
        }
        let scale = screen.backingScaleFactor
        let capture = Task.detached(priority: .userInitiated) {
            await MenuBarOrganizerFloatingItems.previews(in: request.section, control: request.controlID,
                                                         rightArea: request.rightArea, scale: scale)
        }
        floatingWork = Task { [weak self] in
            let previews = await withTaskCancellationHandler(operation: { await capture.value }, onCancel: { capture.cancel() })
            guard !Task.isCancelled, let self, self.floatingRequest == request else { return }
            self.floatingWork = nil
            self.floatingDeadline?.cancel()
            self.floatingDeadline = nil
            guard !previews.isEmpty, self.makeFloatingRequest()?.1 == request,
                  MenuBarOrganizerFloatingItems.allowed else {
                self.toggleHidden(reason: "floating_empty_or_changed")
                return
            }
            self.presentFloatingBar(previews, screen: screen, request: request)
        }
    }

    private func presentFloatingBar(_ previews: [MenuBarOrganizerFloatingItems.Preview], screen: NSScreen,
                                    request: FloatingRequest) {
        let text = MenuBarOrganizerStrings(L10n.shared.language)
        let items = previews.map { preview in
            MenuBarOrganizerFloatingBar.Item(id: preview.window.id,
                image: NSImage(cgImage: preview.image, size: preview.window.frame.size), label: preview.label)
        }
        let island = NotchService.shared
        let avoid = island.pinned && island.presentationWindow?.isVisible == true ? island.presentationWindow?.frame : nil
        if !floatingBar.show(items: items, screen: screen, anchor: request.anchor, avoiding: avoid,
                             title: text.floatingBar, nativeExpand: text.nativeExpand, onSelect: { [weak self] id in
            guard let window = previews.first(where: { $0.window.id == id })?.window else { return }
            self?.pressFloatingItem(window, request: request)
        }, onNativeExpand: { [weak self] in self?.toggleHidden(reason: "user_floating_native_expand") }, onDismiss: { [weak self] in self?.closeFloatingBar() }) {
            toggleHidden(reason: "floating_show_failed")
        }
    }

    private func pressFloatingItem(_ window: MenuBarOrganizerFloatingItems.Window, request: FloatingRequest) {
        closeFloatingBar()
        guard temporaryItem == nil, makeFloatingRequest()?.1 == request else { toggleHidden(reason: "floating_press_changed"); return }
        let item = MenuBarOrganizerTemporaryItem()
        temporaryItem = item
        Task { [weak self] in
            guard let self else { return }
            let outcome = await item.run(item: window, section: request.section, control: request.controlID,
                                         rightArea: request.rightArea, display: request.displayBounds,
                                         isCurrent: { [weak self] in
                guard let self, self.running, self.isEnabled, self.mode == .normalHidden, Self.isInteractiveSession,
                      AppFeature.menuBarOrganizer.isAvailable,
                      self.defaults.bool(forKey: DefaultsKey.menuBarOrganizerEnabled),
                      self.defaults.bool(forKey: DefaultsKey.menuBarOrganizerFloatingBar) else { return false }
                return Self.displayIsPresent(request.displayID)
            }, canRestore: {
                Self.isInteractiveSession && CGDisplayIsAsleep(request.displayID) == 0 && Self.displayIsPresent(request.displayID)
            })
            self.temporaryItem = nil
            self.syncWithPreferences()
            if outcome == .restoreFailed {
                self.showAll(reason: "temp_item_restore_failed")
                self.issue = .placement
            } else if self.showAllAfterTemporaryItem {
                self.showAll(reason: "temp_item_deferred_show_all")
            } else if outcome == .unavailable, self.mode == .normalHidden,
                      self.defaults.bool(forKey: DefaultsKey.menuBarOrganizerFloatingBar), self.finishTermination == nil {
                self.toggleHidden(reason: "temp_item_unavailable_fallback")
            }
            self.showAllAfterTemporaryItem = false
            self.finishDeferredTermination()
        }
    }

    func finishTemporaryItemBeforeTermination(then completion: @escaping () -> Void) -> Bool {
        guard let temporaryItem else { return false }
        temporaryItem.prepareForTermination()
        finishTermination = completion
        // AppKit can wait in a modal run loop, where a queued task might not run.
        let timer = Timer(timeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishDeferredTermination() }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
        terminationTimer = timer
        return true
    }

    private func finishDeferredTermination() {
        terminationTimer?.invalidate()
        terminationTimer = nil
        let completion = finishTermination
        finishTermination = nil
        temporaryItem?.flushPendingMouseUp()
        completion?()
    }

    private func closeFloatingBar() {
        floatingWork?.cancel()
        floatingWork = nil
        floatingDeadline?.cancel()
        floatingDeadline = nil
        floatingRequest = nil
        floatingBar.close()
    }

    private static var isInteractiveSession: Bool {
        SessionActivity.shared.isActive && !KeepAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: CGSessionCopyCurrentDictionary() as? [String: Any])
    }

    private static func displayIsPresent(_ displayID: CGDirectDisplayID) -> Bool {
        NSScreen.screens.contains {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
    }

    private func makeFloatingRequest() -> (NSScreen, FloatingRequest)? {
        guard running, isEnabled, mode == .normalHidden, let layout = layout(), layout.canKeep(mode),
              let controlWindow = control?.button?.window, controlWindow.windowNumber > 0, let anchor = control?.button?.window?.frame,
              let screen = controlWindow.screen ?? NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: anchor.midX, y: anchor.midY)) }),
              let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
              let hiddenID = hiddenDivider?.button?.window?.windowNumber, hiddenID > 0,
              let alwaysID = alwaysHiddenDivider?.button?.window?.windowNumber, alwaysID > 0 else { return nil }
        let display = CGDisplayBounds(displayID)
        // Quartz can report offscreen status windows from multiple bars on the same
        // row. Without unique ownership, keep the native organizer available.
        guard !NSScreen.screens.contains(where: { other in
            guard let id = (other.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
                  id != displayID else { return false }
            return abs(CGDisplayBounds(id).minY - display.minY) <= layout.area.height
        }) else { return nil }
        let bar = CGRect(x: display.minX, y: display.minY + screen.frame.maxY - anchor.maxY,
                         width: display.width, height: anchor.height)
        let section = MenuBarOrganizerFloatingItems.Section(hiddenDivider: CGWindowID(hiddenID),
            alwaysHiddenDivider: CGWindowID(alwaysID), menuBar: bar, ownerPID: getpid())
        let right = layout.area
        let rightArea = CGRect(x: display.minX + right.minX - screen.frame.minX, y: bar.minY - 2,
                               width: right.width, height: max(bar.height, right.height) + 4)
        return (screen, FloatingRequest(displayID: displayID, anchor: anchor, controlID: CGWindowID(controlWindow.windowNumber),
                                        rightArea: rightArea, displayBounds: display, section: section))
    }

    private func setHiding(_ nextMode: MenuBarOrganizerMode, reason: String) {
        closeFloatingBar()
        guard running, isEnabled, temporaryItem == nil, mode != nextMode else { return }
        let current = layoutWithDiagnostic()
        guard let currentLayout = current.layout, currentLayout.canKeep(mode) else {
            let check = current.layout?.failureReason(for: mode) ?? current.nilReason ?? "layout_nil"
            let geo = current.layout?.diagnosticSummary ?? "screens=\(NSScreen.screens.count)"
            restoreForPlacement(trigger: "set_hiding_precheck_failed(\(reason))", detail: "check=\(check) \(geo)")
            return
        }
        issue = nil
        apply(nextMode, reason: reason)
    }

    private func apply(_ newMode: MenuBarOrganizerMode, reason: String, detail: String? = nil) {
        let previous = mode
        let width = newMode == .all ? 0 : MenuBarOrganizerLayout.hidingWidth(screenWidths: NSScreen.screens.map { $0.frame.width })
        hiddenDivider?.length = newMode == .normalHidden ? width : Self.dividerWidth
        alwaysHiddenDivider?.length = newMode == .alwaysHidden ? width : Self.dividerWidth
        mode = newMode
        if previous != newMode {
            let suffix = detail.map { " \($0)" } ?? ""
            let line = "organizer_mode_changed from=\(previous.logName) to=\(newMode.logName) reason=\(reason) screens=\(NSScreen.screens.count)\(suffix)"
            if newMode == .all && !reason.hasPrefix("user_") && reason != "organizer_stop" && reason != "organizer_disable" {
                AppLog.warning(.menubar, line)
            } else {
                AppLog.notice(.menubar, line)
            }
        }
        updateLabels()
        safetyTimer?.invalidate()
        safetyTimer = nil
        guard newMode != .all else { return }
        // Wait for AppKit placement to settle before checking the new layout.
        let timer = Timer(fire: Date(timeIntervalSinceNow: 0.25), interval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.validateHiding() }
        }
        RunLoop.main.add(timer, forMode: .common)
        safetyTimer = timer
    }

    private func updateLabels() {
        let text = MenuBarOrganizerStrings(L10n.shared.language)
        let collapsed = mode == .normalHidden
        let action = collapsed ? text.showHidden : text.hideHidden
        let iconChoice = defaults.string(forKey: DefaultsKey.menuBarOrganizerControlIcon)
        control?.button?.image = MenuBarOrganizerControlIcon.image(for: iconChoice, collapsed: collapsed,
                                                                   accessibilityDescription: action)
        control?.button?.toolTip = action
        control?.button?.setAccessibilityLabel(action)
        hiddenDivider?.button?.title = collapsed ? "" : "│"
        hiddenDivider?.button?.setAccessibilityLabel(text.hiddenDivider)
        alwaysHiddenDivider?.button?.title = mode == .alwaysHidden ? "" : "║"
        alwaysHiddenDivider?.button?.setAccessibilityLabel(text.alwaysHiddenDivider)
    }

    private func validateHiding() {
        guard running, mode != .all, temporaryItem == nil else { return }
        if let controlFrame = control?.button?.window?.frame,
           MenuBarOrganizerLayout.isMenuBarSlidOffTop(control: controlFrame,
                                                      screens: NSScreen.screens.map(\.frame)) {
            if floatingRequest != nil { closeFloatingBar() }
            AppLog.info(.menubar,
                        "organizer_validate_deferred reason=menu_bar_slid_off_top control=\(Int(controlFrame.minX)),\(Int(controlFrame.minY)) \(Int(controlFrame.width))x\(Int(controlFrame.height))",
                        rateLimitKey: "validate-slid-off-top",
                        interval: 60)
            return
        }
        let current = layoutWithDiagnostic()
        if let currentLayout = current.layout {
            if let failure = currentLayout.failureReason(for: mode) {
                restoreForPlacement(trigger: "safety_validate_failed",
                                    detail: "check=\(failure) \(currentLayout.diagnosticSummary)")
                return
            }
        } else {
            restoreForPlacement(trigger: "safety_validate_failed",
                                detail: "check=\(current.nilReason ?? "layout_nil")")
            return
        }
        if let request = floatingRequest, makeFloatingRequest()?.1 != request || !MenuBarOrganizerFloatingItems.allowed {
            closeFloatingBar()
        }
    }

    private func restoreForPlacement(trigger: String = "placement", detail: String? = nil) {
        let wasCollapsed = mode != .all
        showAll(reason: trigger, detail: detail)
        if !wasCollapsed, let detail {
            AppLog.warning(.menubar, "organizer_placement_rejected trigger=\(trigger) \(detail)",
                           rateLimitKey: "placement-reject", interval: 15)
        }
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
        layoutWithDiagnostic().layout
    }

    private func layoutWithDiagnostic() -> (layout: MenuBarOrganizerLayout?, nilReason: String?) {
        guard let controlFrame = control?.button?.window?.frame else {
            return (nil, "control_window_nil")
        }
        guard let dividerFrame = hiddenDivider?.button?.window?.frame else {
            return (nil, "hidden_divider_window_nil")
        }
        guard let screen = NSScreen.screens.first(where: {
            $0.frame.contains(NSPoint(x: controlFrame.midX, y: controlFrame.midY))
        }) else {
            let screens = NSScreen.screens.map {
                "\(Int($0.frame.minX)),\(Int($0.frame.minY)) \(Int($0.frame.width))x\(Int($0.frame.height))"
            }.joined(separator: ";")
            return (nil, "control_outside_screens control=\(Int(controlFrame.minX)),\(Int(controlFrame.minY)) \(Int(controlFrame.width))x\(Int(controlFrame.height)) screens=[\(screens)]")
        }
        let protectedFrame: CGRect?
        if let button = protectedButton?() {
            guard let window = button.window else { return (nil, "protected_button_window_nil") }
            protectedFrame = window.frame
        } else {
            protectedFrame = nil
        }
        // The status-item window can extend slightly below the visible strip.
        // On a notched display, still constrain slots to the right of the notch.
        let area = screen.auxiliaryTopRightArea ?? CGRect(
            x: screen.frame.minX, y: screen.frame.maxY - NSStatusBar.system.thickness - 2,
            width: screen.frame.width, height: NSStatusBar.system.thickness + 2)
        let built = MenuBarOrganizerLayout(area: area, displayMinX: screen.frame.minX,
                                           control: controlFrame, hiddenDivider: dividerFrame,
                                           alwaysHiddenDivider: alwaysHiddenDivider?.button?.window?.frame,
                                           protectedItem: protectedFrame)
        return (built, nil)
    }

    // MARK: - Persistent Layout Configuration

    func refreshLayoutEditor() {
        guard running, isEnabled else {
            reloadSavedLayoutIfNeeded()
            populateOfflinePreviews(for: savedLayout)
            return
        }
        reloadSavedLayoutIfNeeded()
        refreshTask?.cancel()
        isRefreshingLayout = true
        refreshTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isRefreshingLayout = false }
            guard let anchors = self.makeLayoutAnchors(),
                  let capture = await MenuBarOrganizerLayoutApplier.captureLive(anchors: anchors,
                                                                                 captureWindowImages: true),
                  !Task.isCancelled else {
                self.populateOfflinePreviews(for: self.savedLayout)
                return
            }
            let liveIDs = Set(capture.classified.map(\.saved.id))
            let reconciled = self.savedLayout.isEmpty
                ? capture.snapshot
                : self.savedLayout.reconcilingWithLive(capture.snapshot)
            self.liveItemIDs = liveIDs
            var mergedPreviews = self.itemPreviews
            for (id, image) in capture.previews {
                mergedPreviews[id] = image
            }
            self.itemPreviews = mergedPreviews
            if let backdrop = capture.backdrop { self.layoutBackdrop = backdrop }
            if let glyphLuminance = capture.glyphLuminance { self.layoutGlyphLuminance = glyphLuminance }
            self.populateOfflinePreviews(for: reconciled)
            if self.savedLayout != reconciled {
                self.savedLayout = reconciled
            }
        }
    }

    func syncLayoutFromMenuBar() {
        guard running, isEnabled else { return }
        refreshTask?.cancel()
        isRefreshingLayout = true
        layoutNotice = nil
        refreshTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isRefreshingLayout = false }
            guard let anchors = self.makeLayoutAnchors(),
                  let capture = await MenuBarOrganizerLayoutApplier.captureLive(anchors: anchors,
                                                                                 captureWindowImages: true),
                  !Task.isCancelled else {
                self.layoutNotice = .layoutUnavailable
                return
            }
            let merged = self.savedLayout.mergingLiveSnapshot(capture.snapshot)
            self.liveItemIDs = Set(capture.classified.map(\.saved.id))
            var mergedPreviews = self.itemPreviews
            for (id, image) in capture.previews {
                mergedPreviews[id] = image
            }
            self.itemPreviews = mergedPreviews
            if let backdrop = capture.backdrop { self.layoutBackdrop = backdrop }
            if let glyphLuminance = capture.glyphLuminance { self.layoutGlyphLuminance = glyphLuminance }
            self.populateOfflinePreviews(for: merged)
            self.persistLayout(merged)
        }
    }

    func commitLayout(_ updated: MenuBarOrganizerSavedLayout) {
        guard updated != savedLayout else { return }
        persistLayout(updated)
        applySavedLayout(collapseIfHidden: false)
    }

    func moveLayoutItem(_ itemID: String, to section: MenuBarOrganizerSection, before targetID: String? = nil) {
        let updated = savedLayout.moving(itemID: itemID, to: section, before: targetID)
        guard updated != savedLayout else { return }
        persistLayout(updated)
        applySavedLayout(collapseIfHidden: false)
    }

    func shiftLayoutItem(_ itemID: String, by delta: Int) {
        let updated = savedLayout.shifting(itemID: itemID, by: delta)
        guard updated != savedLayout else { return }
        persistLayout(updated)
        applySavedLayout(collapseIfHidden: false)
    }

    func removeOfflineLayoutItem(_ itemID: String) {
        let updated = savedLayout.removing(itemID: itemID)
        guard updated != savedLayout else { return }
        persistLayout(updated)
    }

    func clearSavedLayout() {
        layoutTask?.cancel()
        layoutTask = nil
        isApplyingLayout = false
        layoutNotice = nil
        persistLayout(MenuBarOrganizerSavedLayout())
        refreshLayoutEditor()
    }

    func applySavedLayout(collapseIfHidden: Bool = false) {
        guard running, isEnabled, !savedLayout.isEmpty else { return }
        guard MenuBarOrganizerLayoutApplier.canMoveItems else {
            layoutNotice = .missingPermission
            return
        }
        layoutTask?.cancel()
        isApplyingLayout = true
        layoutNotice = nil
        let target = savedLayout
        layoutTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isApplyingLayout = false }
            let previousMode = self.mode
            if previousMode != .all {
                self.showAll(reason: "apply_saved_layout_expand")
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard !Task.isCancelled, self.running, self.isEnabled else { return }
            guard let anchors = self.makeLayoutAnchors() else {
                self.layoutNotice = .layoutUnavailable
                return
            }
            let outcome = await self.layoutApplier.apply(desired: target, anchors: anchors)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .applied:
                self.layoutNotice = nil
            case .missingPermission:
                self.layoutNotice = .missingPermission
            case .layoutUnavailable:
                self.layoutNotice = .layoutUnavailable
            case .partial:
                self.layoutNotice = .partialApply
            case .cancelled:
                return
            }
            if previousMode != .all {
                self.setHiding(previousMode, reason: "apply_saved_layout_restore")
            } else if collapseIfHidden, target.hasHiddenItems, self.layout()?.canKeep(.all) == true {
                self.setHiding(.normalHidden, reason: "apply_saved_layout_auto_collapse")
            }
            self.refreshLayoutEditor()
        }
    }

    private func scheduleAutoRestoreSavedLayout() {
        reloadSavedLayoutIfNeeded()
        guard !savedLayout.isEmpty, MenuBarOrganizerLayoutApplier.canMoveItems else { return }
        layoutTask?.cancel()
        layoutTask = Task { [weak self] in
            // Wait for AppKit to settle the freshly installed dividers before
            // moving items relative to them.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, self.running, self.isEnabled, !self.savedLayout.isEmpty else { return }
            self.applySavedLayout(collapseIfHidden: true)
        }
    }

    private func snapshotBeforeDisablingIfValid() {
        guard layout()?.canKeep(mode) == true,
              let anchors = makeLayoutAnchors(),
              let windows = MenuBarOrganizerFloatingItems.windows() else { return }
        let bundles = MenuBarOrganizerLayoutApplier.bundleIDMap(for: windows)
        let classified = MenuBarOrganizerLayoutPlanner.classify(
            windows: windows, bundleIDs: bundles, ownerPID: anchors.ownerPID,
            hiddenDivider: anchors.hiddenDivider, alwaysHiddenDivider: anchors.alwaysHiddenDivider,
            menuBar: anchors.menuBar
        )
        guard !classified.isEmpty else { return }
        let snapshot = MenuBarOrganizerLayoutPlanner.snapshot(from: classified)
        let merged = savedLayout.mergingLiveSnapshot(snapshot)
        persistLayout(merged)
    }

    private func cancelLayoutWork() {
        layoutTask?.cancel()
        layoutTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        layoutApplier.flushPendingMouseUp()
        isApplyingLayout = false
        isRefreshingLayout = false
    }

    private func reloadSavedLayoutIfNeeded() {
        let raw = defaults.string(forKey: DefaultsKey.menuBarOrganizerLayout) ?? ""
        guard raw != lastStoredLayoutRaw else { return }
        lastStoredLayoutRaw = raw
        savedLayout = MenuBarOrganizerSavedLayout.decode(raw)
    }

    private func persistLayout(_ layout: MenuBarOrganizerSavedLayout) {
        let encoded = layout.encode()
        lastStoredLayoutRaw = encoded
        savedLayout = layout
        if defaults.string(forKey: DefaultsKey.menuBarOrganizerLayout) != encoded {
            defaults.set(encoded, forKey: DefaultsKey.menuBarOrganizerLayout)
        }
    }

    private func populateOfflinePreviews(for layout: MenuBarOrganizerSavedLayout) {
        var updated = itemPreviews
        var changed = false
        for item in layout.visible + layout.hidden + layout.alwaysHidden where updated[item.id] == nil {
            if let icon = MenuBarOrganizerLayoutApplier.appIcon(bundleID: item.identity.bundleID, pid: nil) {
                updated[item.id] = MenuBarOrganizerItemPreview(
                    image: icon,
                    isMenuBarCapture: false,
                    naturalSize: CGSize(width: 22, height: 22)
                )
                changed = true
            }
        }
        if changed { itemPreviews = updated }
    }

    private func makeLayoutAnchors() -> MenuBarOrganizerLayoutApplier.Anchors? {
        guard running, isEnabled,
              let controlWindow = control?.button?.window, controlWindow.windowNumber > 0,
              let anchor = control?.button?.window?.frame,
              let screen = controlWindow.screen ?? NSScreen.screens.first(where: {
                  $0.frame.contains(CGPoint(x: anchor.midX, y: anchor.midY))
              }),
              let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
              let hiddenID = hiddenDivider?.button?.window?.windowNumber, hiddenID > 0,
              let alwaysID = alwaysHiddenDivider?.button?.window?.windowNumber, alwaysID > 0 else {
            return nil
        }
        let display = CGDisplayBounds(displayID)
        let bar = CGRect(x: display.minX, y: display.minY + screen.frame.maxY - anchor.maxY,
                         width: display.width, height: anchor.height)
        return MenuBarOrganizerLayoutApplier.Anchors(
            displayID: displayID,
            control: CGWindowID(controlWindow.windowNumber),
            hiddenDivider: CGWindowID(hiddenID),
            alwaysHiddenDivider: CGWindowID(alwaysID),
            menuBar: bar,
            ownerPID: getpid(),
            scale: screen.backingScaleFactor
        )
    }
}
