// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

final class PinCanvas: NSView {
    var pin: ScreenshotPinWindow? {
        guard let pin = window as? ScreenshotPinWindow, !pin.editing else { return nil }
        return pin
    }
    var cropping = false
    private var start = CGPoint.zero
    var sampling = false
    private var original = CGRect.zero
    private var selection = CGRect.zero
    private var edge = false
    private var angle: CGFloat = 0
    private var guides = [CGRect]()
    private var targets = [CGRect]()
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    var imageBox: CGRect {
        guard let pin else { return bounds }
        let size = pin.portion?.size ?? CGSize(width: pin.image.width, height: pin.image.height)
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        return CGRect(
            x: bounds.midX - size.width * scale / 2, y: bounds.midY - size.height * scale / 2,
            width: size.width * scale, height: size.height * scale)
    }

    func pixelRect(_ rect: CGRect) -> CGRect {
        guard let pin else { return .zero }
        let box = imageBox
        let src = pin.portion ?? CGRect(x: 0, y: 0, width: pin.image.width, height: pin.image.height)
        let factor = src.width / box.width
        return CGRect(
            x: src.minX + (rect.minX - box.minX) * factor, y: src.minY + (box.maxY - rect.maxY) * factor,
            width: rect.width * factor, height: rect.height * factor
        ).integral.intersection(src)
    }

    func transparent(_ point: CGPoint) -> Bool {
        guard let pin, imageBox.contains(point) else { return true }
        let pixel = pixelRect(CGRect(origin: point, size: CGSize(width: 0.01, height: 0.01)))
        guard let part = pin.result.cropping(to: CGRect(origin: pixel.origin, size: CGSize(width: 1, height: 1))),
            let sample = ScreenshotPinPixels.raster(part), let data = sample.dataProvider?.data
        else { return false }
        return CFDataGetBytePtr(data)?[3] == 0
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pin, let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        let mode = pin.layout.background
        if mode >= 2 {
            let base: CGFloat = mode == 2 ? 0.8 : 0.2
            NSColor(white: base, alpha: 1).setFill()
            dirtyRect.fill()
            for x in stride(from: Int(dirtyRect.minX) / 10, through: Int(dirtyRect.maxX) / 10, by: 1) {
                for y in stride(from: Int(dirtyRect.minY) / 10, through: Int(dirtyRect.maxY) / 10, by: 1)
                where (x + y) % 2 == 0 {
                    NSColor(white: base + 0.12, alpha: 1).setFill()
                    CGRect(x: 10 * x, y: 10 * y, width: 10, height: 10).fill()
                }
            }
        }
        context.interpolationQuality = pin.layout.sharp ? .none : .high
        context.draw(pin.portion.flatMap { pin.result.cropping(to: $0) } ?? pin.result, in: imageBox)
        NSColor.controlAccentColor.set()
        if pin.owner.selected.contains(pin.id) { NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1)).stroke() }
        guides.forEach { $0.fill() }
        if !selection.isEmpty { NSBezierPath(rect: selection).stroke() }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let board = sender.draggingPasteboard
        guard AppFeature.screenshot.isAvailable, ScreenshotPinInput.permits(board.types?.map(\.rawValue) ?? []),
            let items = board.pasteboardItems, !items.isEmpty,
            items.allSatisfy({ ScreenshotPinInput.permits($0.types.map(\.rawValue)) })
        else { return [] }
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard draggingEntered(sender) == .copy, let pin else { return false }
        let board = sender.draggingPasteboard
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            as? [URL], !urls.isEmpty
        {
            pin.replace(true, urls: urls)
        } else if let string = board.string(forType: .string) {
            pin.replace(false, string: string)
        } else {
            return false
        }
        return true
    }

    override func mouseDown(with event: NSEvent) {
        guard let pin else { return }
        pin.makeKeyAndOrderFront(nil)
        start = event.locationInWindow
        original = pin.frame
        if sampling {
            sampling = false
            guard AppFeature.colorPicker.isAvailable, imageBox.contains(start) else { return }
            let point = pixelRect(CGRect(origin: start, size: CGSize(width: 0.01, height: 0.01))).origin
            guard let color = ScreenshotPinColor.sample(pin.result, x: Int(point.x), y: Int(point.y)) else {
                NSSound.beep()
                return
            }
            let menu = NSMenu()
            let values = color.values()
            for value in values {
                menu.pinAction(pinStrings.copyButton + " · " + value) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(value, forType: .string)
                }
            }
            menu.pinAction("+ " + pinText(.pins)) {
                let token = pin.owner.generation
                ScreenshotPinImport.shared.read(text: values[0]) { input in
                    guard token == pin.owner.generation else { return }
                    pin.owner.pin(input: input)
                }
            }
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        if cropping { return }
        if event.modifierFlags.contains(.command) {
            pin.owner.selected.formSymmetricDifference([pin.id])
            pin.owner.refresh()
            return
        }
        if event.clickCount == 2 {
            if event.modifierFlags.contains(.shift) { pin.shrink() } else { pin.owner.remove([pin]) }
            return
        }
        edge = pin.resizing && !bounds.insetBy(dx: 5, dy: 5).contains(start)
        targets = NSScreen.screens.map(\.visibleFrame)
        let excluded = Set(moving.map(\.windowNumber))
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let rows =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        for row in rows {
            guard let number = row[kCGWindowNumber as String] as? Int, !excluded.contains(number),
                let info = row[kCGWindowBounds as String] as? NSDictionary,
                let rect = CGRect(dictionaryRepresentation: info), rect.width > 20, rect.height > 20
            else { continue }
            targets.append(CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height))
        }
    }

    var moving: [ScreenshotPinWindow] {
        guard let pin else { return [] }
        return pin.owner.selected.contains(pin.id) ? pin.owner.chosen : [pin]
    }

    func move(_ dx: CGFloat, _ dy: CGFloat) {
        for item in moving { item.place(item.frame.offsetBy(dx: dx, dy: dy)) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pin else { return }
        if cropping {
            select(event)
            return
        }
        let point = NSEvent.mouseLocation
        if edge {
            let anchor = CGPoint(
                x: start.x < original.width / 2 ? original.maxX : original.minX,
                y: start.y < original.height / 2 ? original.maxY : original.minY)
            let ratio = hypot(point.x - anchor.x, point.y - anchor.y) / hypot(original.width, original.height)
            pin.place(ScreenshotPinLayout.zoom(original, by: ratio, around: anchor))
            return
        }
        var rect = original.offsetBy(dx: point.x - original.minX - start.x, dy: point.y - original.minY - start.y)
        guides = []
        if event.modifierFlags.contains(.shift) {
            let distance = pin.owner.snap
            func nearest(_ value: CGFloat, _ edges: [CGFloat]) -> CGFloat? {
                guard let near = edges.min(by: { abs($0 - value) < abs($1 - value) }),
                    abs(near - value) <= distance
                else { return nil }
                return near - value
            }
            let xs = targets.flatMap { [$0.minX, $0.maxX] }
            let ys = targets.flatMap { [$0.minY, $0.maxY] }
            for x in [rect.minX, rect.maxX] {
                if let dx = nearest(x, xs) {
                    guides.append(CGRect(x: max(0, x - rect.minX - 2), y: 0, width: 2, height: rect.height))
                    rect.origin.x += dx
                    break
                }
            }
            for y in [rect.minY, rect.maxY] {
                if let dy = nearest(y, ys) {
                    guides.append(CGRect(x: 0, y: max(0, y - rect.minY - 2), width: rect.width, height: 2))
                    rect.origin.y += dy
                    break
                }
            }
        }
        move(rect.minX - pin.frame.minX, rect.minY - pin.frame.minY)
        needsDisplay = true
    }

    private func select(_ event: NSEvent) {
        let point = event.locationInWindow
        selection = CGRect(x: start.x, y: start.y, width: point.x - start.x, height: point.y - start.y)
            .standardized.intersection(imageBox)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if cropping && !selection.isEmpty { pin?.transform(.crop(pixelRect(selection))) }
        cropping = false
        selection = .zero
        guides = []
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func rightMouseDragged(with event: NSEvent) { select(event) }
    override func rightMouseUp(with event: NSEvent) {
        guard let pin else { return }
        if selection.width >= 3 && selection.height >= 3 {
            pin.shrink(selection)
        } else {
            NSMenu.popUpContextMenu(pin.actions(), with: event, for: self)
        }
        selection = .zero
        needsDisplay = true
    }

    func zoom(_ factor: CGFloat) {
        guard let pin else { return }
        pin.place(ScreenshotPinLayout.zoom(pin.frame, by: factor, around: NSEvent.mouseLocation))
    }

    override func scrollWheel(with event: NSEvent) {
        guard let pin else { return }
        if event.modifierFlags.contains(.option) {
            pin.layout.opacity = min(1, max(0.1, pin.layout.opacity + event.scrollingDeltaY * 0.01))
            pin.alphaValue = pin.layout.opacity
        } else if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.command) {
            move(event.scrollingDeltaX, -event.scrollingDeltaY)
        } else {
            zoom(pow(1.06, event.scrollingDeltaY))
        }
    }
    override func magnify(with event: NSEvent) { zoom(1 + event.magnification) }
    override func rotate(with event: NSEvent) {
        if event.phase == .began { angle = 0 }
        angle += CGFloat(event.rotation)
        if abs(angle) >= 45 {
            pin?.transform(angle > 0 ? .left : .right)
            angle = 0
        }
    }
    override func smartMagnify(with event: NSEvent) { pin?.resetSize() }
    override func otherMouseDown(with event: NSEvent) { if event.buttonNumber == 2 { pin?.resetSize() } }
}
