// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

enum AppleMenuLogoStyle: String, CaseIterable, Identifiable {
    case system, rainbow, chrome, silverGlass, blueGlass
    case frontApp, battery, customColor, customEmoji, customImage

    static let defaultColor = "#FF453A"
    static let defaultEmoji = "🍎"

    var id: String { rawValue }

    init(preference: String?) {
        if Self.legacyColor(preference) != nil {
            self = .customColor
        } else {
            self = preference.flatMap(Self.init(rawValue:)) ?? .system
        }
    }

    static func legacyColor(_ preference: String?) -> String? {
        switch preference {
        case "red": return defaultColor
        case "blue": return "#0A84FF"
        default: return nil
        }
    }

    static func normalizedColor(_ raw: String?) -> String {
        guard let hex = raw?.uppercased().utf8, hex.count == 7, hex.first == 35,
              hex.dropFirst().allSatisfy({ (48...57).contains($0) || (65...70).contains($0) })
        else { return defaultColor }
        return String(decoding: hex, as: UTF8.self)
    }

    static func sanitizedEmoji(_ raw: String?) -> String {
        guard let first = raw?.trimmingCharacters(in: .whitespacesAndNewlines).first,
              first.unicodeScalars.count <= 32,
              first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation })
                || (first.unicodeScalars.contains(where: { $0.properties.isEmoji })
                    && first.unicodeScalars.contains(where: { $0.value == 0xFE0F || $0.value == 0x20E3 }))
        else { return defaultEmoji }
        return String(first)
    }
}

enum AppleMenuLogoLayout {
    /// Match the on-screen menu bar to this display using Quartz coordinates.
    /// visibleFrame alone can reserve space for a notch even with the bar hidden.
    static func frame(screen: CGRect, quartzScreen: CGRect, visible: CGRect,
                      notchLeftArea: CGRect?, menuBars: [CGRect]) -> CGRect? {
        let tolerance: CGFloat = 2
        let topInset = screen.maxY - visible.maxY
        guard topInset.isFinite, topInset >= 20 else { return nil }
        guard let bar = menuBars.first(where: {
            abs($0.minX - quartzScreen.minX) <= tolerance && abs($0.minY - quartzScreen.minY) <= tolerance
                && abs($0.width - quartzScreen.width) <= tolerance && (20...48).contains($0.height)
        }) else { return nil }
        let side: CGFloat = 24
        let panel = CGRect(x: screen.minX + 15, y: screen.maxY - (bar.height + side) / 2,
                           width: side, height: side)
        guard screen.contains(panel), notchLeftArea.map({ $0.insetBy(dx: 0, dy: -tolerance).contains(panel) }) ?? true
        else { return nil }
        return panel
    }
}
