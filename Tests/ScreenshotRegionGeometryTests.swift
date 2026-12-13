// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotRegionGeometryTests {
    static func run(_ suite: TestSuite) {
        let left = ScreenshotRegionDisplay(id: 1, frame: CGRect(x: -12, y: 0, width: 10, height: 10), scale: 2)
        let right = ScreenshotRegionDisplay(id: 2, frame: CGRect(x: 0, y: 0, width: 10, height: 10), scale: 1)
        let layout = [left, right]
        let r = CGRect(x: -10, y: 1, width: 18, height: 8)
        suite.expect(left.desktop(left.local(r)) == r, "negative desktop coordinates round trip")
        suite.expect(left.snapped(r.offsetBy(dx: 0.48, dy: 0)).minX == -9.5, "one physical pixel")
        suite.expect(ScreenshotRegion(r, on: left, layout: [right]) == nil, "no fallback to another screen")
        suite.expect(ScreenshotRegion(CGRect(x: -2, y: 2, width: 2, height: 1), on: left, layout: layout) == nil, "gap only")
        suite.expect(ScreenshotRegion.adjust(r, handle: 7, dx: 1, dy: 2).size == CGSize(width: 17, height: 8), "left edge only")
        suite.expect(ScreenshotRegion.adjust(r, handle: 3, dx: 2, dy: 0, ratio: 2).height == 10, "ratio lock")
        func solid(_ side: Int) -> CGImage {
            let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            return c.makeImage()!
        }
        let region = ScreenshotRegion(r, on: left, layout: layout)!
        var form = ScreenshotRegionForm(region, radius: 2, pointer: true)
        for _ in 0..<10 { form.switchUnits(scale: 2) }
        suite.expect(form.resolve(layout)?.0 == region, "unit changes preserve both endpoints")
        form.switchUnits(scale: 2)
        suite.expect(form.resolve(layout)?.1 == 2, "point radius resolves to pixels")
        form.fields[2] = "1.25"
        suite.expect(form.resolve(layout) == nil, "reject fractional pixel width")
        form.fields[2] = "NaN"
        suite.expect(form.resolve(layout) == nil, "reject nonfinite input")
        form.fields[2] = "18"
        form.ratio = "1:0"
        suite.expect(form.resolve(layout) == nil, "reject zero denominator")
        form.ratio = "9:4"
        suite.expect(form.resolve(layout)?.0 == region, "custom aspect ratio")
        form.displayID = 3
        suite.expect(form.resolve(layout) == nil, "missing preset display cannot silently retarget")
        let images = [left.id: solid(20), right.id: solid(10)]
        suite.expect(region.render([left.id: solid(20)]) == nil, "missing source stops output")
        suite.expect(region.render(images, radius: 9) == nil, "reject oversized radius")
        let image = region.render(images, radius: 6)!
        suite.expect(image.width == 36 && image.height == 16, "start scale sets composite size")
        let data = image.dataProvider!.data!
        let bytes = CFDataGetBytePtr(data)!
        func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[y * image.bytesPerRow + 4 * x + 3] }
        suite.expect(alpha(0, 0) == 0 && alpha(17, 8) == 0, "transparent corner and gap")
        suite.expect(alpha(5, 8) == 255 && alpha(28, 8) == 255, "both displays contribute")
        let other = ScreenshotRegion(right.frame, on: right, layout: layout)!
        var history = ScreenshotRegionHistory()
        for item in [region, other, region] { history.record(item, limit: 10) }
        suite.expect(history.items == [region, other], "deduplicate newest first")
        suite.expect(history.next(after: other, layout: layout, reverse: false, loop: true) == region, "wrap")
        suite.expect(history.next(after: other, layout: layout, reverse: false, loop: false) == nil, "stop")
        suite.expect(history.next(after: nil, layout: [right], reverse: false, loop: true) == nil, "changed layout")
    }
}
