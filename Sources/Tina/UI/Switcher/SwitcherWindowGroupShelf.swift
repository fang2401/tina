// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Clickable groups are separate from the window grid: modifier release,
/// arrows, searches and window hover continue to target ordinary windows.
struct SwitcherWindowGroupShelf: View {
    static let minWidth: CGFloat = 300
    static let height: CGFloat = 40

    let groups: [SwitcherWindowGroup]
    let activate: (UUID) -> Void
    @ObservedObject private var l10n = L10n.shared
    @State private var selected = 0

    var body: some View {
        let index = min(selected, groups.count - 1)
        let group = groups[index]
        let strings = FeatureStrings.switcherWindowGroups(l10n.language)
        let arrows = FeatureStrings.hostsProfiles(l10n.language)
        HStack(spacing: 8) {
            Label(strings.title, systemImage: "rectangle.stack")
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if groups.count > 1 {
                arrow("chevron.left", label: arrows.moveUp, enabled: index > 0) { selected = index - 1 }
            }
            Button {
                activate(group.id)
            } label: {
                Text(group.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(group.members.isEmpty)
            if groups.count > 1 {
                arrow("chevron.right", label: arrows.moveDown, enabled: index + 1 < groups.count) {
                    selected = index + 1
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .background(HUDBackdrop(cornerRadius: 14))
    }

    private func arrow(_ symbol: String, label: String, enabled: Bool,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .disabled(!enabled)
            .accessibilityLabel(label)
    }
}
