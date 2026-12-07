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
        controlIcons(suite)
        persistentLayout(suite)
    }

    private static func persistentLayout(_ suite: TestSuite) {
        typealias ItemID = MenuBarOrganizerItemID
        typealias SavedItem = MenuBarOrganizerSavedItem
        typealias SavedLayout = MenuBarOrganizerSavedLayout
        typealias Planner = MenuBarOrganizerLayoutPlanner
        typealias Window = MenuBarOrganizerFloatingItems.Window

        let snip = SavedItem(identity: ItemID(bundleID: "com.Snipaste", itemName: "Item-0", occurrence: 0), displayName: "Snipaste")
        let clash = SavedItem(identity: ItemID(bundleID: "io.clash", itemName: "Item-0", occurrence: 0), displayName: "Clash")
        let rect = SavedItem(identity: ItemID(bundleID: "com.Rectangle", itemName: "", occurrence: 0), displayName: "Rectangle")
        let offline = SavedItem(identity: ItemID(bundleID: "com.OfflineApp", itemName: "", occurrence: 0), displayName: "Offline")

        var layout = SavedLayout(visible: [snip, clash], hidden: [rect], alwaysHidden: [offline])
        let encoded = layout.encode()
        suite.expect(!encoded.isEmpty && SavedLayout.decode(encoded) == layout,
                     "saved menu bar layout round-trips cleanly through JSON")
        suite.expect(SavedLayout.decode("not valid json").isEmpty && SavedLayout.decode("").isEmpty,
                     "empty or corrupt saved layout decodes safely to empty")

        // Moving between sections and inserting before a specific item.
        let moved = layout.moving(itemID: clash.id, to: .hidden, before: rect.id)
        suite.expect(moved.visible == [snip] && moved.hidden == [clash, rect] && moved.alwaysHidden == [offline],
                     "moving an item into another section inserts before the drop target without duplicating")
        let shifted = moved.shifting(itemID: clash.id, by: 1)
        suite.expect(shifted.hidden == [rect, clash],
                     "shifting reorders items within their section")

        // Merging a live snapshot preserves offline items in their saved sections.
        let liveSnapshot = SavedLayout(visible: [clash], hidden: [snip, rect], alwaysHidden: [])
        let merged = layout.mergingLiveSnapshot(liveSnapshot)
        suite.expect(merged.visible == [clash] && merged.hidden == [snip, rect] && merged.alwaysHidden == [offline],
                     "merging a live snapshot updates running items while keeping offline saved items")

        // Reconciling preserves saved order/sections and appends newly discovered apps.
        let newcomer = SavedItem(identity: ItemID(bundleID: "com.NewApp", itemName: "", occurrence: 0), displayName: "NewApp")
        let liveWithNew = SavedLayout(visible: [newcomer, rect, snip], hidden: [clash], alwaysHidden: [])
        let reconciled = layout.reconcilingWithLive(liveWithNew)
        suite.expect(reconciled.visible == [snip, clash, newcomer]
                         && reconciled.hidden == [rect]
                         && reconciled.alwaysHidden == [offline],
                     "reconciling keeps saved section assignments and appends newly seen items")

        // Live classification separates alwaysHidden / hidden / visible, excludes Tina, ghost items, and Clock/BentoBox.
        let ownerPID: pid_t = 42
        let menuBar = CGRect(x: 0, y: 0, width: 1800, height: 24)
        func win(_ id: CGWindowID, x: CGFloat, w: CGFloat = 32, pid: pid_t, owner: String, name: String = "", onScreen: Bool = true) -> Window {
            Window(id: id, pid: pid, name: name, owner: owner, frame: CGRect(x: x, y: 0, width: w, height: 24), onScreen: onScreen)
        }
        let windows = [
            win(1, x: 700, w: 24, pid: ownerPID, owner: "Tina"), // alwaysHiddenDivider
            win(2, x: 900, w: 24, pid: ownerPID, owner: "Tina"), // hiddenDivider
            win(3, x: 1100, w: 24, pid: ownerPID, owner: "Tina"), // control
            win(4, x: 640, pid: 101, owner: "OfflineApp"), // alwaysHidden
            win(5, x: 780, pid: 102, owner: "Rectangle"), // hidden
            win(6, x: 1020, pid: 103, owner: "Snipaste", name: "Item-0"), // visible
            win(7, x: 1200, pid: 104, owner: "ControlCenter", name: "WiFi"), // movable CC visible
            win(8, x: 1700, pid: 104, owner: "ControlCenter", name: "BentoBox-0"), // immovable
            win(9, x: 1740, w: 60, pid: 104, owner: "ControlCenter", name: "Clock"), // immovable
            win(10, x: 0, pid: 105, owner: "Ghost", onScreen: false), // unplaced ghost
        ]
        let bundles: [pid_t: String] = [
            101: "com.OfflineApp",
            102: "com.Rectangle",
            103: "com.Snipaste",
            104: "com.apple.controlcenter",
            105: "com.Ghost",
        ]
        let classified = Planner.classify(windows: windows, bundleIDs: bundles, ownerPID: ownerPID,
                                          hiddenDivider: 2, alwaysHiddenDivider: 1, menuBar: menuBar)
        let snap = Planner.snapshot(from: classified)
        suite.expect(snap.alwaysHidden.map(\.identity.bundleID) == ["com.OfflineApp"]
                         && snap.hidden.map(\.identity.bundleID) == ["com.Rectangle"]
                         && snap.visible.map(\.identity.bundleID) == ["com.Snipaste", "com.apple.controlcenter"],
                     "live classification places each movable item in its section and excludes Tina, ghosts, Clock, and BentoBox")

        // Relaxed fallback matching works even if Screen Recording changes itemName between saved and live.
        let savedWithoutName = SavedLayout(visible: [SavedItem(identity: ItemID(bundleID: "com.Snipaste", itemName: "", occurrence: 0), displayName: "Snipaste")],
                                           hidden: [], alwaysHidden: [])
        let matched = Planner.matchLiveWindows(desired: savedWithoutName, classified: classified)
        suite.expect(matched[.visible]?.map(\.id) == [6],
                     "live matching falls back to bundleID and occurrence when window title availability changes")

        // Visible items already to the right of hiddenDivider in correct order need zero moves even when sitting right of control.
        let wifi = windows[6]
        let snipWin = windows[5]
        let visibleBounds = CGFloat(924)...CGFloat.greatestFiniteMagnitude
        suite.expect(Planner.isAlreadyPlaced(wifi, leftOf: nil, in: windows, sectionBounds: visibleBounds, movingAwayIDs: [], requireAdjacent: false)
                         && Planner.isAlreadyPlaced(snipWin, leftOf: wifi, in: windows, sectionBounds: visibleBounds, movingAwayIDs: [], requireAdjacent: false),
                     "visible items already right of the divider in order are recognized as placed without unnecessary drags")

        layout = layout.removing(itemID: offline.id)
        suite.expect(layout.alwaysHidden.isEmpty, "removing an offline item drops it from the saved layout")
    }

    private static func controlIcons(_ suite: TestSuite) {
        typealias Icon = MenuBarOrganizerControlIcon
        let alwaysAvailable: (String) -> Bool = { $0 != "not.a.real.symbol" }
        suite.expect(Icon.resolvedSymbolName(for: nil, collapsed: true, exists: alwaysAvailable) == "chevron.left"
                         && Icon.resolvedSymbolName(for: "", collapsed: false, exists: alwaysAvailable) == "chevron.right"
                         && Icon.resolvedSymbolName(for: "chevron", collapsed: true, exists: alwaysAvailable) == "chevron.left",
                     "empty or default preference resolves to directional chevrons")
        suite.expect(Icon.resolvedSymbolName(for: "chevron.2", collapsed: true, exists: alwaysAvailable) == "chevron.left.2"
                         && Icon.resolvedSymbolName(for: "chevron.2", collapsed: false, exists: alwaysAvailable) == "chevron.right.2"
                         && Icon.resolvedSymbolName(for: "arrow", collapsed: true, exists: alwaysAvailable) == "arrow.left"
                         && Icon.resolvedSymbolName(for: "arrow", collapsed: false, exists: alwaysAvailable) == "arrow.right",
                     "directional presets flip between collapsed and expanded states")
        suite.expect(Icon.resolvedSymbolName(for: "ellipsis", collapsed: true, exists: alwaysAvailable) == "ellipsis"
                         && Icon.resolvedSymbolName(for: "ellipsis", collapsed: false, exists: alwaysAvailable) == "ellipsis"
                         && Icon.resolvedSymbolName(for: "dot", collapsed: true, exists: alwaysAvailable) == "circle.fill"
                         && Icon.preset(for: "dot")?.symbolConfiguration != nil,
                     "ellipsis and dot presets stay symmetrical and dot uses a compact configuration")
        suite.expect(Icon.resolvedSymbolName(for: "  star.fill \n", collapsed: true, exists: alwaysAvailable) == "star.fill"
                         && Icon.customSymbolName(for: " star.fill ") == "star.fill"
                         && Icon.customSymbolName(for: "ellipsis") == "",
                     "custom SF Symbol names are trimmed and distinguished from built-in presets")
        suite.expect(Icon.resolvedSymbolName(for: "not.a.real.symbol", collapsed: true, exists: alwaysAvailable) == "chevron.left"
                         && Icon.resolvedSymbolName(for: "not.a.real.symbol", collapsed: false, exists: alwaysAvailable) == "chevron.right",
                     "unavailable custom symbols fall back to the default chevron")
        suite.expect(Icon.allCases.allSatisfy { Icon.image(for: $0.rawValue, collapsed: true, accessibilityDescription: nil) != nil
                                                && Icon.image(for: $0.rawValue, collapsed: false, accessibilityDescription: nil) != nil },
                     "every built-in organizer control icon preset renders on this Mac")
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
