// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import UniformTypeIdentifiers

@MainActor
final class ScreenshotWorkspaceExport: NSObject, NSTextFieldDelegate, NSOpenSavePanelDelegate {
    private let shot = FeatureStrings.screenshot(L10n.shared.language)
    private let labels = ScreenshotWorkspaceExportStrings()
    private let panel = NSSavePanel()
    private let preview = NSImageView()
    private let details = NSTextField(wrappingLabelWithString: "")
    private let format = NSPopUpButton()
    private let background = NSPopUpButton()
    private let borderColor = NSPopUpButton()
    private let shadowColor = NSPopUpButton()
    private let quality = NSSlider()
    private let corners = NSSlider()
    private let border = NSSlider()
    private let shadow = NSSlider()
    private let watermark = NSTextField()
    private lazy var metadata = NSButton(checkboxWithTitle: labels.metadata, target: nil, action: nil)
    private lazy var open = NSButton(checkboxWithTitle: labels.open, target: nil, action: nil)
    private let colors: [NSColor] = [.white, .black, .red, .orange, .yellow, .green, .blue, .purple]
    private let source: ScreenshotRenderer.Export
    private var payload: Data?
    private var selected: ScreenshotWorkspaceExportCodec.Format {
        ScreenshotWorkspaceExportCodec.Format.allCases[format.indexOfSelectedItem]
    }

    static func save(_ export: ScreenshotRenderer.Export, current: () -> Bool) -> Bool {
        saveResult(export, current: current) == .success
    }

    static func saveResult(_ export: ScreenshotRenderer.Export, current: () -> Bool) -> ScreenshotOutputResult {
        guard current() else { return .cancelled }
        return ScreenshotWorkspaceExport(export).run(current: current)
    }

    private init(_ export: ScreenshotRenderer.Export) {
        source = export
        super.init()
        panel.delegate = self
        panel.sharingType = .none
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = shot.fileNamePrefix + ".png"
        format.addItems(withTitles: ScreenshotWorkspaceExportCodec.Format.allCases.map { $0.rawValue.uppercased() })
        background.addItem(withTitle: shot.canvasFillTransparent)
        for menu in [background, borderColor, shadowColor] {
            menu.addItems(withTitles: [shot.watermarkColorWhite, shot.watermarkColorBlack,
                shot.watermarkColorRed, shot.watermarkColorOrange, shot.watermarkColorYellow,
                shot.watermarkColorGreen, shot.watermarkColorBlue, shot.watermarkColorPurple])
        }
        shadowColor.selectItem(at: 1)
        for slider in [quality, corners, border, shadow] {
            slider.isContinuous = false
            slider.widthAnchor.constraint(equalToConstant: 105).isActive = true
            slider.maxValue = slider === quality ? 100 : (slider === corners ? 160 : 48)
        }
        quality.doubleValue = 90
        watermark.delegate = self
        watermark.placeholderString = shot.watermarkTextPlaceholder
        watermark.widthAnchor.constraint(equalToConstant: 170).isActive = true
        func row(_ title: String, _ control: NSControl, _ color: NSPopUpButton? = nil) -> [NSView] {
            control.setAccessibilityLabel(title)
            color?.setAccessibilityLabel(title + " " + shot.colorLabel)
            return [NSTextField(labelWithString: title), control, color ?? NSGridCell.emptyContentView]
        }
        let grid = NSGridView(views: [
            row(labels.format, format), row(labels.quality, quality),
            row(shot.backdropLabel, background), row(shot.backdropCornersLabel, corners),
            row(labels.border, border, borderColor), row(shot.shadowLabel, shadow, shadowColor),
            row(shot.watermarkLabel, watermark)
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        let options = NSStackView(views: [grid, NSStackView(views: [metadata, open])])
        options.orientation = .vertical
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.widthAnchor.constraint(equalToConstant: 210).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 160).isActive = true
        preview.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        preview.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        details.widthAnchor.constraint(equalToConstant: 210).isActive = true
        details.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        details.preferredMaxLayoutWidth = 210
        details.alignment = .center
        let summary = NSStackView(views: [preview, details])
        summary.orientation = .vertical
        let accessory = NSStackView(views: [summary, options])
        accessory.spacing = 16
        accessory.setFrameSize(accessory.fittingSize)
        panel.accessoryView = accessory
        for control: NSControl in [format, quality, corners, border, shadow, background, borderColor, shadowColor, metadata] {
            control.target = self
            control.action = #selector(update)
        }
        update()
    }

    func controlTextDidChange(_ notification: Notification) {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        payload = nil
        preview.image = nil
        details.stringValue = "…"
        perform(#selector(update), with: nil, afterDelay: 0.25, inModes: [.common])
    }

    @objc private func update() {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        var style = ScreenshotWorkspaceExportCodec()
        style.format = selected
        if panel.allowedContentTypes != [selected.type] {
            let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
            panel.allowedContentTypes = [selected.type]
            panel.nameFieldStringValue = name + "." + selected.rawValue
        }
        quality.isEnabled = selected.lossy
        metadata.isEnabled = selected != .webp
        style.metadata = metadata.isEnabled && metadata.state == .on
        style.quality = quality.doubleValue / 100
        style.radius = corners.integerValue
        style.border = border.integerValue
        style.shadow = shadow.integerValue
        style.borderColor = colors[borderColor.indexOfSelectedItem]
        style.shadowColor = colors[shadowColor.indexOfSelectedItem]
        style.watermark = watermark.stringValue
        if background.indexOfSelectedItem > 0 {
            style.background = colors[background.indexOfSelectedItem - 1]
        }
        payload = nil
        preview.image = nil
        guard !selected.lossy || style.background != nil else {
            details.stringValue = labels.background
            return
        }
        guard let image = style.render(source.image),
              let bytes = style.encode(image, scale: source.scale),
              let decoded = NSImage(data: bytes) else {
            details.stringValue = labels.failed
            return
        }
        payload = bytes
        preview.image = decoded
        let size = ByteCountFormatter.string(fromByteCount: Int64(bytes.count), countStyle: .file)
        details.stringValue = "\(image.width) × \(image.height) px · \(size)"
    }

    func panel(_ sender: Any, validate url: URL) throws {
        if payload == nil { update() }
        guard payload != nil, selected.accepts(url) else {
            let reason = payload == nil ? details.stringValue : labels.format + " · " + selected.rawValue
            throw NSError(domain: "Tina.ScreenshotExport", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
        }
    }

    private func run(current: () -> Bool) -> ScreenshotOutputResult {
        defer { NSObject.cancelPreviousPerformRequests(withTarget: self) }
        while current(), panel.runModal() == .OK, current(), let url = panel.url {
            guard selected.accepts(url), let payload else { return .failed }
            do {
                try payload.write(to: url, options: .atomic)
                ScreenshotSupport.markAsScreenCapture(url)
            } catch {
                NSAlert(error: error).runModal()
                continue
            }
            if current(), open.state == .on {
                let picker = NSOpenPanel()
                picker.allowedContentTypes = [.applicationBundle]
                picker.directoryURL = URL(fileURLWithPath: "/Applications")
                picker.prompt = labels.open
                if picker.runModal() == .OK, current(), let app = picker.url {
                    let config = NSWorkspace.OpenConfiguration()
                    config.addsToRecentItems = false
                    NSWorkspace.shared.open([url], withApplicationAt: app, configuration: config) { _, error in
                        if let error { DispatchQueue.main.async { NSAlert(error: error).runModal() } }
                    }
                }
            }
            return .success
        }
        return .cancelled
    }
}
