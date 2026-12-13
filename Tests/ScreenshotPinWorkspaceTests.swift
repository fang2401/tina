// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreImage
import ImageIO

enum ScreenshotPinWorkspaceTests {
    static func run(_ suite: TestSuite) {
        let draft = NSMutableString(string: "unsaved")
        var edit = ScreenshotPinEdit(editor: draft)
        suite.expect(!edit.setVisible(true), "ordinary refresh leaves editor alone")
        suite.expect(edit.setVisible(false) && edit.suspended, "hide suspends editor")
        suite.expect(!edit.setVisible(false) && edit.editor === draft, "lock while hidden retains draft")
        suite.expect(edit.setVisible(true) && !edit.suspended, "visible pin resumes editing")
        suite.expect(edit.editor === draft && edit.editor == "unsaved", "resume keeps the original editor")
        suite.expect(!edit.setVisible(true), "repeated refresh does not raise editor again")

        let rect = CGRect(x: -50, y: 10, width: 100, height: 50)
        var a = ScreenshotPinLayout(rect: rect, scale: 2)
        var b = a
        b.hidden = true
        let id = UUID()
        suite.expect(a.visible(id: id, active: 0, solo: nil), "default group shows new pin")
        suite.expect(!a.visible(id: id, active: 1, solo: nil), "group switch hides pin")
        suite.expect(!a.visible(id: id, active: 0, solo: []), "outside Solo stays hidden")
        suite.expect(a.visible(id: id, active: 0, solo: [id]), "selected Solo pin shows")
        a.suspended = true
        let c = ScreenshotPinLayout(rect: rect, scale: 1)
        suite.expect(
            !a.visible(id: id, active: 0, solo: nil) && c.visible(id: id, active: 0, solo: nil),
            "new pin visible during hide all")
        a.suspended = false
        suite.expect(
            a.visible(id: id, active: 0, solo: nil) && !b.visible(id: id, active: 0, solo: nil),
            "restore skips individually hidden pins")
        suite.expect(a.reachable(on: [rect]), "negative screen coordinates work")
        suite.expect(!a.reachable(on: [rect.offsetBy(dx: 90, dy: 0)]), "thin sliver cannot be dragged")
        suite.expect(a.valid, "ordinary layout restores")
        suite.expect(a.presented(locked: false, visible: true, onActiveSpace: true, screens: [rect]),
                     "reachable, presented pin succeeds")
        suite.expect(!a.presented(locked: true, visible: true, onActiveSpace: true, screens: [rect]),
                     "screen lock rejects a visible window")
        suite.expect(!a.presented(locked: false, visible: false, onActiveSpace: true, screens: [rect]),
                     "unpresented window fails")
        suite.expect(!a.presented(locked: false, visible: true, onActiveSpace: false, screens: [rect]),
                     "wrong Space fails")
        suite.expect(!a.presented(locked: false, visible: true, onActiveSpace: true, screens: []),
                     "disconnected screen fails")
        a.scale = .infinity
        suite.expect(!a.valid, "corrupt scale rejected")
        let anchor = CGPoint(x: 0, y: 35)
        let doubled = ScreenshotPinLayout.zoom(rect, by: 2, around: anchor)
        suite.expect(
            doubled.midX == anchor.x && doubled.midY == anchor.y && doubled.width == 200, "zoom anchored at cursor"
        )
        suite.expect(ScreenshotPinLayout.zoom(rect, by: -1, around: anchor) == rect, "invalid zoom ignored")
        suite.expect(ScreenshotPinPixels.cost(8192, 8192) == ScreenshotPinPixels.limit, "256 MiB boundary")
        suite.expect(
            ScreenshotPinPixels.cost(8192, 8193) == nil && ScreenshotPinPixels.cost(Int.max, Int.max) == nil,
            "reject over budget without overflow")
        suite.expect(ScreenshotPinMovie(Data([0])) == nil, "corrupt animation rejected")
        let context = CGContext(
            data: nil, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 12,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 2))
        let image = context.makeImage()!
        suite.expect(ScreenshotPinPixels.bytes([image, image]) == 24, "shared pixels counted once")
        let rotated = ScreenshotPinPixels.render(image, change: .right)
        suite.expect(rotated?.width == 2 && rotated?.height == 3, "rotate output pixels")
        let crop = ScreenshotPinPixels.render(image, change: .crop(CGRect(x: 0, y: 0, width: 1, height: 2)))
        suite.expect(crop?.width == 1 && crop?.bytesPerRow == 4, "crop detached from parent")
        suite.expect(ScreenshotPinPixels.render(image, change: .crop(rect)) == nil, "outside crop rejected")
        let flipped = ScreenshotPinPixels.render(image, change: .horizontal)!
        let bytes = flipped.dataProvider!.data!
        suite.expect(
            CFDataGetBytePtr(bytes)[3] == 0 && CFDataGetBytePtr(bytes)[11] == 255, "flip moves opaque pixels")
        let effects = ScreenshotPinPixels.render(image, gray: true, invert: true)!
        let data = effects.dataProvider!.data!
        let values = CFDataGetBytePtr(data)!
        suite.expect(
            values[0] == values[1] && values[1] == values[2] && values[3] == 255, "stacked effects retain opacity")
        let gif = NSMutableData()
        let destination = CGImageDestinationCreateWithData(gif, "com.compuserve.gif" as CFString, 2, nil)!
        for frame in [image, flipped] {
            CGImageDestinationAddImage(
                destination, frame,
                [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.25]] as CFDictionary)
        }
        suite.expect(CGImageDestinationFinalize(destination), "synthetic GIF created")
        let movie = ScreenshotPinMovie(gif as Data)
        suite.expect(movie?.count == 2 && movie?.frame(1, matching: image) != nil, "on-demand second frame")
        suite.expectClose(movie?.delay ?? -1, 0.25, "source delay")
        movie?.freeze()
        movie?.freeze()
        movie?.thaw()
        suite.expect(movie?.canAdvance == false && movie?.index == 0, "second save keeps frame frozen")
        movie?.thaw()
        suite.expect(movie?.canAdvance == true && movie?.playing == true, "last save releases playback")
        movie?.playing = false
        movie?.freeze()
        movie?.thaw()
        suite.expect(movie?.playing == false, "save never starts a paused movie")
        movie?.speed = 2
        suite.expectClose(movie?.delay ?? -1, 0.125, "double speed")
        suite.expect(
            movie?.frame(1, matching: flipped.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1))!) == nil,
            "mismatched dimensions rejected")
        let png = NSMutableData()
        let apng = CGImageDestinationCreateWithData(png, "public.png" as CFString, 2, nil)!
        for frame in [image, flipped] {
            CGImageDestinationAddImage(
                apng, frame,
                [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 0.5]] as CFDictionary)
        }
        suite.expect(CGImageDestinationFinalize(apng), "synthetic APNG created")
        let animated = ScreenshotPinMovie(png as Data)
        suite.expect(animated?.frame(1, matching: image) != nil, "APNG second frame decodes")
        suite.expectClose(animated?.delay ?? -1, 0.5, "APNG source timing")
        let session = ScreenshotPinSession()
        suite.expect(!session.isExpired(at: session.saved.addingTimeInterval(604799)), "session within seven days")
        suite.expect(session.isExpired(at: session.saved.addingTimeInterval(604800)), "expires on day seven")
        var scoped = session
        scoped.scope = [4]
        scoped.groups = [4: "test"]
        scoped.order = [4]
        suite.expect(scoped.permitsRestore(at: session.saved, files: 1, approved: true), "scoped approval")
        suite.expect(!scoped.permitsRestore(at: session.saved, files: 1, approved: false), "decline disables saves")
        suite.expect(!scoped.permitsRestore(at: session.saved, files: 0, approved: true), "no snapshots disables saves")
        suite.expect(!scoped.permitsRestore(at: session.saved.addingTimeInterval(604800), files: 1, approved: true),
                     "expired consent cannot resume")
        scoped.groups[0] = ""
        scoped.order.append(0)
        suite.expect(!scoped.permitsRestore(at: session.saved, files: 1, approved: true),
                     "injected default group cannot broaden scope")
        scoped.scope = nil
        suite.expect(scoped.permitsRestore(at: session.saved, files: 2, approved: true), "explicit all groups")
        scoped.order = []
        suite.expect(!scoped.permitsRestore(at: session.saved, files: 1, approved: true), "empty index rejected")
        let snapshot = ScreenshotPinSession.Snapshot(layout: b, png: Data(), soloHidden: false, edited: true)
        do {
            let encoded = try PropertyListEncoder().encode(snapshot)
            let restored = try PropertyListDecoder().decode(ScreenshotPinSession.Snapshot.self, from: encoded)
            suite.expect(
                restored.layout.hidden && restored.edited && restored.layout.rect == rect,
                "hidden status and layout survive restart")
            let fields = try PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any]
            suite.expect(
                Set(fields?.keys.map { $0 } ?? []) == ["layout", "png", "soloHidden", "edited"],
                "snapshot excludes source and animation")
            suite.expect(
                (try? PropertyListDecoder().decode(ScreenshotPinSession.Snapshot.self, from: Data())) == nil,
                "malformed record cannot restore")
        } catch { suite.expect(false, "snapshot round trip") }
    }
}
