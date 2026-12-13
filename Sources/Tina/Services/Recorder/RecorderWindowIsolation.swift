// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics

/// One take's consent. ScreenCaptureKit excludes the entire process for the
/// lifetime of a display stream, including windows created after startup.
struct RecorderWindowIsolation: Sendable {
    let consentedInk: CGWindowID?
    let protectedIDs: Set<CGWindowID>

    func includesInk(_ id: CGWindowID, ownedByTina: Bool) -> Bool {
        ownedByTina && id != kCGNullWindowID && id == consentedInk && !protectedIDs.contains(id)
    }

    /// A direct window selection can target an ordinary Tina window, but
    /// cannot bypass protection or turn into a display capture if it vanishes.
    func allowsSelection(_ id: CGWindowID, availableID: CGWindowID?) -> Bool {
        id != kCGNullWindowID && id == availableID && !protectedIDs.contains(id)
    }
}
