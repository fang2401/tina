// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

enum AppleMenuLogoArtwork {
    private static let dimensions = CGSize(width: 24, height: 24)
    private static let symbol = NSImage(systemSymbolName: "apple.logo", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 17, weight: .black))
    private static let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold))

    static func preset(_ style: AppleMenuLogoStyle, color: String = AppleMenuLogoStyle.defaultColor) -> NSImage? {
        switch style {
        case .rainbow:
            return apple { glyph in
                let colors: [NSColor] = [.systemGreen, .systemYellow, .systemOrange, .systemRed, .systemPurple, .systemBlue]
                let height = glyph.height / CGFloat(colors.count)
                for (index, color) in colors.enumerated() {
                    color.setFill()
                    CGRect(x: glyph.minX, y: glyph.maxY - CGFloat(index + 1) * height,
                           width: glyph.width, height: height).fill(using: .sourceAtop)
                }
            }
        case .chrome:
            return gradient([0x202B37, 0xABB5BE, 0xFAFDFF, 0x485264, 0xFFFFFF],
                            stops: [0, 0.34, 0.49, 0.53, 1])
        case .silverGlass:
            return gradient([0x51677C, 0xA7B9C2, 0xF6FCFF, 0xC4DAE1],
                            stops: [0, 0.32, 0.78, 1])
        case .blueGlass:
            return gradient([0x1C3382, 0x2168CE, 0x4BE1EB, 0xD3F7FF],
                            stops: [0, 0.37, 0.79, 1])
        case .customColor:
            let hex = AppleMenuLogoStyle.normalizedColor(color)
            guard let rgb = UInt32(hex.dropFirst(), radix: 16) else { return nil }
            return apple { glyph in
                rgbColor(rgb).setFill()
                glyph.fill(using: .sourceAtop)
            }
        case .system, .frontApp, .battery, .customEmoji, .customImage:
            return nil
        }
    }

    static func battery(percent: Int?, charging: Bool) -> NSImage? {
        let level = percent.map { min(100, max(0, $0)) }
        return apple { glyph in
            rgbColor(0x697584).setFill()
            glyph.fill(using: .sourceAtop)
            if let level {
                let fill: NSColor = level <= 15 ? rgbColor(0xF66A54) : rgbColor(0x46CA7D)
                fill.setFill()
                let height = glyph.height * CGFloat(level) / 100
                CGRect(origin: glyph.origin, size: CGSize(width: glyph.width, height: height))
                    .fill(using: .sourceAtop)
            }
            if charging, let bolt {
                bolt.withSymbolConfiguration(.init(hierarchicalColor: .white))?
                    .draw(in: centered(bolt.size, in: glyph.offsetBy(dx: 0, dy: -1)))
            }
        }
    }

    static func emoji(_ value: String) -> NSImage {
        let text = NSAttributedString(string: AppleMenuLogoStyle.sanitizedEmoji(value), attributes: [
            .font: NSFont.systemFont(ofSize: 15)
        ])
        return badge { bounds in
            text.draw(in: centered(text.size(), in: bounds))
        }
    }

    static func picture(_ image: NSImage) -> NSImage? {
        guard image.size.width.isFinite, image.size.height.isFinite,
              image.size.width > 0, image.size.height > 0 else { return nil }
        return badge { bounds in
            let scale = 19 / max(image.size.width, image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: centered(size, in: bounds))
        }
    }

    private static func gradient(_ values: [UInt32], stops: [CGFloat]) -> NSImage? {
        guard let gradient = NSGradient(colors: values.map(rgbColor), atLocations: stops,
                                        colorSpace: .sRGB) else { return nil }
        return apple { glyph in
            // A transparency layer composites the gradient onto the glyph
            // only, leaving the canvas around the silhouette clear.
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.saveGState()
            context.setBlendMode(.sourceAtop)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            gradient.draw(in: glyph, angle: 90)
            context.endTransparencyLayer()
            context.restoreGState()
        }
    }

    private static func apple(paint: @escaping (CGRect) -> Void) -> NSImage? {
        guard let symbol else { return nil }
        return NSImage(size: dimensions, flipped: false) { bounds in
            let glyph = centered(symbol.size, in: bounds)
            symbol.draw(in: glyph)
            paint(glyph)
            return true
        }
    }

    private static func badge(draw: @escaping (CGRect) -> Void) -> NSImage {
        NSImage(size: dimensions, flipped: false) { bounds in
            // Full-color artwork can have a transparent center. Give it its
            // own matte so the native Apple glyph can't show through it.
            NSColor.windowBackgroundColor.setFill()
            let tile = bounds.insetBy(dx: 1, dy: 1)
            NSBezierPath(roundedRect: tile, xRadius: 4, yRadius: 4).fill()
            draw(tile)
            return true
        }
    }

    private static func centered(_ size: CGSize, in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
               width: size.width, height: size.height)
    }

    private static func rgbColor(_ rgb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
