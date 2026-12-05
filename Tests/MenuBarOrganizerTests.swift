// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics

enum MenuBarOrganizerTests {
    static func run(_ suite: TestSuite) {
        let rightOfNotch = CGRect(x: 680, y: 876, width: 520, height: 24)
        func slot(_ x: CGFloat, _ width: CGFloat = 30, y: CGFloat = 876) -> CGRect {
            CGRect(x: x, y: y, width: width, height: 24)
        }
        func layout(control: CGRect? = nil, hidden: CGRect? = nil,
                    always: CGRect? = nil, tina: CGRect? = nil) -> MenuBarOrganizerLayout {
            MenuBarOrganizerLayout(area: rightOfNotch, displayMinX: 0,
                                   control: control ?? slot(1040), hiddenDivider: hidden ?? slot(940),
                                   alwaysHiddenDivider: always ?? slot(840), protectedItem: tina ?? slot(1100))
        }
        suite.expect(MenuBarOrganizerMode.all.toggled == .normalHidden
                         && MenuBarOrganizerMode.normalHidden.toggled == .alwaysHidden
                         && MenuBarOrganizerMode.alwaysHidden.toggled == .normalHidden,
                     "the normal toggle opens only the hidden section, not the always-hidden section")
        suite.expect(layout().canKeep(.all), "native section order leaves the organizer and Tina accessible")
        suite.expect(!layout(control: slot(890)).canKeep(.all), "refuse a separator to the right of the chevron")
        suite.expect(!layout(tina: slot(900)).canKeep(.all), "refuse a separator that would hide Tina")
        suite.expect(!layout(always: slot(980)).canKeep(.all), "refuse crossed dividers")
        suite.expect(!layout(control: slot(0, y: 0)).canKeep(.all), "refuse an unplaced or system-disallowed control")
        suite.expect(!layout(control: slot(670)).canKeep(.all), "refuse a control that overlaps the notch")
        suite.expect(layout(hidden: slot(-500, 1470), always: slot(-540)).canKeep(.normalHidden),
                     "the normal divider may cover the screen's left edge and push out the other divider")
        suite.expect(!layout(hidden: slot(-500, 1470), always: slot(1000)).canKeep(.normalHidden),
                     "the always-hidden divider cannot cross into the visible section while folded")
        suite.expect(layout(always: slot(-500, 1370)).canKeep(.alwaysHidden),
                     "the always-hidden divider alone may push left while the normal section is available")
        suite.expect(!layout().canKeep(.normalHidden) && !layout().canKeep(.alwaysHidden),
                     "restore compact layout when AppKit does not expand the requested divider")
        suite.expect(!layout(always: slot(620, 250)).canKeep(.alwaysHidden),
                     "a divider under the notch is too short if some of the display is still uncovered")
        suite.expect(!layout(control: slot(855), hidden: slot(-500, 1470)).canKeep(.normalHidden),
                     "moving the chevron into a folded section opens the bar again")
        suite.expect(MenuBarOrganizerLayout.hidingWidth(screenWidths: [1900, .nan, 2400, .infinity]) == 4800
                         && MenuBarOrganizerLayout.hidingWidth(screenWidths: [8000]) == 10_000,
                     "the longest screen controls a bounded finite spacer width")
        floatingItems(suite)
        floatingPlacement(suite)
    }

    private static func floatingItems(_ suite: TestSuite) {
        typealias Items = MenuBarOrganizerFloatingItems
        let organizerPID: pid_t = 42
        let menuBar = CGRect(x: 0, y: 100, width: 1200, height: 24)
        let section = Items.Section(hiddenDivider: 1, alwaysHiddenDivider: 2, menuBar: menuBar, ownerPID: organizerPID)
        func window(_ id: CGWindowID, x: CGFloat, y: CGFloat = 100, width: CGFloat = 24,
                    pid: pid_t = 73, onScreen: Bool = false) -> Items.Window {
            Items.Window(id: id, pid: pid, name: "item", owner: "test",
                         frame: CGRect(x: x, y: y, width: width, height: 24), onScreen: onScreen)
        }
        let hidden = window(1, x: -900, width: 2000, pid: organizerPID)
        let always = window(2, x: -1016, pid: organizerPID)
        let ordinary = window(3, x: -980)
        let next = window(4, x: -944)
        let excluded = [window(5, x: -1040), window(6, x: 1120, onScreen: true),
                        window(7, x: -980, y: 0), window(8, x: -980, pid: organizerPID),
                        window(9, x: -915), window(10, x: -1008)]
        suite.expect(section.hidden(in: [next, always, ordinary, hidden] + excluded).map(\.id) == [3, 4],
                     "floating bar orders the current display's normal hidden items and excludes both neighboring sections")
        suite.expect(section.hidden(in: [hidden, ordinary]).isEmpty,
                     "an unverified always-hidden boundary leaves the floating bar empty")
        suite.expect(section.hidden(in: [always, ordinary]).isEmpty,
                     "an unverified normal-hidden boundary leaves the floating bar empty")
        suite.expect(section.hidden(in: [hidden, window(2, x: -880, pid: organizerPID), ordinary]).isEmpty,
                     "reversed dividers leave the floating bar empty")
        suite.expect(section.hidden(in: [hidden, window(2, x: -1016), ordinary]).isEmpty,
                     "another process cannot supply the always-hidden boundary")
        suite.expect(section.hidden(in: [window(1, x: 924, pid: organizerPID), always, ordinary]).isEmpty,
                     "a compact separator means the native section is open")
        let aliased = Items.Section(hiddenDivider: 1, alwaysHiddenDivider: 1, menuBar: menuBar, ownerPID: organizerPID)
        suite.expect(aliased.hidden(in: [hidden, always, ordinary]).isEmpty,
                     "one divider cannot stand in for two section boundaries")
        suite.expect(section.restoreAnchor(for: ordinary, in: [next, always, ordinary, hidden]) == next,
                     "moving a hidden item records its immediate right neighbor for restoration")
        suite.expect(section.restoreAnchor(for: next, in: [next, always, ordinary, hidden]) == hidden,
                     "the rightmost item returns directly next to the hidden divider")
        suite.expect(section.restoreAnchor(for: ordinary, in: [next, always, hidden]) == nil,
                     "an item that disappeared after preview must never be moved")
        suite.expect(section.hasReturned(ordinary, before: next, in: [next, always, ordinary, hidden]),
                     "returning to the original immediate neighbor verifies native order")
        suite.expect(!section.hasReturned(ordinary, before: hidden, in: [next, always, ordinary, hidden]),
                     "returning anywhere in the hidden section is insufficient to verify order")
        suite.expect(section.liveReturnAnchor(next, in: [hidden, always, ordinary]) == hidden,
                     "when the original neighbor exits, fall back only to the verified hidden divider")
        let rightArea = CGRect(x: 900, y: 98, width: 300, height: 28)
        suite.expect(section.hasSafeSlot(for: ordinary, before: window(11, x: 1000, onScreen: true), in: rightArea),
                     "a temporary move can open a menu when the item fits to the right of the notch")
        suite.expect(!section.hasSafeSlot(for: ordinary, before: window(11, x: 910, onScreen: true), in: rightArea)
                     && !section.hasSafeSlot(for: ordinary, before: window(11, x: 1000), in: rightArea),
                     "refuse temporary movement that overlaps the notch or targets an offscreen anchor")
        suite.expect(Items.matches(ordinary.frame.insetBy(dx: 4, dy: 1), window: ordinary.frame),
                     "an AX status button can be inset within its window")
        suite.expect(!Items.matches(next.frame, window: ordinary.frame),
                     "adjacent items of the same size cannot share an AX match")
        suite.expect(!Items.matches(ordinary.frame.insetBy(dx: -4, dy: 0), window: ordinary.frame),
                     "an overlapping AX item wider than the status window cannot match")
    }

    private static func floatingPlacement(_ suite: TestSuite) {
        let visible = CGRect(x: -1280, y: 0, width: 1280, height: 880)
        let anchor = CGRect(x: -200, y: 880, width: 24, height: 24)
        let size = CGSize(width: 200, height: 46)
        func placement(avoiding island: CGRect? = nil, size requestedSize: CGSize? = nil) -> CGRect? {
            MenuBarOrganizerFloatingBar.placement(size: requestedSize ?? size, within: visible,
                                                   anchor: anchor, avoiding: island)
        }
        let standard = placement()
        suite.expect(standard.map { visible.contains($0) && $0.maxY < anchor.minY && $0.maxX == anchor.maxX } == true,
                     "the floating bar stays on its display to the left of the primary display")
        let island = CGRect(x: -500, y: 790, width: 260, height: 114)
        suite.expect(placement(avoiding: island).map { visible.contains($0) && !$0.intersects(island)
                         && $0.maxY == standard?.maxY } == true,
                     "the floating bar shifts along the menu bar to avoid the pinned island")
        let wideIsland = CGRect(x: visible.minX, y: 700, width: visible.width, height: 204)
        suite.expect(placement(avoiding: wideIsland).map { visible.contains($0) && $0.maxY < wideIsland.minY } == true,
                     "the floating bar moves below a pinned island that leaves no room beside it")
        suite.expect(placement(avoiding: visible) == nil,
                     "native expansion remains available when no floating bar fits around the pinned island")
        suite.expect(placement(size: CGSize(width: 4000, height: size.height)).map { visible.contains($0) } == true,
                     "a wide icon row is constrained to the current display")
    }
}
