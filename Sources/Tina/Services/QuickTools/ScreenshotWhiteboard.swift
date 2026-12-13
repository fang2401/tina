// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

final class ScreenshotWhiteboard: ObservableObject {
    static let shared = ScreenshotWhiteboard()
    private init() {}
    private var board: NSPanel?
    private var controls: NSPanel?
    private var canvas: WhiteboardCanvas?
    private var subscriptions = Set<AnyCancellable>()
    private var capture: Task<Void, Never>?
    private weak var dialog: NSWindow?
    private var previousApp: NSRunningApplication?
    private var display: CGDirectDisplayID?
    private var suspendedDraft: ScreenshotEditorModel?
    private var screenFrame = CGRect.zero
    @Published private(set) var desktop = false
    @Published private(set) var hidden = false
    @Published private(set) var transparent = false
    @Published private(set) var isActive = false

    var labels: ScreenshotWhiteboardStrings { .localized(L10n.shared.language) }
    var strings: ScreenshotFeatureStrings { FeatureStrings.screenshot(L10n.shared.language) }
    private func id(_ window: NSWindow?) -> CGWindowID? {
        guard let n = window?.windowNumber, n > 0 else { return nil }
        return CGWindowID(n)
    }

    var protectedWindowIDs: Set<CGWindowID> { recordingExclusions(consent: nil) }

    func recordingExclusions(consent: CGWindowID?) -> Set<CGWindowID> {
        var ids = ScreenshotWhiteboardSupport.protectedIDs(
            canvas: id(board), controls: id(controls), recordingConsent: consent)
        if let number = id(dialog) { ids.insert(number) }
        for child in controls?.childWindows ?? [] {
            if let number = id(child) { ids.insert(number) }
        }
        return ids
    }

    func requestRecordingInk(for displayID: CGDirectDisplayID) -> CGWindowID? {
        guard transparent, display == displayID, let number = id(board), dialog == nil else { return nil }
        let alert = NSAlert()
        alert.messageText = labels.record
        alert.addButton(withTitle: labels.hide)
        alert.addButton(withTitle: labels.show)
        NSApp.activate(ignoringOtherApps: true)
        return present(alert) == .alertSecondButtonReturn && number == id(board) ? number : nil
    }

    func cancelDialog() {
        guard let dialog else { return }
        if let panel = dialog as? NSSavePanel { panel.cancel(nil) }
        else if NSApp.modalWindow === dialog { NSApp.abortModal() }
    }

    private func present(_ alert: NSAlert) -> NSApplication.ModalResponse {
        dialog = alert.window
        alert.window.level = .modalPanel
        defer { dialog = nil }
        return alert.runModal()
    }

    func choosePalette(_ panel: NSSavePanel) -> Bool {
        guard isActive, dialog == nil else { return false }
        dialog = panel
        defer { dialog = nil }
        return panel.runModal() == .OK && isActive && dialog === panel
    }

    func start(live: Bool) -> String {
        guard AppFeature.screenshot.isAvailable else { return "denied" }
        guard dialog == nil else { return "failed" }
        if isActive {
            let result = finishResult()
            guard result == "success" else { return result }
        }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return "failed" }
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        if !live, let draft = suspendedDraft {
            suspendedDraft = nil
            observeSession()
            let screen = screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screens[0]
            show(draft, live: false, on: screen)
            return isActive ? "success" : "cancelled"
        }
        let picker = NSPopUpButton()
        for (index, screen) in screens.enumerated() {
            picker.addItem(withTitle: "\(index + 1) · \(screen.localizedName)")
            if screen.frame.contains(NSEvent.mouseLocation) { picker.selectItem(at: index) }
        }
        let color = NSPopUpButton()
        let colors = ScreenshotSupport.ColorID.allCases
        color.addItems(withTitles: colors.map(strings.watermarkColorName))
        color.selectItem(at: colors.firstIndex(of: .white) ?? 0)
        let width = NSTextField(string: "")
        let height = NSTextField(string: "")
        for field in [width, height] { field.widthAnchor.constraint(equalToConstant: 80).isActive = true }
        width.placeholderString = "↔ px"
        height.placeholderString = "↕ px"
        let size = NSStackView(views: [width, NSTextField(labelWithString: "×"), height, color])
        let stack = NSStackView(views: live ? [picker] : [picker, size])
        stack.orientation = .vertical
        stack.frame.size = stack.fittingSize
        let prompt = NSAlert()
        prompt.messageText = labels.title
        prompt.accessoryView = stack
        prompt.addButton(withTitle: labels.draw)
        prompt.addButton(withTitle: strings.cancel)
        NSApp.activate(ignoringOtherApps: true)
        observeSession()
        guard present(prompt) == .alertFirstButtonReturn, AppFeature.screenshot.isAvailable,
              screens.indices.contains(picker.indexOfSelectedItem) else { dismiss(); return "cancelled" }
        let screen = screens[picker.indexOfSelectedItem]
        let scale = screen.backingScaleFactor
        let frame = screen.frame
        let w = width.stringValue.isEmpty ? Int(frame.width * scale) : width.integerValue
        let h = height.stringValue.isEmpty ? Int(frame.height * scale) : height.integerValue
        let fill = live ? nil : ScreenshotRenderer.color(colors[color.indexOfSelectedItem])
        guard NSScreen.screens.contains(screen),
              let image = ScreenshotWhiteboardSupport.bitmap(width: w, height: h, fill: fill)
        else { dismiss(); fail(); return "failed" }
        show(ScreenshotEditorModel(image: image, scale: scale), live: live, on: screen)
        return isActive ? "success" : "cancelled"
    }

    private func show(_ model: ScreenshotEditorModel, live: Bool, on screen: NSScreen) {
        NSApp.activate(ignoringOtherApps: true)
        let frame = screen.frame
        display = screen.displayID
        screenFrame = frame
        transparent = live
        if !Self.allowed(model.tool) { model.tool = .freehand }
        let view = WhiteboardCanvas(model: model)
        canvas = view
        let panel = WhiteboardPanel(contentRect: frame, styleMask: [.borderless],
                                    backing: .buffered, defer: false, screen: screen)
        panel.setFrame(frame, display: false)
        panel.isOpaque = false
        panel.backgroundColor = live ? NSColor.black.withAlphaComponent(0.005) : .darkGray
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = view
        board = panel
        let host = NSHostingView(rootView: WhiteboardBar(owner: self, model: model))
        let sizeBar = host.fittingSize
        let visible = screen.visibleFrame
        let barFrame = CGRect(x: visible.midX - sizeBar.width / 2, y: visible.maxY - sizeBar.height - 12,
                              width: sizeBar.width, height: sizeBar.height)
        let bar = NSPanel(contentRect: barFrame, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        bar.contentView = host
        bar.setContentSize(sizeBar)
        bar.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        bar.isMovableByWindowBackground = true
        bar.hidesOnDeactivate = false
        bar.collectionBehavior = panel.collectionBehavior
        controls = bar
        model.objectWillChange.sink { [weak view] _ in view?.needsDisplay = true }.store(in: &subscriptions)
        isActive = true
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
        bar.orderFrontRegardless()
    }

    private func observeSession() {
        let workspace = NSWorkspace.shared.notificationCenter
        let lock = Notification.Name("com.apple.screenIsLocked")
        for publisher in [workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification),
                          workspace.publisher(for: NSWorkspace.screensDidSleepNotification),
                          DistributedNotificationCenter.default().publisher(for: lock)] {
            publisher.receive(on: RunLoop.main).sink { [weak self] _ in self?.interrupt() }.store(in: &subscriptions)
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                guard let self else { return }
                guard let screen = NSScreen.screens.first(where: { $0.displayID == self.display }),
                      screen.frame == self.screenFrame, !self.transparent || screen.backingScaleFactor == self.canvas?.model.scale
                else { self.interrupt(); return }
            }.store(in: &subscriptions)
    }

    // An interrupted static document can be reopened explicitly without
    // reactivating any input surface on unlock. Feature teardown drops it.
    private func interrupt() {
        if !transparent, let model = canvas?.model, model.isDirty { suspendedDraft = model }
        dismiss()
    }

    func stop() {
        suspendedDraft = nil
        dismiss()
    }

    private func dismiss() {
        subscriptions.removeAll()
        capture?.cancel()
        capture = nil
        if let dialog, NSApp.modalWindow === dialog { NSApp.abortModal() }
        dialog?.orderOut(nil)
        dialog = nil
        board?.ignoresMouseEvents = true
        controls?.orderOut(nil)
        board?.orderOut(nil)
        controls = nil
        board = nil
        previousApp = nil
        canvas = nil
        display = nil
        hidden = false
        desktop = false
        transparent = false
        isActive = false
    }

    func finish() { _ = finishResult() }

    func finishResult() -> String {
        guard let canvas, dialog == nil else { return "failed" }
        canvas.endStroke()
        if !transparent && canvas.model.isDirty {
            let alert = NSAlert()
            alert.messageText = labels.saveChanges
            alert.addButton(withTitle: strings.saveButton)
            alert.addButton(withTitle: strings.discardConfirm)
            alert.addButton(withTitle: strings.cancel)
            switch present(alert) {
            case .alertFirstButtonReturn:
                let result = saveResult(nil)
                guard result == "success" else { return result }
            case .alertSecondButtonReturn: break
            default: return "cancelled"
            }
        }
        guard self.canvas === canvas else { return "cancelled" }
        dismiss()
        return "success"
    }

    static func allowed(_ tool: ScreenshotSupport.Tool) -> Bool {
        ![.pixelate, .crop, .expandCanvas, .image].contains(tool)
    }

    func toggleDesktop() {
        canvas?.endStroke()
        desktop.toggle()
        board?.ignoresMouseEvents = desktop
        if desktop {
            board?.resignKey()
            previousApp?.activate(options: [])
        } else {
            if let front = NSWorkspace.shared.frontmostApplication,
               front.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
            hidden = false
            canvas?.isHidden = false
            NSApp.activate(ignoringOtherApps: true)
            board?.makeKeyAndOrderFront(nil)
            board?.makeFirstResponder(canvas)
        }
    }

    func toggleHidden() {
        if !desktop && !hidden { toggleDesktop() }
        hidden.toggle()
        canvas?.isHidden = hidden
    }

    func clear() {
        guard let model = canvas?.model, let first = model.annotations.first else { return }
        // deleteSelected registers the entire pre-clear state in the editor history.
        model.selectedID = first.id
        model.extraSelection = Set(model.annotations.map(\.id))
        model.deleteSelected()
    }

    func editText(_ model: ScreenshotEditorModel, id: UUID) {
        let alert = NSAlert()
        alert.messageText = strings.toolText
        let field = NSTextField(string: model.editingText)
        field.frame.size = CGSize(width: 320, height: 26)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: strings.done)
        alert.addButton(withTitle: strings.cancel)
        if present(alert) == .alertFirstButtonReturn { model.editingText = field.stringValue }
        model.commitText(id)
    }

    private func fail() {
        QuickToolHUD.show(icon: "exclamationmark.triangle", message: labels.failed)
    }

    func importImage() {
        guard let canvas, !transparent else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.level = .modalPanel
        dialog = panel
        defer { dialog = nil }
        guard panel.runModal() == .OK, let url = panel.url, self.canvas === canvas,
              AppFeature.screenshot.isAvailable else { return }
        guard let source = ScreenshotImageImport(url: url) else { fail(); return }
        if source.requiresSizeChoice {
            let alert = NSAlert()
            alert.messageText = strings.largeImageTitle
            alert.addButton(withTitle: strings.editReducedImage)
            alert.addButton(withTitle: strings.cancel)
            guard present(alert) == .alertFirstButtonReturn, self.canvas === canvas else { return }
        }
        guard let image = source.decode()?.image, canvas.model.pasteImage(image) else { fail(); return }
    }

    func copyCanvas() {
        guard let image = canvas?.rendered() else { fail(); return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if !pasteboard.writeObjects([NSImage(cgImage: image, size: .zero)]) { fail() }
    }

    func pin() {
        guard let canvas, let image = canvas.rendered(),
              ScreenshotPinController.shared.pin(image: image, scale: canvas.model.scale)
        else { fail(); return }
    }

    func printCanvas() {
        guard let image = canvas?.rendered() else { fail(); return }
        let view = NSImageView(image: NSImage(cgImage: image, size: .zero))
        view.frame.size = CGSize(width: image.width, height: image.height)
        let operation = NSPrintOperation(view: view)
        operation.printInfo.horizontalPagination = .fit
        operation.printInfo.verticalPagination = .fit
        operation.run()
    }

    @discardableResult
    func save(_ preview: CGImage? = nil) -> Bool { saveResult(preview) == "success" }

    private func saveResult(_ preview: CGImage?) -> String {
        guard let canvas, let image = preview ?? canvas.rendered() else { fail(); return "failed" }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = labels.title + ".png"
        panel.level = .modalPanel
        dialog = panel
        defer { dialog = nil }
        guard panel.runModal() == .OK, let url = panel.url, canvas === self.canvas,
              AppFeature.screenshot.isAvailable, preview == nil || CGPreflightScreenCaptureAccess()
        else { return "cancelled" }
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fail(); return "failed" }
        do {
            try data.write(to: url, options: .atomic)
            if preview == nil { canvas.model.markExported() }
            return "success"
        } catch { fail(); return "failed" }
    }

    func saveWithScreen() {
        guard transparent, let display, let canvas, capture == nil, AppFeature.screenshot.isAvailable else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { fail(); return }
        capture = Task { @MainActor [weak self, weak canvas] in
            guard let self, let canvas, canvas === self.canvas, AppFeature.screenshot.isAvailable else { return }
            defer { if canvas === self.canvas { self.capture = nil } }
            let ids = ScreenshotService.shared.protectedWindowIDsForCapture(honoursVisibilityPreference: true)
            let desktop = await ScreenshotCaptureEngine.captureDisplay(
                display, includePointer: false,
                hideTinaWindows: UserDefaults.standard.bool(forKey: DefaultsKey.screenshotHideTinaWindows),
                protectedWindowIDs: ids.union(self.protectedWindowIDs))
            guard !Task.isCancelled, canvas === self.canvas, AppFeature.screenshot.isAvailable else { return }
            guard self.dialog == nil, CGPreflightScreenCaptureAccess(), let desktop, let ink = canvas.rendered(),
                  let combined = ScreenshotWhiteboardSupport.composite(ink: ink, desktop: desktop)
            else { self.fail(); return }
            let alert = NSAlert()
            alert.messageText = self.labels.composite
            let preview = NSImageView(image: NSImage(cgImage: combined, size: .zero))
            preview.imageScaling = .scaleProportionallyUpOrDown
            preview.frame.size = CGSize(width: 480, height: 300)
            alert.accessoryView = preview
            alert.addButton(withTitle: self.strings.saveButton)
            alert.addButton(withTitle: self.strings.cancel)
            guard self.present(alert) == .alertFirstButtonReturn, canvas === self.canvas,
                  CGPreflightScreenCaptureAccess() else { return }
            self.save(combined)
        }
    }
}
