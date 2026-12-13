// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

/// Desktop rectangles use Cocoa points. Only the editor and handles use
/// top-left offsets. Snap both endpoints on the initiating display's grid.
struct ScreenshotRegionDisplay: Equatable {
    let id: CGDirectDisplayID
    let frame: CGRect
    let scale: CGFloat

    func local(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - frame.minX, y: frame.maxY - rect.maxY,
               width: rect.width, height: rect.height)
    }

    func desktop(_ rect: CGRect) -> CGRect {
        CGRect(x: frame.minX + rect.minX, y: frame.maxY - rect.maxY,
               width: rect.width, height: rect.height)
    }

    func snapped(_ rect: CGRect) -> CGRect {
        let r = local(rect)
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        return desktop(CGRect(x: snap(r.minX), y: snap(r.minY),
                              width: snap(r.maxX) - snap(r.minX),
                              height: snap(r.maxY) - snap(r.minY)))
    }
}

struct ScreenshotRegion: Equatable {
    let display: ScreenshotRegionDisplay
    let rect: CGRect
    let layout: [ScreenshotRegionDisplay]

    init?(_ proposed: CGRect, on display: ScreenshotRegionDisplay, layout: [ScreenshotRegionDisplay]) {
        guard layout.contains(display), display.scale > 0, !proposed.isEmpty else { return nil }
        let rect = display.snapped(proposed)
        let width = rect.width * display.scale
        let height = rect.height * display.scale
        guard width >= 1, height >= 1, width * height <= 64 * 1024 * 1024,
              layout.map(\.frame).reduce(CGRect.null, { $0.union($1) }).contains(rect),
              layout.contains(where: { !$0.frame.intersection(rect).isEmpty }) else { return nil }
        self.display = display
        self.rect = rect
        self.layout = layout
    }

    static func handles(_ r: CGRect) -> [CGPoint] {
        [(r.minX,r.minY), (r.midX,r.minY), (r.maxX,r.minY), (r.maxX,r.midY),
         (r.maxX,r.maxY), (r.midX,r.maxY), (r.minX,r.maxY), (r.minX,r.midY)]
            .map { CGPoint(x: $0.0, y: $0.1) }
    }

    static func adjust(_ r: CGRect, handle: Int?, dx: CGFloat, dy: CGFloat,
                       ratio: CGFloat? = nil) -> CGRect {
        guard let handle else { return r.offsetBy(dx: dx, dy: dy) }
        let left = [0,6,7].contains(handle), top = [0,1,2].contains(handle)
        var w = r.width + (left ? -dx : [2,3,4].contains(handle) ? dx : 0)
        var h = r.height + (top ? -dy : [4,5,6].contains(handle) ? dy : 0)
        if let ratio, ratio > 0 {
            if w != r.width { h = w / ratio } else { w = h * ratio }
        }
        guard w > 0, h > 0 else { return r }
        return CGRect(x: left ? r.maxX - w : r.minX, y: top ? r.maxY - h : r.minY,
                      width: w, height: h)
    }

    func render(_ images: [CGDirectDisplayID: CGImage], radius: CGFloat = 0,
                p3: Bool = false) -> CGImage? {
        let scale = display.scale
        let size = CGSize(width: (rect.width * scale).rounded(), height: (rect.height * scale).rounded())
        guard radius >= 0, radius <= min(size.width, size.height) / 2,
              let space = CGColorSpace(name: p3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        if radius > 0 {
            context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size),
                                   cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
        }
        context.scaleBy(x: scale, y: scale)
        for screen in layout where !screen.frame.intersection(rect).isEmpty {
            guard let image = images[screen.id],
                  image.width == Int((screen.frame.width * screen.scale).rounded()),
                  image.height == Int((screen.frame.height * screen.scale).rounded()) else { return nil }
            context.interpolationQuality = screen.scale == scale ? .none : .high
            context.draw(image, in: screen.frame.offsetBy(dx: -rect.minX, dy: -rect.minY))
        }
        return context.makeImage()
    }
}

struct ScreenshotRegionHistory {
    private(set) var items: [ScreenshotRegion] = []

    mutating func record(_ region: ScreenshotRegion, limit: Int) {
        items.removeAll { $0 == region }
        items.insert(region, at: 0)
        trim(to: limit)
    }

    mutating func trim(to limit: Int) {
        items = Array(items.prefix(max(1, min(limit, 100))))
    }

    func next(after current: ScreenshotRegion?, layout: [ScreenshotRegionDisplay],
              reverse: Bool, loop: Bool) -> ScreenshotRegion? {
        let valid = items.filter { $0.layout == layout }
        guard let current, let i = valid.firstIndex(of: current) else { return reverse ? valid.last : valid.first }
        let next = i + (reverse ? -1 : 1)
        if valid.indices.contains(next) { return valid[next] }
        return loop ? (reverse ? valid.last : valid.first) : nil
    }
}

struct ScreenshotRegionForm: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var displayID: CGDirectDisplayID
    var binding: String?
    var pixels = true
    var fields: [String]
    var ratio = ""
    var pointer: Bool
    var delay = 0
    var action = ""

    init(_ region: ScreenshotRegion, radius: CGFloat, pointer: Bool) {
        displayID = region.display.id
        let r = region.display.local(region.rect)
        fields = [r.minX, r.minY, r.width, r.height].map { String(Double($0 * region.display.scale)) }
        fields.append(String(Double(radius)))
        self.pointer = pointer
    }

    var lock: CGFloat? {
        let parts = ratio.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]),
              w > 0, h > 0, (w / h).isFinite, w / h > 0 else { return nil }
        return CGFloat(w / h)
    }

    mutating func switchUnits(scale: CGFloat) {
        guard scale > 0, fields.count == 5 else { return }
        let values = fields.compactMap { Double($0) }
        guard values.count == 5 else { return }
        fields = values.map { String($0 * (pixels ? 1 / scale : scale)) }
        pixels.toggle()
    }

    func resolve(_ layout: [ScreenshotRegionDisplay]) -> (ScreenshotRegion, CGFloat)? {
        guard let display = layout.first(where: { $0.id == displayID }), fields.count == 5,
              ratio.isEmpty || lock != nil else { return nil }
        let values = fields.compactMap { Double($0) }.map { CGFloat($0) * (pixels ? 1 : display.scale) }
        guard values.count == 5, values.allSatisfy({ $0.isFinite && $0.rounded() == $0 }),
              values[2] > 0, values[3] > 0, values[4] >= 0, values[4] <= min(values[2], values[3]) / 2 else { return nil }
        if let lock, abs(values[2] - values[3] * lock) > max(1, lock) / 2 { return nil }
        let rect = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            .applying(.init(scaleX: 1 / display.scale, y: 1 / display.scale))
        guard let region = ScreenshotRegion(display.desktop(rect), on: display, layout: layout) else { return nil }
        return (region, values[4])
    }
}

/// Backup-safe whitelist. A template always needs a new display choice.
struct ScreenshotSizeTemplate: Codable {
    let id: UUID
    let name: String
    let width: String
    let height: String
    let radius: String
    let pixels: Bool
    let ratio: String
    let pointer: Bool
    let delay: Int
    let action: String

    init?(_ form: ScreenshotRegionForm) {
        guard form.fields.count == 5 else { return nil }
        id = form.id
        name = form.name
        width = form.fields[2]
        height = form.fields[3]
        radius = form.fields[4]
        pixels = form.pixels
        ratio = form.ratio
        pointer = form.pointer
        delay = form.delay
        action = form.action
    }
}

extension ScreenshotRegionForm {
    init(template: ScreenshotSizeTemplate) {
        id = template.id
        name = template.name
        displayID = 0
        fields = ["0", "0", template.width, template.height, template.radius]
        pixels = template.pixels
        ratio = template.ratio
        pointer = template.pointer
        delay = template.delay
        action = template.action
    }
}

extension ScreenshotRegion {
    /// Native pixel crops are local to one display, even on a spanning desktop.
    static func crop(displayID: CGDirectDisplayID, pixels: CGRect, scale: CGFloat,
                     layout: [ScreenshotRegionDisplay]) -> Self? {
        guard let display = layout.first(where: { $0.id == displayID }),
              display.scale == scale, scale > 0, !pixels.isEmpty, pixels.integral == pixels else { return nil }
        let local = pixels.applying(.init(scaleX: 1 / scale, y: 1 / scale))
        let rect = display.desktop(local)
        guard display.frame.contains(rect) else { return nil }
        return Self(rect, on: display, layout: layout)
    }
}

extension ScreenshotRegionDisplay {
    /// Fixed presets store desktop points. Switching editor units never rewrites the binding.
    func presetCoordinates(_ rect: CGRect, pixels: Bool) -> CGRect {
        let factor = pixels ? scale : 1
        return local(rect).applying(.init(scaleX: factor, y: factor))
    }

    func presetDesktop(_ coordinates: CGRect, pixels: Bool) -> CGRect {
        let factor = pixels ? 1 / scale : 1
        return desktop(coordinates.applying(.init(scaleX: factor, y: factor)))
    }

    /// Never round an invalid preset into a different crop, or use a resized result as its source.
    func presetPixels(_ rect: CGRect, imageSize: CGSize? = nil) -> CGRect? {
        guard rect.size.width > 0, rect.size.height > 0, scale.isFinite, scale > 0,
              frame.contains(rect) else { return nil }
        let pixels = presetCoordinates(rect, pixels: true)
        guard imageSize == nil || imageSize == pixels.size,
              ScreenshotRegion.crop(displayID: id, pixels: pixels, scale: scale, layout: [self])?.rect == rect
        else { return nil }
        return pixels
    }
}
