// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotWhiteboardSupport {
    static func bitmap(width: Int, height: Int, fill: CGColor? = nil,
                       draw: (CGContext) -> Void = { _ in }) -> CGImage? {
        guard (1...16384).contains(width), (1...16384).contains(height),
              width * height <= 40_000_000,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.clear(bounds)
        if let fill {
            context.setFillColor(fill)
            context.fill(bounds)
        }
        draw(context)
        return context.makeImage()
    }

    static func composite(ink: CGImage, desktop: CGImage) -> CGImage? {
        guard ink.width == desktop.width, ink.height == desktop.height else { return nil }
        return bitmap(width: ink.width, height: ink.height) { context in
            let rect = CGRect(x: 0, y: 0, width: ink.width, height: ink.height)
            context.draw(desktop, in: rect)
            context.draw(ink, in: rect)
        }
    }

    static func protectedIDs(canvas: CGWindowID?, controls: CGWindowID?,
                             recordingConsent: CGWindowID?) -> Set<CGWindowID> {
        Set([controls, canvas == recordingConsent ? nil : canvas].compactMap { $0 })
    }
}
