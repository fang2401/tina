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
        let previews: [String: NSImage]
    }

    struct Anchors: Equatable, Sendable {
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

        var previews: [String: NSImage] = [:]
        var capturedByWindow: [CGWindowID: NSImage] = [:]
        if captureWindowImages, CGPreflightScreenCaptureAccess(), !classified.isEmpty {
            let scale = max(1, anchors.scale)
            let targets = classified.map(\.window)
            capturedByWindow = await Task.detached(priority: .userInitiated) {
                await Self.captureWindowPreviews(targets, scale: scale)
            }.value
        }

        for entry in classified {
            if let shot = capturedByWindow[entry.window.id] {
                previews[entry.saved.id] = shot
            } else if let fallback = appIcon(bundleID: entry.saved.identity.bundleID, pid: entry.window.pid) {
                previews[entry.saved.id] = fallback
            }
        }
        return LiveCapture(classified: classified, snapshot: Planner.snapshot(from: classified), previews: previews)
    }

    private static func captureWindowPreviews(_ targets: [Items.Window], scale: CGFloat) async -> [CGWindowID: NSImage] {
        guard let shareable = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
              !Task.isCancelled else { return [:] }
        let byID = Dictionary(shareable.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        var images: [CGWindowID: NSImage] = [:]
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
            if let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                images[candidate.id] = NSImage(cgImage: cgImage, size: candidate.frame.size)
            }
        }
        return images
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
