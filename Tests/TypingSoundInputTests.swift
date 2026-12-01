// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import CoreGraphics
import Foundation
import IOKit.hidsystem

enum TypingSoundInputTests {
    static func run(_ suite: TestSuite) {
        var input = TypingSoundInput()
        func key(_ type: CGEventType, _ code: Int = kVK_ANSI_A, repeat repeated: Bool = false)
        -> TypingSoundInput.Sample? {
            input.sample(type: type, keyCode: code, repeated: repeated, modifiers: false, mouse: false)
        }
        suite.expect(key(.keyUp) == nil, "typing sounds ignore a release without a press")
        suite.expect(key(.keyDown, repeat: true) == nil, "typing sounds ignore auto-repeat")
        suite.expect(key(.keyDown)?.key == "a", "typing sounds use ANSI physical positions for pack overrides")
        suite.expect(key(.keyDown) == nil, "typing sounds do not replay a held key")
        suite.expect(key(.keyUp)?.released == true && key(.keyUp) == nil, "a held key has one release")
        suite.expect(key(.keyDown, kVK_Space)?.category == "large", "spacer has a distinct sound category")
        suite.expect(key(.keyDown, kVK_LeftArrow)?.key == "arrLeft", "imported packs match public navigation key names")
        suite.expect(key(.keyDown, kVK_Delete)?.key == "del" && key(.keyDown, kVK_ANSI_KeypadEnter)?.key == "enter",
                     "backspace and keypad enter use their public sample names")
        suite.expect(key(.keyDown, kVK_F1)?.key == "f1" && key(.keyDown, kVK_ANSI_Keypad1)?.key == "1",
                     "function and keypad overrides work without reading text")
        input.reset()
        suite.expect(key(.keyUp, kVK_Space) == nil, "a focus or policy reset drops old release sounds")
        suite.expect(key(.keyDown, -1) == nil && key(.keyDown, 128) == nil, "held key tracking is bounded")

        let left = CGEventFlags(rawValue: UInt64(NX_DEVICELSHIFTKEYMASK))
        let right = CGEventFlags(rawValue: UInt64(NX_DEVICERSHIFTKEYMASK))
        func modifier(_ code: Int, _ flags: CGEventFlags, enabled: Bool = true) -> TypingSoundInput.Sample? {
            input.sample(type: .flagsChanged, keyCode: code, flags: flags, modifiers: enabled, mouse: false)
        }
        suite.expect(modifier(kVK_Shift, left, enabled: false) == nil, "modifier sounds default off")
        suite.expect(modifier(kVK_Shift, left)?.category == "modifier", "enabled modifier sounds use their category")
        suite.expect(modifier(kVK_RightShift, [left, right])?.key == "shiftRight", "each side has a separate press")
        suite.expect(modifier(kVK_Shift, right)?.released == true, "left release does not wait for the right shift")
        suite.expect(modifier(kVK_RightShift, [])?.released == true, "right modifier release is accepted independently")
        suite.expect(modifier(kVK_CapsLock, .maskAlphaShift)?.key == "capsLock"
                     && modifier(kVK_CapsLock, [])?.released == false, "caps lock toggles are single clicks")

        func click(_ type: CGEventType, enabled: Bool = true) -> TypingSoundInput.Sample? {
            input.sample(type: type, modifiers: false, mouse: enabled)
        }
        suite.expect(click(.leftMouseDown, enabled: false) == nil, "mouse clicks default off")
        suite.expect(click(.otherMouseDown) == nil && click(.mouseMoved) == nil, "other pointer activity is ignored")
        suite.expect(click(.leftMouseUp) == nil, "mouse up without a down is ignored")
        suite.expect(click(.leftMouseDown)?.key == "left", "enabled left click plays a separate sample")
        suite.expect(click(.rightMouseDown)?.key == "right", "enabled right click plays a separate sample")
        suite.expect(click(.leftMouseUp)?.mouse == true && click(.rightMouseUp)?.released == true, "either click can release")

        suite.expect(TypingSoundInput.volume(0.5, 0.6) == 0.3, "master and channel volumes multiply")
        suite.expect(TypingSoundInput.volume(2, 2) == 1 && TypingSoundInput.volume(1, -1) == 0, "volumes clamp")
        suite.expect(TypingSoundInput.volume(.infinity, 1) == 0
                     && TypingSoundInput.volume(1, .nan) == 0, "non-finite values are silent")

        if let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_A), keyDown: true) {
            let flags = event.flags
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            var sawSameInstance = false
            let returned = TypingSoundInput.observing(event) { sawSameInstance = $0 === event }
            suite.expect(sawSameInstance && returned.takeUnretainedValue() === event, "the production event boundary passes through the same instance")
            suite.expect(event.flags == flags && event.getIntegerValueField(.keyboardEventKeycode) == code,
                         "the observer boundary does not change keyboard metadata")
        } else {
            suite.expect(false, "synthetic input event is available without a live tap")
        }

        suite.expect(NotchPlaybackSource.aggregatePlayback([nil, true], complete: false) == true,
                     "known playing pauses typing even with an incomplete media scan")
        suite.expect(NotchPlaybackSource.aggregatePlayback([nil, false], complete: true) == nil
                     && NotchPlaybackSource.aggregatePlayback([false], complete: false) == nil,
                     "unanswered media sources never count as stopped")
        suite.expect(NotchPlaybackSource.aggregatePlayback([], complete: true) == false
                     && NotchPlaybackSource.aggregatePlayback([false, false], complete: true) == false,
                     "complete media scans establish when to resume")

        let exportable = SettingsBackupSupport.exportKeys()
        suite.expect(AppFeature.typingSounds.group == .sound && AppFeature.typingSounds.permissions == [.accessibility],
                     "typing sounds belong to Sound and require only existing Accessibility")
        suite.expect(!AppFeature.typingSounds.installedByDefault
                     && Defaults.registeredDefaults[DefaultsKey.typingSoundsEnabled] as? Bool == false,
                     "typing sounds are off until deliberately installed and enabled")
        suite.expect(exportable.contains(DefaultsKey.typingSoundsVolume)
                     && exportable.contains(DefaultsKey.typingSoundsExcludedApps)
                     && !exportable.contains(DefaultsKey.typingSoundsOutputUID)
                     && !exportable.contains(DefaultsKey.typingSoundsKeyboardPackID),
                     "portable preferences travel without local audio routes or pack data")
        let portable = SettingsBackupSupport.portableSettings([
            DefaultsKey.typingSoundsExcludedApps: ["com.example.Test", "/inert/device-local/path"],
        ])
        suite.expect(portable[DefaultsKey.typingSoundsExcludedApps] as? [String] == ["com.example.Test"],
                     "the typing exclusion backup strips executable paths")
        for language in AppLanguage.allCases {
            let words = Mirror(reflecting: TypingSoundStrings.localized(language)).children.compactMap {
                $0.value as? String
            }
            suite.expect(words.count == 26 && words.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                         "typing-sounds settings strings are complete in \(language)")
        }
        let shortcut = GlobalShortcutRole.typingSounds
        suite.expect(shortcut.requiredEnableKeys == [DefaultsKey.typingSoundsShortcutEnabled],
                     "keyboard shortcut can still resume while playback is muted")
    }
}
