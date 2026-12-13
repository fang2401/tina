// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

struct ScreenshotPinImportStyle {
    var font = NSFont.systemFont(ofSize: 18)
    var spacing: CGFloat = 4
    var padding: CGFloat = 16
    var width: CGFloat = 540
    var ink = NSColor.black
    var paper = NSColor.white
    var rich = false
    var uppercase = true
    var prefix = "#"
    var format = 0

    func draw(_ text: String, html: String?, card: ScreenshotPinColor?) -> ScreenshotPinInput? {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = spacing
        paragraph.lineBreakMode = .byCharWrapping
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: paragraph]
        var display = text
        var source = text
        if let card {
            var values = card.values(uppercase: uppercase, prefix: prefix)
            source = values[format]
            values.insert(values.remove(at: format), at: 0)
            display = "sRGB\n" + values.joined(separator: "\n")
        }
        let string = NSMutableAttributedString(string: display, attributes: attrs)
        if rich, card == nil, let html {
            // Interpret only the literal formatting tokens produced by sanitized().
            string.mutableString.setString("")
            var traits: NSFontTraitMask = []
            for piece in html.components(separatedBy: "<").enumerated() {
                let parts = piece.element.split(separator: ">", maxSplits: 1, omittingEmptySubsequences: false)
                if parts.count == 2 {
                    switch parts[0] {
                    case "b": traits.insert(.boldFontMask)
                    case "/b": traits.remove(.boldFontMask)
                    case "i": traits.insert(.italicFontMask)
                    case "/i": traits.remove(.italicFontMask)
                    case "br": string.append(NSAttributedString(string: "\n", attributes: attrs))
                    default: break
                    }
                }
                var run = attrs
                run[.font] = NSFontManager.shared.convert(font, toHaveTrait: traits)
                let content = String(parts.last ?? "").replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
                string.append(NSAttributedString(string: content, attributes: run))
            }
        }
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let bounds = string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                         options: options).integral
        let swatch: CGFloat = card == nil ? 0 : 86
        let size = CGSize(width: bounds.width + 2 * padding, height: bounds.height + 2 * padding + swatch)
        guard size.height <= 30_000, size.width * size.height <= 14_000_000,
              let context = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: 2, y: 2)
        context.setFillColor(paper.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        if let card {
            context.setFillColor(card.color.cgColor)
            context.fill(CGRect(x: 0, y: size.height - swatch, width: size.width, height: swatch))
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        string.draw(with: CGRect(x: padding, y: padding, width: width, height: bounds.height), options: options)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = context.makeImage() else { return nil }
        return ScreenshotPinInput(image: image, scale: 2, text: source, html: card == nil ? html : nil)
    }
}

@MainActor
final class ScreenshotPinImportControls {
    let stack = NSStackView()
    let field = NSTextField()
    let mode = NSPopUpButton()
    let fonts = NSPopUpButton()
    let format = NSPopUpButton()
    let prefix = NSPopUpButton()
    let uppercase = NSButton(checkboxWithTitle: "ABC", target: nil, action: nil)
    let ink = NSColorWell()
    let paper = NSColorWell()
    let size = NSTextField(string: "18")
    let spacing = NSTextField(string: "4")
    let padding = NSTextField(string: "16")
    let width = NSTextField(string: "540")

    init(text: String, rich: Bool, color: Bool) {
        let shot = FeatureStrings.screenshot(L10n.shared.language)
        let labels = ScreenshotPinInputStrings.strings(L10n.shared.language)
        stack.orientation = .vertical
        stack.alignment = .leading
        field.stringValue = text
        field.widthAnchor.constraint(equalToConstant: 410).isActive = true
        field.maximumNumberOfLines = 3
        field.setAccessibilityLabel(shot.toolText)
        stack.addArrangedSubview(field)
        mode.addItems(withTitles: [shot.toolText, shot.colorLabel] + (rich ? ["HTML"] : []))
        mode.selectItem(at: color ? 1 : 0)
        fonts.addItems(withTitles: NSFontManager.shared.availableFontFamilies)
        fonts.selectItem(withTitle: "Helvetica")
        format.addItems(withTitles: ["HEX", "RGB", "HSV"])
        prefix.addItems(withTitles: ["#", "0x", "∅"])
        uppercase.state = .on
        ink.color = .black
        paper.color = .white
        func row(_ name: String, _ views: NSView...) {
            let line = NSStackView(views: [NSTextField(labelWithString: name)] + views)
            for view in views {
                view.setAccessibilityLabel(name)
                if view is NSTextField { view.widthAnchor.constraint(equalToConstant: 70).isActive = true }
            }
            stack.addArrangedSubview(line)
        }
        row(shot.toolText, mode, fonts)
        row(shot.fontSizeLabel, size)
        row(labels.spacing, spacing)
        row(labels.padding, padding)
        row(L10n.shared.s.mediaWidth, width)
        row(shot.colorLabel, ink)
        row(shot.backdropLabel, paper)
        row("sRGB", format, prefix, uppercase)
        stack.frame.size = stack.fittingSize
    }

    var style: ScreenshotPinImportStyle {
        let pointSize = CGFloat(min(96, max(8, size.integerValue)))
        return ScreenshotPinImportStyle(font: NSFont(name: fonts.title, size: pointSize) ?? .systemFont(ofSize: pointSize),
            spacing: CGFloat(min(60, max(0, spacing.integerValue))), padding: CGFloat(min(128, max(0, padding.integerValue))),
            width: CGFloat(min(2000, max(160, width.integerValue))), ink: ink.color, paper: paper.color,
            rich: mode.indexOfSelectedItem == 2, uppercase: uppercase.state == .on,
            prefix: prefix.indexOfSelectedItem == 2 ? "" : prefix.title, format: format.indexOfSelectedItem)
    }
}
