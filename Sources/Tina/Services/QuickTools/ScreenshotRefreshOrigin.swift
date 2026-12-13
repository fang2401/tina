// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

/// Session-only provenance. An anchor used to position UI is never a capture source.
enum ScreenshotRefreshOrigin: Equatable {
    case region(displayID: CGDirectDisplayID, pixelRect: CGRect, scale: CGFloat)
    case precision(ScreenshotRegion, radius: CGFloat, p3: Bool)
    case window(id: CGWindowID, owner: pid_t, scale: CGFloat, composited: Bool = false)

    static func verifiedWindow(_ id: CGWindowID, before: pid_t?, after: pid_t?,
                               scale: CGFloat, composited: Bool = false) -> Self? {
        guard id != 0, let before, before > 0, before == after, before != getpid(),
              scale.isFinite, scale > 0 else { return nil }
        return .window(id: id, owner: before, scale: scale, composited: composited)
    }

    /// A flattened image no longer carries the layers needed for mask review.
    func forOutput(source: CGSize, output: CGSize, flattened: Bool) -> Self? {
        guard !flattened, source == output else { return nil }
        return self
    }
}
