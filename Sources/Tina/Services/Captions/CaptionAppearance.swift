// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct CaptionStyle: Codable {
    var family = ""
    var bold = true
    var foreground = 0xffffff
    var translated = 0xb4e5ff
    var highlight = 0xffca64
    var highlightEnabled = true
    var stroke = 0
    var outline = 0.0
    var background = 0
    var opacity = 0.78
    var transparent = false

    static let standard = CaptionStyle()
    init() {}

    static func color(_ rgb: Int) -> Color {
        Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }

    var backdrop: Color { Self.color(background).opacity(transparent ? 0 : opacity) }
}

@dynamicMemberLookup
struct CaptionAppearance: RawRepresentable {
    static let standard = CaptionAppearance()
    private var value = CaptionStyle()
    init() {}
    init?(rawValue: String) {
        guard let decoded = try? JSONDecoder().decode(CaptionStyle.self, from: Data(rawValue.utf8)) else { return nil }
        value = decoded
        value.opacity = min(1, max(0, value.opacity))
        value.outline = min(3, max(0, value.outline))
    }
    var rawValue: String {
        (try? JSONEncoder().encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
    subscript<T>(dynamicMember path: WritableKeyPath<CaptionStyle, T>) -> T {
        get { value[keyPath: path] }
        set { value[keyPath: path] = newValue }
    }
    var backdrop: Color { value.backdrop }
}

struct CaptionDisplayLines: View {
    let lines: [String]
    let fontSize: Double
    let maxLines: Int
    var translationOnly = false
    var preview = false
    @ObservedObject private var service = CaptionService.shared
    @AppStorage("captionsAppearance") private var style = CaptionAppearance.standard

    var body: some View {
        VStack(spacing: 2) {
            ForEach(lines.indices, id: \.self) { index in
                let text = lines[index]
                let translated = translationOnly || index > 0
                let start = preview ? 8 : service.liveChangeStart
                let highlight = !translated && style.highlightEnabled && (preview || !service.liveIsFinal)
                let split = highlight ? min(text.count, max(0, start)) : text.count
                let line = Text(verbatim: String(text.prefix(split)))
                    .foregroundColor(CaptionStyle.color(translated ? style.translated : style.foreground))
                    + Text(verbatim: String(text.dropFirst(split)))
                    .foregroundColor(CaptionStyle.color(style.highlight)).underline(highlight)
                let outline = CaptionStyle.color(style.stroke)
                line
                    .font(style.family.isEmpty ? .system(size: fontSize, design: .rounded) :
                        .custom(style.family, fixedSize: fontSize))
                    .fontWeight(style.bold ? .semibold : .regular)
                    .shadow(color: outline, radius: 0, x: style.outline)
                    .shadow(color: outline, radius: 0, x: -style.outline)
                    .shadow(color: outline, radius: 0, y: style.outline)
                    .shadow(color: outline, radius: 0, y: -style.outline)
                    .lineLimit(lines.count == 2 ? max(1, (maxLines + 1 - index) / 2) : max(1, maxLines))
                    .truncationMode(.head).minimumScaleFactor(0.72)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(text)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CaptionAppearanceSettings: View {
    @ObservedObject private var l10n = L10n.shared
    private var preview: [String] {
        let original: AppLanguage = l10n.language == .enUS ? .zhHans : .enUS
        return [Strings.localized(original).obStepWelcomeTitle, l10n.s.obStepWelcomeTitle]
    }

    @AppStorage("captionsAppearance") private var style = CaptionAppearance.standard
    @AppStorage(DefaultsKey.captionsFontSize) private var size = 20.0
    @AppStorage(DefaultsKey.captionsMaxLines) private var lines = 2

    var body: some View {
        DisclosureGroup(captionControls.appearance) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Picker(captionControls.font, selection: $style.family) {
                        Text(captionControls.system).tag("")
                        ForEach(NSFontManager.shared.availableFontFamilies.sorted(), id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    Toggle(captionControls.bold, isOn: $style.bold)
                }
                HStack {
                    color(captionControls.original, \.foreground)
                    color(captionControls.translation, \.translated)
                    color(captionControls.outline, \.stroke)
                    Slider(value: $style.outline, in: 0...3, step: 0.5)
                }
                HStack {
                    Toggle(captionControls.highlightChanges, isOn: $style.highlightEnabled)
                    color(captionControls.highlight, \.highlight)
                }
                HStack {
                    Toggle(captionControls.transparent, isOn: $style.transparent)
                    color(captionControls.background, \.background)
                    Slider(value: $style.opacity, in: 0...1).disabled(style.transparent)
                }
                CaptionDisplayLines(lines: preview, fontSize: size,
                                    maxLines: lines, preview: true)
                    .padding(10).background(style.backdrop).background(
                        LinearGradient(colors: [.white, .black], startPoint: .leading, endPoint: .trailing))
                Button(captionControls.resetAppearance) {
                    style = .standard
                    size = 20
                    lines = 2
                }
            }.padding(.vertical, 6)
        }
    }

    private func color(_ label: String, _ path: WritableKeyPath<CaptionAppearance, Int>) -> some View {
        ColorPicker(label, selection: Binding(
            get: { CaptionStyle.color(style[keyPath: path]) },
            set: { value in
                guard let c = NSColor(value).usingColorSpace(.sRGB) else { return }
                style[keyPath: path] = Int(c.redComponent * 255) << 16 |
                    Int(c.greenComponent * 255) << 8 | Int(c.blueComponent * 255)
            }), supportsOpacity: false)
    }
}
