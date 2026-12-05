// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import OSLog

/// Keeps a single user-selected status item visible while its native menu is open.
@MainActor
final class MenuBarOrganizerTemporaryItem {
    typealias Items = MenuBarOrganizerFloatingItems
    enum Outcome { case completed, unavailable, cancelled, restoreFailed }

    private static let log = Logger(subsystem: "com.tina.utils", category: "MenuBarFloatingBar")
    private var cancelled = false
    private var quitDeadline: ContinuousClock.Instant?
    private var releaseDrag: (() -> Void)?
    private var press: Task<Items.Activation, Never>?

    func cancelActivation() {
        cancelled = true
        press?.cancel()
    }

    func prepareForTermination() {
        cancelActivation()
        quitDeadline = .now + .seconds(1)
    }

    func flushPendingMouseUp() {
        let release = releaseDrag
        releaseDrag = nil
        release?()
    }

    func run(item: Items.Window, section: Items.Section, control: CGWindowID, rightArea: CGRect, display: CGRect,
             isCurrent: () -> Bool, canRestore: () -> Bool) async -> Outcome {
        guard !cancelled, isCurrent() else { return .cancelled }
        guard Items.allowed, let before = Items.windows(),
              let originalNeighbor = section.restoreAnchor(for: item, in: before),
              let anchor = before.first(where: { $0.id == control && $0.pid == section.ownerPID }),
              section.hasSafeSlot(for: item, before: anchor, in: rightArea),
              await drag(item, before: anchor) else { return .unavailable }

        var outcome: Outcome = .unavailable
        if let visible = await waitForItem(item, satisfying: { item, _ in item.onScreen && rightArea.contains(item.frame) }),
           !cancelled, isCurrent() {
            let menuZone = CGRect(x: display.minX, y: display.minY, width: display.width,
                                  height: min(display.height, rightArea.height + 18))
            if let baseline = Self.interfaceWindows(pid: visible.pid, near: menuZone) {
                let task = Task.detached(priority: .userInitiated) { Items.press(visible) }
                press = task
                let pressed = await task.value
                press = nil
                if pressed == .sent {
                    outcome = .completed
                    guard await waitForInterface(pid: item.pid, near: menuZone, baseline: baseline) else {
                        Self.log.error("Cannot confirm that the status-item menu has closed")
                        return .restoreFailed
                    }
                }
            }
        }

        if await restore(item, section: section, neighbor: originalNeighbor, canRestore: canRestore) {
            return cancelled ? .cancelled : outcome
        }
        Self.log.error("Could not restore status item from its temporary visible position")
        return .restoreFailed
    }

    private func restore(_ item: Items.Window, section: Items.Section, neighbor: Items.Window,
                         canRestore: () -> Bool) async -> Bool {
        for _ in 0..<3 {
            for _ in 0..<20 where NSEvent.pressedMouseButtons != 0 || !canRestore() {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard NSEvent.pressedMouseButtons == 0, canRestore() else { return false }
            guard let windows = Items.windows() else {
                try? await Task.sleep(for: .milliseconds(95))
                continue
            }
            if NSRunningApplication(processIdentifier: item.pid) == nil { return true }
            guard let current = windows.first(where: { item.identifies($0) }),
                  let anchor = section.liveReturnAnchor(neighbor, in: windows) else { return false }
            if section.hasReturned(current, before: anchor, in: windows) { return true }
            guard await drag(current, before: anchor) else { return false }
            if await waitForItem(item, satisfying: { _, windows in
                section.hasReturned(item, before: anchor, in: windows)
            }) != nil { return true }
        }
        return NSRunningApplication(processIdentifier: item.pid) == nil
    }

    private func waitForItem(_ item: Items.Window, satisfying condition: (Items.Window, [Items.Window]) -> Bool) async -> Items.Window? {
        var prior: Items.Window?
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(45))
            guard let windows = Items.windows() else { prior = nil; continue }
            let current = windows.first(where: { item.identifies($0) })
            if let current, current == prior, condition(current, windows) { return current }
            prior = current
        }
        return nil
    }

    private func waitForInterface(pid: pid_t, near menuZone: CGRect, baseline: Set<CGWindowID>) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(120)
        var openingPolls = 12
        var closedPolls = 0
        while ContinuousClock.now < min(deadline, quitDeadline ?? deadline), NSRunningApplication(processIdentifier: pid) != nil {
            try? await Task.sleep(for: .milliseconds(70))
            guard let windows = Self.interfaceWindows(pid: pid, near: menuZone) else { closedPolls = 0; continue }
            if !windows.subtracting(baseline).isEmpty {
                openingPolls = 0
                closedPolls = 0
            } else if openingPolls > 0 {
                openingPolls -= 1
            } else if NSEvent.pressedMouseButtons == 0 {
                closedPolls += 1
                if closedPolls >= 3 { return true }
            }
        }
        return NSRunningApplication(processIdentifier: pid) == nil
    }

    private static func interfaceWindows(pid: pid_t, near menuZone: CGRect) -> Set<CGWindowID>? {
        guard let entries = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return nil }
        let popupLevel = Int(CGWindowLevelForKey(.popUpMenuWindow))
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))
        return Set(entries.compactMap { entry in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == pid,
                  let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let layer = entry[kCGWindowLayer as String] as? Int,
                  let frame = entry[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = frame["X"], let y = frame["Y"], let width = frame["Width"], let height = frame["Height"],
                  width > 0, height > 0 else { return nil }
            let rect = CGRect(x: x, y: y, width: width, height: height)
            // A layer used for native menus may have submenus farther down.
            let isMenu = layer == popupLevel && rect.maxX > menuZone.minX && rect.minX < menuZone.maxX
            let isStatusPopover = layer == statusLevel && y >= menuZone.minY + 5 && rect.intersects(menuZone)
            return isMenu || isStatusPopover ? id : nil
        })
    }

    /// WindowServer's status-item Command-drag uses an additional window ID field
    /// beyond the two public mouse-window fields. Keep it isolated to this gesture.
    private func drag(_ item: Items.Window, before anchor: Items.Window) async -> Bool {
        guard quitDeadline.map({ .now < $0 }) ?? true,
              AXIsProcessTrusted(), CGPreflightPostEventAccess(), NSEvent.pressedMouseButtons == 0,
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
        try? await Task.sleep(for: .milliseconds(50))
        flushPendingMouseUp()
        return true
    }
}
