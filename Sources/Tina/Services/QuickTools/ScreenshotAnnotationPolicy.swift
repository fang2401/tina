// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

struct ScreenshotAnnotationStyle: Equatable {
    enum Pattern: Int, CaseIterable, Codable { case solid, dashed, dotted }
    enum Shape: Int, CaseIterable, Codable { case box, oval, brush }
    var pattern = Pattern.solid
    var shape = Shape.box
    var opacity: CGFloat = 1
    var rotation: CGFloat = 0
    var rounded = false
    var doubleArrow = false
    var textBackground = false
    var outline: CGFloat = 0
    var outlineColor = "black"
    var group = 1
    var start = 1
    var magnification: CGFloat = 1
    var bubbleOffset = CGPoint(x: 100, y: 100)
    var connector = true
}

struct ScreenshotAnnotationPalette: Codable, Equatable {
    var name: String
    var colors: [String]

    struct Invalid: Error {
        let position: Int
    }

    static func decode(_ data: Data, allowed: Set<String>) throws -> Self {
        guard data.count <= 4096,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["name"] as? String,
              (1...40).contains(name.count), name.utf8.count <= 256,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil,
              let entries = object["colors"] as? [Any], !entries.isEmpty else { throw Invalid(position: 0) }
        guard entries.count <= 16 else { throw Invalid(position: 17) }
        var palette = Self(name: name, colors: [])
        var seen = Set<String>()
        for (index, entry) in entries.enumerated() {
            guard let color = entry as? String, allowed.contains(color), seen.insert(color).inserted else {
                throw Invalid(position: index + 1)
            }
            palette.colors.append(color)
        }
        return palette
    }
}

struct ScreenshotRefreshReview {
    private(set) var remaining: [UUID]
    var ready: Bool { remaining.isEmpty }

    mutating func approve(_ id: UUID) {
        if remaining.first == id { remaining.removeFirst() }
    }
}

extension ScreenshotAnnotationStyle {
    static func constrained(_ point: CGPoint, from start: CGPoint, square: Bool) -> CGPoint {
        let x = point.x - start.x, y = point.y - start.y
        let side = max(abs(x), abs(y))
        if square {
            return CGPoint(x: start.x + (x < 0 ? -side : side), y: start.y + (y < 0 ? -side : side))
        }
        let step = CGFloat.pi / 4
        let angle = (atan2(y, x) / step).rounded() * step
        return CGPoint(x: start.x + cos(angle) * hypot(x, y), y: start.y + sin(angle) * hypot(x, y))
    }
}

/// Undo may restore the same CGImage. Each revision still needs a fresh identity.
struct ScreenshotEditorOutputPolicy {
    private(set) var revision = Progress(totalUnitCount: 1)
    private(set) var closed = false
    var requiresConfirmation = false

    mutating func revise() {
        revision.cancel()
        if !closed { revision = Progress(totalUnitCount: 1) }
    }

    mutating func close() {
        closed = true
        revise()
    }

    func permits(blocked: Bool, confirming: Bool = false) -> Bool {
        !closed && !blocked && requiresConfirmation == confirming
    }
}

/// Only reusable brush attributes travel between documents. In particular,
/// a nib must never transplant a magnifier, counter group or mask geometry.
struct ScreenshotAnnotationNib: Codable, Equatable {
    var color: String
    var stroke: String
    var pattern: ScreenshotAnnotationStyle.Pattern
    var opacity: CGFloat

    func applying(to style: ScreenshotAnnotationStyle) -> ScreenshotAnnotationStyle {
        var result = style
        result.pattern = pattern
        result.opacity = opacity
        return result
    }
}

struct ScreenshotAnnotationPreferences: Codable, Equatable {
    static let key = "screenshotAnnotationPreferences"
    static let paletteLimit = 16
    var current: ScreenshotAnnotationPalette?
    var saved: [ScreenshotAnnotationPalette] = []
    var brushes: [String: ScreenshotAnnotationNib] = [:]
    var nibs: [ScreenshotAnnotationNib] = []

    static func decode(_ raw: String, colors: Set<String>, strokes: Set<String>,
                       tools: Set<String>) -> Self? {
        guard raw.utf8.count <= 65536,
              let value = try? JSONDecoder().decode(Self.self, from: Data(raw.utf8)),
              value.saved.count <= paletteLimit,
              Set(value.saved.map(\.name)).count == value.saved.count,
              value.nibs.count <= 5, Set(value.brushes.keys).isSubset(of: tools) else { return nil }
        for palette in value.saved + [value.current].compactMap({ $0 }) {
            guard let data = try? JSONEncoder().encode(palette),
                  (try? ScreenshotAnnotationPalette.decode(data, allowed: colors)) == palette else { return nil }
        }
        for nib in value.nibs + value.brushes.values {
            guard colors.contains(nib.color), strokes.contains(nib.stroke),
                  (0.05...1).contains(nib.opacity) else { return nil }
        }
        return value
    }

    static func copyName(_ name: String, among saved: [ScreenshotAnnotationPalette]) -> String {
        var candidate = name
        var number = 2
        while saved.contains(where: { $0.name == candidate }) {
            let suffix = " (\(number))"
            var base = String(name.prefix(40 - suffix.count))
            while base.utf8.count + suffix.utf8.count > 256 { base.removeLast() }
            candidate = base + suffix
            number += 1
        }
        return candidate
    }
}
