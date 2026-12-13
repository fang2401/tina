// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

struct ScreenshotAnnotationStyle: Equatable {
    enum Pattern: Int, CaseIterable { case solid, dashed, dotted }
    enum Shape: Int, CaseIterable { case box, oval, brush }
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
              let palette = try? JSONDecoder().decode(Self.self, from: data),
              (1...40).contains(palette.name.count),
              !palette.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              palette.name.rangeOfCharacter(from: .controlCharacters) == nil,
              (1...16).contains(palette.colors.count) else { throw Invalid(position: 0) }
        var seen = Set<String>()
        for (index, color) in palette.colors.enumerated() {
            guard allowed.contains(color), seen.insert(color).inserted else {
                throw Invalid(position: index + 1)
            }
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
