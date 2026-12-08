// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics
import OSLog
import ScreenCaptureKit

/// Scans live menu bar status items (with optional ScreenCaptureKit icon
/// previews) and rearranges them to match a persisted layout using WindowServer
/// Command-drag events.
@MainActor
final class MenuBarOrganizerLayoutApplier {
    typealias Items = MenuBarOrganizerFloatingItems
    typealias Planner = MenuBarOrganizerLayoutPlanner

    struct LiveCapture {
        let classified: [Planner.ClassifiedItem]
        let snapshot: MenuBarOrganizerSavedLayout
        let previews: [String: MenuBarOrganizerItemPreview]
        let backdrop: MenuBarOrganizerBackdrop?
        let glyphLuminance: Double?
    }

    struct Anchors: Equatable, Sendable {
        let displayID: CGDirectDisplayID
        let control: CGWindowID
        let hiddenDivider: CGWindowID
        let alwaysHiddenDivider: CGWindowID
        let menuBar: CGRect
        let ownerPID: pid_t
        let scale: CGFloat
    }

    enum ApplyOutcome: Equatable {
        case applied
        case missingPermission
        case layoutUnavailable
        case partial
        case cancelled
    }

    private static let log = Logger(subsystem: "com.tina.utils", category: "MenuBarOrganizerLayout")
    private var releaseDrag: (() -> Void)?

    static var canMoveItems: Bool {
        AXIsProcessTrusted() && CGPreflightPostEventAccess()
    }

    func flushPendingMouseUp() {
        let release = releaseDrag
        releaseDrag = nil
        release?()
    }

    static func bundleIDMap(for windows: [Items.Window]) -> [pid_t: String] {
        var map: [pid_t: String] = [:]
        for window in windows where window.pid > 0 && map[window.pid] == nil {
            if let bundle = NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier, !bundle.isEmpty {
                map[window.pid] = bundle
            }
        }
        return map
    }

    static func appIcon(bundleID: String, pid: pid_t?) -> NSImage? {
        if let pid, let app = NSRunningApplication(processIdentifier: pid), let icon = app.icon {
            return icon
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }

    static func captureLive(anchors: Anchors, captureWindowImages: Bool) async -> LiveCapture? {
        guard let windows = Items.windows() else { return nil }
        let bundles = bundleIDMap(for: windows)
        let classified = Planner.classify(windows: windows, bundleIDs: bundles, ownerPID: anchors.ownerPID,
                                          hiddenDivider: anchors.hiddenDivider,
                                          alwaysHiddenDivider: anchors.alwaysHiddenDivider,
                                          menuBar: anchors.menuBar)
        guard !classified.isEmpty || windows.contains(where: { $0.id == anchors.hiddenDivider && $0.pid == anchors.ownerPID }) else {
            return nil
        }

        var previews: [String: MenuBarOrganizerItemPreview] = [:]
        var capturedByWindow: [CGWindowID: MenuBarOrganizerItemPreview] = [:]
        var backdrop: MenuBarOrganizerBackdrop?
        var glyphLuminance: Double?
        if captureWindowImages, CGPreflightScreenCaptureAccess(), !classified.isEmpty {
            let scale = max(1, anchors.scale)
            let targets = classified.map(\.window)
            let displayID = anchors.displayID
            let barHeight = anchors.menuBar.height
            let captured = await Task.detached(priority: .userInitiated) {
                await Self.captureWindowPreviews(targets, displayID: displayID,
                                                 menuBarHeight: barHeight, scale: scale)
            }.value
            capturedByWindow = captured.previews
            backdrop = captured.backdrop
            glyphLuminance = captured.glyphLuminance
        }

        for entry in classified {
            if let shot = capturedByWindow[entry.window.id] {
                previews[entry.saved.id] = shot
            } else if let fallback = appIcon(bundleID: entry.saved.identity.bundleID, pid: entry.window.pid) {
                previews[entry.saved.id] = MenuBarOrganizerItemPreview(
                    image: fallback,
                    isMenuBarCapture: false,
                    naturalSize: CGSize(width: 22, height: 22)
                )
            }
        }
        return LiveCapture(classified: classified, snapshot: Planner.snapshot(from: classified),
                           previews: previews, backdrop: backdrop, glyphLuminance: glyphLuminance)
    }

    private struct PreviewCaptureBundle: @unchecked Sendable {
        let previews: [CGWindowID: MenuBarOrganizerItemPreview]
        let backdrop: MenuBarOrganizerBackdrop?
        let glyphLuminance: Double?
    }

    private static func captureWindowPreviews(_ targets: [Items.Window],
                                              displayID: CGDirectDisplayID,
                                              menuBarHeight: CGFloat,
                                              scale: CGFloat) async -> PreviewCaptureBundle {
        guard let shareable = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
              !Task.isCancelled else {
            return PreviewCaptureBundle(previews: [:], backdrop: nil, glyphLuminance: nil)
        }
        let byID = Dictionary(shareable.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        var images: [CGWindowID: MenuBarOrganizerItemPreview] = [:]
        var capturedCGImages: [CGImage] = []
        for candidate in targets.prefix(48) {
            guard !Task.isCancelled else { break }
            guard let scWindow = byID[candidate.id],
                  scWindow.owningApplication?.processID == candidate.pid else { continue }
            let config = SCStreamConfiguration()
            config.width = max(1, Int(ceil(candidate.frame.width * scale)))
            config.height = max(1, Int(ceil(candidate.frame.height * scale)))
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            if let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
               MenuBarOrganizerBackdrop.hasVisiblePixels(cgImage) {
                capturedCGImages.append(cgImage)
                let nsImage = NSImage(cgImage: cgImage, size: candidate.frame.size)
                images[candidate.id] = MenuBarOrganizerItemPreview(
                    image: nsImage,
                    isMenuBarCapture: true,
                    naturalSize: candidate.frame.size
                )
            }
        }
        let glyphLuminance = MenuBarOrganizerBackdrop.averageGlyphLuminance(of: capturedCGImages)
        let backdrop = await captureMenuBarBackdrop(shareable: shareable, displayID: displayID,
                                                    menuBarHeight: menuBarHeight)
        return PreviewCaptureBundle(previews: images, backdrop: backdrop, glyphLuminance: glyphLuminance)
    }

    /// Samples the display's real menu bar color following Ice's 3-tier strategy:
    /// 1. The WindowServer `Menubar` window on the display (right quarter).
    /// 2. The Dock `Wallpaper` window on the display (top-right strip).
    /// 3. Display composite fallback excluding status/menu overlays.
    private static func captureMenuBarBackdrop(shareable: SCShareableContent,
                                               displayID: CGDirectDisplayID,
                                               menuBarHeight: CGFloat) async -> MenuBarOrganizerBackdrop? {
        guard !Task.isCancelled else { return nil }
        let displayBounds = CGDisplayBounds(displayID)
        let containment = displayBounds.insetBy(dx: -2, dy: -2)
        let mainMenuLayer = Int(CGWindowLevelForKey(.mainMenuWindow))

        // Tier 1: WindowServer Menubar window (exact native menu bar surface).
        if let menuBarWindow = shareable.windows.first(where: { win in
            win.isOnScreen
                && win.windowLayer == mainMenuLayer
                && win.title == "Menubar"
                && win.frame.width >= 100 && win.frame.height >= 4
                && containment.contains(win.frame)
        }) {
            let w = menuBarWindow.frame.width
            let h = menuBarWindow.frame.height
            let rect = CGRect(x: (w * 0.75).rounded(.down), y: 0,
                              width: max(16, (w * 0.25).rounded(.down)),
                              height: min(4, h))
            if let sampled = await sampleWindowStrip(menuBarWindow, localRect: rect, source: .menuBarWindow) {
                return sampled
            }
        }

        // Tier 2: Dock Wallpaper window (top-right strip).
        if let wallpaperWindow = shareable.windows.first(where: { win in
            win.owningApplication?.bundleIdentifier == "com.apple.dock"
                && win.title?.hasPrefix("Wallpaper") == true
                && win.frame.width >= 100 && win.frame.height >= 4
                && containment.contains(win.frame)
        }) {
            let w = wallpaperWindow.frame.width
            let h = wallpaperWindow.frame.height
            let rect = CGRect(x: (w * 0.50).rounded(.down), y: 0,
                              width: max(16, (w * 0.50).rounded(.down)),
                              height: min(4, h))
            if let sampled = await sampleWindowStrip(wallpaperWindow, localRect: rect, source: .desktopWallpaper) {
                return sampled
            }
        }

        // Tier 3: Display composite fallback excluding status/menu windows.
        guard let display = shareable.displays.first(where: { $0.displayID == displayID }) ?? shareable.displays.first else {
            return nil
        }
        let excluded = shareable.windows.filter { $0.windowLayer >= mainMenuLayer }
        let displayWidth = CGFloat(display.width)
        let displayHeight = CGFloat(display.height)
        guard displayWidth >= 100, displayHeight >= 24 else { return nil }
        let stripHeight = min(max(20, menuBarHeight), displayHeight)
        let sampleRect = CGRect(
            x: (displayWidth * 0.62).rounded(.down),
            y: 0,
            width: max(40, (displayWidth * 0.34).rounded(.down)),
            height: stripHeight
        )
        let config = SCStreamConfiguration()
        config.sourceRect = sampleRect
        config.width = 32
        config.height = 4
        config.showsCursor = false
        config.colorSpaceName = CGColorSpace.sRGB
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        guard let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else {
            return nil
        }
        return MenuBarOrganizerBackdrop.averageColor(from: cgImage, source: .displayComposite)
    }

    private static func sampleWindowStrip(_ window: SCWindow,
                                          localRect: CGRect,
                                          source: MenuBarOrganizerBackdrop.Source) async -> MenuBarOrganizerBackdrop? {
        guard !Task.isCancelled else { return nil }
        let config = SCStreamConfiguration()
        config.sourceRect = localRect
        config.width = 32
        config.height = 4
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.colorSpaceName = CGColorSpace.sRGB
        let filter = SCContentFilter(desktopIndependentWindow: window)
        guard let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else {
            return nil
        }
        return MenuBarOrganizerBackdrop.averageColor(from: cgImage, source: source)
    }

    /// Rearranges live menu bar items to match `desired` across the three
    /// organizer sections. Caller must ensure the organizer is expanded (`.all`)
    /// so all dividers are compact and on-screen.
    func apply(desired: MenuBarOrganizerSavedLayout, anchors: Anchors) async -> ApplyOutcome {
        guard !desired.isEmpty else { return .applied }
        guard Self.canMoveItems else { return .missingPermission }
        guard let initialWindows = Items.windows() else { return .layoutUnavailable }

        let bundles = Self.bundleIDMap(for: initialWindows)
        let classified = Planner.classify(windows: initialWindows, bundleIDs: bundles, ownerPID: anchors.ownerPID,
                                          hiddenDivider: anchors.hiddenDivider,
                                          alwaysHiddenDivider: anchors.alwaysHiddenDivider,
                                          menuBar: anchors.menuBar)
        guard !classified.isEmpty else { return .applied }

        let matchedBySection = Planner.matchLiveWindows(desired: desired, classified: classified)
        let targetSectionByID: [CGWindowID: MenuBarOrganizerSection] = {
            var map: [CGWindowID: MenuBarOrganizerSection] = [:]
            for (section, list) in matchedBySection {
                for window in list { map[window.id] = section }
            }
            return map
        }()

        var hadFailure = false

        // Process sections right-to-left: visible -> hidden -> alwaysHidden.
        // Within each section, anchor items right-to-left using drag(leftOf:).
        let sectionOrder: [MenuBarOrganizerSection] = [.visible, .hidden, .alwaysHidden]
        for section in sectionOrder {
            guard !Task.isCancelled else { return .cancelled }
            let sectionTargets = matchedBySection[section] ?? []
            guard !sectionTargets.isEmpty else { continue }

            guard let fresh = Items.windows(),
                  let controlWin = fresh.first(where: { $0.id == anchors.control && $0.pid == anchors.ownerPID }),
                  let hiddenWin = fresh.first(where: { $0.id == anchors.hiddenDivider && $0.pid == anchors.ownerPID }),
                  let alwaysWin = fresh.first(where: { $0.id == anchors.alwaysHiddenDivider && $0.pid == anchors.ownerPID }) else {
                return .layoutUnavailable
            }

            var currentAnchorID: CGWindowID?
            let fallbackAnchorID: CGWindowID
            switch section {
            case .visible:
                currentAnchorID = nil
                fallbackAnchorID = controlWin.id
            case .hidden:
                currentAnchorID = hiddenWin.id
                fallbackAnchorID = hiddenWin.id
            case .alwaysHidden:
                currentAnchorID = alwaysWin.id
                fallbackAnchorID = alwaysWin.id
            }

            let movingAwayIDs = Set(targetSectionByID.compactMap { id, dest in dest != section ? id : nil })

            for target in sectionTargets.reversed() {
                guard !Task.isCancelled else { return .cancelled }
                guard await waitForMouseRelease() else { return .cancelled }
                guard let live = Items.windows(),
                      let currentItem = live.first(where: { target.identifies($0) }),
                      let liveHidden = live.first(where: { $0.id == anchors.hiddenDivider && $0.pid == anchors.ownerPID }),
                      let liveAlways = live.first(where: { $0.id == anchors.alwaysHiddenDivider && $0.pid == anchors.ownerPID }),
                      let liveFallback = live.first(where: { $0.id == fallbackAnchorID }) else {
                    hadFailure = true
                    continue
                }
                let orderAnchor = currentAnchorID.flatMap { id in live.first(where: { $0.id == id }) }
                let dragAnchor = orderAnchor ?? liveFallback

                let bounds = Self.sectionBounds(for: section, hidden: liveHidden, always: liveAlways)
                let requireAdjacent = section != .visible

                if Planner.isAlreadyPlaced(currentItem, leftOf: orderAnchor, in: live,
                                           sectionBounds: bounds, movingAwayIDs: movingAwayIDs,
                                           requireAdjacent: requireAdjacent) {
                    currentAnchorID = currentItem.id
                    continue
                }

                var moved = false
                for _ in 0..<2 {
                    guard !Task.isCancelled else { return .cancelled }
                    guard await drag(currentItem, before: dragAnchor) else { break }
                    if await waitForPlacement(item: currentItem, orderAnchorID: orderAnchor?.id ?? dragAnchor.id,
                                              section: section, anchors: anchors,
                                              movingAwayIDs: movingAwayIDs, requireAdjacent: requireAdjacent) {
                        moved = true
                        break
                    }
                }
                if moved {
                    currentAnchorID = currentItem.id
                } else {
                    Self.log.notice("Could not place status item \(currentItem.owner, privacy: .public) into \(section.rawValue, privacy: .public)")
                    hadFailure = true
                }
            }
        }

        return hadFailure ? .partial : .applied
    }

    private static func sectionBounds(for section: MenuBarOrganizerSection,
                                      hidden: Items.Window,
                                      always: Items.Window) -> ClosedRange<CGFloat> {
        switch section {
        case .visible:
            return hidden.frame.maxX...CGFloat.greatestFiniteMagnitude
        case .hidden:
            return always.frame.maxX...max(always.frame.maxX, hidden.frame.minX)
        case .alwaysHidden:
            return -CGFloat.greatestFiniteMagnitude...always.frame.minX
        }
    }

    private func waitForMouseRelease() async -> Bool {
        for _ in 0..<40 {
            if Task.isCancelled { return false }
            if NSEvent.pressedMouseButtons == 0 { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return NSEvent.pressedMouseButtons == 0
    }

    private func waitForPlacement(item: Items.Window, orderAnchorID: CGWindowID,
                                  section: MenuBarOrganizerSection, anchors: Anchors,
                                  movingAwayIDs: Set<CGWindowID>, requireAdjacent: Bool) async -> Bool {
        for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(45))
            if Task.isCancelled { return false }
            guard let live = Items.windows(),
                  let currentItem = live.first(where: { item.identifies($0) }),
                  let anchor = live.first(where: { $0.id == orderAnchorID }),
                  let liveHidden = live.first(where: { $0.id == anchors.hiddenDivider && $0.pid == anchors.ownerPID }),
                  let liveAlways = live.first(where: { $0.id == anchors.alwaysHiddenDivider && $0.pid == anchors.ownerPID }) else {
                continue
            }
            let bounds = Self.sectionBounds(for: section, hidden: liveHidden, always: liveAlways)
            if Planner.isAlreadyPlaced(currentItem, leftOf: anchor, in: live,
                                       sectionBounds: bounds, movingAwayIDs: movingAwayIDs,
                                       requireAdjacent: requireAdjacent) {
                return true
            }
        }
        return false
    }

    /// Posts WindowServer's Command-drag event sequence to move `item` directly
    /// to the left of `anchor`. Mirrors MenuBarOrganizerTemporaryItem.drag.
    private func drag(_ item: Items.Window, before anchor: Items.Window) async -> Bool {
        guard !Task.isCancelled, Self.canMoveItems, NSEvent.pressedMouseButtons == 0,
              let windowField = CGEventField(rawValue: 0x33),
              let source = CGEventSource(stateID: .hidSystemState) else { return false }
        let point = CGPoint(x: anchor.frame.minX, y: anchor.frame.midY)
        guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: .left) else { return false }
        source.localEventsSuppressionInterval = 0
        down.flags = [.maskCommand]
        up.flags = []
        for (event, window) in [(down, item.id), (up, anchor.id)] {
            let value = Int64(window)
            event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: value)
            event.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: value)
            event.setIntegerValueField(windowField, value: value)
        }
        releaseDrag = {
            up.post(tap: .cghidEventTap)
            up.postToPid(item.pid)
        }
        down.post(tap: .cghidEventTap)
        down.postToPid(item.pid)
        try? await Task.sleep(for: .milliseconds(55))
        flushPendingMouseUp()
        return true
    }
}
