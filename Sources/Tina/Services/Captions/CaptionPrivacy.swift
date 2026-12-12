// SPDX-License-Identifier: MIT
import Carbon
import SwiftUI

func captionLabel(_ en: String, _ zh: String) -> String {
    L10n.shared.language.rawValue.lowercased().hasPrefix("zh") ? zh : en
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
        hidden ? captionLabel("Show captions", "恢复显示字幕") : captionLabel("Hide for sharing", "共享保护")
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
            Toggle(captionLabel("Sharing protection shortcut", "共享保护快捷键"), isOn: $enabled)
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
        Text(captionLabel("Hide captions before sharing. Listening and recording continue.",
                          "请在共享前隐藏字幕。收听和录音将继续。"))
            .font(.caption).foregroundStyle(.secondary)
    }
}
