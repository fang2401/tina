// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Ephemeral, per-capture values. Never put these in defaults or a session archive.
struct ScreenshotNaming: Equatable, Sendable {
    static let titleKey = "screenshotAllowWindowTitle"
    static let metadataKey = "screenshotCreatorMetadata"
    static let soundKey = "screenshotSuccessSound"
    static let silentKey = "screenshotSilentSuccess"

    private let app: String?
    private let title: String?
    private var windowPrefix: String?

    static let empty = ScreenshotNaming()
    static let example = ScreenshotNaming(app: "Tina", title: "Demo")

    init(app: String? = nil, title: String? = nil) {
        self.app = app.map { Self.clean($0, limit: 72) }
        self.title = title.map { Self.clean($0, limit: 120) }
    }

    /// Only a verified window gets an automatic prefix. Region captures can
    /// still have an app for explicit %app tokens.
    static func window(localizedName: String?, ownerName: String?, title: String? = nil) -> Self {
        for name in [localizedName, ownerName].compactMap({ $0 }) {
            let stripped = name.components(separatedBy: .controlCharacters.union(.newlines)).joined()
            let safe = clean(stripped, limit: 72)
            guard safe != "-" else { continue }
            var source = Self(app: safe, title: title)
            source.windowPrefix = String(safe.prefix(64))
            return source
        }
        return Self(title: title)
    }

    func prefixedFileName(_ name: String, pattern: String) -> String {
        guard let windowPrefix, !pattern.hasPrefix("%app") else { return name }
        // Reserve room for the largest collision suffix (" 9999") without
        // truncating the expanded template, sequence number or extension.
        let budget = 255 - name.utf8.count - 1 - 5
        var prefix = ""
        for character in windowPrefix {
            guard prefix.utf8.count + character.utf8.count <= budget else { break }
            prefix.append(character)
        }
        return prefix.isEmpty ? name : prefix + "-" + name
    }

    // Insert source text last and in one pass. A window can itself be named "%app".
    func expand(_ pattern: String, allowTitle: Bool) -> String {
        let parts = pattern.components(separatedBy: "%app")
        let expanded = parts.map {
            $0.replacingOccurrences(of: "%title", with: allowTitle ? title ?? "-" : "-")
        }.joined(separator: app ?? "-")
        return Self.clean(expanded, limit: 220)
    }

    private static func clean(_ value: String, limit: Int) -> String {
        let illegal = CharacterSet.controlCharacters.union(.newlines)
            .union(CharacterSet(charactersIn: "/:\\?*\"<>|"))
        let trimmed = value.components(separatedBy: illegal).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var result = ""
        for character in trimmed {
            guard result.utf8.count + character.utf8.count <= limit else { break }
            result.append(character)
        }
        return result.isEmpty ? "-" : result
    }

    enum Feedback: Equatable {
        case silent, hud, hudAndSound

        static func success(silent: Bool, sound: Bool) -> Self {
            if silent { return .silent }
            return sound ? .hudAndSound : .hud
        }
    }
}
