// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// PastePal-inspired collection editor popover/sheet: name field, 12 curated
/// accent colors, and a 7-column native SF Symbol icon picker.
struct ClipboardCollectionEditorView: View {
    @ObservedObject private var l10n = L10n.shared
    let existing: ClipboardCollection?
    let onSave: (String, ClipboardCollectionColor, String) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var selectedColor: ClipboardCollectionColor
    @State private var selectedIcon: String
    @FocusState private var nameFocused: Bool

    private var strings: ClipboardCollectionsStrings {
        FeatureStrings.clipboardCollections(l10n.language)
    }

    private var normalizedName: String? {
        ClipboardCollectionsEditing.normalizedName(name)
    }

    init(existing: ClipboardCollection? = nil,
         onSave: @escaping (String, ClipboardCollectionColor, String) -> Void,
         onCancel: @escaping () -> Void) {
        self.existing = existing
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: existing?.name ?? "")
        _selectedColor = State(initialValue: existing?.color ?? .blue)
        _selectedIcon = State(initialValue: existing?.icon ?? ClipboardCollectionIcon.defaultSymbol)
    }

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    nameSection
                    colorSection
                    iconSection
                }
                .padding(14)
            }
        }
        .frame(width: 344, height: 436)
        .onAppear {
            DispatchQueue.main.async { nameFocused = true }
        }
    }

    private var header: some View {
        HStack {
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help(FeatureStrings.clipboard(l10n.language).cancel)

            Spacer()

            Text(existing == nil ? strings.newCollection : strings.editCollection)
                .font(.system(size: 13.5, weight: .semibold))

            Spacer()

            Button(action: submit) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(normalizedName == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.white))
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(normalizedName == nil
                                      ? Color.primary.opacity(0.06)
                                      : selectedColor.color)
                    )
                    .overlay(
                        Circle().strokeBorder(
                            normalizedName == nil ? Color.primary.opacity(0.1) : Color.clear,
                            lineWidth: 0.5
                        )
                    )
            }
            .buttonStyle(.plain)
            .disabled(normalizedName == nil)
            .help(FeatureStrings.clipboard(l10n.language).save)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var nameSection: some View {
        HStack(spacing: 10) {
            Image(systemName: selectedIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selectedColor.color)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selectedColor.color.opacity(0.14))
                )
            TextField(strings.namePlaceholder, text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($nameFocused)
                .onSubmit { submit() }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardSurface)
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(strings.colorLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(ClipboardCollectionColor.allCases, id: \.self) { option in
                    let isSelected = option == selectedColor
                    Button {
                        selectedColor = option
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.color)
                                .frame(width: 24, height: 24)
                            if isSelected {
                                Circle()
                                    .strokeBorder(option.color.opacity(0.6), lineWidth: 2)
                                    .frame(width: 31, height: 31)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.rawValue)
                }
            }
            .padding(10)
            .background(cardSurface)
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(strings.iconLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(ClipboardCollectionIcon.allSymbols, id: \.self) { symbol in
                    let isSelected = symbol == selectedIcon
                    Button {
                        selectedIcon = symbol
                    } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(isSelected ? selectedColor.color : Color.secondary)
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? selectedColor.color.opacity(0.16) : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(isSelected ? selectedColor.color.opacity(0.45) : Color.clear,
                                                  lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(cardSurface)
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
    }

    private func submit() {
        guard let normalized = normalizedName else { return }
        onSave(normalized, selectedColor, selectedIcon)
    }
}
