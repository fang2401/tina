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

    static let empty = ScreenshotNaming()
    static let example = ScreenshotNaming(app: "Tina", title: "Demo")

    init(app: String? = nil, title: String? = nil) {
        self.app = app.map { Self.clean($0, limit: 72) }
        self.title = title.map { Self.clean($0, limit: 120) }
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
