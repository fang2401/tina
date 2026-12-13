// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO
import UniformTypeIdentifiers

struct ScreenshotWorkspaceExportCodec {
    enum Format: String, CaseIterable {
        case png, jpeg, heic, webp

        var type: UTType {
            switch self {
            case .png: return .png
            case .jpeg: return .jpeg
            case .heic: return .heic
            case .webp: return .webP
            }
        }

        var lossy: Bool { self == .jpeg || self == .heic }

        func accepts(_ url: URL) -> Bool {
            let suffix = url.pathExtension.lowercased()
            return suffix == rawValue || (self == .jpeg && suffix == "jpg")
        }
    }

    var format = Format.png
    var quality = 0.9
    var radius = 0
    var border = 0
    var borderColor = NSColor.white
    var shadow = 0
    var shadowColor = NSColor.black
    var background: NSColor?
    var watermark = ""
    var metadata = false

    func render(_ image: CGImage) -> CGImage? {
        let padding = border + shadow * 2
        let width = image.width + padding * 2
        let height = image.height + padding * 2
        guard width <= 64_000_000 / height,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let canvas = CGRect(x: 0, y: 0, width: width, height: height)
        if let background {
            ctx.setFillColor(background.cgColor)
            ctx.fill(canvas)
        }
        let rect = canvas.insetBy(dx: CGFloat(padding), dy: CGFloat(padding))
        let r = min(CGFloat(radius), min(rect.width, rect.height) / 2)
        let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        if shadow > 0 {
            ctx.setShadow(offset: .zero, blur: CGFloat(shadow), color: shadowColor.withAlphaComponent(0.65).cgColor)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.draw(image, in: rect)
        if !watermark.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            let size = max(8, min(rect.width, rect.height) / 18)
            let text = NSAttributedString(string: String(watermark.prefix(128)), attributes: [
                .font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: NSColor.white,
                .backgroundColor: NSColor.black.withAlphaComponent(0.5)
            ])
            text.draw(at: CGPoint(x: max(rect.minX, rect.maxX - text.size().width - size / 2),
                                  y: rect.minY + size / 2))
            NSGraphicsContext.restoreGraphicsState()
        }
        ctx.restoreGState()
        if border > 0 {
            let half = CGFloat(border) / 2
            ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: -half, dy: -half),
                               cornerWidth: r + half, cornerHeight: r + half, transform: nil))
            ctx.setStrokeColor(borderColor.cgColor)
            ctx.setLineWidth(CGFloat(border))
            ctx.strokePath()
        }
        if shadow > 0 { ctx.endTransparencyLayer() }
        return ctx.makeImage()
    }

    func encode(_ image: CGImage, scale: CGFloat) -> Data? {
        if format == .webp { return Self.webP(image) }
        guard !format.lossy || background != nil else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil)
        else { return nil }
        var options: [CFString: Any] = [:]
        if format.lossy { options[kCGImageDestinationLossyCompressionQuality] = quality }
        if metadata {
            options[kCGImagePropertyDPIWidth] = scale * 72
            options[kCGImagePropertyDPIHeight] = scale * 72
        }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    // ImageIO reads WebP but does not ship a writer. VP8L permits a single
    // fixed, literal-only prefix group. This trades compression for simplicity.
    private static func webP(_ image: CGImage) -> Data? {
        let w = image.width, h = image.height
        guard w <= 16384, h <= 16384, image.bitsPerPixel == 32,
              image.alphaInfo == .premultipliedLast,
              let buffer = image.dataProvider?.data, let pixels = CFDataGetBytePtr(buffer),
              CFDataGetLength(buffer) >= h * image.bytesPerRow else { return nil }
        var payload = Data([0x2f])
        payload.reserveCapacity(w * h * 4 + 200)
        var bits = 0, count = 0
        func write(_ value: Int, _ length: Int) {
            bits |= value << count
            count += length
            while count >= 8 {
                payload.append(UInt8(truncatingIfNeeded: bits))
                bits >>= 8
                count -= 8
            }
        }
        write(w - 1, 14)
        write(h - 1, 14)
        write(1, 1) // Alpha
        write(0, 6) // Version, no transforms, no cache, one group
        for channel in 0..<4 {
            write(0, 1)
            write(8, 4) // 12 code-length symbols, only 0 and 8 have length 1
            for i in 0..<12 { write(i == 2 || i == 11 ? 1 : 0, 3) }
            write(0, 1)
            for _ in 0..<256 { write(1, 1) }
            if channel == 0 { write(0, 24) } // No length references
        }
        write(1, 4) // Single unused distance symbol 0
        let reverse = (0..<256).map { byte in
            (0..<8).reduce(0) { ($0 << 1) | ((byte >> $1) & 1) }
        }
        for y in 0..<h {
            var p = pixels + y * image.bytesPerRow
            for _ in 0..<w {
                let a = Int(p[3])
                func straight(_ c: UInt8) -> Int {
                    a == 0 ? 0 : min(255, (Int(c) * 255 + a / 2) / a)
                }
                write(reverse[straight(p[1])] | reverse[straight(p[0])] << 8 |
                      reverse[straight(p[2])] << 16 | reverse[a] << 24, 32)
                p += 4
            }
        }
        if count > 0 { write(0, 8 - count) }
        let length = payload.count
        if length % 2 != 0 { payload.append(0) }
        var file = Data("RIFF".utf8)
        file.append(contentsOf: withUnsafeBytes(of: UInt32(12 + payload.count).littleEndian, Array.init))
        file.append(contentsOf: "WEBPVP8L".utf8)
        file.append(contentsOf: withUnsafeBytes(of: UInt32(length).littleEndian, Array.init))
        file.append(payload)
        return file
    }
}
