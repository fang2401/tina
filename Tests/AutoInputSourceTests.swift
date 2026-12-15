// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Pins the rules engine, the stored formats and the rules file. Everything
/// here is pure, so no window, input source or app activation is needed.
enum AutoInputSourceTests {
    static func run(_ suite: TestSuite) {
        // MARK: Stored format

        let rule = AutoInputSourceRule(
            bundleID: "com.example.Editor",
            appName: "Editor",
            timings: AutoInputSourceTimings(firstActivation: .fixed("com.apple.keylayout.US"),
                                            reactivation: .rememberLast))
        let configuration = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .noSwitch,
                                           reactivation: .fixed("com.apple.inputmethod.SCIM")),
            excludedBundleIDs: ["com.example.Terminal"],
            rules: [rule])
        let stored = AutoInputSourceSupport.encodeConfiguration(configuration)
        suite.expect(AutoInputSourceSupport.decodeConfiguration(stored) == configuration,
                     "configuration round-trips through the stored JSON")
        suite.expect(AutoInputSourceSupport.decodeConfiguration(nil) == .empty
                && AutoInputSourceSupport.decodeConfiguration("") == .empty
                && AutoInputSourceSupport.decodeConfiguration("not json") == .empty,
                     "missing or corrupt stored data reads as the empty configuration")

        let exported = AutoInputSourceSupport.exportData(configuration)
        suite.expect((try? JSONSerialization.jsonObject(with: exported)) != nil,
                     "the exported rules file is JSON")
        let imported = AutoInputSourceSupport.importConfiguration(from: exported)
        suite.expect((try? imported.get()) == configuration,
                     "the exported rules file imports as the same configuration")

        // MARK: Sanitizing

        let messy = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .followGlobal,
                                           reactivation: .noSwitch),
            excludedBundleIDs: [" com.example.One ", "com.example.One", "", "not a bundle id"],
            rules: [
                AutoInputSourceRule(bundleID: "com.example.One", appName: "  One  "),
                AutoInputSourceRule(bundleID: "com.example.One", appName: "Duplicate"),
                AutoInputSourceRule(bundleID: "bad id", appName: "Bad"),
                AutoInputSourceRule(bundleID: "com.example.Two", appName: ""),
            ])
        let clean = AutoInputSourceSupport.sanitized(messy)
        suite.expect(clean.global.firstActivation == .noSwitch,
                     "a global default cannot follow itself")
        suite.expect(clean.excludedBundleIDs == ["com.example.One"],
                     "exclusions are trimmed, validated and deduplicated")
        suite.expect(clean.rules.map(\.bundleID) == ["com.example.One", "com.example.Two"],
                     "rules keep the first entry per app and drop invalid ids")
        suite.expect(clean.rules.first?.appName == "One",
                     "a rule's app name is trimmed")
        suite.expect(clean.rules.last?.appName == "com.example.Two",
                     "an empty app name falls back to the bundle id")

        var manyRules: [AutoInputSourceRule] = []
        for index in 0..<(AutoInputSourceConfiguration.maxRules + 20) {
            manyRules.append(AutoInputSourceRule(bundleID: "com.example.App\(index)",
                                                 appName: "App \(index)"))
        }
        let capped = AutoInputSourceSupport.sanitized(
            AutoInputSourceConfiguration(rules: manyRules))
        suite.expect(capped.rules.count == AutoInputSourceConfiguration.maxRules,
                     "the rule list is capped at its limit")

        // MARK: Decisions

        let enabled: Set<String> = ["com.apple.keylayout.US", "com.apple.inputmethod.SCIM"]
        func decide(_ bundleID: String, first: Bool,
                    _ configuration: AutoInputSourceConfiguration,
                    last: [String: String] = [:],
                    current: String? = "com.apple.inputmethod.SCIM",
                    enabled: Set<String> = enabled) -> AutoInputSourceSupport.Decision {
            AutoInputSourceSupport.decision(bundleID: bundleID, firstActivation: first,
                                            configuration: configuration, lastSources: last,
                                            enabledSourceIDs: enabled,
                                            currentSourceID: current)
        }

        let follows = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .fixed("com.apple.keylayout.US"),
                                           reactivation: .fixed("com.apple.inputmethod.SCIM")),
            rules: [AutoInputSourceRule(
                bundleID: "com.example.Editor", appName: "Editor",
                timings: AutoInputSourceTimings(firstActivation: .followGlobal,
                                                reactivation: .followGlobal))])
        suite.expect(decide("com.example.Editor", first: true, follows) == .select("com.apple.keylayout.US"),
                     "a rule that follows the global default uses the launch behavior")
        suite.expect(decide("com.example.Editor", first: false, follows) == .stay,
                     "the same rule on reactivation uses the activation behavior, which is already active")
        suite.expect(decide("com.example.Other", first: true, follows) == .select("com.apple.keylayout.US"),
                     "an app with no rule uses the global launch behavior")

        let overridden = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .noSwitch,
                                           reactivation: .noSwitch),
            rules: [AutoInputSourceRule(
                bundleID: "com.example.Editor", appName: "Editor",
                timings: AutoInputSourceTimings(firstActivation: .fixed("com.apple.keylayout.US"),
                                                reactivation: .fixed("com.apple.keylayout.US")))])
        suite.expect(decide("com.example.Editor", first: true, overridden) == .select("com.apple.keylayout.US"),
                     "a rule overrides the global default")
        suite.expect(decide("com.example.Other", first: true, overridden) == .stay,
                     "an app without a rule keeps the global no-switch answer")

        let excluded = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .fixed("com.apple.keylayout.US"),
                                           reactivation: .fixed("com.apple.keylayout.US")),
            excludedBundleIDs: ["com.example.Terminal"],
            rules: [AutoInputSourceRule(
                bundleID: "com.example.Terminal", appName: "Terminal",
                timings: AutoInputSourceTimings(firstActivation: .fixed("com.apple.keylayout.US"),
                                                reactivation: .fixed("com.apple.keylayout.US")))])
        suite.expect(decide("com.example.Terminal", first: true, excluded) == .stay,
                     "an exclusion wins over a rule and the global default")

        let fixedMissing = AutoInputSourceConfiguration(
            global: AutoInputSourceTimings(firstActivation: .fixed("com.example.disabled"),
                                           reactivation: .fixed("com.example.disabled")))
        suite.expect(decide("com.example.Editor", first: true, fixedMissing) == .stay,
                     "a fixed source that is no longer enabled is not selected")
        suite.expect(decide("com.example.Editor", first: true,
                            AutoInputSourceConfiguration(
                                global: AutoInputSourceTimings(
                                    firstActivation: .fixed("com.apple.inputmethod.SCIM"),
                                    reactivation: .fixed("com.apple.inputmethod.SCIM")))) == .stay,
                     "the source already active is never selected again")

        let remembered = AutoInputSourceConfiguration(rules: [
            AutoInputSourceRule(bundleID: "com.example.Editor", appName: "Editor",
                                timings: AutoInputSourceTimings(firstActivation: .rememberLast,
                                                                reactivation: .rememberLast))])
        suite.expect(decide("com.example.Editor", first: false, remembered,
                            last: ["com.example.Editor": "com.apple.keylayout.US"])
                     == .select("com.apple.keylayout.US"),
                     "remember last uses the source the app last typed with")
        suite.expect(decide("com.example.Editor", first: false, remembered) == .stay,
                     "an app with no remembered source stays put")
        suite.expect(decide("com.example.Editor", first: false, remembered,
                            last: ["com.example.Editor": "com.example.disabled"]) == .stay,
                     "a remembered source that is no longer enabled is ignored")

        suite.expect(decide("", first: true, fixedMissing) == .stay,
                     "an empty bundle id never switches")
        suite.expect(decide("com.example.Other", first: true,
                            AutoInputSourceConfiguration(
                                global: AutoInputSourceTimings(firstActivation: .noSwitch,
                                                               reactivation: .noSwitch))) == .stay,
                     "the no-switch behavior answers with no change")

        // MARK: Last sources

        let lastRaw = AutoInputSourceSupport.encodeLastSources(
            ["com.example.Editor": "com.apple.keylayout.US",
             "com.example.Terminal": "com.apple.inputmethod.SCIM"])
        suite.expect(AutoInputSourceSupport.decodeLastSources(lastRaw).count == 2,
                     "last sources round-trip through the stored JSON")
        suite.expect(AutoInputSourceSupport.decodeLastSources("not json").isEmpty,
                     "corrupt last sources read as empty")
        let pruned = AutoInputSourceSupport.pruned(
            ["com.example.Editor": "com.apple.keylayout.US",
             "com.example.Terminal": "com.example.disabled",
             "bad id": "com.apple.keylayout.US"],
            enabledSourceIDs: enabled)
        suite.expect(pruned == ["com.example.Editor": "com.apple.keylayout.US"],
                     "pruning drops disabled sources and malformed app ids")

        // MARK: Rules file failures

        let wrongFormat = Data(#"{"format":"other","version":1,"rules":[]}"#.utf8)
        suite.expect(AutoInputSourceSupport.importConfiguration(from: wrongFormat)
            == .failure(.unsupportedFormat),
                     "a file for another feature is refused")
        let newer = Data(#"{"format":"tina.auto-input-source","version":99,"rules":[]}"#.utf8)
        suite.expect(AutoInputSourceSupport.importConfiguration(from: newer)
            == .failure(.newerVersion),
                     "a file from a newer version is refused rather than half-read")
        suite.expect(AutoInputSourceSupport.importConfiguration(from: Data("not json".utf8))
            == .failure(.unreadable),
                     "an unreadable file is refused")
        let handWritten = Data("""
            {"global":{"firstActivation":{"kind":"fixed","sourceID":"com.apple.keylayout.US"},
                       "reactivation":{"kind":"noSwitch"}},
             "rules":[{"bundleID":"com.example.Editor","appName":"Editor",
                       "timings":{"firstActivation":{"kind":"rememberLast"},
                                  "reactivation":{"kind":"noSwitch"}}}]}
            """.utf8)
        guard case .success(let importedHandWritten) = AutoInputSourceSupport
            .importConfiguration(from: handWritten) else {
            suite.expect(false, "a hand-written dotfile without the envelope still imports")
            return
        }
        suite.expect(importedHandWritten.rules.count == 1
                && importedHandWritten.global.firstActivation == .fixed("com.apple.keylayout.US"),
                     "a hand-written dotfile imports with its rules intact")

        // MARK: Catalog, defaults and backup

        suite.expect(AppFeature.autoInputSource.group == .mouseKeyboard,
                     "automatic input source lives under Mouse and keyboard")
        suite.expect(AppFeature.autoInputSource.installedByDefault == false,
                     "the feature is opt-in")
        suite.expect(AppFeature.autoInputSource.enabledKeys == [DefaultsKey.autoInputSourceEnabled],
                     "the feature's own switch is its enable key")
        suite.expect(AppFeature.autoInputSource.permissions.isEmpty,
                     "switching input sources asks for no system permission")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.autoInputSourceData] as? String == "",
                     "an empty rule set is the registered default")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.autoInputSourceEnabled] as? Bool == false,
                     "automatic switching starts switched off")
        suite.expect(!SettingsBackupSupport.exportKeys().isDisjoint(with: [
            DefaultsKey.autoInputSourceData, DefaultsKey.autoInputSourceEnabled,
            DefaultsKey.panelUtilityAutoInputSource]),
                     "rules and the panel row travel in settings backups")
        suite.expect(SettingsBackupSupport.exportKeys()
            .isDisjoint(with: [DefaultsKey.autoInputSourceLastSources]),
                     "last-used sources never leave this Mac in a settings backup")

        // MARK: Indicator defaults, backup, gating and placement

        let indicatorBackupKeys: Set<String> = [
            DefaultsKey.autoInputSourceIndicatorEnabled,
            DefaultsKey.autoInputSourceIndicatorOnlyOnChange,
            DefaultsKey.autoInputSourceIndicatorPreferCaret,
            DefaultsKey.autoInputSourceIndicatorCaretOnly,
            DefaultsKey.autoInputSourceIndicatorDuration,
            DefaultsKey.autoInputSourceIndicatorCaretPlacement,
            DefaultsKey.autoInputSourceIndicatorWindowPosition,
            DefaultsKey.autoInputSourceIndicatorStyle,
            DefaultsKey.autoInputSourceIndicatorSize,
        ]
        suite.expect(indicatorBackupKeys.isSubset(of: SettingsBackupSupport.exportKeys()),
                     "all input source indicator preferences travel in settings backups")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.autoInputSourceIndicatorEnabled] as? Bool == false,
                     "the switch indicator starts off")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.autoInputSourceIndicatorDuration] as? Int == 1,
                     "the switch indicator defaults to 1 second")

        suite.expect(AutoInputSourceIndicatorDuration.sanitized(99) == .one
                && AutoInputSourceIndicatorDuration.sanitized(5) == .five,
                     "indicator duration sanitizes unknown values back to 1s")
        suite.expect(AutoInputSourceCaretPlacement.sanitized("bogus") == .above
                && AutoInputSourceWindowPosition.sanitized("bogus") == .screen
                && AutoInputSourceIndicatorStyle.sanitized("bogus") == .iconAndText
                && AutoInputSourceIndicatorSize.sanitized("bogus") == .normal,
                     "indicator enum preferences sanitize corrupt values to defaults")

        var ind = AutoInputSourceIndicatorSettings(enabled: false)
        suite.expect(!AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .sourceChanged, hasCaret: true),
                     "disabled indicator never shows")

        ind.enabled = true
        ind.onlyOnChange = true
        suite.expect(!AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .appActivated(sourceChanged: false), hasCaret: true),
                     "only-on-change suppresses app activation when the source did not change")
        suite.expect(AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .appActivated(sourceChanged: true), hasCaret: true),
                     "only-on-change shows when activation switched the source")
        suite.expect(AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .sourceChanged, hasCaret: false),
                     "manual source change shows when caret-only is off")

        ind.onlyOnChange = false
        suite.expect(AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .appActivated(sourceChanged: false), hasCaret: false),
                     "turning only-on-change off shows indicator on every app activation")

        ind.caretOnly = true
        suite.expect(!AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .sourceChanged, hasCaret: false),
                     "caret-only suppresses indicator when no text caret is present")
        suite.expect(AutoInputSourceSupport.shouldShowIndicator(
            settings: ind, trigger: .sourceChanged, hasCaret: true),
                     "caret-only shows indicator when a text caret is present")

        let axConverted = AutoInputSourceSupport.appKitRect(
            fromAXRect: CGRect(x: 200, y: 100, width: 2, height: 20),
            primaryScreenHeight: 900)
        suite.expect(axConverted == CGRect(x: 200, y: 780, width: 2, height: 20),
                     "AX top-left coordinates convert cleanly into AppKit bottom-left coordinates")

        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let panelSize = CGSize(width: 120, height: 32)
        let caret = CGRect(x: 400, y: 500, width: 2, height: 18)

        var placementSettings = AutoInputSourceIndicatorSettings(
            enabled: true, preferCaret: true, caretOnly: false, caretPlacement: .above)
        let above = AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: caret, mouseLocation: .zero, visibleFrame: screen)
        suite.expect(above != nil && above!.minY > caret.maxY,
                     "above caret placement positions the indicator above the caret")

        placementSettings.caretPlacement = .below
        let below = AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: caret, mouseLocation: .zero, visibleFrame: screen)
        suite.expect(below != nil && below!.maxY < caret.minY,
                     "below caret placement positions the indicator below the caret")

        placementSettings.caretPlacement = .right
        let right = AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: caret, mouseLocation: .zero, visibleFrame: screen)
        suite.expect(right != nil && right!.minX > caret.maxX,
                     "right caret placement positions the indicator to the right of the caret")

        placementSettings.caretOnly = true
        suite.expect(AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: nil, mouseLocation: CGPoint(x: 300, y: 300), visibleFrame: screen) == nil,
                     "caret-only returns no frame when caret is unavailable")

        placementSettings.caretOnly = false
        placementSettings.preferCaret = false
        placementSettings.windowPosition = .screen
        let screenFrame = AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: caret, mouseLocation: CGPoint(x: 100, y: 100), visibleFrame: screen)
        suite.expect(screenFrame != nil && abs(screenFrame!.midX - screen.midX) <= 1,
                     "screen window position centers horizontally on the screen")

        placementSettings.windowPosition = .mouse
        let mouseFrame = AutoInputSourceSupport.indicatorFrame(
            panelSize: panelSize, settings: placementSettings,
            caretRect: caret, mouseLocation: CGPoint(x: 1430, y: 890), visibleFrame: screen)
        suite.expect(mouseFrame != nil && screen.contains(mouseFrame!),
                     "mouse window position clamps inside the visible screen frame")

        // MARK: Secure input suppression

        suite.expect(
            !AutoInputSourceSupport.shouldSuppressSwitch(
                bundleID: "com.apple.Notes", secureInputEnabled: true),
            "background secure input does not block switching for regular apps")
        suite.expect(
            !AutoInputSourceSupport.shouldSuppressSwitch(
                bundleID: "com.cmuxterm.app", secureInputEnabled: true),
            "terminal apps with secure keyboard entry are not globally blocked from switching")
        for promptBundleID in AutoInputSourceSupport.systemPasswordPromptBundleIDs {
            suite.expect(
                AutoInputSourceSupport.shouldSuppressSwitch(
                    bundleID: promptBundleID, secureInputEnabled: true),
                "system password prompt \(promptBundleID) suppresses switching while secure input is active")
            suite.expect(
                !AutoInputSourceSupport.shouldSuppressSwitch(
                    bundleID: promptBundleID, secureInputEnabled: false),
                "system password prompt \(promptBundleID) does not suppress when secure input is off")
        }

        // MARK: Copy

        var fields = 0
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.autoInputSource(language)
            let values = Mirror(reflecting: strings).children.compactMap { $0.value as? String }
            fields = values.count
            suite.expect(values.allSatisfy { !$0.isEmpty },
                         "every automatic input source string is filled in \(language.rawValue)")
            suite.expect(values.allSatisfy { !$0.contains("\u{2014}") },
                         "no em-dash in visible automatic input source copy (\(language.rawValue))")
            suite.expect(String(format: strings.indicatorDurationFormat, 3).contains("3"),
                         "indicator duration formats cleanly in \(language.rawValue)")
        }
        suite.expect(fields >= 60, "the strings set is complete, got \(fields) fields")
        suite.expect(FeatureStrings.autoInputSource(.zhHans).title == "自动切换输入法",
                     "the Simplified Chinese menu title is concise")
        suite.expect(String(format: FeatureStrings.autoInputSource(.enUS).importSuccessFormat, 3)
            .contains("3"),
                     "the import result names the number of rules")
    }
}
