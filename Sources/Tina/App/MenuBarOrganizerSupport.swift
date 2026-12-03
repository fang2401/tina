// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics

enum MenuBarOrganizerMode: Equatable {
    case all
    case normalHidden
    case alwaysHidden

    var toggled: Self { self == .normalHidden ? .alwaysHidden : .normalHidden }
}

enum MenuBarOrganizerIssue: Equatable {
    case checkSystemAllowance
    case placement
}

/// A long divider's right edge stays at its slot while its left edge moves
/// off-screen. Only use the edge for the divider that is currently long.
struct MenuBarOrganizerLayout {
    let area: CGRect
    let displayMinX: CGFloat
    let control: CGRect
    let hiddenDivider: CGRect
    let alwaysHiddenDivider: CGRect?
    let protectedItem: CGRect?

    static var supportsNativeLayout: Bool {
        if #available(macOS 27, *) { return false }
        return true
    }

    var hasVisibleControl: Bool { containsSlot(control) }

    func canKeep(_ mode: MenuBarOrganizerMode) -> Bool {
        guard hasVisibleControl else { return false }
        guard mode == .normalHidden ? coversLeftOfDisplay(hiddenDivider) : containsSlot(hiddenDivider),
              hiddenDivider.maxX <= control.minX else { return false }
        if let protectedItem {
            guard containsSlot(protectedItem), hiddenDivider.maxX <= protectedItem.minX else { return false }
        }
        // The long normal divider pushes the second divider out along with
        // its section. Its location is only meaningful when that space opens again.
        if mode == .normalHidden {
            guard let alwaysHiddenDivider, containsEdge(alwaysHiddenDivider) else { return true }
            return alwaysHiddenDivider.maxX <= hiddenDivider.maxX
        }
        guard let alwaysHiddenDivider,
              mode == .alwaysHidden ? coversLeftOfDisplay(alwaysHiddenDivider) : containsSlot(alwaysHiddenDivider)
        else { return false }
        return alwaysHiddenDivider.maxX <= hiddenDivider.minX
    }

    static func hidingWidth(screenWidths: [CGFloat]) -> CGFloat {
        let widest = screenWidths.filter { $0.isFinite && $0 > 0 }.max() ?? 0
        // AppKit can normalize a requested long item. Leave room for that
        // overhead while still asking for a finite width on every display.
        return min(10_000, max(1, widest * 2))
    }

    private func coversLeftOfDisplay(_ frame: CGRect) -> Bool {
        containsEdge(frame) && frame.minX <= displayMinX
    }

    private func containsSlot(_ frame: CGRect) -> Bool {
        containsEdge(frame) && frame.minX >= area.minX
    }

    private func containsEdge(_ frame: CGRect) -> Bool {
        !frame.isEmpty && frame.maxX.isFinite && frame.minY.isFinite && frame.maxY.isFinite
            && frame.maxX > area.minX && frame.maxX <= area.maxX
            && frame.minY >= area.minY && frame.maxY <= area.maxY
    }
}
