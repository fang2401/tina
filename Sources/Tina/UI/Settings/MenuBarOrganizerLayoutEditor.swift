// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Ice-style visual menu bar layout editor: drag icons between Visible,
/// Hidden, and Always Hidden sections or reorder them left-to-right. Changes
/// persist across restarts and toggle off/on cycles.
struct MenuBarOrganizerLayoutEditor: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var organizer = MenuBarOrganizer.shared
    @ObservedObject private var permissions = Permissions.shared
    @State private var targetedSection: MenuBarOrganizerSection?
    @State private var targetedItemID: String?

    private var text: MenuBarOrganizerStrings { MenuBarOrganizerStrings(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsRow(symbol: "rectangle.split.3x1", title: text.layoutTitle,
                        caption: text.layoutCaption) {
                HStack(spacing: 6) {
                    Button {
                        organizer.syncLayoutFromMenuBar()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help(text.layoutSyncFromBar)
                    .accessibilityLabel(text.layoutSyncFromBar)
                    .disabled(organizer.isRefreshingLayout || organizer.isApplyingLayout)

                    Button(text.layoutApply) {
                        organizer.applySavedLayout(collapseIfHidden: false)
                    }
                    .disabled(organizer.savedLayout.isEmpty || organizer.isApplyingLayout)
                }
            }

            if !permissions.accessibility {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text.layoutNeedsPermission)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    PermissionRow(kind: .accessibility)
                }
                .padding(.leading, settingsRowTextInset)
            }

            if let notice = organizer.layoutNotice {
                Label(noticeMessage(for: notice), systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, settingsRowTextInset)
            }

            VStack(alignment: .leading, spacing: 8) {
                sectionTray(.visible, symbol: "eye", tint: .accentColor,
                            title: text.layoutVisibleSection, emptyText: text.layoutEmptyVisible)
                sectionTray(.hidden, symbol: "eye.slash", tint: .orange,
                            title: text.layoutHiddenSection, emptyText: text.layoutEmptyHidden)
                sectionTray(.alwaysHidden, symbol: "lock.fill", tint: .secondary,
                            title: text.layoutAlwaysHiddenSection, emptyText: text.layoutEmptyAlwaysHidden)
            }
            .padding(.leading, settingsRowTextInset)

            HStack(spacing: 10) {
                Button(text.layoutSyncFromBar) {
                    organizer.syncLayoutFromMenuBar()
                }
                .controlSize(.small)
                .disabled(organizer.isRefreshingLayout || organizer.isApplyingLayout)

                if !organizer.savedLayout.isEmpty {
                    Button(text.layoutReset, role: .destructive) {
                        organizer.clearSavedLayout()
                    }
                    .controlSize(.small)
                    .disabled(organizer.isApplyingLayout)
                }

                Spacer()

                if organizer.isApplyingLayout || organizer.isRefreshingLayout {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(.leading, settingsRowTextInset)
        }
        .onAppear {
            organizer.refreshLayoutEditor()
        }
    }

    private func sectionTray(_ section: MenuBarOrganizerSection,
                             symbol: String,
                             tint: Color,
                             title: String,
                             emptyText: String) -> some View {
        let items = organizer.savedLayout.items(in: section)
        let isTargeted = targetedSection == section

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text("\(items.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.secondary.opacity(0.12)))
                Spacer()
            }

            if items.isEmpty && section != .visible {
                Text(emptyText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                FlowLayoutLite(spacing: 6) {
                    if items.isEmpty && section == .visible {
                        Text(emptyText)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.vertical, 4)
                    }
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        itemChip(item, section: section, index: index, count: items.count)
                    }
                    if section == .visible {
                        pinnedTinaChip
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isTargeted ? Color.accentColor.opacity(0.75) : Color.secondary.opacity(0.14),
                              lineWidth: isTargeted ? 1.5 : 1)
        )
        .dropDestination(for: String.self) { droppedIDs, _ in
            guard let itemID = droppedIDs.first else { return false }
            targetedSection = nil
            targetedItemID = nil
            organizer.moveLayoutItem(itemID, to: section, before: nil)
            return true
        } isTargeted: { inside in
            targetedSection = inside ? section : (targetedSection == section ? nil : targetedSection)
        }
    }

    private func itemChip(_ item: MenuBarOrganizerSavedItem,
                          section: MenuBarOrganizerSection,
                          index: Int,
                          count: Int) -> some View {
        let isLive = organizer.liveItemIDs.isEmpty || organizer.liveItemIDs.contains(item.id)
        let isDropTarget = targetedItemID == item.id

        return HStack(spacing: 5) {
            if let preview = organizer.itemPreviews[item.id] {
                Image(nsImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            Text(item.displayName)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 110, alignment: .leading)
            if !isLive {
                Text(text.layoutOfflineTag)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(isLive ? 0.92 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    isDropTarget ? Color.accentColor : Color.secondary.opacity(isLive ? 0.22 : 0.16),
                    style: isLive ? StrokeStyle(lineWidth: isDropTarget ? 1.5 : 1)
                                  : StrokeStyle(lineWidth: 1, dash: [3, 2])
                )
        )
        .overlay(alignment: .leading) {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .padding(.vertical, 2)
            }
        }
        .opacity(isLive ? 1 : 0.7)
        .help(item.displayName)
        .draggable(item.id)
        .dropDestination(for: String.self) { droppedIDs, _ in
            guard let draggedID = droppedIDs.first, draggedID != item.id else { return false }
            targetedItemID = nil
            targetedSection = nil
            organizer.moveLayoutItem(draggedID, to: section, before: item.id)
            return true
        } isTargeted: { inside in
            targetedItemID = inside ? item.id : (targetedItemID == item.id ? nil : targetedItemID)
        }
        .contextMenu {
            ForEach(MenuBarOrganizerSection.allCases) { destination in
                if destination != section {
                    Button("\(text.layoutMoveToPrefix) \(sectionName(destination))") {
                        organizer.moveLayoutItem(item.id, to: destination, before: nil)
                    }
                }
            }
            Divider()
            Button(text.layoutMoveLeft) {
                organizer.shiftLayoutItem(item.id, by: -1)
            }
            .disabled(index == 0)
            Button(text.layoutMoveRight) {
                organizer.shiftLayoutItem(item.id, by: 1)
            }
            .disabled(index >= count - 1)
            if !isLive {
                Divider()
                Button(text.layoutRemoveOffline, role: .destructive) {
                    organizer.removeOfflineLayoutItem(item.id)
                }
            }
        }
    }

    private var pinnedTinaChip: some View {
        HStack(spacing: 5) {
            if let mark = BlackHoleGlyph.mark(symbolName: "") {
                Image(nsImage: mark)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: "circle.fill")
                    .font(.system(size: 10))
            }
            Text(text.layoutPinnedTina)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 1)
        )
    }

    private func sectionName(_ section: MenuBarOrganizerSection) -> String {
        switch section {
        case .visible: return text.layoutVisibleSection
        case .hidden: return text.layoutHiddenSection
        case .alwaysHidden: return text.layoutAlwaysHiddenSection
        }
    }

    private func noticeMessage(for notice: MenuBarOrganizerLayoutNotice) -> String {
        switch notice {
        case .missingPermission: return text.layoutNeedsPermission
        case .layoutUnavailable: return text.layoutUnavailableNotice
        case .partialApply: return text.layoutPartialNotice
        }
    }
}
