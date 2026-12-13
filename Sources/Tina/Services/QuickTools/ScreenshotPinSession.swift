// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO

extension ScreenshotPinSession {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Tina").appendingPathComponent("PinSession")
    }
    static var index: URL { folder.appendingPathComponent("session.plist") }
    static var files: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter
        { $0.pathExtension == "pin" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    static func size(_ url: URL) -> Int { (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
}

extension ScreenshotPinController {
    private typealias Store = ScreenshotPinSession
    private var hasIndex: Bool { FileManager.default.fileExists(atPath: Store.index.path) }

    private func writeIndex() throws {
        try FileManager.default.createDirectory(
            at: Store.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: Store.folder.path)
        try PropertyListEncoder().encode(session).write(to: Store.index, options: .atomic)
    }

    func clearStoredPins() {
        persistenceEnabled = false
        if FileManager.default.fileExists(atPath: Store.folder.path) {
            do { try FileManager.default.removeItem(at: Store.folder) } catch { pinWarning(pinText(.failed)) }
        }
        session = Store()
    }

    func sessionMenu(_ menu: NSMenu) {
        let app = L10n.shared.s
        let size = Store.files.reduce(Store.size(Store.index)) { $0 + Store.size($1) }
        let title =
            "\(pinText(.storage)) · \(session.days) · \(ByteCountFormatter.string(fromByteCount:Int64(size),countStyle:.binary)) / 512 MiB"
        menu.pinAction(pinText(.session), persistenceEnabled) {
            if self.persistenceEnabled {
                self.clearStoredPins()
                return
            }
            let scope = self.session.scope.map { ids in
                self.order.filter(ids.contains).map(self.groupName).joined(separator: ", ")
            } ?? app.menuSelectAll
            let prompt = pinText(.session) + "\n" + title + "\n" + pinText(.group) + " · " + scope
            guard pinPrompt(prompt, accept: pinText(.session)) != nil else { return }
            guard !self.locked, AppFeature.screenshot.isAvailable else { return }
            do {
                try self.writeIndex()
                self.persistenceEnabled = true
            } catch { pinWarning(pinText(.failed)) }
        }
        menu.pinAction(title) {
            if let raw = pinPrompt(pinText(.storage), String(self.session.days)), let days = Int(raw),
                (1...365).contains(days)
            {
                self.session.days = days
            }
        }
        menu.pinAction(app.menuSelectAll, self.session.scope == nil) { self.session.scope = nil }
        for id in order {
            menu.pinAction(groupName(id), session.scope?.contains(id) ?? true) {
                if self.session.scope == nil {
                    self.session.scope = [id]
                } else {
                    self.session.scope?.formSymmetricDifference([id])
                }
            }
        }
        menu.pinAction(app.actionClear) {
            guard pinPrompt(app.actionClear + " · " + pinText(.session), accept: app.actionClear) != nil else {
                return
            }
            self.clearStoredPins()
        }
    }

    func shutdown() {
        defer { closeAll() }
        guard persistenceEnabled, restored, AppFeature.screenshot.isAvailable else { return }
        session.saved = Date()
        session.active = active
        session.order = order.filter { session.scope?.contains($0) ?? true }
        session.groups = groups.filter { session.order.contains($0.key) }
        var failed = [String]()
        do {
            for url in Store.files { try FileManager.default.removeItem(at: url) }
            try writeIndex()
            var remaining = Store.limit - Store.size(Store.index)
            for pin in pins where !pin.editing && session.order.contains(pin.layout.group) {
                autoreleasepool {
                    var layout = pin.layout
                    layout.rect = pin.full ?? layout.rect
                    guard let png = ScreenshotRenderer.pngData(from: pin.result, scale: layout.scale) else {
                        failed.append(pin.label)
                        return
                    }
                    let record = Store.Snapshot(
                        layout: layout, png: png,
                        soloHidden: solo.map { !$0.contains(pin.id) && layout.group == active } ?? false,
                        edited: pin.edited)
                    do {
                        let data = try PropertyListEncoder().encode(record)
                        guard data.count <= remaining else {
                            failed.append(pin.label)
                            return
                        }
                        try data.write(
                            to: Store.folder.appendingPathComponent(String(format: "%09d.pin", pin.number)),
                            options: .atomic)
                        remaining -= data.count
                    } catch { failed.append(pin.label) }
                }
            }
        } catch { failed.append(pinText(.session)) }
        if !failed.isEmpty,
            pinPrompt(pinText(.failed) + "\n" + failed.joined(separator: "\n"), accept: L10n.shared.s.actionClear)
                != nil
        {
            clearStoredPins()
        }
    }

    func restoreIfNeeded() {
        guard AppFeature.screenshot.isAvailable, !restored else { return }
        watch()
        guard !locked else { return }
        restored = true
        guard hasIndex else {
            clearStoredPins()
            return
        }
        guard Store.size(Store.index) < 1024 * 1024,
            let data = try? Data(contentsOf: Store.index),
            let saved = try? PropertyListDecoder().decode(Store.self, from: data),
            (1...365).contains(saved.days), Set(saved.order).count == saved.order.count
        else {
            clearStoredPins()
            pinWarning(pinText(.failed))
            return
        }
        let files = Store.files
        let token = generation
        let expired = saved.isExpired(at: Date())
        let approved =
            !expired && !files.isEmpty && !saved.order.isEmpty
            && pinPrompt(
                "\(pinText(.session)) × \(files.count)", accept: pinText(.show), cancel: L10n.shared.s.actionClear)
                != nil
        guard token == generation else { return }
        if locked {
            restored = false
            return
        }
        guard saved.permitsRestore(at: Date(), files: files.count, approved: approved) else {
            clearStoredPins()
            return
        }
        session = saved
        defer {
            for file in files {
                do { try FileManager.default.removeItem(at: file) } catch { pinWarning(pinText(.failed)) }
            }
        }
        groups = saved.groups
        groups[0] = ""
        order = saved.order.filter { groups[$0] != nil }
        if !order.contains(0) { order.insert(0, at: 0) }
        active = order.contains(saved.active) ? saved.active : 0
        var skipped = 0
        var remaining = Store.limit
        var excluded = Set<UUID>()
        for url in files {
            let size = Store.size(url)
            guard size > 0, size <= remaining else {
                skipped += 1
                continue
            }
            remaining -= size
            autoreleasepool {
                guard let data = try? Data(contentsOf: url),
                    let record = try? PropertyListDecoder().decode(Store.Snapshot.self, from: data),
                    record.layout.valid, saved.order.contains(record.layout.group),
                    let source = CGImageSourceCreateWithData(record.png as CFData, nil),
                    CGImageSourceGetCount(source) == 1,
                    let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                    let width = info[kCGImagePropertyPixelWidth] as? Int,
                    let height = info[kCGImagePropertyPixelHeight] as? Int,
                    let cost = ScreenshotPinPixels.cost(width, height), fits([], replacing: nil, extra: cost),
                    let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                    let raster = ScreenshotPinPixels.raster(image)
                else {
                    skipped += 1
                    return
                }
                add(ScreenshotPinInput(image: raster, scale: record.layout.scale), raster, record.layout)
                pins.last?.edited = record.edited
                if record.soloHidden, let id = pins.last?.id { excluded.insert(id) }
            }
        }
        persistenceEnabled = skipped < files.count
        if !persistenceEnabled { clearStoredPins() }
        if !excluded.isEmpty { solo = Set(pins.map(\.id)).subtracting(excluded) }
        refresh()
        if skipped > 0 { pinWarning("\(pinText(.failed)) × \(skipped)") }
    }
}
