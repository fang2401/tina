// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

extension ScreenshotPinWindow {
    func actions(manager: Bool = false) -> NSMenu {
        let menu = NSMenu()
        let s = pinStrings
        let app = L10n.shared.s
        if !manager { menu.pinAction(pinText(.pins)) { self.owner.showManager() } }
        menu.pinAction(pinText(.select), owner.selected.contains(id)) {
            self.owner.selected.formSymmetricDifference([self.id])
            self.owner.refresh()
        }
        menu.pinAction(pinText(isVisible ? .hidden : .show)) {
            if self.isVisible {
                self.layout.hidden = true
            } else {
                self.layout.hidden = false
                self.layout.suspended = false
                self.owner.switchGroup(self.layout.group)
            }
            self.owner.refresh()
        }
        if let movie {
            let play = menu.pinSub("\(pinText(.frame)) · \(movie.index+1)/\(movie.count)")
            play.pinAction(movie.playing ? app.actionPause : app.actionPlay) {
                movie.playing.toggle()
                self.schedule()
            }
            for step in [-1, 1] {
                play.pinAction(step == 1 ? "▶ +1" : "◀ −1") {
                    movie.playing = false
                    self.advance(step)
                }
            }
            play.pinAction(pinText(.loop), movie.loop) { movie.loop.toggle() }
            for speed in [0.25, 0.5, 1, 1.5, 2, 4] {
                play.pinAction("× \(speed)", movie.speed == speed) {
                    movie.speed = speed
                    self.schedule()
                }
            }
        }
        menu.pinAction(s.copyButton) { self.copy(self.result) }
        menu.pinAction(s.saveAsButton) { self.save(self.result, scale: self.layout.scale) }
        menu.pinAction(s.editButton + " · ␣" + (movie == nil ? "" : " · " + pinText(.frame))) {
            self.edit(inPlace: true)
        }
        menu.pinAction(s.editButton + (movie == nil ? "" : " · " + pinText(.frame))) { self.edit() }
        if AppFeature.screenOCR.isAvailable {
            for codes in [false, true] {
                menu.pinAction(codes ? app.qrScanName : "OCR") {
                    self.movie?.playing = false
                    self.schedule()
                    ScreenshotRecognition.shared.recognize(image: self.result, codes: codes, owner: self.id)
                }
            }
        }
        if AppFeature.colorPicker.isAvailable {
            menu.pinAction(s.colorLabel + " · 1 px") {
                self.movie?.playing = false
                self.schedule()
                self.canvas.sampling = true
                QuickToolHUD.show(icon: "eyedropper", message: s.colorLabel)
            }
        }
        let source = menu.pinSub(app.menuPaste + " / " + s.copyButton)
        if text != nil { source.pinAction(s.editButton + " · TXT") { self.replace(false, configure: true) } }
        source.pinAction(app.menuPaste) { self.replace(false) }
        source.pinAction(app.mediaSelectFile) { self.replace(true) }
        for (title, value, type) in [
            ("TXT", text, NSPasteboard.PasteboardType.string), ("HTML", html, .html), ("URL", url?.path, .string),
        ] where value != nil {
            let token = revision
            source.pinAction(s.copyButton + " · " + title) {
                guard self.revision == token, let value else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: type)
            }
        }
        let effects = menu.pinSub(app.menuEdit)
        if !past.isEmpty { effects.pinAction(app.menuUndo) { self.transform() } }
        if !future.isEmpty { effects.pinAction(app.menuRedo) { self.transform(redo: true) } }
        for (name, change) in [
            ("↶ 90°", ScreenshotPinPixels.Change.left), ("↷ 90°", .right), ("↔", .horizontal), ("↕", .vertical),
        ] {
            effects.pinAction(pinText(name.contains("90") ? .rotate : .flip) + " " + name) {
                self.transform(change)
            }
        }
        effects.pinAction(s.toolCrop) {
            self.expand()
            self.movie?.playing = false
            self.schedule()
            self.canvas.cropping = true
            QuickToolHUD.show(icon: "crop", message: s.hintDrag)
        }
        effects.pinAction(pinText(.gray), gray) {
            _ = self.setResult(self.image, !self.gray, self.invert, undo: self.past, redo: self.future)
        }
        effects.pinAction(pinText(.invert), invert) {
            _ = self.setResult(self.image, self.gray, !self.invert, undo: self.past, redo: self.future)
        }
        effects.pinAction("↺ " + pinText(.gray) + " / " + pinText(.invert)) {
            _ = self.setResult(self.image, false, false, undo: self.past, redo: self.future)
        }
        effects.pinAction(s.copyButton + " · − " + pinText(.gray) + " / " + pinText(.invert)) {
            self.copy(self.image)
        }
        effects.pinAction(s.saveAsButton + " · − " + pinText(.gray) + " / " + pinText(.invert)) {
            self.save(self.image, scale: self.layout.scale)
        }
        effects.pinAction(s.saveAsButton + " · " + app.menuZoom) {
            let scale = self.backingScaleFactor
            let box = self.canvas.imageBox
            guard
                let output = ScreenshotPinPixels.raster(
                    self.result, size: CGSize(width: box.width * scale, height: box.height * scale),
                    sharp: self.layout.sharp)
            else {
                pinWarning(pinText(.memory))
                return
            }
            self.save(output, scale: scale)
        }
        let display = menu.pinSub(app.menuWindow)
        display.pinAction("100%") { self.resetSize() }
        display.pinAction(pinText(.resize), resizing) { self.resizing.toggle() }
        display.pinAction("1 px", layout.sharp) {
            self.layout.sharp.toggle()
            self.canvas.needsDisplay = true
        }
        display.pinAction(pinText(.thumbnail), full != nil) { self.shrink() }
        for short in [true, false] {
            let name = pinText(.thumbnail) + (short ? " · min px" : " · max px")
            display.pinAction(name, owner.shortSide == short) {
                if let raw = pinPrompt(name, String(Int(self.owner.thumbnail))), let n = Double(raw),
                    (16...2048).contains(n)
                {
                    self.owner.shortSide = short
                    self.owner.thumbnail = n
                }
            }
        }
        display.pinAction(pinText(.align) + " ⇧") {
            if let raw = pinPrompt(pinText(.align), String(Int(self.owner.snap))), let n = Double(raw),
                (0...100).contains(n)
            {
                self.owner.snap = n
            }
        }
        let bg = display.pinSub(pinText(.transparent))
        for (mode, name) in [s.pinClickThrough, "✥", "☀︎ ▦", "☾ ▦"].enumerated() {
            bg.pinAction(name, layout.background == mode) {
                self.layout.background = mode
                self.owner.refresh()
            }
        }
        owner.controls(menu, [self])
        return menu
    }
}
