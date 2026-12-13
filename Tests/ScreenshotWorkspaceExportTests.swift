// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO

enum ScreenshotWorkspaceExportTests {
    static func run(_ suite: TestSuite) {
        let ctx = CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let source = ctx.makeImage()!
        var style = ScreenshotWorkspaceExportCodec()
        style.radius = 20
        style.border = 2
        style.shadow = 3
        for include in [false, true] {
            style.metadata = include
            let data = style.encode(source, scale: 2)!
            let decoded = CGImageSourceCreateWithData(data as CFData, nil)!
            let properties = CGImageSourceCopyPropertiesAtIndex(decoded, 0, nil) as? [CFString: Any]
            let dpi = properties?[kCGImagePropertyDPIWidth] as? Double ?? 0
            suite.expect((abs(dpi - 144) < 1) == include, "Resolution metadata follows consent")
            suite.expect(properties?[kCGImagePropertyGPSDictionary] == nil, "No source location")
        }
        style.format = .webp
        let wide = CGContext(data: nil, width: 16385, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                             space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        suite.expect(style.encode(wide.makeImage()!, scale: 1) == nil, "Reject VP8L width overflow")
        for format in ScreenshotWorkspaceExportCodec.Format.allCases {
            style.format = format
            style.background = nil
            suite.expect(!format.accepts(URL(fileURLWithPath: "/capture.pdf")), "Reject mismatched extension")
            suite.expect(format.accepts(URL(fileURLWithPath: "/capture." + format.rawValue)), "Match extension")
            if format.lossy {
                suite.expect(style.encode(style.render(source)!, scale: 2) == nil, "Require a chosen background")
                style.background = .white
            }
            guard let image = style.render(source), let data = style.encode(image, scale: 2),
                  let decoded = CGImageSourceCreateWithData(data as CFData, nil),
                  let result = CGImageSourceCreateImageAtIndex(decoded, 0, nil) else {
                suite.expect(false, "Round trip \(format)")
                continue
            }
            suite.expect(CGImageSourceGetType(decoded) as String? == format.type.identifier, "Type \(format)")
            suite.expect(result.width == 80 && result.height == 64, "Padding \(format)")
            if !format.lossy {
                ctx.clear(CGRect(x: 0, y: 0, width: 64, height: 48))
                ctx.draw(result, in: CGRect(x: 0, y: 0, width: 80, height: 64))
                let pixels = ctx.data!.assumingMemoryBound(to: UInt8.self)
                let center = 4 * (24 * 64 + 32)
                suite.expect(pixels[center] == 255 && abs(Int(pixels[center + 1]) - 128) <= 1 &&
                             pixels[center + 2] == 0 && pixels[center + 3] == 255, "sRGB \(format)")
                suite.expect(pixels[47 * 256 + 3] == 0, "Transparent corner \(format)")
            }
        }
    }
}
