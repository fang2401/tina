// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct SwitcherWindowGroupSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.switcherWindowGroups) private var data = Data()
    @State private var editing: SwitcherWindowGroup?

    private var groups: [SwitcherWindowGroup] { SwitcherWindowGroups.decode(data) }
    private var strings: SwitcherWindowGroupStrings { FeatureStrings.switcherWindowGroups(l10n.language) }

    var body: some View {
        SettingsCard(title: strings.title) {
            Text(strings.caption).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                HStack(spacing: 8) {
                    Text(group.name).lineLimit(1)
                    Spacer()
                    Button(FeatureStrings.displayPreset(l10n.language).edit) { editing = group }
                    GroupOrderButtons(index: index, count: groups.count) {
                        store(SwitcherWindowGroups.moving(groups, at: index, toward: $0))
                    }
                    Button(role: .destructive) {
                        store(groups.filter { $0.id != group.id })
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help(l10n.s.actionRemove)
                    .accessibilityLabel(l10n.s.actionRemove)
                }
            }
            Button {
                editing = SwitcherWindowGroup()
            } label: {
                Label(strings.newGroup, systemImage: "plus")
            }
            .disabled(groups.count >= SwitcherWindowGroups.maxGroups)
        }
        .sheet(item: $editing) { group in
            SwitcherWindowGroupEditor(draft: group) { edited in
                var updated = groups
                if let index = updated.firstIndex(where: { $0.id == edited.id }) {
                    updated[index] = edited
                } else {
                    updated.append(edited)
                }
                store(updated)
            }
        }
    }

    private func store(_ groups: [SwitcherWindowGroup]) {
        if let encoded = SwitcherWindowGroups.encode(groups) { data = encoded }
    }
}

private struct SwitcherWindowGroupEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared
    @State var draft: SwitcherWindowGroup
    let save: (SwitcherWindowGroup) -> Void
    @State private var choices: [SwitcherWindowGroupActions.Choice]?
    @State private var loading = false

    private var strings: SwitcherWindowGroupStrings { FeatureStrings.switcherWindowGroups(l10n.language) }
    private var additions: [SwitcherWindowGroupActions.Choice] {
        (choices ?? []).filter { !draft.members.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(strings.name, text: $draft.name)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(strings.name)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(draft.members.enumerated()), id: \.element) { index, member in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.title).lineLimit(2)
                                if let choices,
                                   let app = choices.first(where: { $0.id == member }) {
                                    Text(app.appName).font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Text(member.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                                    if choices != nil {
                                        Label(strings.unavailable, systemImage: "exclamationmark.circle")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                            GroupOrderButtons(index: index, count: draft.members.count) {
                                draft.members = SwitcherWindowGroups.moving(draft.members, at: index, toward: $0)
                            }
                            Button {
                                draft = SwitcherWindowGroups.removing(member, from: draft)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .help(l10n.s.actionRemove)
                            .accessibilityLabel(l10n.s.actionRemove)
                        }
                    }
                }
            }
            .frame(minHeight: 90, maxHeight: 240)
            if !loading, choices == nil || (choices?.isEmpty == true && draft.members.isEmpty) {
                Text(strings.unavailable).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Menu(strings.addWindow) {
                    ForEach(additions) { choice in
                        Button {
                            guard draft.members.count < SwitcherWindowGroups.maxMembers,
                                  !draft.members.contains(choice.id) else { return }
                            draft.members.append(choice.id)
                        } label: {
                            Text("\(choice.id.title) (\(choice.appName))")
                        }
                    }
                }
                .disabled(loading || additions.isEmpty || draft.members.count >= SwitcherWindowGroups.maxMembers)
                Button(FeatureStrings.windowPinning(l10n.language).refresh, action: refresh)
                    .disabled(loading)
                if loading { ProgressView().controlSize(.small) }
            }
            Divider()
            HStack {
                Spacer()
                Button(FeatureStrings.displayPreset(l10n.language).cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(FeatureStrings.totpAuthenticator(l10n.language).save) {
                    save(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(SwitcherWindowGroups.sanitized([draft]).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 450)
        .onAppear(perform: refresh)
    }

    private func refresh() {
        loading = true
        AppSwitcher.shared.loadWindowGroupChoices {
            choices = $0
            loading = false
        }
    }
}

private struct GroupOrderButtons: View {
    @ObservedObject private var l10n = L10n.shared
    let index: Int
    let count: Int
    let move: (Int) -> Void

    var body: some View {
        let strings = FeatureStrings.hostsProfiles(l10n.language)
        HStack(spacing: 5) {
            arrow("chevron.up", label: strings.moveUp, enabled: index > 0, offset: -1)
            arrow("chevron.down", label: strings.moveDown, enabled: index + 1 < count, offset: 1)
        }
    }

    private func arrow(_ symbol: String, label: String, enabled: Bool, offset: Int) -> some View {
        Button { move(offset) } label: { Image(systemName: symbol) }
            .disabled(!enabled)
            .help(label)
            .accessibilityLabel(label)
    }
}
