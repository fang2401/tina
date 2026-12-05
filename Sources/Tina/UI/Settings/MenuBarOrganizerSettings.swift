// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct MenuBarOrganizerSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var organizer = MenuBarOrganizer.shared
    @ObservedObject private var audit = ShortcutRegistrationAudit.shared
    @AppStorage(DefaultsKey.menuBarOrganizerEnabled) private var enabled = false
    @AppStorage(DefaultsKey.menuBarOrganizerFloatingBar) private var floatingBar = false
    @AppStorage(DefaultsKey.menuBarOrganizerShortcutEnabled) private var shortcutEnabled = false

    private let role = GlobalShortcutRole.menuBarOrganizer
    private var text: MenuBarOrganizerStrings { MenuBarOrganizerStrings(l10n.language) }

    var body: some View {
        SettingsCard {
            SettingsRow(symbol: "menubar.arrow.up.rectangle", title: text.title,
                        caption: caption) {
                Toggle(text.title, isOn: $enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled && !MenuBarOrganizerLayout.supportsNativeLayout)
            }
            if let issue = organizer.issue {
                Label(message(for: issue), systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if enabled, organizer.isEnabled {
                HStack {
                    Button(text.showAll) { organizer.showAll() }
                        .disabled(organizer.mode == .all)
                    if organizer.mode == .normalHidden {
                        Button(text.showHidden) { organizer.toggleHidden() }
                    } else {
                        Button(text.hideBoth) { organizer.hideBoth() }
                    }
                }
                Divider()
                SettingsRow(symbol: "rectangle.topthird.inset.filled", title: text.floatingBar,
                            caption: text.floatingBarHint) {
                    Toggle(text.floatingBar, isOn: $floatingBar)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                if floatingBar {
                    PermissionRow(kind: .accessibility)
                    PermissionRow(kind: .screenRecording)
                }
                Divider()
                Toggle(l10n.s.hotkeyToggle, isOn: $shortcutEnabled)
                ShortcutPreferenceRow(role: role, isEnabled: shortcutEnabled, label: text.shortcut,
                                      registrationFailed: audit.isFailed(role.storageKey),
                                      additionalConflict: { shortcut in
                    guard AppFeature.windowLayout.isAvailable else { return nil }
                    return WindowLayoutService.shared.shortcutConflictTitle(shortcut, excluding: nil)
                }) {
                    organizer.syncWithPreferences()
                }
            }
        }
    }

    private var caption: String? {
        if !MenuBarOrganizerLayout.supportsNativeLayout { return text.unsupportedSystem }
        return enabled ? text.instructions : nil
    }

    private func message(for issue: MenuBarOrganizerIssue) -> String {
        switch issue {
        case .checkSystemAllowance: return text.checkSystemAllowance
        case .placement: return text.placement
        }
    }
}
