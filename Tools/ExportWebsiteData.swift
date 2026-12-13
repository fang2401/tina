// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Tina contributors

import Foundation

// Compiled as the sole entry point of a temporary, tagged source tree.
// Run each language in a fresh process so L10n's singleton sees an explicit
// argument domain without writing a user's language preference.
private typealias Labels = [String: String]

private func groupLabel(_ group: FeatureGroup, _ language: AppLanguage) -> String {
    let hub = FeatureStrings.hub(language)
    switch group {
    case .windowsDock: return hub.groupWindowsDock
    case .mouseKeyboard: return hub.groupMouseKeyboard
    case .clipboardFiles: return hub.groupClipboardFiles
    case .sound: return hub.groupSound
    case .energyDisplay: return hub.groupEnergyDisplay
    case .tools: return hub.groupTools
    case .dynamicIsland: return FeatureStrings.notch(language).title
    case .monitor: return hub.groupMonitor
    }
}

private func labels(_ language: AppLanguage) throws -> Labels {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    process.arguments = ["--labels", language.rawValue]
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CocoaError(.executableRuntimeMismatch) }
    return try JSONDecoder().decode(Labels.self, from: data)
}

private func exportTranslations() throws -> [String: Labels] {
    var translations: [String: Labels] = [:]
    for language in AppLanguage.allCases {
        let copy = try labels(language)
        for (key, value) in copy {
            precondition(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
            translations[key, default: [:]][language.rawValue] = value
        }
    }
    return translations
}

private func catalog(_ translations: [String: Labels]) -> [String: Any] {
    let groups = FeatureGroup.allCases
    let features = groups.flatMap { AppFeature.features(in: $0) }
    return [
        "groups": groups.map { ["id": $0.rawValue, "title": translations["group." + $0.rawValue]!] as [String: Any] },
        "features": features.map { feature -> [String: Any] in
            let id = feature.rawValue
            return ["id": id, "group": feature.group.rawValue,
                    "title": translations["title." + id]!,
                    "description": translations["description." + id]!,
                    "beta": feature.isBeta, "catalogPermissions": feature.permissions.map(\.rawValue)]
        },
        "presets": FeaturePreset.allCases.map { preset -> [String: Any] in
            ["id": preset.rawValue, "featureIds": features.filter(preset.features.contains).map(\.rawValue)]
        }
    ]
}

private func exportNotes(_ published: Set<String>) throws -> [[String: Any]] {
    let changelog = try String(contentsOfFile: "CHANGELOG.md", encoding: .utf8)
    let languages: [AppLanguage] = [.enUS, .zhHans, .zhTW, .zhHK]
    func translated(_ text: String, by lookup: (String, AppLanguage) -> String) -> Labels {
        Dictionary(uniqueKeysWithValues: languages.map { ($0.rawValue, lookup(text, $0)) })
    }
    return ReleaseNotes.allVersions(changelog: changelog).compactMap { version -> [String: Any]? in
        guard published.contains("v" + version) else { return nil }
        let notes = ReleaseNotes.notes(for: version, changelog: changelog)
        guard let date = notes.date else { return nil }
        let sections = notes.sections.map { section -> [String: Any] in
            let items = section.items.compactMap { item -> Labels? in
                switch item {
                case let .bullet(text), let .paragraph(text):
                    return translated(text, by: ReleaseNoteLocalization.text)
                case .image: return nil
                }
            }
            return ["title": translated(section.title, by: ReleaseNoteLocalization.sectionTitle), "items": items]
        }
        return ["version": version, "date": date, "sections": sections]
    }
}

private func runExport() throws {
    let args = CommandLine.arguments
    if args[1] == "--labels", let language = AppLanguage(rawValue: args[2]) {
        UserDefaults.standard.setVolatileDomain([
            DefaultsKey.language: language.rawValue,
            DefaultsKey.whatsAppDownloadsEnabled: false
        ], forName: UserDefaults.argumentDomain)
        precondition(L10n.shared.language == language)
        let hub = FeatureStrings.hub(language)
        let strings = Strings.localized(language)
        var copy: Labels = [:]
        for group in FeatureGroup.allCases {
            copy["group." + group.rawValue] = groupLabel(group, language)
        }
        for permission in AppPermission.allCases {
            copy["permissionTitle." + permission.rawValue] = permission.name(hub)
            copy["permissionDescription." + permission.rawValue] = permission.explainer(hub)
        }
        for feature in AppFeature.allCases {
            copy["title." + feature.rawValue] = feature.hubTitle(strings, hub: hub, language: language)
            copy["description." + feature.rawValue] = feature.hubDescription(hub)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(copy))
        return
    }

    let published = Set(try String(contentsOfFile: "published.txt", encoding: .utf8)
        .components(separatedBy: .newlines))
    let stamp: [String: Any] = ["schemaVersion": 1, "tag": args[1], "sourceCommit": args[2]]
    func write(_ name: String, _ payload: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: payload,
                                              options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes])
        try (data + Data([10])).write(to: URL(fileURLWithPath: name), options: .atomic)
    }
    let notes = try exportNotes(published)
    precondition(notes.first?["version"] as? String == String(args[1].dropFirst()), "No published notes for tag")
    let translations = try exportTranslations()
    let permissions = Dictionary(uniqueKeysWithValues: AppPermission.allCases.map { permission in
        let id = permission.rawValue
        return (id, ["title": translations["permissionTitle." + id]!,
                     "description": translations["permissionDescription." + id]!])
    })
    try write("catalog.json", stamp.merging(catalog(translations)) { current, _ in current })
    try write("notes.json", stamp.merging(["versions": notes]) { current, _ in current })
    try write("permissions.json", permissions)
}

try runExport()
