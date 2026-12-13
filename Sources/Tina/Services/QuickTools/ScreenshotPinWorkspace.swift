// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreImage
import ImageIO

// Keep the same draft and interaction lock across temporary visibility changes.
struct ScreenshotPinEdit<Editor: AnyObject> {
    let editor: Editor
    private(set) var suspended = false

    mutating func setVisible(_ visible: Bool) -> Bool {
        let shouldSuspend = !visible
        guard suspended != shouldSuspend else { return false }
        suspended = shouldSuspend
        return true
    }
}

struct ScreenshotPinLayout: Codable {
    var group = 0
    var hidden = false
    var suspended = false
    var through = false
    var floating = true
    var shadow = true
    var allSpaces = true
    var sharp = false
    var background = 1
    var opacity: CGFloat = 1
    var rect: CGRect
    var scale: CGFloat

    // Rows are ordered from the top in the settings grid. Cocoa's Y axis points up.
    static func position(_ index: Int, size: CGSize, in frame: CGRect) -> CGPoint? {
        guard (0...8).contains(index), frame.width >= size.width, frame.height >= size.height else { return nil }
        return CGPoint(x: frame.minX + (frame.width - size.width) * CGFloat(index % 3) / 2,
                       y: frame.minY + (frame.height - size.height) * CGFloat(2 - index / 3) / 2)
    }

    func visible(id: UUID, active: Int, solo: Set<UUID>?) -> Bool {
        group == active && !hidden && !suspended && (solo?.contains(id) ?? true)
    }

    var valid: Bool {
        (0...3).contains(background) && (0.1...1).contains(opacity) && (0.01...100).contains(scale)
            && [rect.width, rect.height].allSatisfy { (1...65536).contains($0) }
            && [rect.origin.x, rect.origin.y].allSatisfy { abs($0) < 1_000_000 }
    }

    func reachable(on screens: [CGRect]) -> Bool {
        screens.contains {
            let overlap = rect.intersection($0)
            return overlap.width >= min(24, rect.width) && overlap.height >= min(24, rect.height)
        }
    }

    func presented(locked: Bool, visible: Bool, onActiveSpace: Bool, screens: [CGRect]) -> Bool {
        !locked && visible && onActiveSpace && valid && reachable(on: screens)
    }

    static func zoom(_ rect: CGRect, by factor: CGFloat, around point: CGPoint) -> CGRect {
        let size = CGSize(width: rect.width * factor, height: rect.height * factor)
        guard factor > 0, max(size.width, size.height) <= 65536, min(size.width, size.height) >= 1 else {
            return rect
        }
        return CGRect(
            origin: CGPoint(
                x: point.x + (rect.minX - point.x) * factor, y: point.y + (rect.minY - point.y) * factor),
            size: size)
    }
}

enum ScreenshotPinPixels {
    static let limit = 256 * 1024 * 1024
    static func cost(_ width: Int, _ height: Int) -> Int? {
        guard width > 0, height > 0, width <= 65536, height <= 65536, width <= limit / 4 / height else {
            return nil
        }
        return width * height * 4
    }

    static func bytes(_ images: [CGImage]) -> Int {
        var seen = Set<ObjectIdentifier>()
        return images.reduce(0) {
            $0 + (seen.insert(ObjectIdentifier($1)).inserted ? $1.bytesPerRow * $1.height : 0)
        }
    }

    // Rasterize into independent storage. A cropped CGImage can retain its entire parent.
    static func raster(_ image: CGImage, size: CGSize? = nil, sharp: Bool = false) -> CGImage? {
        let w = size.map { Int($0.width.rounded()) } ?? image.width
        let h = size.map { Int($0.height.rounded()) } ?? image.height
        guard cost(w, h) != nil,
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = sharp ? .none : .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }

    enum Change { case left, right, horizontal, vertical, crop(CGRect) }
    private static let renderer = CIContext(options: [.cacheIntermediates: false])
    static func render(_ image: CGImage, change: Change? = nil, gray: Bool = false, invert: Bool = false)
        -> CGImage?
    {
        var value = CIImage(cgImage: image)
        switch change {
        case .left: value = value.oriented(.left)
        case .right: value = value.oriented(.right)
        case .horizontal: value = value.oriented(.upMirrored)
        case .vertical: value = value.oriented(.downMirrored)
        case .crop(let box):
            guard box.width >= 1, box.height >= 1, value.extent.contains(box),
                let cropped = image.cropping(to: box)
            else { return nil }
            return raster(cropped)
        case nil: if !gray && !invert { return image }
        }
        if gray { value = value.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]) }
        if invert { value = value.applyingFilter("CIColorInvert") }
        guard
            let output = renderer.createCGImage(
                value, from: value.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                deferred: false)
        else { return nil }
        return raster(output)
    }
}

final class ScreenshotPinMovie {
    private let source: CGImageSource
    let count: Int
    var index = 0
    var playing = true
    var loop = true
    var speed = 1.0

    init?(_ data: Data) {
        guard data.count <= 64 * 1024 * 1024,
            let source = CGImageSourceCreateWithData(
                data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        self.source = source
        count = CGImageSourceGetCount(source)
        guard (2...10000).contains(count) else { return nil }
    }

    private var holds = 0
    var canAdvance: Bool { holds == 0 }
    func freeze() { holds += 1 }
    func thaw() { holds = max(0, holds - 1) }

    var delay: TimeInterval {
        let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = info?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let png = info?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        let gifDelay =
            gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double
        let pngDelay =
            png?[kCGImagePropertyAPNGUnclampedDelayTime] as? Double ?? png?[kCGImagePropertyAPNGDelayTime]
            as? Double
        return max(0.01, (gifDelay ?? pngDelay ?? 0.1) / speed)
    }

    func frame(_ number: Int, matching image: CGImage) -> CGImage? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, number, nil) as? [CFString: Any],
            info[kCGImagePropertyPixelWidth] as? Int == image.width,
            info[kCGImagePropertyPixelHeight] as? Int == image.height,
            let decoded = CGImageSourceCreateImageAtIndex(
                source, number, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return ScreenshotPinPixels.raster(decoded)
    }
}

struct ScreenshotPinSession: Codable {
    var days = 7
    var scope: Set<Int>?
    var active = 0
    var groups = [Int: String]()
    var order = [Int]()
    var saved = Date()
    static let limit = 512 * 1024 * 1024
    func isExpired(at date: Date) -> Bool {
        date.timeIntervalSince(saved) >= Double(days) * 86400
    }

    func permitsRestore(at date: Date, files: Int, approved: Bool) -> Bool {
        approved && files > 0 && !isExpired(at: date) && !order.isEmpty
            && order.allSatisfy { groups[$0] != nil && (scope?.contains($0) ?? true) }
    }

    struct Snapshot: Codable {
        let layout: ScreenshotPinLayout
        let png: Data
        let soloHidden: Bool
        let edited: Bool
    }
}
