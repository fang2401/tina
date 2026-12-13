// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotAnnotationSafetyTests {
    static func run(_ suite: TestSuite) {
        let allowed: Set<String> = ["blue", "red"]
        let palette = ScreenshotAnnotationPalette(name: "A", colors: ["red", "blue"])
        func decode(_ json: String) -> ScreenshotAnnotationPalette? {
            try? ScreenshotAnnotationPalette.decode(Data(json.utf8), allowed: allowed)
        }
        suite.expect(decode(#"{"name":"A","colors":["red","blue"]}"#) == palette, "palette preserves order")
        suite.expect(decode(#"{"name":" ","colors":["blue"]}"#) == nil, "reject blank names")
        suite.expect(decode(#"{"name":"A","colors":["red","red"]}"#) == nil, "reject duplicates")
        suite.expect(decode(String(repeating: "x", count: 4097)) == nil, "reject oversized input")
        do {
            _ = try ScreenshotAnnotationPalette.decode(Data(#"{"name":"A","colors":["blue","bad"]}"#.utf8),
                                                     allowed: allowed)
            suite.expect(false, "unknown swatch accepted")
        } catch {
            suite.expect((error as? ScreenshotAnnotationPalette.Invalid)?.position == 2, "identify invalid swatch")
        }
        let first = UUID(), second = UUID()
        var review = ScreenshotRefreshReview(remaining: [first, second])
        review.approve(second)
        suite.expect(!review.ready && review.remaining.first == first, "cannot skip a cover")
        review.approve(first)
        review.approve(first)
        suite.expect(!review.ready, "duplicate approval cannot release next cover")
        review.approve(second)
        suite.expect(review.ready, "all covers checked")
        suite.expect(ScreenshotRefreshReview(remaining: []).ready, "unmasked replacement")
        let square = ScreenshotAnnotationStyle.constrained(CGPoint(x: -3, y: 7), from: .zero, square: true)
        suite.expect(square == CGPoint(x: -7, y: 7), "shift square preserves direction")
        let line = ScreenshotAnnotationStyle.constrained(CGPoint(x: 10, y: 1), from: .zero, square: false)
        suite.expect(line.y == 0 && line.x > 10, "shift snaps to horizontal")
    }
}
