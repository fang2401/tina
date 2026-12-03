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
    }
}
