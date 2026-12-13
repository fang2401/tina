// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

// Never use the editable base for copy, export, recognition or session storage.
struct PinDocument {
    let base: CGImage
    let scale: CGFloat
    let marks: [ScreenshotSupport.Annotation]
    let hideNotes: Bool
    let shadows: Bool
    let dim: CGFloat
    let backdrop: ScreenshotSupport.BackdropStyle
    let watermark: ScreenshotSupport.WatermarkStyle

    var pixels: [CGImage] { [base] + marks.compactMap { $0.imageAsset?.image } }

    init?(_ model: ScreenshotEditorModel, knownRaster: CGImage? = nil, withBackdrop: Bool = true) {
        guard !model.outputBlocked else { return nil }
        if let knownRaster, model.baseImage === knownRaster {
            base = knownRaster
        } else {
            // A cropped CGImage can retain the entire original screen.
            guard let detached = ScreenshotPinPixels.raster(model.baseImage) else { return nil }
            base = detached
        }
        scale = model.scale
        marks = model.annotations
        hideNotes = model.hideNotes
        shadows = model.annotationShadowsEnabled
        dim = model.spotlightDimStrength
        var style = model.backdropStyle
        if !withBackdrop { style.kind = .none }
        backdrop = style
        watermark = model.watermarkStyle
    }

    func restore(_ model: ScreenshotEditorModel) {
        model.annotations = marks
        model.hideNotes = hideNotes
        model.annotationShadowsEnabled = shadows
        model.spotlightDimStrength = dim
        model.backdropStyle = backdrop
        model.watermarkStyle = watermark
        model.markExported()
    }
}

final class ScreenshotPinWindow: OverlayPanel {
    let id = UUID()
    let number: Int
    var document: PinDocument?
    private var editSession: ScreenshotPinEdit<ScreenshotEditorController>?
    private weak var editWindow: NSWindow?
    var editor: ScreenshotEditorController? { editSession?.editor }
    var editing: Bool { editor != nil }
    var revision = UUID() {
        didSet { MainActor.assumeIsolated { ScreenshotRecognition.shared.cancel(owner: id) } }
    }
    var refreshOrigin: ScreenshotRefreshOrigin?
    var layout: ScreenshotPinLayout
    var image: CGImage
    var result: CGImage
    var text: String?
    var html: String?
    var url: URL?
    var movie: ScreenshotPinMovie?
    var timer: Timer?
    var gray = false
    var invert = false
    var edited = false
    var past: [CGImage] = []
    var future: [CGImage] = []
    var full: CGRect?
    var portion: CGRect?
    var resizing = true
    let canvas = PinCanvas()
    var owner: ScreenshotPinController { .shared }
    var pixels: [CGImage] { past + future + [image, result] + (document?.pixels ?? []) }
    var label: String { "#\(number) · \(image.width)×\(image.height)" }
    override var canBecomeKey: Bool { true }

    init(_ input: ScreenshotPinInput, _ raster: CGImage, _ layout: ScreenshotPinLayout, _ number: Int) {
        self.number = number
        self.layout = layout
        image = raster
        result = raster
        super.init(
            contentRect: layout.rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        contentView = canvas
        canvas.registerForDraggedTypes([.fileURL, .string])
        canvas.setAccessibilityLabel(pinText(.pins))
        load(input, raster)
    }

    func load(_ input: ScreenshotPinInput, _ raster: CGImage) {
        revision = UUID()
        document = nil
        refreshOrigin = nil
        movie = input.animation.flatMap(ScreenshotPinMovie.init)
        if input.animation != nil && movie == nil { pinWarning("GIF / APNG · \(pinText(.failed))") }
        text = input.text
        html = input.html
        url = input.url
        layout.scale = input.scale
        past = []
        future = []
        gray = false
        invert = false
        image = raster
        result = raster
        edited = false
        expand()
        canvas.needsDisplay = true
        schedule()
    }

    func dispose() {
        editor?.discardAndClose()
        apply(false)
    }

    func apply(_ show: Bool) {
        if !show {
            if editSession?.setVisible(false) == true {
                editor?.releaseRefresh()
                editWindow?.orderOut(nil)
            }
            timer?.invalidate()
            timer = nil
            if isVisible { orderOut(nil) }
            return
        }
        level = layout.floating ? .floating : .normal
        hasShadow = layout.shadow
        alphaValue = layout.opacity
        collectionBehavior =
            layout.allSpaces
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle] : [.fullScreenAuxiliary, .ignoresCycle]
        if frame != layout.rect { setFrame(layout.rect, display: true) }
        if !isVisible { orderFrontRegardless() }
        if isVisible, editSession?.setVisible(true) == true {
            if let editWindow, let screen {
                editWindow.setFrame(editWindow.constrainFrameRect(editWindow.frame, to: screen), display: true)
            }
            editWindow?.orderFront(nil)
        }
        updateHit()
        canvas.needsDisplay = true
        if timer == nil || !isOnActiveSpace { schedule() }
    }

    func updateHit() {
        if editing { ignoresMouseEvents = false; return }
        ignoresMouseEvents =
            layout.through || (layout.background == 0 && canvas.transparent(mouseLocationOutsideOfEventStream))
    }

    func schedule() {
        timer?.invalidate()
        timer = nil
        guard !editing, isVisible, isOnActiveSpace, let movie, movie.playing, movie.canAdvance else { return }
        timer = Timer.scheduledTimer(withTimeInterval: movie.delay, repeats: false) { [weak self] _ in
            self?.advance(1)
        }
    }

    func advance(_ step: Int) {
        guard !editing, let movie, movie.canAdvance, isVisible, isOnActiveSpace else { return }
        if movie.playing && !movie.loop && movie.index + step == movie.count {
            movie.playing = false
            schedule()
            return
        }
        let index = (movie.index + movie.count + step) % movie.count
        guard let next = movie.frame(index, matching: image), setResult(next, gray, invert) else {
            movie.playing = false
            schedule()
            pinWarning("GIF / APNG · \(pinText(.failed))")
            return
        }
        movie.index = index
        schedule()
    }

    func setResult(_ base: CGImage, _ mono: Bool, _ negative: Bool, undo: [CGImage] = [], redo: [CGImage] = [])
        -> Bool
    {
        guard let output = ScreenshotPinPixels.render(base, gray: mono, invert: negative),
            owner.fits([base, output] + undo + redo + (base === image ? document?.pixels ?? [] : []), replacing: self)
        else {
            pinWarning(pinText(.memory))
            return false
        }
        if base !== image {
            document = nil
            refreshOrigin = nil
        }
        revision = UUID()
        past = undo
        future = redo
        image = base
        result = output
        gray = mono
        invert = negative
        canvas.needsDisplay = true
        return true
    }

    func transform(_ change: ScreenshotPinPixels.Change? = nil, redo: Bool = false) {
        var back = past
        var forward = future
        let next: CGImage?
        if let change {
            next = ScreenshotPinPixels.render(image, change: change)
            back = Array((back + [image]).suffix(10))
            forward = []
        } else if redo {
            next = forward.popLast()
            back.append(image)
        } else {
            next = back.popLast()
            forward.append(image)
        }
        let oldWidth = CGFloat(image.width)
        guard let next, setResult(next, gray, invert, undo: back, redo: forward) else { return }
        edited = true
        movie = nil
        schedule()
        text = nil
        html = nil
        url = nil
        expand()
        resize(to: frame.width / oldWidth)
    }

    func edit(refresh: Bool = false, inPlace: Bool = false) {
        guard !editing, !owner.locked, owner.pins.contains(self), AppFeature.screenshot.isAvailable,
            !canvas.cropping, !canvas.sampling, isVisible, isOnActiveSpace
        else { return }
        revision = UUID()
        let through = layout.through
        let capture = ScreenshotSelectionController.Capture(
            image: document?.base ?? result, scale: document?.scale ?? layout.scale,
            anchorRect: frame, refreshOrigin: refreshOrigin)
        let controller = ScreenshotEditorController(capture: capture)
        document?.restore(controller.model)
        controller.sourcePin = self
        editSession = ScreenshotPinEdit(editor: controller)
        WindowActivationPolicy.retain()
        layout.through = false
        schedule()
        controller.onOutputCancel = { [weak self] in self?.finishEditing(through) }
        controller.onConfirm = { [weak self, weak controller] output, scale in
            guard let self, let controller, self.editor === controller, self.editSession?.suspended == false, !self.owner.locked,
                self.owner.pins.contains(self), AppFeature.screenshot.isAvailable,
                !controller.model.outputBlocked else { return false }
            var separate = self.movie != nil
            if !inPlace && !separate {
                let choice = NSAlert()
                choice.messageText = pinStrings.pinButton + " · " + self.label
                choice.addButton(withTitle: "↺ " + self.label)
                choice.addButton(withTitle: "+ " + pinStrings.pinButton)
                choice.addButton(withTitle: pinStrings.cancel)
                switch choice.runModal() {
                case .alertFirstButtonReturn: break
                case .alertSecondButtonReturn: separate = true
                default: return false
                }
                guard self.editor === controller, self.editSession?.suspended == false, !controller.model.outputBlocked,
                    !self.owner.locked, self.owner.pins.contains(self), AppFeature.screenshot.isAvailable
                else { return false }
            }
            let input = ScreenshotPinInput(image: output, scale: scale)
            guard let next = PinDocument(controller.model, knownRaster: capture.image) else {
                pinWarning(pinText(.memory))
                return false
            }
            if separate {
                guard self.owner.pin(input: input, refreshOrigin: controller.refreshOrigin, document: next)
                else { return false }
                self.finishEditing(through)
                return true
            }
            guard let raster = self.owner.prepare(input, replacing: self) else { return false }
            guard self.owner.fits(next.pixels + [raster], replacing: self) else {
                pinWarning(pinText(.memory))
                return false
            }
            self.load(input, raster)
            self.document = next
            self.refreshOrigin = controller.refreshOrigin
            self.edited = true
            self.finishEditing(through)
            return true
        }
        controller.show()
        guard editor === controller else { return }
        editWindow = NSApp.windows.first(where: { $0.delegate === controller })
        if movie != nil { QuickToolHUD.show(icon: "film", message: pinText(.frame)) }
        if inPlace, let surface = editWindow, let screen {
            // Keep the editor's own event monitors, sheets and F5 exclusion window.
            let area = screen.visibleFrame
            var box = surface.frame
            box.origin.x = max(area.minX, min(area.maxX - box.width, frame.midX - box.width / 2))
            box.origin.y = max(area.minY, min(area.maxY - box.height, frame.midY - box.height / 2))
            surface.isMovable = false
            surface.setFrame(box, display: true)
            addChildWindow(surface, ordered: .above)
            canvas.isHidden = true
            surface.makeKeyAndOrderFront(nil)
        }
        owner.refresh()
        if refresh, editSession?.suspended == false { controller.refresh(held: true) }
    }

    private func finishEditing(_ through: Bool) {
        guard editing else { return }
        if let editWindow, editWindow.parent === self { removeChildWindow(editWindow) }
        editWindow = nil
        canvas.isHidden = false
        editSession = nil
        layout.through = through
        WindowActivationPolicy.release()
        schedule()
        updateHit()
        DispatchQueue.main.async { [weak self] in self?.owner.refresh() }
    }

    func replace(_ files: Bool, urls: [URL] = [], string: String? = nil, configure: Bool = false) {
        guard !editing else { return }
        let token = revision
        let receive: (ScreenshotPinInput) -> Void = { [weak self] input in
            guard let self, !self.editing, !self.owner.locked, self.revision == token, self.owner.pins.contains(self),
                AppFeature.screenshot.isAvailable
            else { return }
            guard !self.edited || pinPrompt("\(L10n.shared.s.menuPaste) · \(self.label)") != nil,
                !self.editing, !self.owner.locked, self.revision == token, self.owner.pins.contains(self),
                let raster = self.owner.prepare(input, replacing: self)
            else { return }
            self.load(input, raster)
            self.owner.refresh()
        }
        if !urls.isEmpty {
            ScreenshotPinImport.shared.read(urls: urls, receive: receive)
        } else if let string {
            ScreenshotPinImport.shared.read(text: string, receive: receive)
        } else if configure, let text {
            ScreenshotPinImport.shared.edit(text: text, html: html, receive: receive)
        } else if files {
            ScreenshotPinImport.shared.readFiles { receive($0) }
        } else {
            ScreenshotPinImport.shared.readClipboard { receive($0) }
        }
    }

    func copy(_ output: CGImage) {
        if ScreenshotEditorController.copyImage(
            ScreenshotRenderer.Export(image: output, scale: layout.scale),
            fileNamePrefix: pinStrings.fileNamePrefix)
        {
            QuickToolHUD.show(icon: "camera.viewfinder", message: pinStrings.copiedHUD)
        } else {
            pinWarning(pinText(.failed))
        }
    }

    func save(_ output: CGImage, scale: CGFloat) {
        guard !editing else { return }
        let frozen = movie
        frozen?.freeze()
        schedule()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ScreenshotSupport.fileName(prefix: pinStrings.fileNamePrefix, date: Date())
        let token = revision
        panel.begin { [weak self] response in
            defer { frozen?.thaw(); self?.schedule() }
            guard let self, !self.editing, !self.owner.locked, self.revision == token, self.owner.pins.contains(self),
                AppFeature.screenshot.isAvailable, response == .OK, let url = panel.url
            else { return }
            do {
                guard let data = ScreenshotRenderer.pngData(from: output, scale: scale) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: url, options: .atomic)
            } catch { pinWarning(pinText(.failed)) }
        }
    }

    func place(_ rect: CGRect) {
        layout.rect = rect
        setFrame(rect, display: true)
    }

    func resize(to ratio: CGFloat) {
        guard ratio > 0 else { return }
        let w = CGFloat(image.width) * ratio
        let h = CGFloat(image.height) * ratio
        guard w >= 1, h >= 1, max(w, h) <= 65536 else { return }
        place(CGRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h))
    }

    func expand() {
        if let full { place(full) }
        full = nil
        portion = nil
        canvas.needsDisplay = true
    }

    func shrink(_ box: CGRect? = nil) {
        if full != nil {
            expand()
            return
        }
        full = frame
        if let box {
            portion = canvas.pixelRect(box)
            place(box.offsetBy(dx: frame.minX, dy: frame.minY))
        } else {
            resize(
                to: owner.thumbnail
                    / CGFloat(owner.shortSide ? min(image.width, image.height) : max(image.width, image.height)))
        }
    }

    func resetSize() {
        expand()
        layout.opacity = 1
        resize(to: 1 / layout.scale)
        owner.refresh()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !editing else { return false }
        if handleLocalKey(event, equivalent: true) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard !editing else { return }
        if !handleLocalKey(event, equivalent: false) { super.keyDown(with: event) }
    }

    private func handleLocalKey(_ event: NSEvent, equivalent: Bool) -> Bool {
        guard !ScreenshotLocalShortcut.paused(in: self, recording: ShortcutCapture.isCapturing,
                                               editing: editing) else { return false }
        let bindings = ScreenshotLocalShortcut.Bindings(
            UserDefaults.standard.string(forKey: ScreenshotLocalShortcut.storageKey))
        let input = GlobalShortcut(keyCode: Int64(event.keyCode), modifiers: .init(eventFlags: event.modifierFlags))
        let custom = bindings.owner(input, in: .pin)
        let original = ScreenshotLocalShortcut.original(input, in: .pin,
                                                       pinCharacter: event.charactersIgnoringModifiers ?? "")
        guard let action = custom ?? original else { return false }
        if custom == nil {
            // Leave ordinary key-downs with the responder chain as before.
            guard equivalent == action.standard.modifiers.contains(.command) else { return false }
            if bindings.displaced(action, by: input) { return true }
            if equivalent && event.isARepeat { return false }
        }
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 12 : 1
        if event.isARepeat && ![.left, .right, .up, .down, .escape].contains(action) { return true }
        switch action {
        case .selectAll: owner.selectAll()
        case .pinCopy: copy(result)
        case .replace: replace(false)
        case .close: owner.remove([self])
        case .pinUndo, .pinRedo: transform(redo: action == .pinRedo)
        case .edit: edit(inPlace: true)
        case .pinRefresh:
            if !canvas.cropping && !canvas.sampling { edit(refresh: true) }
        case .escape:
            if canvas.cropping || canvas.sampling {
                canvas.cropping = false
                canvas.sampling = false
            } else {
                owner.remove([self])
            }
        case .left: canvas.move(-step, 0)
        case .right: canvas.move(step, 0)
        case .down: canvas.move(0, -step)
        case .up: canvas.move(0, step)
        default: return false
        }
        return true
    }
}
