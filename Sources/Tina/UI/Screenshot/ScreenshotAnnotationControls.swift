// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI
import UniformTypeIdentifiers

struct ScreenshotAnnotationControls: View {
    @ObservedObject var model: ScreenshotEditorModel
    let controller: ScreenshotEditorController
    let strings: ScreenshotFeatureStrings
    let commit: () -> Void
    @State private var open = false
    @State private var candidate: ScreenshotAnnotationPalette?
    @State private var invalid: Int?
    @State private var comparing = false
    private var labels: ScreenshotAnnotationStrings { .current }

    var body: some View {
        HStack {
            if model.outputBlocked {
                Button(strings.cancel) { controller.cancelRefresh() }
                if model.refreshing {
                    ProgressView().controlSize(.small)
                } else if let old = model.previousFrame {
                    Button("◧") { comparing.toggle() }
                        .popover(isPresented: $comparing) {
                            if let original = model.previousPreview() {
                                Image(decorative: original, scale: 1).resizable().scaledToFit()
                                    .frame(width: 440, height: 300)
                            }
                        }
                    Text("\(old.image.width)×\(old.image.height) → \(model.baseImage.width)×\(model.baseImage.height)")
                    if let id = model.review.remaining.first {
                        Button("←") { model.nudgeReview(-1, 0) }
                        Button("→") { model.nudgeReview(1, 0) }
                        Button("↑") { model.nudgeReview(0, -1) }
                        Button("↓") { model.nudgeReview(0, 1) }
                        Button("\(labels.review) (\(model.review.remaining.count))") {
                            model.review.approve(id)
                            model.selectedID = model.review.remaining.first
                        }
                    } else {
                        Button(strings.done) { model.finishReview(accept: true) }
                    }
                }
            } else {
                Button { commit(); open.toggle() } label: { Image(systemName: "slider.horizontal.3") }
                    .popover(isPresented: $open) { inspector }
                Button { commit(); model.hideNotes.toggle() } label: {
                    Image(systemName: model.hideNotes ? "eye.slash" : "eye")
                }
                Button { commit(); controller.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .help("F5")
                if controller.onConfirm != nil {
                    Button(strings.done) { commit(); controller.confirm() }.buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button(strings.backdropImageButton) { open = false; controller.replaceFrame() }
                    Button(strings.pinButton + " + " + strings.backdropLabel) { controller.pin(withBackdrop: true) }
                }
                if AppFeature.screenOCR.isAvailable {
                    HStack {
                        Button(L10n.shared.s.ocrName) { open = false; controller.recognize(codes: false) }
                        Button(L10n.shared.s.qrScanName) { open = false; controller.recognize(codes: true) }
                    }
                }
                Divider()
                objectTools
                Divider()
                palette
                Divider()
                Text(labels.warning).font(.caption).fixedSize(horizontal: false, vertical: true)
                Button(FeatureStrings.recentCaptures(L10n.shared.language).title) {
                    RecentCaptureService.shared.showHistoryWindow()
                }
            }.padding()
        }.frame(width: 390, height: 510)
    }

    @ViewBuilder private var objectTools: some View {
        let tool = model.picked.first?.tool ?? model.tool
        HStack {
            Button("⌘⇧C") { model.copiedMarks = model.picked }.disabled(model.picked.isEmpty)
            Button("⌘⇧V") { model.pasteMarks(model.copiedMarks) }.disabled(model.copiedMarks.isEmpty)
            Button { model.pasteMarks(model.picked) } label: { Image(systemName: "plus.square.on.square") }
            Button { model.erasing.toggle() } label: {
                Image(systemName: model.erasing ? "eraser.fill" : "eraser")
            }
            if tool == .line || tool == .arrow {
                Button("⇄") { model.updateSelected { $0.points.reverse() } }
            }
        }
        if tool == .line { Toggle("⦿—⦿—⦿", isOn: $model.polyline) }
        if tool == .arrow { Toggle("↔", isOn: $model.pen.doubleArrow) }
        if [.rect, .ellipse, .line, .arrow, .freehand].contains(tool) {
            Picker(strings.strokeLabel, selection: $model.pen.pattern) {
                Text("━━━━").tag(ScreenshotAnnotationStyle.Pattern.solid)
                Text("━ ━ ━").tag(ScreenshotAnnotationStyle.Pattern.dashed)
                Text("• • • •").tag(ScreenshotAnnotationStyle.Pattern.dotted)
            }.pickerStyle(.segmented)
        }
        if [.highlight, .pixelate].contains(tool) {
            Picker(strings.strokeLabel, selection: $model.pen.shape) {
                Text(strings.toolRect).tag(ScreenshotAnnotationStyle.Shape.box)
                Text(strings.toolEllipse).tag(ScreenshotAnnotationStyle.Shape.oval)
                Text(strings.toolFreehand).tag(ScreenshotAnnotationStyle.Shape.brush)
            }
        }
        if tool == .pixelate {
            Button(labels.repair) { model.blurStyle = .erase }
        }
        if tool == .counter {
            Stepper("\(strings.toolCounter) #\(model.pen.group)", value: $model.pen.group, in: 1...99)
            Stepper("± \(model.pen.start)", value: $model.pen.start, in: 1...9999)
        }
        if [.text, .rect, .ellipse, .highlight, .sticker].contains(tool) {
            Slider(value: $model.pen.rotation, in: -180...180, step: 5) { Text(strings.watermarkRotationLabel) }
        }
        if tool == .text {
            Toggle(strings.backdropLabel, isOn: $model.pen.textBackground)
            Slider(value: $model.pen.outline, in: 0...12) { Text(strings.strokeLabel) }
            HStack {
                ForEach(ScreenshotSupport.ColorID.allCases, id: \.self) { color in
                    Button { model.pen.outlineColor = color.rawValue } label: { dot(color) }
                }
            }
        }
        if tool == .rect {
            Toggle(strings.backdropCornersLabel, isOn: $model.pen.rounded)
            Slider(value: $model.pen.magnification, in: 1...5, step: 0.25) { Text("🔍 ×") }
            if model.pen.magnification > 1 {
                Slider(value: $model.pen.bubbleOffset.x, in: -model.imageSize.width...model.imageSize.width) { Text("↔") }
                Slider(value: $model.pen.bubbleOffset.y, in: -model.imageSize.height...model.imageSize.height) { Text("↕") }
                Toggle(strings.toolLine, isOn: $model.pen.connector)
            }
        }
        if ![.redact, .pixelate].contains(tool) {
            Slider(value: $model.pen.opacity, in: 0.05...1) { Text(strings.watermarkOpacityLabel) }
        }
        HStack {
            Button("[ + ]") { model.nibs.append((model.color, model.stroke, model.pen)) }
                .disabled(model.nibs.count >= 5)
            ForEach(model.nibs.indices, id: \.self) { i in
                Button {
                    let nib = model.nibs[i]
                    model.color = nib.0
                    model.stroke = nib.1
                    model.pen = nib.2
                } label: { dot(model.nibs[i].0) }
            }
            Button("−") { model.nibs.removeLast() }.disabled(model.nibs.isEmpty)
        }
    }

    private func dot(_ id: ScreenshotSupport.ColorID) -> some View {
        Circle().fill(Color(nsColor: ScreenshotRenderer.nsColor(id))).frame(width: 16, height: 16)
    }

    @ViewBuilder private var palette: some View {
        TextField(strings.colorLabel, text: $model.palette.name)
        HStack {
            ForEach(model.palette.colors, id: \.self) { color in
                dot(.sanitized(color)).draggable(color)
                    .dropDestination(for: String.self) { values, _ in
                        guard let first = values.first, let i = model.palette.colors.firstIndex(of: first),
                              let j = model.palette.colors.firstIndex(of: color) else { return false }
                        model.palette.colors.remove(at: i)
                        model.palette.colors.insert(first, at: j)
                        return true
                    }
                    .onTapGesture { model.color = .sanitized(color) }
                    .contextMenu {
                        Button("−") { model.palette.colors.removeAll { $0 == color } }
                            .disabled(model.palette.colors.count == 1)
                    }
            }
            Menu("+") {
                ForEach(ScreenshotSupport.ColorID.allCases, id: \.self) { color in
                    Button { model.palette.colors.append(color.rawValue) } label: { dot(color) }
                        .disabled(model.palette.colors.contains(color.rawValue))
                }
            }.fixedSize()
        }
        HStack {
            Button("↺") { model.palette.colors = ScreenshotSupport.ColorID.allCases.map(\.rawValue) }
            Button(strings.saveButton) { savePalette(model.palette) }
            Menu(strings.colorLabel) {
                ForEach(model.savedPalettes, id: \.name) { item in
                    Button(item.name) { model.palette = item }
                }
            }
            Button("⇩ JSON") { loadPalette() }
            Button("⇧ JSON") { exportPalette() }
        }
        if let invalid { Text("⚠ JSON #\(invalid)").foregroundStyle(.orange) }
        if let candidate {
            Text("→ " + candidate.name)
            HStack {
                ForEach(candidate.colors, id: \.self) { color in dot(.sanitized(color)) }
                Button(strings.saveAsButton) { savePalette(candidate) }
                Button(strings.cancel) { self.candidate = nil }
            }
        }
        if let data = try? JSONEncoder().encode(model.palette) {
            ShareLink(item: String(decoding: data, as: UTF8.self))
        }
    }

    private func validated(_ data: Data) -> ScreenshotAnnotationPalette? {
        invalid = nil
        do {
            return try ScreenshotAnnotationPalette.decode(data, allowed: Set(ScreenshotSupport.ColorID.allCases.map(\.rawValue)))
        } catch {
            invalid = (error as? ScreenshotAnnotationPalette.Invalid)?.position ?? 0
            return nil
        }
    }

    private func savePalette(_ item: ScreenshotAnnotationPalette) {
        guard let data = try? JSONEncoder().encode(item), var copy = validated(data) else { return }
        var index = 2
        while model.savedPalettes.contains(where: { $0.name == copy.name }) {
            copy.name = String(item.name.prefix(30)) + " (\(index))"
            index += 1
        }
        model.savedPalettes.append(copy)
        model.palette = copy
        candidate = nil
    }

    private func loadPalette() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        candidate = nil
        guard let handle = try? FileHandle(forReadingFrom: url) else { invalid = 0; return }
        defer { try? handle.close() }
        candidate = validated((try? handle.read(upToCount: 4097)) ?? Data())
    }

    private func exportPalette() {
        guard let data = try? JSONEncoder().encode(model.palette), validated(data) != nil else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url, options: .atomic) } catch { invalid = 0 }
    }
}
