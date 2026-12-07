// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

enum AppleMenuLogoTests {
    static func run(_ suite: TestSuite) {
        testPreferences(suite)
        testLayout(suite)
        testArtwork(suite)
    }

    private static func testPreferences(_ suite: TestSuite) {
        suite.expect(AppleMenuLogoStyle(preference: nil) == .system
                     && AppleMenuLogoStyle(preference: "unrecognized") == .system,
                     "a missing or unknown preference leaves the native logo alone")
        suite.expect(AppleMenuLogoStyle.allCases.allSatisfy { AppleMenuLogoStyle(preference: $0.rawValue) == $0 },
                     "all ten styles round-trip through settings")
        suite.expect(AppleMenuLogoStyle(preference: "red") == .customColor
                     && AppleMenuLogoStyle.legacyColor("red") == AppleMenuLogoStyle.defaultColor
                     && AppleMenuLogoStyle(preference: "blue") == .customColor
                     && AppleMenuLogoStyle.legacyColor("blue") == "#0A84FF",
                     "the earlier fixed red and blue selections preserve their color")
        suite.expect(AppleMenuLogoStyle.normalizedColor("#08af42") == "#08AF42"
                     && AppleMenuLogoStyle.normalizedColor("#12345600") == AppleMenuLogoStyle.defaultColor,
                     "color settings accept opaque sRGB hex and reject unsupported alpha")
        suite.expect(AppleMenuLogoStyle.sanitizedEmoji(" 👩‍👩‍👧‍👦🙂 ") == "👩‍👩‍👧‍👦"
                     && AppleMenuLogoStyle.sanitizedEmoji("🇨🇳") == "🇨🇳"
                     && AppleMenuLogoStyle.sanitizedEmoji("text🙂") == AppleMenuLogoStyle.defaultEmoji,
                     "emoji settings retain one whole emoji, including family or flag sequences")
    }

    private static func testLayout(_ suite: TestSuite) {

        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let visible = CGRect(x: 0, y: 92, width: 1920, height: 963)
        let bar = CGRect(x: 0, y: 0, width: 1920, height: 24)
        suite.expect(AppleMenuLogoLayout.frame(screen: screen, quartzScreen: screen,
                                              visible: visible, notchLeftArea: nil, menuBars: [bar])
                     == CGRect(x: 15, y: 1056, width: 24, height: 24),
                     "the overlay is centered on the native menu bar, not the dock inset")
        suite.expect(AppleMenuLogoLayout.frame(screen: screen, quartzScreen: screen,
                                              visible: screen, notchLeftArea: nil, menuBars: [bar]) == nil,
                     "a temporarily revealed auto-hidden menu bar does not draw an overlay")
        suite.expect(AppleMenuLogoLayout.frame(screen: screen, quartzScreen: screen,
                                              visible: visible, notchLeftArea: nil, menuBars: []) == nil,
                     "a reserved screen inset with no visible menu bar does not draw an overlay")
        suite.expect(AppleMenuLogoLayout.frame(screen: screen, quartzScreen: screen,
                                              visible: visible, notchLeftArea: nil,
                                              menuBars: [bar.offsetBy(dx: 0, dy: -8)]) == nil,
                     "a menu bar partway off the display does not qualify")

        let external = CGRect(x: -1440, y: 300, width: 1440, height: 900)
        let quartzExternal = CGRect(x: -1440, y: -120, width: 1440, height: 900)
        let externalVisible = CGRect(x: -1440, y: 300, width: 1440, height: 862)
        let externalBar = CGRect(x: -1440, y: -120, width: 1440, height: 38)
        let safe = CGRect(x: -1440, y: 1162, width: 525, height: 38)
        suite.expect(AppleMenuLogoLayout.frame(screen: external, quartzScreen: quartzExternal,
                                              visible: externalVisible, notchLeftArea: safe,
                                              menuBars: [bar, externalBar])
                     == CGRect(x: -1425, y: 1169, width: 24, height: 24),
                     "a notched screen left of and above the main display uses its own bar and coordinates")
        suite.expect(AppleMenuLogoLayout.frame(screen: external, quartzScreen: quartzExternal,
                                              visible: externalVisible, notchLeftArea: safe,
                                              menuBars: [bar]) == nil,
                     "menus on other displays cannot authorize an overlay on this one")
        suite.expect(AppleMenuLogoLayout.frame(screen: external, quartzScreen: quartzExternal,
                                              visible: externalVisible,
                                              notchLeftArea: CGRect(x: -1440, y: 1162, width: 30, height: 38),
                                              menuBars: [externalBar]) == nil,
                     "an overlay crossing a notch or an unavailable area is suppressed")
    }

    private static func testArtwork(_ suite: TestSuite) {
        let presets: [AppleMenuLogoStyle] = [.rainbow, .chrome, .silverGlass, .blueGlass, .customColor]
        let rendered = presets.compactMap { style -> Data? in
            guard let artwork = AppleMenuLogoArtwork.preset(style), let data = artwork.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: data) else { return nil }
            let center = rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)
            guard center?.alphaComponent ?? 0 > 0.9, rep.colorAt(x: 0, y: 0)?.alphaComponent == 0 else {
                return nil
            }
            return data
        }
        suite.expect(rendered.count == presets.count && Set(rendered).count == presets.count,
                     "each preset draws a distinct opaque silhouette on a clear surround")
        if let rainbowData = AppleMenuLogoArtwork.preset(.rainbow)?.tiffRepresentation,
           let rainbowRep = NSBitmapImageRep(data: rainbowData),
           let shoulder = rainbowRep.colorAt(x: rainbowRep.pixelsWide / 2 - 2, y: 9)?.usingColorSpace(.sRGB) {
            suite.expect(shoulder.greenComponent > shoulder.redComponent && shoulder.greenComponent > shoulder.blueComponent,
                         "rainbow keeps the classic green band across the upper shoulder of the apple")
        } else {
            suite.expect(false, "rainbow preset renders a readable sRGB bitmap")
        }
        if let chromeData = AppleMenuLogoArtwork.preset(.chrome)?.tiffRepresentation,
           let chromeRep = NSBitmapImageRep(data: chromeData),
           let lower = chromeRep.colorAt(x: chromeRep.pixelsWide / 2, y: 17)?.usingColorSpace(.sRGB) {
            let luminance = 0.2126 * lower.redComponent + 0.7152 * lower.greenComponent + 0.0722 * lower.blueComponent
            suite.expect(luminance > 0.55,
                         "chrome stays bright metallic silver rather than dark slate at the lower body")
        } else {
            suite.expect(false, "chrome preset renders a readable sRGB bitmap")
        }
        let empty = AppleMenuLogoArtwork.battery(percent: 0, charging: false)?.tiffRepresentation
        let full = AppleMenuLogoArtwork.battery(percent: 100, charging: false)?.tiffRepresentation
        let charging = AppleMenuLogoArtwork.battery(percent: 100, charging: true)?.tiffRepresentation
        suite.expect(empty != nil && full != nil && charging != nil && empty != full && full != charging,
                     "battery level and charging state each change the drawing")
        suite.expect(AppleMenuLogoArtwork.emoji("🍎").tiffRepresentation != nil
                     && AppleMenuLogoArtwork.picture(NSImage(size: NSSize(width: 32, height: 24))) != nil,
                     "emoji and image styles render on the badge canvas")
    }
}
