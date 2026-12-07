// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AppleMenuLogoSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.appleMenuLogoStyle) private var rawStyle = AppleMenuLogoStyle.system.rawValue
    @AppStorage(DefaultsKey.appleMenuLogoColor) private var rawColor = AppleMenuLogoStyle.defaultColor
    @AppStorage(DefaultsKey.appleMenuLogoEmoji) private var rawEmoji = AppleMenuLogoStyle.defaultEmoji
    @FocusState private var editingEmoji: Bool
    @State private var emojiDraft = ""
    @State private var choosingImage = false
    @State private var importedImage: NSImage?
    @State private var imageError: ImageError?

    private enum ImageError { case importFailed, removeFailed }

    private var text: AppleMenuLogoStrings { .localized(l10n.language) }
    private var currentStyle: AppleMenuLogoStyle { AppleMenuLogoStyle(preference: rawStyle) }

    private var style: Binding<AppleMenuLogoStyle> {
        Binding(get: { currentStyle }, set: { rawStyle = $0.rawValue })
    }

    private var color: Binding<Color> {
        Binding(get: {
            let normalized = AppleMenuLogoStyle.normalizedColor(rawColor)
            let rgb = UInt32(normalized.dropFirst(), radix: 16) ?? 0xFF453A
            return Color(red: Double((rgb >> 16) & 255) / 255,
                         green: Double((rgb >> 8) & 255) / 255,
                         blue: Double(rgb & 255) / 255)
        }, set: { value in
            guard let rgb = NSColor(value).usingColorSpace(.sRGB) else { return }
            func byte(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
            rawColor = String(format: "#%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsMenuRow(symbol: "apple.logo", title: text.title, selection: style) {
                ForEach(AppleMenuLogoStyle.allCases) { option in
                    Text(text.label(for: option)).tag(option)
                }
            }
            if currentStyle == .customColor {
                ColorPicker(text.label(for: .customColor), selection: color, supportsOpacity: false)
            } else if currentStyle == .customEmoji {
                HStack {
                    Text(text.label(for: .customEmoji))
                    Spacer()
                    TextField(text.label(for: .customEmoji), text: $emojiDraft, prompt: Text(verbatim: AppleMenuLogoStyle.defaultEmoji))
                        .labelsHidden()
                        .multilineTextAlignment(.center)
                        .frame(width: 96)
                        .focused($editingEmoji)
                        .onSubmit(commitEmoji)
                        .onChange(of: editingEmoji) { _, editing in
                            if !editing { commitEmoji() }
                        }
                }
            } else if currentStyle == .customImage {
                HStack {
                    if let importedImage {
                        Image(nsImage: importedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 24, height: 24)
                            .accessibilityHidden(true)
                    }
                    Spacer()
                    Button(text.chooseImage) {
                        imageError = nil
                        choosingImage = true
                    }
                    if importedImage != nil {
                        Button(text.removeImage, role: .destructive, action: removeImage)
                    }
                }
                if let imageError {
                    Label(imageError == .importFailed ? text.imageImportFailed : text.imageRemoveFailed,
                          systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Text(text.caption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            emojiDraft = AppleMenuLogoStyle.sanitizedEmoji(rawEmoji)
            if currentStyle == .customImage { refreshImage() }
        }
        .onChange(of: currentStyle) { _, choice in
            if choice == .customImage { refreshImage() }
        }
        .onChange(of: rawEmoji) { _, value in
            if !editingEmoji { emojiDraft = AppleMenuLogoStyle.sanitizedEmoji(value) }
        }
        .onReceive(NotificationCenter.default.publisher(for: AppleMenuLogoImageStore.didChangeNotification)) { _ in
            refreshImage()
        }
        .fileImporter(isPresented: $choosingImage, allowedContentTypes: [.image], onCompletion: importImage)
    }

    private func commitEmoji() {
        let value = AppleMenuLogoStyle.sanitizedEmoji(emojiDraft)
        emojiDraft = value
        if rawEmoji != value { rawEmoji = value }
    }

    private func refreshImage() {
        importedImage = AppleMenuLogoImageStore.preview()
    }

    private func importImage(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            try AppleMenuLogoImageStore.importImage(at: url)
            refreshImage()
        } catch CocoaError.userCancelled {
            return
        } catch {
            imageError = .importFailed
        }
    }

    private func removeImage() {
        imageError = nil
        do {
            try AppleMenuLogoImageStore.remove()
            refreshImage()
        } catch {
            imageError = .removeFailed
        }
    }
}
