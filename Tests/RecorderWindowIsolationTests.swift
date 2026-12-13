// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics

func testRecorderWindowIsolation(_ suite: TestSuite) {
    let hidden = RecorderWindowIsolation(consentedInk: nil, protectedIDs: [2, 3])
    let shown = RecorderWindowIsolation(consentedInk: 1, protectedIDs: [2, 3])
    suite.expect(!hidden.includesInk(1, ownedByTina: true), "ink needs consent for this take")
    suite.expect(shown.includesInk(1, ownedByTina: true), "consent admits the current canvas")
    suite.expect(!shown.includesInk(1, ownedByTina: false), "another process cannot inherit consent")
    suite.expect(!RecorderWindowIsolation(consentedInk: 2, protectedIDs: [2])
        .includesInk(2, ownedByTina: true), "a protected control overrides consent")
    let laterWindows: [CGWindowID] = Array(4...103)
    suite.expect(laterWindows.allSatisfy {
        !shown.includesInk($0, ownedByTina: true) && !hidden.includesInk($0, ownedByTina: true)
    }, "new pins, editors, controls and replacement canvases stay out of an active recording")
    suite.expect(hidden.allowsSelection(4, availableID: 4), "explicit ordinary window selection works")
    suite.expect(!hidden.allowsSelection(2, availableID: 2), "a protected window cannot be recorded directly")
    suite.expect(!hidden.allowsSelection(4, availableID: nil)
        && !hidden.allowsSelection(4, availableID: 5), "lost targets cannot broaden capture")
}
