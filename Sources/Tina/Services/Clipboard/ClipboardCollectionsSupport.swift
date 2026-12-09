// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Twelve curated accent colors for clipboard collections, matching a clean
/// native palette that reads well on both light and dark surfaces.
enum ClipboardCollectionColor: String, Codable, CaseIterable, Equatable, Hashable {
    case blue
    case brown
    case cyan
    case green
    case indigo
    case mint
    case orange
    case pink
    case purple
    case red
    case teal
    case yellow

    var color: Color {
        switch self {
        case .blue: return Color(.sRGB, red: 0.16, green: 0.49, blue: 1.00, opacity: 1)
        case .brown: return Color(.sRGB, red: 0.62, green: 0.48, blue: 0.34, opacity: 1)
        case .cyan: return Color(.sRGB, red: 0.25, green: 0.72, blue: 0.96, opacity: 1)
        case .green: return Color(.sRGB, red: 0.19, green: 0.78, blue: 0.25, opacity: 1)
        case .indigo: return Color(.sRGB, red: 0.35, green: 0.34, blue: 0.84, opacity: 1)
        case .mint: return Color(.sRGB, red: 0.18, green: 0.76, blue: 0.72, opacity: 1)
        case .orange: return Color(.sRGB, red: 1.00, green: 0.58, blue: 0.00, opacity: 1)
        case .pink: return Color(.sRGB, red: 0.98, green: 0.19, blue: 0.35, opacity: 1)
        case .purple: return Color(.sRGB, red: 0.69, green: 0.32, blue: 0.87, opacity: 1)
        case .red: return Color(.sRGB, red: 0.96, green: 0.26, blue: 0.21, opacity: 1)
        case .teal: return Color(.sRGB, red: 0.30, green: 0.64, blue: 0.74, opacity: 1)
        case .yellow: return Color(.sRGB, red: 1.00, green: 0.80, blue: 0.00, opacity: 1)
        }
    }

    var nsColor: NSColor {
        NSColor(color)
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .blue
    }
}

/// Curated native SF Symbols available on macOS 14+ for clipboard collections.
enum ClipboardCollectionIcon {
    static let defaultSymbol = "folder.fill"

    static let allSymbols: [String] = [
        // Row 1
        "archivebox.fill", "book.fill", "bookmark.fill", "building.columns.fill",
        "calendar.badge.plus", "cart.fill", "checkmark.circle.fill",
        // Row 2
        "shippingbox.fill", "cup.and.saucer.fill", "dollarsign.circle.fill", "drop.fill",
        "externaldrive.fill", "folder.fill", "gift.fill",
        // Row 3
        "guitars.fill", "hammer.fill", "hand.raised.fill", "hand.thumbsup.fill",
        "heart.fill", "house.fill", "hourglass",
        // Row 4
        "leaf.fill", "pawprint.fill", "key.fill", "terminal.fill",
        "lifepreserver.fill", "lightbulb.fill", "map.fill",
        // Row 5
        "message.fill", "moon.fill", "newspaper.fill", "person.fill",
        "photo.fill", "rosette", "signpost.right.fill",
        // Row 6
        "face.smiling.fill", "chevron.left.forwardslash.chevron.right", "server.rack",
        "link", "star.fill", "tag.fill", "doc.text.fill",
    ]

    static func sanitized(_ symbol: String) -> String {
        let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64 else { return defaultSymbol }
        return trimmed
    }
}

/// A named, colored, icon-badged collection that organizes and permanently
/// preserves clipboard history entries.
struct ClipboardCollection: Codable, Equatable, Identifiable, Hashable {
    private(set) var id: UUID
    var name: String
    var color: ClipboardCollectionColor
    var icon: String
    var createdAt: Date

    init(id: UUID = UUID(),
         name: String,
         color: ClipboardCollectionColor = .blue,
         icon: String = ClipboardCollectionIcon.defaultSymbol,
         createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.color = color
        self.icon = ClipboardCollectionIcon.sanitized(icon)
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, color, icon, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        let rawName = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        name = ClipboardCollectionsEditing.normalizedName(rawName) ?? "Collection"
        color = try container.decodeIfPresent(ClipboardCollectionColor.self, forKey: .color) ?? .blue
        let rawIcon = try container.decodeIfPresent(String.self, forKey: .icon) ?? ClipboardCollectionIcon.defaultSymbol
        icon = ClipboardCollectionIcon.sanitized(rawIcon)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
    static func restoringUniqueIDs(_ collections: [Self]) -> [Self] {
        var seen: Set<UUID> = []
        var result: [Self] = []
        for original in collections {
            guard result.count < ClipboardCollectionsEditing.maxCollectionCount else { break }
            var item = original
            while !seen.insert(item.id).inserted { item.id = UUID() }
            result.append(item)
        }
        return result
    }
}

enum ClipboardCollectionsEditing {
    static let maxNameCharacters = 40
    static let maxCollectionCount = 50
    static let maxEncodedBytes = 1 * 1_024 * 1_024

    static func normalizedName(_ raw: String) -> String? {
        let singleLine = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let capped = String(singleLine.prefix(maxNameCharacters)).trimmingCharacters(in: .whitespaces)
        return capped.isEmpty ? nil : capped
    }

    static func restoringUniqueIDs(_ collections: [ClipboardCollection]) -> [ClipboardCollection] {
        ClipboardCollection.restoringUniqueIDs(collections)
    }

    /// Steps across `[nil (All)] + collections.map(\.id)` with wrap-around.
    static func steppedCollectionID(from current: UUID?,
                                    in collections: [ClipboardCollection],
                                    direction: Int) -> UUID? {
        guard !collections.isEmpty, direction != 0 else { return nil }
        let slots: [UUID?] = [nil] + collections.map { Optional($0.id) }
        let currentIndex = slots.firstIndex(where: { $0 == current }) ?? 0
        let count = slots.count
        let nextIndex = ((currentIndex + direction) % count + count) % count
        return slots[nextIndex]
    }

    /// Reorders `id` by `offset` (-1 = left/up, +1 = right/down) if within bounds.
    static func moved(_ collections: [ClipboardCollection], id: UUID, by offset: Int) -> [ClipboardCollection]? {
        guard let from = collections.firstIndex(where: { $0.id == id }) else { return nil }
        let to = from + offset
        guard collections.indices.contains(to), to != from else { return nil }
        var copy = collections
        copy.swapAt(from, to)
        return copy
    }

    static func canLoadEncodedCollections(byteCount: Int?) -> Bool {
        guard let byteCount else { return false }
        return byteCount >= 0 && byteCount <= maxEncodedBytes
    }

    static func encodedCollections(_ collections: [ClipboardCollection]) -> Data? {
        guard let data = try? JSONEncoder().encode(collections),
              data.count <= maxEncodedBytes else { return nil }
        return data
    }
}

enum ClipboardEntryTypeFilter: String, CaseIterable, Equatable, Hashable {
    case all
    case text
    case link
    case image
    case files
    case color

    func matches(_ entry: ClipboardHistoryEntry) -> Bool {
        switch self {
        case .all: return true
        case .text: return entry.kind == .text && entry.linkURL == nil && entry.color == nil
        case .link: return entry.linkURL != nil
        case .image: return entry.kind == .image
        case .files: return entry.kind == .files
        case .color: return entry.color != nil
        }
    }

    var symbolName: String {
        switch self {
        case .all: return "line.3.horizontal.decrease.circle"
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .files: return "folder"
        case .color: return "paintpalette"
        }
    }

    func title(clipboard: ClipboardFeatureStrings, collections: ClipboardCollectionsStrings) -> String {
        switch self {
        case .all: return collections.allHistory
        case .text: return clipboard.cardKindText
        case .link: return clipboard.cardKindLink
        case .image: return clipboard.imageEntryLabel
        case .files: return clipboard.cardKindFile
        case .color: return clipboard.cardKindColor
        }
    }
}

enum ClipboardCollectionNavigation {
    /// Returns -1 for previous collection (`⌘[` or `⌃⇧Tab`), +1 for next
    /// collection (`⌘]` or `⌃Tab`), or nil for any other key press.
    static func step(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, key: String?) -> Int? {
        if modifiers == [.command] {
            if key == "[" || keyCode == UInt16(kVK_ANSI_LeftBracket) { return -1 }
            if key == "]" || keyCode == UInt16(kVK_ANSI_RightBracket) { return 1 }
        }
        if keyCode == UInt16(kVK_Tab) {
            if modifiers == [.control] { return 1 }
            if modifiers == [.control, .shift] { return -1 }
        }
        return nil
    }
}
