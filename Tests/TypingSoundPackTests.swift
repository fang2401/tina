// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

enum TypingSoundPackTests {
    static func run(_ suite: TestSuite) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("tina-typing-pack-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
            try lifecycle(suite, in: base)
            try rejection(suite, in: base)
            try bundled(suite, in: base)
        } catch {
            suite.expect(false, "typing sound pack fixtures should complete: \(error)")
        }
    }

    private static func lifecycle(_ suite: TestSuite, in base: URL) throws {
        let root = base.appendingPathComponent("owned-store")
        let store = TypingSoundPackStore(root: root, builtInRoot: nil)
        let source = try folder("copy-source", in: base)
        let id = UUID()
        try manifest(id: id, category: nil, supportsKeyUp: true, ["default": map(["press.wav", "variation.wav"],
                                                                              ["release.wav"]),
                                                               "a": map(["override.wav"]),
                                                               "large": map(["large.wav"])]).write(to: source.config)
        for name in ["press.wav", "variation.wav", "release.wav", "override.wav", "large.wav", "unused.wav"] {
            try wav().write(to: source.appendingPathComponent(name))
        }

        let keyboard = try store.importPack(from: source)
        suite.expect(keyboard.id == id.uuidString.lowercased() && keyboard.category == .keyboard,
                     "missing pinned-schema category defaults to keyboard; UUID is canonicalized")
        suite.expect(keyboard.name == "Fixture" && keyboard.licenseType == "CC0-1.0"
                     && keyboard.licenseURL == "https://example.invalid/license",
                     "name and inert license attribution survive copying")
        suite.expect(keyboard.sampleURLs.count == 5, "only manifest references are copied")
        let defaultSamples: Set<String> = ["press.wav", "variation.wav"]
        suite.expect(defaultSamples.contains(keyboard.sampleURL(for: "unmapped", released: false)?.lastPathComponent ?? ""),
                     "unmapped keyboard key falls back to a declared sample variant")
        suite.expect(keyboard.sampleURL(for: "a", categoryKey: "large", released: false)?.lastPathComponent == "override.wav"
                     && keyboard.sampleURL(for: "unmapped", categoryKey: "large", released: false)?.lastPathComponent == "large.wav",
                     "specific key wins, followed by the Tina category, then keyboard fallback")
        suite.expect(keyboard.sampleURL(for: "unmapped", released: true)?.lastPathComponent == "release.wav",
                     "release phase uses the release sample when supported")
        suite.expect(store.packs().map(\.id) == [keyboard.id], "only the complete stored pack is listed")
        suite.expect(store.pack(id: keyboard.id, for: .keyboard)?.id == keyboard.id
                     && store.pack(id: keyboard.id, for: .mouse) == nil,
                     "direct chosen-pack lookup is category constrained")

        let managedFile = keyboard.sampleURLs.first!
        let attributes = try FileManager.default.attributesOfItem(atPath: managedFile.path)
        let mode = attributes[.posixPermissions] as? NSNumber
        suite.expect(mode?.intValue == 0o600, "copied sample file is owner-only")
        let rootMode = try FileManager.default.attributesOfItem(atPath: root.path)[.posixPermissions] as? NSNumber
        suite.expect(rootMode?.intValue == 0o700, "pack directory is owner-only")

        try manifest(id: id, name: "Replacement", ["default": map(["press.wav"])]).write(to: source.config)
        expectFailure(.alreadyImported, suite, "duplicate UUID cannot replace pack", action: { try store.importPack(from: source) })
        suite.expect(store.packs().first?.name == "Fixture", "duplicate operation leaves the original config untouched")
        try FileManager.default.removeItem(at: source)
        let decoded = try TypingSoundPack.decodeSample(at: managedFile)
        suite.expect(decoded.frameLength == 240, "same playback decoder reads the managed copy after source removal")

        let mouseSource = try folder("mouse-source", in: base)
        try manifest(category: "mouse", ["left": map(["left.wav"], ["up.wav"])]).write(to: mouseSource.config)
        for name in ["left.wav", "up.wav"] { try wav().write(to: mouseSource.appendingPathComponent(name)) }
        let mouse = try store.importPack(from: mouseSource)
        suite.expect(mouse.category == .mouse && mouse.sampleURL(for: "left", released: false) != nil,
                     "mouse-only pack has its own press mapping")
        suite.expect(mouse.sampleURL(for: "right", released: false) == nil,
                     "unmapped right button never uses left button or keyboard fallback")
        suite.expect(mouse.sampleURL(for: "left", released: true) == nil,
                     "omitted supportsKeyUp defaults to false even if release audio was imported")

        expectFailure(.notRemovable, suite, "built-in ID cannot be removed", action: { try store.removePack(id: TypingSoundPack.bundledID) })
        expectFailure(.notRemovable, suite, "traversal cannot be removed", action: { try store.removePack(id: "../mouse-source") })
        try store.removePack(id: keyboard.id)
        suite.expect(store.packs().map(\.id) == [mouse.id] && !FileManager.default.fileExists(atPath: managedFile.path),
                     "removal clears only the selected managed pack")
    }

    private static func rejection(_ suite: TestSuite, in base: URL) throws {
        let store = TypingSoundPackStore(root: base.appendingPathComponent("reject-store"), builtInRoot: nil)
        let source = try folder("reject-source", in: base)
        func rejected(_ error: TypingSoundPackStore.Failure, _ label: String) {
            expectFailure(error, suite, label, action: { try store.importPack(from: source) })
        }

        let validFile = source.appendingPathComponent("Press.wav")
        try wav().write(to: validFile)
        try manifest(category: "keyboard", ["default": map(["Press.wav"])]).write(to: source.config)
        let linkedSource = base.appendingPathComponent("linked-source")
        try FileManager.default.createSymbolicLink(at: linkedSource, withDestinationURL: source)
        expectFailure(.unsafeFile, suite, "selected folder cannot be a symlink", action: { try store.importPack(from: linkedSource) })

        for filename in ["press.wav", "missing.wav", "../Press.wav", "/Press.wav", "folder/Press.wav",
                         "folder\\Press.wav", "https:Press.wav", ".Press.wav", "Press\0.wav", "Press.aif"] {
            try manifest(["default": map([filename])]).write(to: source.config)
            rejected(.unsafeFile, "reject missing, case-mismatched, escaped or unsupported file \(String(reflecting: filename))")
        }
        for category in ["?", "Keyboard"] {
            try manifest(category: category, ["default": map(["Press.wav"])]).write(to: source.config)
            rejected(.invalidManifest, "reject unknown or incorrectly cased category")
        }
        try manifest(category: "mouse", ["default": map(["Press.wav"])]).write(to: source.config)
        rejected(.invalidManifest, "mouse must carry a real button mapping")
        try manifest(["default": map([], ["Press.wav"])]).write(to: source.config)
        rejected(.invalidManifest, "release-only profile is not playable")
        try manifest(["default": ["down": ["Press.wav"]]]).write(to: source.config)
        rejected(.invalidManifest, "missing up array does not match pinned schema")
        try manifest(["default": map(Array(repeating: "Press.wav", count: 17))]).write(to: source.config)
        rejected(.limitsExceeded, "bounded sample variations")
        try Data(repeating: 32, count: 64 * 1_024 + 1).write(to: source.config)
        rejected(.limitsExceeded, "bounded manifest before parsing")

        for (name, data) in [("bad.wav", Data("not audio".utf8)),
                             ("wrong.mp3", wav()),
                             ("long.wav", wav(frames: 96_001)),
                             ("oversized.wav", Data(repeating: 0, count: 2 * 1_024 * 1_024 + 1))] {
            try data.write(to: source.appendingPathComponent(name))
            // At least one real sample is staged before the invalid one.
            try manifest(["default": map(["Press.wav", name])]).write(to: source.config)
            rejected(name == "oversized.wav" ? .limitsExceeded : .invalidAudio, "reject sample \(name)")
        }

        let outside = base.appendingPathComponent("outside.wav")
        try wav().write(to: outside)
        let symlink = source.appendingPathComponent("alias.wav")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: outside)
        try manifest(["default": map(["alias.wav"])]).write(to: source.config)
        rejected(.unsafeFile, "asset is not followed when symlinked to valid audio elsewhere")

        let hardlink = source.appendingPathComponent("hardlink.wav")
        try FileManager.default.linkItem(at: outside, to: hardlink)
        try manifest(["default": map(["hardlink.wav"])]).write(to: source.config)
        rejected(.unsafeFile, "hard-linked asset cannot alias another path")
        let fifo = source.appendingPathComponent("fifo.wav")
        suite.expect(mkfifo(fifo.path, 0o600) == 0, "synthetic nonregular file was created")
        try manifest(["default": map(["fifo.wav"])]).write(to: source.config)
        rejected(.unsafeFile, "FIFO is rejected without waiting on a writer")

        let finderAlias = source.appendingPathComponent("finder-alias.wav")
        try wav().write(to: finderAlias)
        var finderInfo = [UInt8](repeating: 0, count: 32)
        finderInfo[8] = 0x80
        let markedAlias = finderInfo.withUnsafeBytes {
            setxattr(finderAlias.path, "com.apple.FinderInfo", $0.baseAddress, $0.count, 0, 0) == 0
        }
        suite.expect(markedAlias, "synthetic Finder alias flag was written")
        try manifest(["default": map(["finder-alias.wav"])]).write(to: source.config)
        rejected(.unsafeFile, "Finder alias flag is checked on the actual opened file")

        let twentyOneSamples = (0..<21).map { "long-\($0).wav" }
        for name in twentyOneSamples { try wav(frames: 96_000).write(to: source.appendingPathComponent(name)) }
        try manifest(["default": map(Array(twentyOneSamples.prefix(11))),
                      "a": map(Array(twentyOneSamples.suffix(10)))]).write(to: source.config)
        rejected(.limitsExceeded, "aggregate decoded 48 kHz playback frame budget is enforced before publishing")

        try FileManager.default.removeItem(at: source.config)
        let separateManifest = base.appendingPathComponent("external-config.json")
        try manifest(["default": map(["Press.wav"])]).write(to: separateManifest)
        try FileManager.default.createSymbolicLink(at: source.config, withDestinationURL: separateManifest)
        rejected(.unsafeFile, "config.json is safety-checked just like audio")
        try FileManager.default.removeItem(at: source.config)
        try manifest(["default": map(["Press.wav"])]).write(to: source.appendingPathComponent("Config.json"))
        rejected(.unsafeFile, "case-variant Config.json is rejected on a case-insensitive volume too")

        let leftovers = try FileManager.default.contentsOfDirectory(atPath: store.root.path)
        suite.expect(store.packs().isEmpty && leftovers.isEmpty,
                     "every rejected import leaves no published pack or private staging directory")
        suite.expect(FileManager.default.fileExists(atPath: outside.path),
                     "rejected aliases do not alter the source or the external target")
    }

    private static func bundled(_ suite: TestSuite, in base: URL) throws {
        let resources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/TypingSounds")
        let store = TypingSoundPackStore(root: base.appendingPathComponent("unused-store"), builtInRoot: resources)
        let packs = store.packs()
        suite.expect(packs.map(\.id) == [TypingSoundPack.bundledID, TypingSoundPack.bundledMouseID],
                     "one local factory family supplies both keyboard and mouse packs")
        suite.expect(store.pack(id: "", for: .keyboard)?.id == TypingSoundPack.bundledID
                     && store.pack(id: TypingSoundPack.bundledMouseID, for: .keyboard) == nil,
                     "blank selection means the same-category built-in pack, not the other channel")
        for pack in packs {
            suite.expect(pack.licenseType == "CC0-1.0" && pack.isBuiltIn, "factory assets carry their original sound attribution")
            for sample in pack.sampleURLs {
                let pcm = try TypingSoundPack.decodeSample(at: sample)
                suite.expect(pcm.frameLength > 0 && pcm.format.sampleRate == 48_000 && pcm.format.channelCount == 1,
                             "factory asset \(sample.lastPathComponent) has playable 48 kHz mono content")
            }
        }
    }

    private static func expectFailure<T>(_ failure: TypingSoundPackStore.Failure, _ suite: TestSuite, _ label: String,
                                         action: () throws -> T) {
        do {
            _ = try action()
            suite.expect(false, label + " (no failure)")
        } catch {
            suite.expect(error as? TypingSoundPackStore.Failure == failure, label + " (actual failure: \(error))")
        }
    }

    private static func folder(_ name: String, in root: URL) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    private static func map(_ down: [String], _ up: [String] = []) -> [String: [String]] {
        ["down": down, "up": up]
    }

    private static func manifest(id: UUID = UUID(), name: String = "Fixture", category: String? = "keyboard",
                                 supportsKeyUp: Bool? = nil, _ sounds: [String: [String: [String]]]) throws -> Data {
        var metadata: [String: Any] = ["name": name, "brand": "Test", "author": "Tina"]
        metadata["category"] = category
        metadata["supportsKeyUp"] = supportsKeyUp
        return try JSONSerialization.data(withJSONObject: [
            "id": id.uuidString, "metadata": metadata, "sounds": sounds,
            "license": ["type": "CC0-1.0", "url": "https://example.invalid/license"]
        ])
    }

    private static func wav(frames: Int = 240) -> Data {
        var bytes = Data()
        func text(_ value: String) { bytes.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) } }
        func u32(_ value: Int) { withUnsafeBytes(of: UInt32(value).littleEndian) { bytes.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + frames * 2); text("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(48_000); u32(96_000); u16(2); u16(16)
        text("data"); u32(frames * 2)
        bytes.append(Data(repeating: 0, count: frames * 2))
        return bytes
    }
}

private extension URL {
    var config: URL { appendingPathComponent("config.json") }
}
