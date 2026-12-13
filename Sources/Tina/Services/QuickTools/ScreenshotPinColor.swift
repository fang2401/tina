// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

struct ScreenshotPinColor {
    let color: NSColor

    private init(color: NSColor) { self.color = color }

    init?(_ raw: String, explicit: Bool = false) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hex = value.hasPrefix("#") ? String(value.dropFirst()) :
            value.hasPrefix("0x") ? String(value.dropFirst(2)) : value
        if (explicit || value != hex || (hex.count == 6 && hex.contains(where: \.isLetter))),
           [3, 6].contains(hex.count), hex.allSatisfy(\.isHexDigit),
           let number = Int(hex.count == 3 ? hex.map { "\($0)\($0)" }.joined() : hex, radix: 16) {
            color = NSColor(srgbRed: CGFloat(number >> 16) / 255, green: CGFloat(number >> 8 & 255) / 255,
                            blue: CGFloat(number & 255) / 255, alpha: 1)
            return
        }
        guard explicit || value.hasPrefix("rgb") else { return nil }
        var body = (value.hasPrefix("rgb") ? String(value.dropFirst(3)) : value)
            .trimmingCharacters(in: .whitespaces)
        if body.hasPrefix("("), body.hasSuffix(")") { body = String(body.dropFirst().dropLast()) }
        let parts = body.contains(",") ? body.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            : body.split(whereSeparator: \.isWhitespace).map(String.init)
        let numbers = parts.compactMap(Double.init)
        guard parts.count == 3, numbers.count == 3,
              parts.allSatisfy({ $0.allSatisfy { $0.isNumber || $0 == "." } }),
              numbers.allSatisfy({ (0...255).contains($0) }) else { return nil }
        let divisor = body.contains(".") && numbers.allSatisfy({ $0 <= 1 }) ? 1.0 : 255.0
        color = NSColor(srgbRed: numbers[0] / divisor, green: numbers[1] / divisor,
                        blue: numbers[2] / divisor, alpha: 1)
    }

    func values(uppercase: Bool = true, prefix: String = "#") -> [String] {
        let bytes = [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
        let hex = bytes.map { String(format: uppercase ? "%02X" : "%02x", $0) }.joined()
        return [prefix + hex, "RGB(\(bytes.map(String.init).joined(separator: ", ")))",
                String(format: "HSV(%.0f°, %.0f%%, %.0f%%)", locale: Locale(identifier: "en_US_POSIX"),
                       (color.hueComponent * 360).rounded().truncatingRemainder(dividingBy: 360),
                       color.saturationComponent * 100, color.brightnessComponent * 100)]
    }

    /// Coordinates are top-left pixels of the flattened, protected output.
    static func sample(_ image: CGImage, x: Int, y: Int) -> ScreenshotPinColor? {
        guard x >= 0, y >= 0, x < image.width, y < image.height,
              let rgb = QuickToolsSupport.sampledColor(in: image, x: x, y: y)?.usingColorSpace(.sRGB),
              rgb.alphaComponent > 0 else { return nil }
        return ScreenshotPinColor(color: rgb)
    }
}
