// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

struct ScreenshotPreset: Codable, Identifiable, Equatable {
    static let sources = ["region", "window", "screen", "scrolling", "last", "fixed", "all", "clipboard", "file", "text", "html"]
    static let outputs = ["copy", "pin", "save", "history", "shelf", "print", "saveAs", "ocr", "edit"]
    var id = UUID()
    var name: String
    var workspace: String?
    var enabled = true
    var source = "region"
    var delay = 0.0
    var confirm = false
    var destinations: Set<String> = ["copy"]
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

    func requiresEditor(overrideEdit: Bool) -> Bool {
        overrideEdit || destinations.contains("edit")
    }

    var finalOutputs: Set<String> { destinations.subtracting(["edit"]) }

    var allowsMultipleFiles: Bool {
        source == "file" && destinations.isDisjoint(with: ["copy", "ocr"])
    }

    var valid: Bool {
        enabled && Self.sources.contains(source) && (0...60).contains(delay)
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

struct ScreenshotPresetTask: Encodable {
    let id = UUID()
    let preset: UUID
    var state = "running"
    var results: [String: String]

    init(_ plan: ScreenshotPreset) {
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
        guard state == "running", results[key] == "pending" else { return }
        results[key] = success ? "success" : "failed"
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
struct ScreenshotTriggerRegion: Codable {
    let display: String
    let frame: CGRect
    var rect: CGRect

    func matches(display id: String, frame current: CGRect) -> Bool {
        !display.isEmpty && id == display && current == frame
    }

    var valid: Bool {
        !display.isEmpty && rect.size.width >= 1 && rect.size.height >= 1
            && [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height].allSatisfy { $0.isFinite }
            && frame.contains(rect)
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
        resolvedDestination = destination.path
    }
}
