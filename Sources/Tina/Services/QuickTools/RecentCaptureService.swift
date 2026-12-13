// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import AVFoundation
import Carbon.HIToolbox
import ImageIO
import SwiftUI

/// A bounded, on-demand list of captures. Screenshots live in this cache so
/// copy-only captures can return after their preview closes. Recordings keep
/// only their file path and a small thumbnail, never a second video copy.
final class RecentCaptureService: ObservableObject {
    static let shared = RecentCaptureService()

    @Published private(set) var entries: [RecentCaptureEntry] = []
    @Published private(set) var shortcutRegistrationFailed = false

    private let manager = FileManager.default
    private let hotkey = QuickToolHotkey(id: 21)
    private let queue = DispatchQueue(label: "com.tina.utils.recent-captures",
                                      qos: .utility)
    private let generationLock = NSLock()
    private let thumbnailCache = NSCache<NSString, NSImage>()
    private lazy var store = RecentCaptureStore(directoryURL: root)
    // Provenance never enters the on-disk index. An old UI anchor cannot authorize a capture.
    @Published private var sources: [UUID: ScreenshotRefreshOrigin] = [:]
    private var clearGeneration = 0
    private var screenshotGeneration = 0

    func invalidatePendingScreenshots() {
        generationLock.withLock { screenshotGeneration &+= 1 }
        sources.removeAll()
    }

    private func currentScreenshotGeneration() -> Int {
        generationLock.withLock { screenshotGeneration }
    }
    private var panel: NSPanel?
    private var panelKeyMonitor: Any?
    private var panelLocalClickMonitor: Any?
    private var panelGlobalClickMonitor: Any?
    private var panelActivationObserver: NSObjectProtocol?

    private init() {
        thumbnailCache.countLimit = ScreenshotSupport.recentCaptureLimit
        hotkey.onPress = { [weak self] in self?.showHistoryWindow() }
        reload()
    }

    func syncWithPreferences() {
        let available = AppFeature.screenshot.isAvailable || AppFeature.screenRecorder.isAvailable
        let enabled = available
            && UserDefaults.standard.bool(forKey: DefaultsKey.recentCapturesShortcutEnabled)
        let shortcut = GlobalShortcut.saved(for: DefaultsKey.recentCapturesShortcut,
                                            fallback: .recentCapturesDefault)
        shortcutRegistrationFailed = !hotkey.sync(enabled: enabled, shortcut: shortcut,
                                                  storageKey: DefaultsKey.recentCapturesShortcut)
        if !available { hideHistoryWindow() }
    }

    func suspend() {
        hotkey.unregister()
        hideHistoryWindow()
    }

    // MARK: - History palette

    func showHistoryWindow() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.showHistoryWindow() }
            return
        }
        guard AppFeature.screenshot.isAvailable || AppFeature.screenRecorder.isAvailable else {
            return
        }
        let anchor = NSApp.keyWindow?.isVisible == true ? NSApp.keyWindow : nil
        let panel = ensurePanel()
        reload()
        position(panel, over: anchor)
        installPanelMonitors(for: panel)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
    }

    func hideHistoryWindow() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.hideHistoryWindow() }
            return
        }
        removePanelMonitors()
        // Ordering out alone keeps the confirmation attached for the next opening.
        if let panel, let sheet = panel.attachedSheet { panel.endSheet(sheet) }
        panel?.orderOut(nil)
    }

    private final class KeyableHistoryPanel: OverlayPanel {
        override var canBecomeKey: Bool { true }
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = KeyableHistoryPanel(
            contentRect: NSRect(x: 0, y: 0, width: 468, height: 360),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.title = FeatureStrings.recentCaptures(L10n.shared.language).title
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        // The palette is summoned from other apps. A panel that hides on deactivate
        // stays off screen until this app activates, so it would appear late.
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingController(rootView: RecentCapturesWindowView(
            onClose: { [weak self] in self?.hideHistoryWindow() }))
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel, over anchor: NSWindow?) {
        panel.contentViewController?.view.layoutSubtreeIfNeeded()
        let size = panel.contentViewController?.view.fittingSize
            ?? NSSize(width: 468, height: 360)
        let screen = anchor?.screen?.visibleFrame ?? NSScreen.pointerVisibleFrame
        let center = anchor.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
            ?? CGPoint(x: screen.midX, y: screen.midY)
        let x = min(max(center.x - size.width / 2, screen.minX + 16),
                    screen.maxX - size.width - 16)
        let y = min(max(center.y - size.height / 2, screen.minY + 16),
                    screen.maxY - size.height - 16)
        panel.setFrame(NSRect(origin: CGPoint(x: x, y: y), size: size),
                       display: true,
                       animate: false)
    }

    private func refreshPanelLayout() {
        guard let panel, panel.isVisible else { return }
        panel.contentViewController?.view.layoutSubtreeIfNeeded()
        let size = panel.contentViewController?.view.fittingSize ?? panel.frame.size
        let screen = panel.screen?.visibleFrame ?? NSScreen.pointerVisibleFrame
        var frame = panel.frame
        frame.origin.y = min(max(frame.maxY - size.height, screen.minY + 16),
                             screen.maxY - size.height - 16)
        frame.origin.x = min(max(frame.origin.x, screen.minX + 16),
                             screen.maxX - size.width - 16)
        frame.size = size
        panel.setFrame(frame, display: true, animate: false)
    }

    private func installPanelMonitors(for panel: NSPanel) {
        removePanelMonitors()
        panelKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self, weak panel] event in
            guard event.window === panel else { return event }
            if Int(event.keyCode) == kVK_Escape {
                self?.hideHistoryWindow()
                return nil
            }
            return event
        }
        panelLocalClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel] event in
                // The Clear history confirmation is a sheet, a window of its own
                // attached to the palette. Hiding on a click there closed the
                // palette before the button could act (issue #3380).
                if event.window !== panel, event.window?.sheetParent !== panel {
                    self?.hideHistoryWindow()
                }
                return event
            }
        panelGlobalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.hideHistoryWindow()
            }
        panelActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication,
                      app.bundleIdentifier != Bundle.main.bundleIdentifier,
                      app.bundleIdentifier != AssistiveKeyboard.bundleID
                else { return }
                self?.hideHistoryWindow()
            }
    }

    private func removePanelMonitors() {
        if let panelKeyMonitor { NSEvent.removeMonitor(panelKeyMonitor) }
        if let panelLocalClickMonitor { NSEvent.removeMonitor(panelLocalClickMonitor) }
        if let panelGlobalClickMonitor { NSEvent.removeMonitor(panelGlobalClickMonitor) }
        if let panelActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(panelActivationObserver)
        }
        panelKeyMonitor = nil
        panelLocalClickMonitor = nil
        panelGlobalClickMonitor = nil
        panelActivationObserver = nil
    }

    private var root: URL? {
        guard let base = manager.urls(for: .cachesDirectory, in: .userDomainMask).first,
              let bundleID = Bundle.main.bundleIdentifier
        else { return nil }
        return base
            .appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("RecentCaptures", isDirectory: true)
    }

    func reload() {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            self.pruneMissingEntries()
            self.store.persist()
            self.publish()
        }
    }

    func recordScreenshot(_ capture: ScreenshotSelectionController.Capture,
                          isCurrent: (() -> Bool)? = nil,
                          completion: ((Bool) -> Void)? = nil) {
        let generation = currentScreenshotGeneration()
        let id = UUID()
        let screenshotName = "\(id.uuidString).png"
        let thumbnailName = "\(id.uuidString)-thumbnail.png"
        let entry = RecentCaptureEntry(
            id: id,
            kind: .screenshot,
            createdAt: Date(),
            screenshotName: screenshotName,
            recordingPath: nil,
            thumbnailName: thumbnailName,
            scale: Double(capture.scale),
            anchorX: Double(capture.anchorRect.origin.x),
            anchorY: Double(capture.anchorRect.origin.y),
            anchorWidth: Double(capture.anchorRect.width),
            anchorHeight: Double(capture.anchorRect.height))
        let origin = capture.pinDocument == nil ? capture.refreshOrigin : nil
        let image = capture.image
        let scale = capture.scale

        queue.async { [weak self] in
            var persisted = false
            defer {
                let result = persisted
                DispatchQueue.main.async { [weak self] in
                    if result, let self, let origin, self.currentScreenshotGeneration() == generation,
                       self.entries.contains(entry), AppFeature.screenshot.isAvailable {
                        self.sources[id] = origin
                    }
                    completion?(result)
                }
            }
            guard let self, let root = self.root, self.currentScreenshotGeneration() == generation else { return }
            guard self.store.loadIfNeeded() else { return }
            do {
                guard let full = ScreenshotRenderer.pngData(from: image, scale: scale),
                      let smallImage = Self.thumbnail(from: image),
                      let small = ScreenshotRenderer.pngData(from: smallImage, scale: 1)
                else { return }
                guard self.currentScreenshotGeneration() == generation else { return }
                if let isCurrent, !DispatchQueue.main.sync(execute: isCurrent) { return }
                let screenshotURL = root.appendingPathComponent(screenshotName)
                let thumbnailURL = root.appendingPathComponent(thumbnailName)
                defer {
                    if !persisted {
                        try? self.manager.removeItem(at: screenshotURL)
                        try? self.manager.removeItem(at: thumbnailURL)
                    }
                }
                try RecentCaptureStore.write(full, to: screenshotURL)
                try RecentCaptureStore.write(small, to: thumbnailURL)

                // Invalidation and clear take the same lock. Never wait for
                // main or invoke caller code while holding it.
                func commit() -> Bool {
                    self.generationLock.withLock {
                        guard self.screenshotGeneration == generation else { return false }
                        return self.prepend(entry)
                    }
                }
                if let isCurrent {
                    // Automation cancellation runs on main. Keep its last
                    // check and the index commit in one turn of that queue.
                    persisted = DispatchQueue.main.sync { isCurrent() && commit() }
                } else {
                    persisted = commit()
                }
            } catch {
                return
            }
        }
    }

    func recordRecording(at url: URL, audioOnly: Bool = false) {
        guard RecentCaptureStore.isRegularFile(url) else { return }
        let id = UUID()
        let thumbnailName = "\(id.uuidString)-thumbnail.png"
        let createdAt = Date()
        let generation = currentClearGeneration()

        Task { @MainActor [weak self] in
            let thumbnail = audioOnly ? nil : await Self.recordingThumbnail(at: url)
            self?.storeRecording(at: url, id: id, createdAt: createdAt,
                                 thumbnailName: thumbnailName, thumbnail: thumbnail,
                                 generation: generation, audioOnly: audioOnly)
        }
    }

    private func storeRecording(at url: URL,
                                id: UUID,
                                createdAt: Date,
                                thumbnailName: String,
                                thumbnail: CGImage?,
                                generation: Int, audioOnly: Bool) {
        queue.async { [weak self] in
            guard let self, self.currentClearGeneration() == generation,
                  let root = self.root, RecentCaptureStore.isRegularFile(url) else { return }
            guard self.store.loadIfNeeded() else { return }
            var storedThumbnail: String?
            if let thumbnail,
               let data = ScreenshotRenderer.pngData(from: thumbnail, scale: 1),
               (try? RecentCaptureStore.write(data, to: root.appendingPathComponent(thumbnailName))) != nil {
                storedThumbnail = thumbnailName
            }
            guard self.currentClearGeneration() == generation else {
                if let storedThumbnail {
                    try? self.manager.removeItem(
                        at: root.appendingPathComponent(storedThumbnail))
                }
                return
            }
            let entry = RecentCaptureEntry(
                id: id,
                kind: .recording,
                createdAt: createdAt,
                screenshotName: nil,
                recordingPath: url.standardizedFileURL.path,
                thumbnailName: storedThumbnail,
                scale: nil,
                anchorX: nil,
                anchorY: nil,
                anchorWidth: nil,
                anchorHeight: nil,
                audioOnly: audioOnly)
            self.prepend(entry)
        }
    }

    func removeScreenshots(_ targets: [RecentCaptureEntry], completion: @escaping (Bool) -> Void) {
        let generation = currentScreenshotGeneration()
        queue.async {
            let previous = self.store.entries
            let removed = self.generationLock.withLock {
                guard self.screenshotGeneration == generation else { return false }
                return self.store.removeScreenshots(targets)
            }
            // Cleanup can fail after the index commits. Publish the actual committed state.
            if previous != self.store.entries {
                for entry in targets {
                    if let name = entry.thumbnailName { self.thumbnailCache.removeObject(forKey: name as NSString) }
                }
                self.publish()
            }
            DispatchQueue.main.async { completion(removed) }
        }
    }

    func remove(_ entry: RecentCaptureEntry) {
        sources[entry.id] = nil
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            guard self.store.entries.contains(where: { $0.id == entry.id }) else { return }
            self.store.entries.removeAll { $0.id == entry.id }
            self.store.persist()
            self.publish()
        }
    }

    func clear() {
        sources.removeAll()
        generationLock.lock()
        screenshotGeneration &+= 1
        clearGeneration &+= 1
        generationLock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            guard self.store.loadIfNeeded() else { return }
            self.store.entries.removeAll()
            self.store.persist()
            self.thumbnailCache.removeAllObjects()
            self.publish()
        }
    }

    func thumbnail(for entry: RecentCaptureEntry) -> NSImage? {
        guard let name = entry.thumbnailName, Self.isSafeName(name), let root else { return nil }
        let key = name as NSString
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        guard let image = NSImage(contentsOf: root.appendingPathComponent(name)) else { return nil }
        thumbnailCache.setObject(image, forKey: key)
        return image
    }

    @MainActor
    func original(_ entry: RecentCaptureEntry) async -> CGImage? {
        guard AppFeature.screenshot.isAvailable, entries.contains(entry) else { return nil }
        let generation = currentScreenshotGeneration()
        let image: CGImage? = await withCheckedContinuation { continuation in
            loadOriginal(entry, generation: generation, continuation: continuation)
        }
        guard !Task.isCancelled, generation == currentScreenshotGeneration(),
              AppFeature.screenshot.isAvailable, entries.contains(entry) else { return nil }
        return image
    }

    private func loadOriginal(_ entry: RecentCaptureEntry, generation: Int,
                              continuation: CheckedContinuation<CGImage?, Never>) {
        queue.async { [weak self] in
            guard let self, self.currentScreenshotGeneration() == generation, self.store.entries.contains(entry) else {
                continuation.resume(returning: nil)
                return
            }
            continuation.resume(returning: self.loadScreenshot(entry)?.image)
        }
    }

    func hasSource(_ entry: RecentCaptureEntry) -> Bool {
        sources[entry.id] != nil && entries.contains(entry)
    }

    @MainActor
    func recapture(_ entry: RecentCaptureEntry) {
        guard AppFeature.screenshot.isAvailable, hasSource(entry) else { return }
        guard CGPreflightScreenCaptureAccess() else { Permissions.shared.requestScreenRecording(); return }
        hideHistoryWindow()
        appDelegate()?.closePopover()
        let generation = currentScreenshotGeneration()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard AppFeature.screenshot.isAvailable, generation == self.currentScreenshotGeneration(),
                  self.entries.contains(entry), let source = self.sources[entry.id],
                  CGPreflightScreenCaptureAccess() else { return }
            let layout = ScreenshotRegionDisplay.connected
            switch source {
            case let .region(id, pixels, scale):
                if let region = ScreenshotRegion.crop(displayID: id, pixels: pixels, scale: scale, layout: layout) {
                    ScreenshotPrecisionCapture.captureFixed(region.rect, displayID: id)
                    return
                }
            case let .precision(region, radius, _) where region.layout == layout:
                ScreenshotPrecisionCapture.captureFixed(region.rect, displayID: region.display.id, radius: radius)
                return
            case let .window(id, owner, _, _) where ScreenshotPrecisionCapture.owner(id) == owner:
                ScreenshotPrecisionCapture.captureWindow(id)
                return
            default: break
            }
            QuickToolHUD.show(icon: "camera.viewfinder", message: FeatureStrings.screenshot(L10n.shared.language).captureFailed)
        }
    }

    func open(_ entry: RecentCaptureEntry) {
        hideHistoryWindow()
        switch entry.kind {
        case .screenshot:
            restoreScreenshot(entry)
        case .recording:
            guard let url = entry.recordingURL, RecentCaptureStore.isRegularFile(url) else {
                remove(entry)
                NSSound.beep()
                return
            }
            appDelegate()?.closePopover()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func restoreScreenshot(_ entry: RecentCaptureEntry, pin: Bool = false) {
        guard AppFeature.screenshot.isAvailable else { return }
        let generation = currentScreenshotGeneration()
        if pin { hideHistoryWindow() }
        queue.async { [weak self] in
            guard let self, let capture = self.loadScreenshot(entry) else {
                DispatchQueue.main.async { [weak self] in
                    self?.remove(entry)
                    NSSound.beep()
                }
                return
            }
            DispatchQueue.main.async {
                appDelegate()?.closePopover()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard AppFeature.screenshot.isAvailable, self.currentScreenshotGeneration() == generation else { return }
                    if pin {
                        ScreenshotWorkspaceAction.pin(.init(image: capture.image, scale: capture.scale))
                    } else {
                        ScreenshotService.shared.restorePreview(capture)
                    }
                }
            }
        }
    }

    private func loadScreenshot(_ entry: RecentCaptureEntry)
        -> ScreenshotSelectionController.Capture? {
        guard entry.kind == .screenshot,
              let name = entry.screenshotName,
              Self.isSafeName(name),
              let root,
              RecentCaptureStore.isRegularFile(root.appendingPathComponent(name)),
              let scale = entry.scale,
              scale.isFinite, scale > 0,
              let source = CGImageSourceCreateWithURL(
                root.appendingPathComponent(name) as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateImageAtIndex(
                source, 0,
                [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        let anchor = CGRect(
            x: entry.anchorX ?? 0,
            y: entry.anchorY ?? 0,
            width: entry.anchorWidth ?? 0,
            height: entry.anchorHeight ?? 0)
        return ScreenshotSelectionController.Capture(
            image: image, scale: CGFloat(scale), anchorRect: anchor)
    }

    private func pruneMissingEntries() {
        var kept: [RecentCaptureEntry] = []
        for entry in store.entries where entryExists(entry) {
            kept.append(entry)
        }
        let keepIDs = cappedIDs(for: kept)
        store.entries = kept.filter { keepIDs.contains($0.id) }
    }

    @discardableResult
    private func prepend(_ entry: RecentCaptureEntry) -> Bool {
        let previousEntries = store.entries
        if let path = entry.recordingPath,
           let previous = store.entries.first(where: { $0.recordingPath == path }) {
            store.entries.removeAll { $0.id == previous.id }
        }
        store.entries.append(entry)
        store.entries.sort { $0.createdAt > $1.createdAt }
        let keepIDs = cappedIDs(for: store.entries)
        store.entries.removeAll { !keepIDs.contains($0.id) }
        guard keepIDs.contains(entry.id), store.persist() else {
            store.entries = previousEntries
            return false
        }
        publish()
        return true
    }

    private func entryExists(_ entry: RecentCaptureEntry) -> Bool {
        switch entry.kind {
        case .screenshot:
            guard let name = entry.screenshotName, Self.isSafeName(name), let root else { return false }
            return RecentCaptureStore.isRegularFile(root.appendingPathComponent(name))
        case .recording:
            guard let url = entry.recordingURL else { return false }
            return RecentCaptureStore.isRegularFile(url)
        }
    }

    private func cappedIDs(for entries: [RecentCaptureEntry]) -> Set<UUID> {
        var screenshotBytes: [UUID: Int64] = [:]
        if let root {
            for entry in entries where entry.kind == .screenshot {
                guard let name = entry.screenshotName, Self.isSafeName(name),
                      let size = try? root.appendingPathComponent(name).resourceValues(
                        forKeys: [.fileSizeKey]).fileSize
                else { continue }
                screenshotBytes[entry.id] = Int64(size)
            }
        }
        return Set(ScreenshotSupport.cappedRecentCaptureIDs(
            entries.map(\.id), screenshotBytes: screenshotBytes))
    }

    private func publish() {
        let value = store.entries
        DispatchQueue.main.async { [weak self] in
            self?.sources = self?.sources.filter { id, _ in value.contains { $0.id == id } } ?? [:]
            self?.entries = value
            DispatchQueue.main.async { [weak self] in self?.refreshPanelLayout() }
        }
    }

    private func currentClearGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return clearGeneration
    }

    private static func isSafeName(_ name: String) -> Bool {
        !name.isEmpty && name == URL(fileURLWithPath: name).lastPathComponent
    }

    private static func thumbnail(from image: CGImage) -> CGImage? {
        let maximum = CGFloat(360)
        let longest = CGFloat(max(image.width, image.height))
        let factor = min(1, maximum / max(1, longest))
        let width = max(1, Int((CGFloat(image.width) * factor).rounded()))
        let height = max(1, Int((CGFloat(image.height) * factor).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private static func recordingThumbnail(at url: URL) async -> CGImage? {
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 360,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 360, height: 360)
        return try? await generator.image(at: .zero).image
    }
}
