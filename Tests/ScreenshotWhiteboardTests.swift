// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotWhiteboardTests {
    static func run(_ suite: TestSuite) {
        typealias Board = ScreenshotWhiteboardSupport
        suite.expect(Board.bitmap(width: -1, height: 10) == nil, "negative width rejected")
        suite.expect(Board.bitmap(width: Int.max, height: 1) == nil, "overflow rejected")
        suite.expect(Board.bitmap(width: 8192, height: 8192) == nil, "oversize canvas rejected")
        let black = CGColor(gray: 0, alpha: 1)
        let ink = Board.bitmap(width: 2, height: 2) { context in
            context.setFillColor(black)
            context.fill(CGRect(x: 0, y: 1, width: 1, height: 1))
        }!
        let base = Board.bitmap(width: 2, height: 2, fill: CGColor(gray: 1, alpha: 1))!
        func bytes(_ image: CGImage) -> [UInt8] {
            Array((image.dataProvider!.data! as Data).prefix(8))
        }
        suite.expect(bytes(ink) == [0, 0, 0, 255, 0, 0, 0, 0], "ink preserves transparent pixels")
        let combined = Board.composite(ink: ink, desktop: base)!
        suite.expect(bytes(combined) == [0, 0, 0, 255, 255, 255, 255, 255], "top left stays aligned")
        suite.expect(Board.composite(ink: ink, desktop: Board.bitmap(width: 2, height: 3)!) == nil,
                     "changed display bounds prevent composition")
        suite.expect(Board.protectedIDs(canvas: 4, controls: 5, recordingConsent: nil) == [4, 5],
                     "default excludes ink and controls")
        suite.expect(Board.protectedIDs(canvas: 4, controls: 5, recordingConsent: 4) == [5],
                     "only ink allowed")
        suite.expect(Board.protectedIDs(canvas: 6, controls: 5, recordingConsent: 4) == [5, 6],
                     "new session does not inherit consent")
    }
}
