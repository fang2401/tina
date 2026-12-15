// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import UniformTypeIdentifiers

@MainActor
final class ScreenshotPinImport {
    static let shared = ScreenshotPinImport()
    typealias Receiver = (ScreenshotPinInput) -> Void
    private var task: Task<Void, Never>?
    private var batch: ScreenshotWorkspaceBatch?
    private var modal: NSWindow?
    private var revision: Int?
    private var configureInput = false
    private var labels: ScreenshotPinInputStrings { .strings(L10n.shared.language) }
    private var shot: ScreenshotFeatureStrings { FeatureStrings.screenshot(L10n.shared.language) }

    func cancelWorkspace() {
        if batch != nil { cancel() }
    }

    func cancel() {
        let old = batch
        batch = nil
        task?.cancel()
        task = nil
        if let modal, NSApp.modalWindow === modal { NSApp.abortModal() }
        let window = modal
        modal = nil
        (window as? NSOpenPanel)?.cancel(nil)
        window?.orderOut(nil)
        revision = nil
        configureInput = false
        if let old {
            ScreenshotRecognition.shared.cancelWorkspace(old)
            old.cancel()
        }
    }

    private func finishImport() {
        guard !Task.isCancelled else { return }
        let completed = batch
        batch = nil
        task = nil
        let valid = current
        revision = nil
        configureInput = false
        if valid { completed?.close() } else { completed?.cancel() }
    }

    private var current: Bool {
        !Task.isCancelled && AppFeature.screenshot.isAvailable &&
            (revision == nil || revision == NSPasteboard.general.changeCount)
    }

    private struct Item {
        var url: URL?
        var bitmap: Data?
        var text: String?
        var html: String?
        var rtf: Data?

        var label: String {
            if let url {
                let ext = url.pathExtension
                let image = UTType(filenameExtension: ext)?.conforms(to: .image) == true
                return (image || bitmap != nil ? "✓ " : "⚠︎ ") + (ext.isEmpty ? "?" : ext.uppercased())
            }
            if bitmap != nil { return "✓ 🖼" }
            if html != nil { return "HTML" }
            if rtf != nil { return "RTF" }
            return text != nil ? "TXT" : "⚠︎"
        }
    }

    func readClipboard(batch: ScreenshotWorkspaceBatch? = nil, receive: @escaping Receiver) {
        cancel()
        guard AppFeature.screenshot.isAvailable else { batch?.record("denied"); batch?.close(); return }
        self.batch = batch
        configureInput = NSEvent.modifierFlags.contains(.option)
        let count = NSPasteboard.general.changeCount
        revision = count
        task = Task {
            defer { finishImport() }
            let items = await Task.detached(priority: .userInitiated) { () -> [Item]? in
                let board = NSPasteboard.general
                guard board.changeCount == count else { return nil }
                guard let types = board.types else { return [] }
                guard ScreenshotPinInput.permits(types.map(\.rawValue)) else { return nil }
                let entries = board.pasteboardItems ?? []
                guard entries.allSatisfy({ ScreenshotPinInput.permits($0.types.map(\.rawValue)) }) else { return nil }
                return entries.compactMap { entry -> Item? in
                    guard board.changeCount == count else { return nil }
                    let file = entry.string(forType: .fileURL).flatMap(URL.init(string:))
                    let formats = entry.types.filter { UTType($0.rawValue)?.conforms(to: .image) == true }
                    let type = formats.first { $0 != .tiff } ?? formats.first
                    let data = type.flatMap { entry.data(forType: $0) }
                    if let file, file.isFileURL { return Item(url: file, bitmap: data) }
                    if let data { return Item(bitmap: data) }
                    return Item(text: entry.string(forType: .string) ?? entry.string(forType: .URL),
                                html: entry.string(forType: .html), rtf: entry.data(forType: .rtf))
                }
            }.value
            guard current else { return }
            guard let items else { batch?.record("denied"); return }
            await process(items, receive)
        }
    }

    func readFiles(batch: ScreenshotWorkspaceBatch? = nil, receive: @escaping Receiver) {
        cancel()
        guard AppFeature.screenshot.isAvailable else { batch?.record("denied"); batch?.close(); return }
        self.batch = batch
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = true
        picker.allowedContentTypes = [.image]
        modal = picker
        picker.begin { [weak self] response in
            guard let self, self.modal === picker else { return }
            self.modal = nil
            guard response == .OK else { self.cancel(); return }
            self.processFiles(picker.urls, receive: receive)
        }
    }

    func read(urls: [URL], receive: @escaping Receiver) {
        cancel()
        processFiles(urls, receive: receive)
    }

    func read(reference: NSURL, receive: @escaping Receiver) {
        cancel()
        task = Task {
            defer { finishImport() }
            let data = await Task.detached(priority: .userInitiated) {
                ScreenshotImageImport.pinData(from: reference)
            }.value
            guard current else { return }
            guard let data else { failed(shot.imageImportFailed, receive); return }
            await process([Item(bitmap: data)], receive)
        }
    }

    private func processFiles(_ urls: [URL], receive: @escaping Receiver) {
        task = Task {
            defer { finishImport() }
            await process(urls.map { $0.isFileURL ? Item(url: $0) : Item(text: $0.absoluteString) }, receive)
        }
    }

    func read(text: String, receive: @escaping Receiver) {
        cancel()
        configureInput = NSEvent.modifierFlags.contains(.option)
        task = Task { await process([Item(text: text)], receive) }
    }

    @discardableResult
    private func ask(_ title: String, detail: String = "", view: NSView? = nil,
                     action: String? = nil, alternate: String? = nil) -> Int {
        guard current else { return 1 }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.accessoryView = view
        alert.addButton(withTitle: action ?? shot.pinButton)
        alert.addButton(withTitle: shot.cancel)
        if let alternate { alert.addButton(withTitle: alternate) }
        let previous = NSWorkspace.shared.frontmostApplication
        modal = alert.window
        // A modal loop can outlive the clipboard item it describes.
        var watcher: Timer?
        if let revision {
            let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard self?.modal === alert.window else { timer.invalidate(); return }
                    if NSPasteboard.general.changeCount != revision { self?.cancel() }
                }
            }
            RunLoop.main.add(timer, forMode: .modalPanel)
            watcher = timer
        }
        let result = alert.runModal()
        watcher?.invalidate()
        if modal === alert.window { modal = nil }
        if NSApp.isActive, previous?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previous?.activate(options: [])
        }
        return current ? result.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue : 1
    }

    private func failed(_ message: String, _ receive: @escaping Receiver) {
        let retry = ask(message, action: L10n.shared.s.mediaSelectFile) == 0
        guard current else { return }
        if retry {
            let pending = batch
            batch = nil
            readFiles(batch: pending, receive: receive)
        } else {
            batch?.record("failed")
        }
    }

    private func process(_ items: [Item], _ receive: @escaping Receiver) async {
        guard current else { return }
        guard !items.isEmpty else { failed(labels.empty, receive); return }
        var selected = items
        if items.count > 1 {
            let checks = items.enumerated().map { index, item in
                let check = NSButton(checkboxWithTitle: "\(index + 1) · \(item.label)", target: nil, action: nil)
                check.state = .on
                check.frame = CGRect(x: 0, y: (items.count - index - 1) * 26, width: 330, height: 26)
                return check
            }
            let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 350, height: min(300, items.count * 26)))
            scroll.hasVerticalScroller = true
            let list = NSView(frame: CGRect(x: 0, y: 0, width: 330, height: items.count * 26))
            checks.forEach { list.addSubview($0) }
            scroll.documentView = list
            list.scroll(NSPoint(x: 0, y: list.bounds.height))
            let choice = ask("\(shot.pinButton) · \(items.count)", detail: "⚠︎ " + labels.empty,
                             view: scroll, alternate: items.contains { $0.url != nil } ? labels.paths : nil)
            selected = zip(items, checks).compactMap { $1.state == .on ? $0 : nil }
            guard current else { return }
            if choice == 2 {
                let paths = selected.compactMap { $0.url?.path }.joined(separator: "\n")
                if !paths.isEmpty { render(paths, html: nil, receive: receive) }
                return
            }
            guard choice == 0 else { return }
        }
        for (index, item) in selected.enumerated() {
            guard current, batch?.stopped != true else { return }
            if item.url != nil || item.bitmap != nil {
                let source = await Task.detached(priority: .userInitiated) { () -> (ScreenshotImageImport, Data, URL?)? in
                    if let url = item.url, url.host?.isEmpty != false || url.host == "localhost",
                       (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                       let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                       let input = ScreenshotImageImport(data: data) {
                        return (input, data, Optional(url))
                    }
                    if let data = item.bitmap, let input = ScreenshotImageImport(data: data) {
                        return (input, data, nil as URL?)
                    }
                    return nil
                }.value
                guard current else { return }
                let error = "\(index + 1) · " + shot.imageImportFailed
                guard let (input, data, url) = source else { failed(error, receive); continue }
                if input.requiresSizeChoice && ask(shot.largeImageTitle, detail: shot.largeImageMessageFormat,
                                                   action: shot.editReducedImage) != 0 {
                    if current { batch?.record("cancelled") }
                    continue
                }
                let result = await Task.detached(priority: .userInitiated) { () -> ScreenshotPinInput? in
                    guard let decoded = input.decode() else { return nil }
                    var animation: Data?
                    if !input.requiresSizeChoice, let image = CGImageSourceCreateWithData(data as CFData, nil),
                       CGImageSourceGetCount(image) > 1,
                       ["com.compuserve.gif", "public.png", "org.webmproject.webp"].contains(CGImageSourceGetType(image) as String? ?? "") {
                        animation = data
                    }
                    return ScreenshotPinInput(image: decoded.image, scale: decoded.scale, url: url, animation: animation)
                }.value
                guard current else { return }
                if let result {
                    receive(result)
                    if current { await batch?.waitForOutput() }
                } else if url != nil, let bitmap = item.bitmap {
                    await process([Item(bitmap: bitmap)], receive)
                } else {
                    failed(error, receive)
                }
            } else {
                let rich = item.html.map(ScreenshotPinInput.sanitized)
                    ?? item.rtf.flatMap(ScreenshotPinInput.formattedRTF)
                let text = item.text ?? rich?.text
                guard let text, !text.isEmpty else { failed(labels.empty, receive); continue }
                render(text, html: rich?.html, receive: receive)
            }
        }
    }

    /// Invoke from the pin's edit action only while original content is accessible.
    func edit(text: String, html: String? = nil, receive: @escaping Receiver) {
        cancel()
        task = Task { render(text, html: html.map { ScreenshotPinInput.sanitized($0).html }, configure: true, receive: receive) }
    }

    private func render(_ original: String, html: String?, configure: Bool = false, receive: @escaping Receiver) {
        guard current else { return }
        var text = original
        var markup = html
        if text.count > 20_000 {
            let scroll = NSTextView.scrollableTextView()
            scroll.frame = CGRect(x: 0, y: 0, width: 430, height: 240)
            guard let view = scroll.documentView as? NSTextView else { return }
            view.string = text
            view.isEditable = false
            repeat {
                guard ask(labels.select + " ≤ 20,000", view: scroll) == 0 else {
                    if current { batch?.record("cancelled") }
                    return
                }
                text = (original as NSString).substring(with: view.selectedRange())
            } while text.isEmpty || text.count > 20_000
            markup = nil
        }
        var style = ScreenshotPinImportStyle()
        var card = ScreenshotPinColor(text)
        if configure || configureInput {
            let controls = ScreenshotPinImportControls(text: text, rich: markup != nil, color: card != nil)
            while true {
                guard ask(shot.pinButton, view: controls.stack) == 0 else {
                    if current { batch?.record("cancelled") }
                    return
                }
                let value = controls.field.stringValue
                guard !value.isEmpty, value.count <= 20_000 else { NSSound.beep(); continue }
                card = nil
                if controls.mode.indexOfSelectedItem == 1 {
                    guard let parsed = ScreenshotPinColor(value, explicit: true) else { NSSound.beep(); continue }
                    card = parsed
                }
                if text != value { markup = nil }
                text = value
                style = controls.style
                break
            }
        }
        guard let input = style.draw(text, html: markup, card: card) else { failed(labels.empty, receive); return }
        if current { receive(input) }
    }
}
