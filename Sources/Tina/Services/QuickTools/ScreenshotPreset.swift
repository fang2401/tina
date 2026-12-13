// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

struct ScreenshotPreset: Codable, Identifiable, Equatable {
    static let sources = ["region", "window", "screen", "scrolling", "last", "fixed", "all", "each", "clipboard", "file", "text", "html"]
    static let outputs = ["copy", "pin", "save", "history", "shelf", "print", "saveAs", "ocr", "edit", "open"]
    var id = UUID()
    var name: String
    var workspace: String?
    var enabled = true
    var source = "region"
    var delay = 0.0
    var confirm = false
    var destinations: Set<String> = ["copy"]
    // Absent options preserve the encoded form of previously authorized plans.
    var fixedRatio: String?
    var customDirectory: Bool?
    var customPinGroup: Bool?
    var pinPosition: Int?
    var includePointer: Bool?
    var includeShadow: Bool?
    var freeze: Bool?
    var silent: Bool?
    var shortcut = ""
    var excluded = ""

    var localInput: Bool { ["clipboard", "file", "text", "html"].contains(source) }
    // A grant cannot authorize reading the clipboard or reusing a changing screen area.
    // File and typed inputs always require fresh foreground selection and review.
    var permitsGrant: Bool {
        guard valid else { return false }
        if let workspace { return ["visibility", "undo", "unlock", "manager", "presets"].contains(workspace) }
        return source != "clipboard" && source != "last"
    }

    private struct Grant: Encodable {
        let preset: ScreenshotPreset
        let region: ScreenshotTriggerRegion?
        let save: ScreenshotPresetSaveGrant?
        let directory: ScreenshotAutomationTarget?
        let receiver: ScreenshotAutomationTarget?
        let displays: [ScreenshotTriggerRegion]?
        let pinGroup: Int?
    }

    func grantData(region: ScreenshotTriggerRegion?, save: ScreenshotPresetSaveGrant?,
                   directory: ScreenshotAutomationTarget?, receiver: ScreenshotAutomationTarget?,
                   displays: [ScreenshotTriggerRegion]? = nil, pinGroup: Int? = nil) -> Data? {
        guard source != "each" || (displays?.isEmpty == false && displays?.allSatisfy(\.valid) == true),
              permitsGrant, !needsPinGroup || pinGroup != nil, !destinations.contains("save") || save != nil,
              !needsDirectory || (directory != nil && directory?.path == save?.folder && directory?.bundleID == nil),
              !destinations.contains("open") || receiver?.bundleID != nil else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        // Preserve existing grants by appending sorted keys separately from the encoded set.
        var copy = self
        copy.destinations = []
        let grant = Grant(preset: copy, region: region, save: save,
                          directory: needsDirectory ? directory : nil,
                          receiver: destinations.contains("open") ? receiver : nil,
                          displays: source == "each" ? displays : nil, pinGroup: needsPinGroup ? pinGroup : nil)
        guard var bytes = try? encoder.encode(grant) else { return nil }
        bytes.append(Data(destinations.sorted().joined(separator: ",").utf8))
        return bytes
    }

    func requiresEditor(overrideEdit: Bool) -> Bool {
        overrideEdit || destinations.contains("edit")
    }

    var finalOutputs: Set<String> { destinations.subtracting(["edit"]) }

    var allowsBatch: Bool { destinations.isDisjoint(with: ["copy", "ocr"]) }

    var allowsMultipleFiles: Bool { source == "file" && allowsBatch }

    var aspect: CGFloat? {
        guard let parts = fixedRatio?.split(separator: ":", omittingEmptySubsequences: false),
              parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]),
              w > 0, h > 0, (w / h).isFinite, w / h > 0 else { return nil }
        return CGFloat(w / h)
    }

    var needsPinGroup: Bool { customPinGroup == true && destinations.contains("pin") }

    var needsDirectory: Bool { customDirectory == true && destinations.contains("save") }

    func unavailableOutputs(directory: URL?, receiver: URL?) -> Set<String> {
        var missing = Set<String>()
        if needsDirectory && directory == nil { missing.insert("save") }
        if destinations.contains("open") && receiver == nil { missing.insert("open") }
        return missing
    }

    var valid: Bool {
        enabled && (pinPosition.map { (0...8).contains($0) } ?? true) && (source != "fixed" || fixedRatio == nil || aspect != nil)
            && (source != "each" || allowsBatch) && Self.sources.contains(source) && (0...60).contains(delay)
            && !finalOutputs.isEmpty && destinations.isSubset(of: Self.outputs)
            && !destinations.isSuperset(of: ["copy", "ocr"])
    }

    static func excluded(_ list: String, app: String?) -> Bool {
        let ids = list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let app else { return !ids.isEmpty }
        return ids.contains(app)
    }
}

struct ScreenshotPresetConfiguration: Codable, Equatable {
    var presets: [ScreenshotPreset] = []
    var shortcuts = true
    var corners = false
    var drag = false
    var dragPreset: UUID?
    var dragFlags = 3
    var dragExcluded = ""
    var cornerExcluded = ""
    var dwell = 0.5
    var cornerFlags = 0

    func shortcutEnabled(_ plan: ScreenshotPreset, app: String?) -> Bool {
        shortcuts && plan.valid && !plan.shortcut.isEmpty && !ScreenshotPreset.excluded(plan.excluded, app: app)
    }

    func preset(_ id: UUID?) -> ScreenshotPreset? {
        presets.first { $0.id == id && $0.valid }
    }
}

/// One entry per physical visit, even when the action opens and closes a window.
struct ScreenshotTriggerVisit {
    private var key: String?
    private var since = 0.0
    private var fired = false

    mutating func enter(_ target: String?, at time: Double, dwell: Double, allowed: Bool) -> Bool {
        if key != target {
            key = target
            since = time
            fired = false
        }
        guard target != nil, !fired else { return false }
        guard allowed else { since = time; return false }
        guard time - since >= dwell else { return false }
        fired = true
        return true
    }
}

enum ScreenshotAutomationCommand: Equatable {
    case list, run(UUID, Double), status(UUID), cancel(UUID)

    init?(_ text: String) {
        let words = text.split(separator: " ").map(String.init)
        if words == ["list"] { self = .list; return }
        guard (2...3).contains(words.count), let id = UUID(uuidString: words[1]) else { return nil }
        switch words[0] {
        case "run":
            guard let timeout = Double(words.count == 3 ? words[2] : "120"),
                  (1...3600).contains(timeout) else { return nil }
            self = .run(id, timeout)
        case "status" where words.count == 2: self = .status(id)
        case "cancel" where words.count == 2: self = .cancel(id)
        default: return nil
        }
    }
}

enum ScreenshotOutputResult: String {
    case success, failed, cancelled, denied

    init(_ success: Bool) {
        self = success ? .success : .failed
    }
}

struct ScreenshotPresetTask: Encodable {
    let id: UUID
    let preset: UUID
    var state = "running"
    var results: [String: String]

    init(_ plan: ScreenshotPreset, id: UUID = UUID()) {
        self.id = id
        preset = plan.id
        results = Dictionary(uniqueKeysWithValues: plan.destinations.map { ($0, "pending") })
    }

    mutating func beginBatch(count: Int) {
        guard count > 1 else { return }
        let keys = Array(results.keys)
        results.removeAll()
        for index in 1...count {
            for key in keys { results["\(index):" + key] = "pending" }
        }
    }

    mutating func record(_ key: String, success: Bool) {
        record(key, result: ScreenshotOutputResult(success))
    }

    mutating func record(_ key: String, result: ScreenshotOutputResult) {
        guard state == "running", results[key] == "pending" else { return }
        results[key] = result.rawValue
    }

    var outcome: String {
        let values = Set(results.values)
        if values.contains("failed") || values.contains("pending") { return "failed" }
        if values.contains("denied") { return "denied" }
        if values.contains("cancelled") { return "cancelled" }
        return "success"
    }

    func indicator(for key: String) -> String {
        switch results[key] {
        case "success": return " ✓"
        case "cancelled": return " ⊘"
        case "denied": return " 🔒"
        case "timeout": return " ⏱"
        case "pending": return " …"
        default: return " ✗"
        }
    }

    func pendingOutputs(_ plan: ScreenshotPreset, prefix: String) -> Set<String> {
        plan.finalOutputs.filter { results[prefix + $0] == "pending" }
    }

    var failedDestinations: Set<String> {
        Set(results.compactMap { $0.value == "failed" ? $0.key : nil })
    }

    mutating func finish(_ reason: String) {
        guard state == "running" else { return }
        state = reason
        results = results.mapValues { $0 == "pending" ? reason : $0 }
    }
}

/// Coordinates are Cocoa points. A fixed binding belongs only to its original display layout.
struct ScreenshotTriggerRegion: Codable, Equatable {
    let display: String
    let frame: CGRect
    var rect: CGRect
    var scale: CGFloat?

    mutating func linkDimensions(_ aspect: CGFloat?, widthChanged: Bool) {
        guard let aspect, aspect > 0, aspect.isFinite else { return }
        let factor = scale ?? 1
        let value = widthChanged ? rect.size.width / aspect : rect.size.height * aspect
        let linked = (value * factor).rounded() / factor
        guard linked.isFinite else { return }
        if widthChanged { rect.size.height = linked } else { rect.size.width = linked }
    }

    func fits(_ aspect: CGFloat?) -> Bool {
        guard let aspect else { return true }
        return abs(rect.width - rect.height * aspect) * (scale ?? 1) <= max(1, aspect) / 2
    }

    func matches(display id: String, frame current: CGRect, scale currentScale: CGFloat? = nil) -> Bool {
        !display.isEmpty && id == display && current == frame && (scale == nil || currentScale == scale)
    }

    var valid: Bool {
        !display.isEmpty && rect.size.width >= 1 && rect.size.height >= 1
            && [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height].allSatisfy { $0.isFinite }
            && frame.contains(rect)
    }
}

/// The save destination the user explicitly authorized. The dated part of the
/// subfolder is resolved again for every save, so it must not take part in
/// authorization: a calendar change would otherwise expire a grant the user
/// never revoked. The binding still validates the expanded path when the grant
/// is issued and again when a file is written.
struct ScreenshotPresetSaveGrant: Encodable, Equatable {
    let folder: String
    let subfolder: String
    let resolvedBase: String

    init(_ binding: ScreenshotPresetSaveBinding) {
        folder = binding.folder
        subfolder = binding.subfolder
        resolvedBase = binding.resolvedBase
    }
}

/// Only stored in local grants. Resolve existing ancestors even when a dated
/// output directory has not yet been created.
struct ScreenshotPresetSaveBinding: Encodable, Equatable {
    let folder: String
    let subfolder: String
    let resolvedBase: String
    let resolvedDestination: String

    init?(folder: String, subfolder: String, expanded: String) {
        let fm = FileManager.default
        let base = folder.isEmpty
            ? fm.urls(for: .desktopDirectory, in: .userDomainMask).first ?? fm.homeDirectoryForCurrentUser
            : URL(fileURLWithPath: (folder as NSString).expandingTildeInPath)
        var directory: ObjCBool = false
        guard fm.fileExists(atPath: base.path, isDirectory: &directory), directory.boolValue else { return nil }
        self.folder = folder
        self.subfolder = subfolder
        resolvedBase = base.resolvingSymlinksInPath().path
        var destination = URL(fileURLWithPath: resolvedBase)
        for part in expanded.split(separator: "/") {
            destination.appendPathComponent(String(part))
            if fm.fileExists(atPath: destination.path, isDirectory: &directory) {
                guard directory.boolValue else { return nil }
                destination = destination.resolvingSymlinksInPath()
            } else if (try? fm.destinationOfSymbolicLink(atPath: destination.path)) != nil {
                return nil
            }
        }
        guard destination.path == resolvedBase || destination.path.hasPrefix(resolvedBase == "/" ? "/" : resolvedBase + "/")
        else { return nil }
        resolvedDestination = destination.path
    }
}

/// Machine-local only. A replacement item at the same path needs a fresh selection.
struct ScreenshotAutomationTarget: Codable, Equatable {
    let path: String
    let volume: UInt64
    let inode: UInt64
    let bundleID: String?

    init?(_ selection: URL, application: Bool) {
        guard selection.isFileURL, selection.host?.isEmpty != false else { return nil }
        let url = selection.resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .isDirectoryKey, .isApplicationKey]),
              values.volumeIsLocal == true, values.isDirectory == true, values.isApplication == application,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let device = attributes[.systemNumber] as? NSNumber,
              let file = attributes[.systemFileNumber] as? NSNumber else { return nil }
        if application {
            guard url.pathExtension.lowercased() == "app", let bundle = Bundle(url: url),
                  let id = bundle.bundleIdentifier, !id.isEmpty, let executable = bundle.executableURL,
                  FileManager.default.isExecutableFile(atPath: executable.path),
                  executable.resolvingSymlinksInPath().path.hasPrefix(url.path + "/") else { return nil }
            bundleID = id
        } else {
            bundleID = nil
        }
        path = url.path
        volume = device.uint64Value
        inode = file.uint64Value
    }

    func resolve(application: Bool) -> URL? {
        let url = URL(fileURLWithPath: path)
        return Self(url, application: application) == self ? url : nil
    }
}
