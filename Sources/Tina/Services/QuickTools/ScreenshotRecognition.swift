// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI
@preconcurrency import Vision

@MainActor
final class ScreenshotRecognition: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = ScreenshotRecognition()
    private var panel: NSPanel?
    private var request: VNImageBasedRequest?
    @Published fileprivate var rows = [String]()
    @Published fileprivate var status = ""
    @Published fileprivate var busy = false

    func cancel() {
        request?.cancel()
        request = nil
        panel?.delegate = nil
        panel?.close()
        panel = nil
        rows.removeAll()
        busy = false
    }

    func windowWillClose(_ notification: Notification) {
        panel = nil
        cancel()
    }

    func recognize(image: CGImage, codes: Bool) {
        cancel()
        guard AppFeature.screenshot.isAvailable, AppFeature.screenOCR.isAvailable else { return }
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 510),
                             styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel = window
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.level = .floating
        window.hidesOnDeactivate = false
        window.title = codes ? L10n.shared.s.qrScanName : L10n.shared.s.ocrName
        window.contentView = NSHostingView(rootView: ScanResults(service: self, image: image, codes: codes))
        window.center()
        window.makeKeyAndOrderFront(nil)
        scan(image, codes: codes)
    }

    fileprivate func scan(_ image: CGImage, codes: Bool) {
        guard panel != nil, AppFeature.screenOCR.isAvailable, AppFeature.screenshot.isAvailable else { return }
        request?.cancel()
        let strings = ScreenshotPinInputStrings.strings(L10n.shared.language)
        rows = []
        status = strings.busy
        busy = true
        let work: VNImageBasedRequest
        if codes {
            let barcode = VNDetectBarcodesRequest()
            barcode.symbologies = BarcodeDetector.scanSymbologies
            work = barcode
        } else {
            let text = VNRecognizeTextRequest()
            text.recognitionLevel = .accurate
            text.automaticallyDetectsLanguage = true
            work = text
        }
        request = work
        DispatchQueue.global(qos: .userInitiated).async {
            let result: [String]?
            do {
                try VNImageRequestHandler(cgImage: image).perform([work])
                if let barcode = work as? VNDetectBarcodesRequest {
                    result = barcode.results?.compactMap(\.payloadStringValue) ?? []
                } else {
                    result = (work as? VNRecognizeTextRequest)?.results?.compactMap {
                        $0.topCandidates(1).first?.string
                    } ?? []
                }
            } catch {
                result = nil
            }
            DispatchQueue.main.async {
                guard self.request === work else { return }
                guard AppFeature.screenOCR.isAvailable, AppFeature.screenshot.isAvailable else {
                    self.cancel()
                    return
                }
                self.request = nil
                self.busy = false
                self.rows = result?.filter { !$0.isEmpty } ?? []
                self.status = result == nil ? strings.failed :
                    self.rows.isEmpty ? (codes ? strings.none : L10n.shared.s.ocrNoText) : ""
            }
        }
    }

    fileprivate func copy(_ text: String) {
        guard panel != nil, AppFeature.screenOCR.isAvailable, AppFeature.screenshot.isAvailable else { return }
        let board = NSPasteboard.general
        board.clearContents()
        status = board.setString(text, forType: .string) ? L10n.shared.s.copiedToClipboard :
            ScreenshotPinInputStrings.strings(L10n.shared.language).copyFailed
    }
}

private struct ScanResults: View {
    @ObservedObject var service: ScreenshotRecognition
    let image: CGImage
    let codes: Bool
    @State private var box = CGRect.zero
    @State private var link: URL?
    private let labels = ScreenshotPinInputStrings.strings(L10n.shared.language)

    var body: some View {
        VStack {
            Image(decorative: image, scale: 1)
                .resizable().scaledToFit()
                .overlay {
                    GeometryReader { proxy in
                        Rectangle().stroke(Color.accentColor, lineWidth: 2)
                            .frame(width: box.width, height: box.height)
                            .position(x: box.midX, y: box.midY)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .gesture(DragGesture().onChanged { drag in
                                box = CGRect(origin: drag.startLocation, size: drag.translation).standardized
                                    .intersection(CGRect(origin: .zero, size: proxy.size))
                            }.onEnded { _ in
                                let scale = CGFloat(image.width) / proxy.size.width
                                guard box.width > 1, box.height > 1,
                                      let crop = image.cropping(to: box.applying(.init(scaleX: scale, y: scale))) else { return }
                                service.scan(crop, codes: codes)
                            })
                    }
                }
                .frame(height: 150)
                .accessibilityLabel(labels.area)
            HStack {
                Button(labels.area + " · 100%") {
                    box = .zero
                    service.scan(image, codes: codes)
                }
                Spacer()
                if service.busy { ProgressView().controlSize(.small) }
                Text(service.status)
            }
            List(service.rows.indices, id: \.self) { index in
                let value = service.rows[index]
                HStack {
                    Text(verbatim: value).textSelection(.enabled)
                    Spacer()
                    if let url = QuickToolsSupport.openableURL(from: value) {
                        Button(L10n.shared.s.qrResultOpen) { link = url }
                    }
                    Button(L10n.shared.s.menuCopy) { service.copy(value) }
                }.buttonStyle(.borderless)
            }
            HStack {
                Button(L10n.shared.s.menuClose) { service.cancel() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(labels.copyAll) { service.copy(service.rows.joined(separator: "\n")) }
                    .disabled(service.rows.isEmpty)
            }
        }.padding()
        .alert(L10n.shared.s.qrResultOpen, isPresented: Binding(get: { link != nil },
               set: { if !$0 { link = nil } }), presenting: link) { url in
            Button(L10n.shared.s.qrResultOpen) { NSWorkspace.shared.open(url) }
            Button(FeatureStrings.screenshot(L10n.shared.language).cancel, role: .cancel) {}
        } message: { url in Text(verbatim: url.absoluteString) }
    }
}
