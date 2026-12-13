// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotFixedPresetCoordinatesTests {
    static func run(_ suite: TestSuite) {
        let frame = CGRect(x: -1440, y: -150, width: 1440, height: 900)
        let display = ScreenshotRegionDisplay(id: 9, frame: frame, scale: 2)
        let points = CGRect(x: 10.5, y: 20, width: 640, height: 360)
        let pixels = CGRect(x: 21, y: 40, width: 1280, height: 720)
        let rect = CGRect(x: -1429.5, y: 370, width: 640, height: 360)
        suite.expect(display.presetCoordinates(rect, pixels: false) == points, "top-left offsets on secondary display")
        suite.expect(display.presetDesktop(pixels, pixels: true) == rect, "physical pixels map to desktop points")
        suite.expect(display.presetDesktop(points, pixels: false) == rect, "unit switch retains odd pixel offset")
        suite.expect(display.presetPixels(rect, imageSize: pixels.size) == pixels, "native source can refresh")
        suite.expect(display.presetPixels(rect, imageSize: points.size) == nil, "resized output cannot refresh")
        suite.expect(display.presetPixels(frame)?.origin == .zero, "separate display starts at local zero")
        suite.expect(display.presetPixels(rect.offsetBy(dx: 0.25, dy: 0)) == nil, "reject subpixel offset")
        suite.expect(display.presetPixels(rect.offsetBy(dx: 0, dy: 21)) == nil, "reject crop above bound display")
        let other = ScreenshotRegionDisplay(id: 10, frame: frame.offsetBy(dx: 1440, dy: 0), scale: 1)
        suite.expect(other.presetPixels(rect) == nil, "no fallback to adjacent display")
        suite.expect(other.presetPixels(other.frame)?.size == frame.size, "1x full display has native dimensions")
    }
}
