// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

// The editor releases its confirmation closure on cancel as well as success.
private final class PinEditPause {
    weak var editor: ScreenshotEditorController?
    weak var pin: ScreenshotPinWindow?
    let revision: UUID
    let playing: Bool
    let through: Bool

    init(_ pin: ScreenshotPinWindow) {
        self.pin = pin
        revision = pin.revision
        playing = pin.movie?.playing ?? false
        through = pin.layout.through
    }

    deinit {
        DispatchQueue.main.async { [weak pin, revision, playing, through] in
            guard let pin, pin.revision == revision, pin.owner.pins.contains(pin) else { return }
            pin.layout.through = through
            pin.movie?.playing = playing
            pin.owner.refresh()
        }
    }
}

final class ScreenshotPinWindow: OverlayPanel {
    let id = UUID()
    let number: Int
    var revision = UUID()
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
    var pixels: [CGImage] { past + future + [image, result] }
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

    func apply(_ show: Bool) {
        if !show {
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
        updateHit()
        canvas.needsDisplay = true
        if timer == nil || !isOnActiveSpace { schedule() }
    }

    func updateHit() {
        ignoresMouseEvents =
            layout.through || (layout.background == 0 && canvas.transparent(mouseLocationOutsideOfEventStream))
    }

    func schedule() {
        timer?.invalidate()
        timer = nil
        guard isVisible, isOnActiveSpace, let movie, movie.playing else { return }
        timer = Timer.scheduledTimer(withTimeInterval: movie.delay, repeats: false) { [weak self] _ in
            self?.advance(1)
        }
    }

    func advance(_ step: Int) {
        guard let movie, isVisible, isOnActiveSpace else { return }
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
            owner.fits([base, output] + undo + redo, replacing: self)
        else {
            pinWarning(pinText(.memory))
            return false
        }
        refreshOrigin = nil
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

    func edit(refresh: Bool = false) {
        let pause = PinEditPause(self)
        layout.through = false
        movie?.playing = false
        schedule()
        owner.refresh()
        let editor = ScreenshotService.shared.editForOutput(
            image: result, scale: layout.scale, refreshOrigin: refreshOrigin
        ) { [weak self] image, scale in
            guard let self, pause.revision == self.revision, self.owner.pins.contains(self),
                AppFeature.screenshot.isAvailable
            else { return false }
            let input = ScreenshotPinInput(image: image, scale: scale)
            guard let raster = self.owner.prepare(input, replacing: self) else { return false }
            self.load(input, raster)
            self.refreshOrigin = pause.editor?.outputOrigin(for: image)
            self.layout.through = pause.through
            self.edited = true
            self.owner.refresh()
            return true
        }
        pause.editor = editor
        editor?.sourcePin = self
        if refresh { editor?.refresh(held: true) }
    }

    func replace(_ files: Bool, urls: [URL] = [], string: String? = nil, configure: Bool = false) {
        let token = revision
        let receive: (ScreenshotPinInput) -> Void = { [weak self] input in
            guard let self, self.revision == token, self.owner.pins.contains(self),
                AppFeature.screenshot.isAvailable
            else { return }
            guard !self.edited || pinPrompt("\(L10n.shared.s.menuPaste) · \(self.label)") != nil,
                self.revision == token, self.owner.pins.contains(self),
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
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ScreenshotSupport.fileName(prefix: pinStrings.fileNamePrefix, date: Date())
        let token = revision
        panel.begin { [weak self] response in
            guard let self, self.revision == token, self.owner.pins.contains(self),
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
        guard event.modifierFlags.contains(.command), !event.isARepeat else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "a": owner.selectAll()
        case "c": copy(result)
        case "v": replace(false)
        case "w": owner.remove([self])
        case "z": transform(redo: event.modifierFlags.contains(.shift))
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 12 : 1
        switch event.keyCode {
        case UInt16(kVK_F5):
            if !event.isARepeat && !canvas.cropping && !canvas.sampling { edit(refresh: true) }
        case 53:
            if canvas.cropping || canvas.sampling {
                canvas.cropping = false
                canvas.sampling = false
            } else {
                owner.remove([self])
            }
        case 123: canvas.move(-step, 0)
        case 124: canvas.move(step, 0)
        case 125: canvas.move(0, -step)
        case 126: canvas.move(0, step)
        default: super.keyDown(with: event)
        }
    }
}
