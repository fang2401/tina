// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

/// Pinned to the original layout so unplugging a display cannot retarget a job.
extension ScreenshotTriggerRegion {

    static func key(_ screen: NSScreen) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(screen.displayID)?.takeRetainedValue()
        else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    init(screen: NSScreen, rect: CGRect) {
        self.init(display: Self.key(screen), frame: screen.frame, rect: rect, scale: screen.backingScaleFactor)
    }

    var screen: NSScreen? {
        NSScreen.screens.first { matches(display: Self.key($0), frame: $0.frame, scale: $0.backingScaleFactor) }
    }

    static var layout: [Self] {
        NSScreen.screens.map { Self(screen: $0, rect: $0.frame) }
    }

    @MainActor static func capture(_ region: Self?, all: Bool, separate: Bool,
                                   includePointer: Bool?) async -> [ScreenshotSelectionController.Capture]? {
        guard !Task.isCancelled, CGPreflightScreenCaptureAccess() else { return nil }
        let defaults = UserDefaults.standard
        let hide = defaults.bool(forKey: DefaultsKey.screenshotHideTinaWindows)
        let pointer = includePointer ?? defaults.bool(forKey: DefaultsKey.screenshotIncludePointer)
        let ids = ScreenshotService.shared.protectedWindowIDsForCapture(honoursVisibilityPreference: true)
        if !all && !separate {
            guard let region, let screen = region.screen, region.valid else { return nil }
            let scale = screen.backingScaleFactor
            let pixels = CGRect(x: (region.rect.minX - region.frame.minX) * scale,
                                y: (region.frame.maxY - region.rect.maxY) * scale,
                                width: region.rect.width * scale, height: region.rect.height * scale)
            guard let image = await ScreenshotCaptureEngine.captureDisplayRegion(
                displayID: screen.displayID, pixelRect: pixels, includePointer: pointer,
                hideTinaWindows: hide, protectedWindowIDs: ids),
                !Task.isCancelled, region.screen?.displayID == screen.displayID else { return nil }
            return [.init(image: image, scale: scale, anchorRect: region.rect)]
        }
        let screens = NSScreen.screens
        let snapshot = layout
        guard !screens.isEmpty, snapshot.allSatisfy(\.valid),
              screens.reduce(CGFloat.zero, { $0 + $1.frame.width * $1.frame.height
                  * $1.backingScaleFactor * $1.backingScaleFactor }) <= 64_000_000 else { return nil }
        let bounds = screens.reduce(CGRect.null) { $0.union($1.frame) }
        guard let scale = screens.map(\.backingScaleFactor).max(),
              separate || bounds.width * bounds.height * scale * scale <= 64_000_000 else { return nil }
        let images = await ScreenshotCaptureEngine.captureAllDisplays(
            includePointer: pointer, hideTinaWindows: hide, protectedWindowIDs: ids)
        guard !Task.isCancelled, snapshot == layout else { return nil }
        if separate {
            var captures: [ScreenshotSelectionController.Capture] = []
            for screen in screens {
                guard let image = images[screen.displayID] else { return nil }
                captures.append(.init(image: image, scale: screen.backingScaleFactor, anchorRect: screen.frame))
            }
            return captures
        }
        guard let context = CGContext(
            data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        for screen in screens {
            guard let image = images[screen.displayID],
                  NSScreen.screens.contains(where: { $0.displayID == screen.displayID && $0.frame == screen.frame })
            else { return nil }
            context.draw(image, in: screen.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY))
        }
        guard let image = context.makeImage() else { return nil }
        return [.init(image: image, scale: scale, anchorRect: bounds)]
    }
}
