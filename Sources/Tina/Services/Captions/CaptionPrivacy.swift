// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Carbon
import SwiftUI

var captionControls: CaptionControlStrings {
    FeatureStrings.captionControls(L10n.shared.language)
}

final class CaptionPrivacy: ObservableObject {
    static let shared = CaptionPrivacy()
    static let shortcutKey = "captionsShieldShortcut"
    static let fallback = GlobalShortcut(keyCode: Int64(kVK_ANSI_H), modifiers: [.control, .option, .shift])
    @Published private(set) var hidden = false
    @Published private(set) var failed = false
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var title: String {
        hidden ? captionControls.showCaptions : captionControls.hideForSharing
    }

    func toggle() {
        hidden.toggle()
    }

    func sync(enabled: Bool) {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        failed = false
        guard enabled, UserDefaults.standard.bool(forKey: "captionsShieldEnabled") else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard id.signature == 0x5443_5052, id.id == 1 else { return OSStatus(eventNotHandledErr) }
                DispatchQueue.main.async { CaptionPrivacy.shared.toggle() }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        let shortcut = GlobalShortcut.saved(for: Self.shortcutKey, fallback: Self.fallback)
        let status = RegisterEventHotKey(shortcut.carbonKeyCode, shortcut.carbonModifiers,
            EventHotKeyID(signature: 0x5443_5052, id: 1), GetEventDispatcherTarget(), 0, &hotKey)
        failed = status != noErr || handler == nil
    }
}

struct CaptionShieldSettings: View {
    @ObservedObject private var privacy = CaptionPrivacy.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage("captionsShieldEnabled") private var enabled = false
    @AppStorage(CaptionPrivacy.shortcutKey) private var key = CaptionPrivacy.fallback.storageValue

    var body: some View {
        HStack {
            Toggle(captionControls.sharingShortcut, isOn: $enabled)
                .onChange(of: enabled) { _, _ in privacy.sync(enabled: AppFeature.captions.isAvailable) }
            Spacer()
            if privacy.failed { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
            ShortcutRecorderButton(
                shortcut: GlobalShortcut(storageValue: key) ?? CaptionPrivacy.fallback,
                isEnabled: enabled, waitingTitle: l10n.s.shortcutPressKeys,
                recordingChanged: { recording in privacy.sync(enabled: !recording && AppFeature.captions.isAvailable) },
                invalidAction: {},
                captureAction: { shortcut in
                    key = shortcut.storageValue
                    privacy.sync(enabled: AppFeature.captions.isAvailable)
                }
            ).frame(width: 108)
        }
        Text(captionControls.sharingHint)
            .font(.caption).foregroundStyle(.secondary)
    }
}
