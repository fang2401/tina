// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

private struct SettingsCollectionEditorTarget: Identifiable {
    let id = UUID()
    let collection: ClipboardCollection?
}

struct ClipboardSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @ObservedObject private var history = ClipboardHistoryService.shared
    @ObservedObject private var pastePlain = PastePlainService.shared
    @ObservedObject private var permissions = Permissions.shared
    @State private var clearingIDs: [UUID: Date]?
    @State private var collectionEditor: SettingsCollectionEditorTarget?
    @State private var deletingCollection: ClipboardCollection?
    @State private var advancedExpanded = false
    @AppStorage(DefaultsKey.pastePlainEnabled) private var pastePlainEnabled = false
    @AppStorage(DefaultsKey.clipboardHistoryEnabled) private var enabled = false
    @AppStorage(DefaultsKey.clipboardHistoryLimit) private var limit = 50
    @AppStorage(DefaultsKey.clipboardHistoryRetentionDays) private var retentionDays = 0
    @AppStorage(DefaultsKey.clipboardHistoryFilterSensitiveText) private var skipSensitive = false
    @AppStorage(DefaultsKey.clipboardHistoryIncludeImagesFiles) private var includeImagesFiles = true
    @AppStorage(DefaultsKey.clipboardHistoryShortcutEnabled) private var shortcutEnabled = true
    @AppStorage(DefaultsKey.clipboardHistoryShowSourceAppIcons) private var showSourceAppIcons = false
    @AppStorage(DefaultsKey.clipboardHistoryLayout) private var historyLayout = ClipboardHistoryLayout.list
    @AppStorage(DefaultsKey.clipboardHistoryMenuBarPreview) private var menuBarPreview = false
    @AppStorage(DefaultsKey.clipboardHistoryMenuBarPreviewLength)
    private var menuBarPreviewLength = Defaults.defaultClipboardMenuBarPreviewLength
    @AppStorage(DefaultsKey.panelUtilityClipboard) private var showInPanel = true
    @AppStorage(DefaultsKey.finderPasteImageAsFile) private var pasteImageAsFile = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnDelay) private var autoClearOnDelay = false
    @AppStorage(DefaultsKey.clipboardAutoClearDelay)
    private var autoClearDelay = Defaults.defaultClipboardAutoClearDelay
    @AppStorage(DefaultsKey.clipboardAutoClearOnSleep) private var autoClearOnSleep = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnDisplaySleep) private var autoClearOnDisplaySleep = false
    @AppStorage(DefaultsKey.clipboardAutoClearOnScreenLock) private var autoClearOnScreenLock = false

    private var text: ClipboardFeatureStrings {
        FeatureStrings.clipboard(l10n.language)
    }

    private var retentionText: ClipboardRetentionStrings {
        FeatureStrings.clipboardRetention(l10n.language)
    }

    private var collectionText: ClipboardCollectionsStrings {
        FeatureStrings.clipboardCollections(l10n.language)
    }

    var body: some View {
        Form {
            if AppFeature.clipboardHistory.isAvailable {
                coreSection
                collectionsSection
                storageSection
                advancedSection
            }

            if AppFeature.finderCutPaste.isAvailable {
                Section {
                    Toggle(text.pasteImageAsFile, isOn: $pasteImageAsFile)
                        .onChange(of: pasteImageAsFile) { _, _ in
                            FinderCutPaste.shared.syncWithPreferences()
                        }
                    Text(text.pasteImageAsFileCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if pasteImageAsFile, !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                }
            }

            if AppFeature.pastePlain.isAvailable {
                Section {
                    Toggle(l10n.s.pastePlainName, isOn: $pastePlainEnabled)
                        .onChange(of: pastePlainEnabled) { _, _ in
                            PastePlainService.shared.syncWithPreferences()
                        }
                    Text(l10n.s.pastePlainCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ShortcutPreferenceRow(role: .pastePlain,
                                          isEnabled: pastePlainEnabled) {
                        PastePlainService.shared.syncWithPreferences()
                    }
                    if pastePlainEnabled, pastePlain.shortcutRegistrationFailed {
                        Text(l10n.s.shortcutUnavailable)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if pastePlainEnabled, !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                } header: {
                    Text(l10n.s.pastePlainName)
                }
                .settingsFormSectionAnchor(.pastePlain)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $collectionEditor) { target in
            ClipboardCollectionEditorView(existing: target.collection) { name, color, icon in
                if let existing = target.collection {
                    history.updateCollection(existing.id, name: name, color: color, icon: icon)
                } else {
                    history.createCollection(name: name, color: color, icon: icon)
                }
                collectionEditor = nil
            } onCancel: {
                collectionEditor = nil
            }
        }
        .confirmationDialog(
            deletingCollection.map { String(format: collectionText.deleteConfirmFormat, $0.name) } ?? "",
            isPresented: Binding(get: { deletingCollection != nil },
                                 set: { if !$0 { deletingCollection = nil } }),
            titleVisibility: .visible
        ) {
            Button(collectionText.deleteCollection, role: .destructive) {
                if let target = deletingCollection {
                    history.deleteCollection(target.id)
                }
                deletingCollection = nil
            }
            Button(text.cancel, role: .cancel) {
                deletingCollection = nil
            }
        } message: {
            Text(collectionText.deleteConfirmMessage)
        }
        .onAppear {
            limit = Defaults.sanitizedClipboardHistoryLimit(limit)
            retentionDays = Defaults.sanitizedClipboardHistoryRetentionDays(retentionDays)
            autoClearDelay = Defaults.sanitizedClipboardAutoClearDelay(autoClearDelay)
            menuBarPreviewLength = Defaults.sanitizedClipboardMenuBarPreviewLength(menuBarPreviewLength)
        }
        .onChange(of: limit) { _, value in
            let sanitized = Defaults.sanitizedClipboardHistoryLimit(value)
            if sanitized != value { limit = sanitized }
            ClipboardHistoryService.shared.trimToLimit()
        }
        .onChange(of: retentionDays) { _, value in
            let sanitized = Defaults.sanitizedClipboardHistoryRetentionDays(value)
            if sanitized != value { retentionDays = sanitized }
            ClipboardHistoryService.shared.trimToLimit()
        }
        .onChange(of: autoClearDelay) { _, value in
            let sanitized = Defaults.sanitizedClipboardAutoClearDelay(value)
            if sanitized != value { autoClearDelay = sanitized }
        }
        .onChange(of: menuBarPreviewLength) { _, value in
            let sanitized = Defaults.sanitizedClipboardMenuBarPreviewLength(value)
            if sanitized != value { menuBarPreviewLength = sanitized }
        }
    }

    // MARK: - Core

    private var coreSection: some View {
        Section {
            HStack {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in
                        ClipboardHistoryService.shared.syncWithPreferences()
                    }
                if enabled, history.isRunning {
                    Spacer(minLength: 8)
                    Label(text.active, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
            Text(text.caption)
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle(text.shortcut, isOn: $shortcutEnabled)
                .onChange(of: shortcutEnabled) { _, _ in
                    ClipboardHistoryService.shared.syncHotkey()
                }
                .disabled(!enabled)
            ShortcutPreferenceRow(role: .clipboard,
                                  isEnabled: enabled && shortcutEnabled,
                                  additionalConflict: WindowLayoutService.shared.shortcutConflictTitle) {
                ClipboardHistoryService.shared.syncHotkey()
            }
            if enabled, shortcutEnabled, history.shortcutRegistrationFailed {
                Text(l10n.s.shortcutUnavailable)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Picker(text.historyLayout, selection: $historyLayout) {
                    Text(text.historyLayoutCards).tag(ClipboardHistoryLayout.cards)
                    Text(text.historyLayoutList).tag(ClipboardHistoryLayout.list)
                }
                .pickerStyle(.segmented)
                Button {
                    ClipboardHistoryService.shared.showHistoryWindow()
                } label: {
                    Image(systemName: "arrow.up.forward.app")
                }
                .disabled(history.entries.isEmpty)
                .help(text.shortcut)
                .accessibilityLabel(text.shortcut)
            }

            if enabled, !permissions.accessibility {
                PermissionRow(kind: .accessibility)
                Text(collectionText.accessibilityPasteHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsFormSectionAnchor(.clipboardHistory)
    }

    // MARK: - Collections

    private var collectionsSection: some View {
        Section {
            if history.collections.isEmpty {
                Text(collectionText.noCollectionsYet)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(history.collections) { collection in
                    HStack(spacing: 10) {
                        Image(systemName: collection.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(collection.color.color)
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(collection.color.color.opacity(0.14))
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(collection.name)
                                .font(.system(size: 13, weight: .medium))
                            Text(String(format: collectionText.itemCountFormat,
                                        history.entryCount(in: collection.id)))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Button {
                                history.moveCollection(collection.id, by: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(!history.canMoveCollection(collection.id, by: -1))
                            .help(collectionText.moveLeft)

                            Button {
                                history.moveCollection(collection.id, by: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(!history.canMoveCollection(collection.id, by: 1))
                            .help(collectionText.moveRight)

                            Button {
                                collectionEditor = SettingsCollectionEditorTarget(collection: collection)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.borderless)
                            .help(collectionText.editCollection)

                            Button(role: .destructive) {
                                deletingCollection = collection
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.borderless)
                            .help(collectionText.deleteCollection)
                        }
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            HStack {
                Text(collectionText.title)
                Spacer()
                Button {
                    collectionEditor = SettingsCollectionEditorTarget(collection: nil)
                } label: {
                    Label(collectionText.newCollection, systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(history.collections.count >= ClipboardCollectionsEditing.maxCollectionCount)
            }
        }
    }

    // MARK: - Storage & Retention

    private var storageSection: some View {
        Section {
            Toggle(text.includeImagesFiles, isOn: $includeImagesFiles)
                .disabled(!enabled)
            Picker(text.limit, selection: $limit) {
                ForEach(Defaults.allowedClipboardHistoryLimits, id: \.self) { value in
                    Text(value == 0 ? text.limitUnlimited : "\(value)").tag(value)
                }
            }
            .disabled(!enabled)
            Picker(retentionText.title, selection: $retentionDays) {
                ForEach(Defaults.allowedClipboardHistoryRetentionDays, id: \.self) { value in
                    Text(retentionText.label(days: value)).tag(value)
                }
            }
            .disabled(!enabled)
            HStack {
                Text("\(history.pinnedEntries.count)")
                Text(text.pinned)
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text("\(history.recentEntries.count)")
                Text(text.recent)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(text.clearRecent) {
                    clearingIDs = history.recentEntriesSnapshot
                }
                .disabled(history.clearableRecentEntries.isEmpty)
                .modifier(ClipboardClearRecentConfirmation(entryIDs: $clearingIDs))
            }
        }
    }

    // MARK: - Advanced & Privacy

    private var advancedSection: some View {
        Section {
            DisclosureGroup(collectionText.advancedPrivacy, isExpanded: $advancedExpanded) {
                Toggle(text.skipSensitive, isOn: $skipSensitive)
                    .disabled(!enabled)
                Text(text.skipSensitiveCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ClipboardIgnoredAppsList()
                    .disabled(!enabled)

                Toggle(text.showSourceAppIconsInList, isOn: $showSourceAppIcons)
                Toggle(text.showInPanel, isOn: $showInPanel)

                Toggle(text.menuBarPreview, isOn: $menuBarPreview)
                    .disabled(!enabled)
                if menuBarPreview {
                    HStack {
                        Text(text.menuBarPreviewLength)
                        Spacer()
                        TextField("", value: $menuBarPreviewLength, formatter: Self.menuBarPreviewLengthFormatter)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 50)
                            .multilineTextAlignment(.trailing)
                        Text(text.menuBarPreviewLengthSuffix)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(!enabled)
                }

                HStack {
                    Toggle(text.autoClearEnable, isOn: $autoClearOnDelay)
                        .onChange(of: autoClearOnDelay) { _, _ in
                            ClipboardAutoClearService.shared.syncWithPreferences()
                        }
                    TextField("", value: $autoClearDelay, formatter: Self.delayFieldFormatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 60)
                        .disabled(!autoClearOnDelay)
                    Text(text.autoClearSecondsSuffix)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Toggle(text.autoClearOnSleep, isOn: $autoClearOnSleep)
                    .onChange(of: autoClearOnSleep) { _, _ in
                        ClipboardAutoClearService.shared.syncWithPreferences()
                    }
                Toggle(text.autoClearOnDisplaySleep, isOn: $autoClearOnDisplaySleep)
                    .onChange(of: autoClearOnDisplaySleep) { _, _ in
                        ClipboardAutoClearService.shared.syncWithPreferences()
                    }
                Toggle(text.autoClearOnScreenLock, isOn: $autoClearOnScreenLock)
                    .onChange(of: autoClearOnScreenLock) { _, _ in
                        ClipboardAutoClearService.shared.syncWithPreferences()
                    }
                Text(text.autoClearCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static let menuBarPreviewLengthFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = NSNumber(value: Defaults.allowedClipboardMenuBarPreviewLengthRange.lowerBound)
        formatter.maximum = NSNumber(value: Defaults.allowedClipboardMenuBarPreviewLengthRange.upperBound)
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private static let delayFieldFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.minimum = NSNumber(value: Defaults.allowedClipboardAutoClearDelayRange.lowerBound)
        formatter.maximum = NSNumber(value: Defaults.allowedClipboardAutoClearDelayRange.upperBound)
        formatter.usesGroupingSeparator = false
        return formatter
    }()
}
