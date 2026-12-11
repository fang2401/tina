// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

enum MenuBarOrganizerControlIcon: String, CaseIterable, Identifiable {
    case chevron = ""
    case chevronDouble = "chevron.2"
    case arrow = "arrow"
    case chevronCircle = "chevron.circle"
    case ellipsis = "ellipsis"
    case ellipsisCircle = "ellipsis.circle"
    case dot = "dot"
    case lines = "line.3.horizontal"
    case diamond = "diamond.fill"
    case sparkle = "sparkle"
    case grid = "square.grid.2x2"

    var id: String { rawValue }

    /// Presets shown in Settings; directional shapes flip between collapsed
    /// and expanded states while symmetrical shapes stay constant.
    func symbolName(collapsed: Bool) -> String {
        switch self {
        case .chevron: return collapsed ? "chevron.left" : "chevron.right"
        case .chevronDouble: return collapsed ? "chevron.left.2" : "chevron.right.2"
        case .arrow: return collapsed ? "arrow.left" : "arrow.right"
        case .chevronCircle: return collapsed ? "chevron.left.circle" : "chevron.right.circle"
        case .ellipsis: return "ellipsis"
        case .ellipsisCircle: return "ellipsis.circle"
        case .dot: return "circle.fill"
        case .lines: return "line.3.horizontal"
        case .diamond: return "diamond.fill"
        case .sparkle: return "sparkle"
        case .grid: return "square.grid.2x2"
        }
    }

    var symbolConfiguration: NSImage.SymbolConfiguration? {
        switch self {
        case .dot:
            return NSImage.SymbolConfiguration(pointSize: 7, weight: .bold)
        case .diamond:
            return NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        default:
            return nil
        }
    }

    static func sanitized(_ rawValue: String?) -> String {
        let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed == "chevron" ? "" : trimmed
    }

    static func preset(for rawValue: String?) -> Self? {
        let key = sanitized(rawValue)
        return Self(rawValue: key)
    }

    static func customSymbolName(for rawValue: String?) -> String {
        let key = sanitized(rawValue)
        guard !key.isEmpty, Self(rawValue: key) == nil else { return "" }
        return key
    }

    static func resolvedSymbolName(for rawValue: String?, collapsed: Bool,
                                   exists: (String) -> Bool = { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }) -> String {
        let key = sanitized(rawValue)
        if let preset = Self(rawValue: key) {
            let candidate = preset.symbolName(collapsed: collapsed)
            return exists(candidate) ? candidate : Self.chevron.symbolName(collapsed: collapsed)
        }
        return exists(key) ? key : Self.chevron.symbolName(collapsed: collapsed)
    }

    static func image(for rawValue: String?, collapsed: Bool, accessibilityDescription: String?) -> NSImage? {
        let key = sanitized(rawValue)
        let symbolName = resolvedSymbolName(for: key, collapsed: collapsed)
        guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription) else {
            return nil
        }
        if let preset = Self(rawValue: key), let config = preset.symbolConfiguration {
            return base.withSymbolConfiguration(config) ?? base
        }
        return base
    }
}

enum MenuBarOrganizerMode: Equatable {
    case all
    case normalHidden
    case alwaysHidden

    var toggled: Self { self == .normalHidden ? .alwaysHidden : .normalHidden }

    var logName: String {
        switch self {
        case .all: return "all"
        case .normalHidden: return "normal_hidden"
        case .alwaysHidden: return "always_hidden"
        }
    }
}

enum MenuBarOrganizerIssue: Equatable {
    case checkSystemAllowance
    case placement
}

/// A long divider's right edge stays at its slot while its left edge moves
/// off-screen. Only use the edge for the divider that is currently long.
struct MenuBarOrganizerLayout {
    let area: CGRect
    let displayMinX: CGFloat
    let control: CGRect
    let hiddenDivider: CGRect
    let alwaysHiddenDivider: CGRect?
    let protectedItem: CGRect?

    static var supportsNativeLayout: Bool {
        if #available(macOS 27, *) { return false }
        return true
    }

    var hasVisibleControl: Bool { containsSlot(control) }

    func canKeep(_ mode: MenuBarOrganizerMode) -> Bool {
        failureReason(for: mode) == nil
    }

    /// Explains the exact geometry predicate that refused `mode`, or `nil` when valid.
    func failureReason(for mode: MenuBarOrganizerMode) -> String? {
        guard hasVisibleControl else { return "control_not_in_slot" }
        if mode == .normalHidden {
            guard coversLeftOfDisplay(hiddenDivider) else { return "hidden_divider_not_covering_left" }
        } else {
            guard containsSlot(hiddenDivider) else { return "hidden_divider_not_in_slot" }
        }
        guard hiddenDivider.maxX <= control.minX else { return "hidden_divider_right_of_control" }
        if let protectedItem {
            guard containsSlot(protectedItem) else { return "protected_item_not_in_slot" }
            guard hiddenDivider.maxX <= protectedItem.minX else { return "hidden_divider_right_of_protected_item" }
        }
        // The long normal divider pushes the second divider out along with
        // its section. Its location is only meaningful when that space opens again.
        if mode == .normalHidden {
            guard let alwaysHiddenDivider, containsEdge(alwaysHiddenDivider) else { return nil }
            return alwaysHiddenDivider.maxX <= hiddenDivider.maxX ? nil : "always_divider_right_of_hidden_divider"
        }
        guard let alwaysHiddenDivider else { return "always_divider_missing" }
        if mode == .alwaysHidden {
            guard coversLeftOfDisplay(alwaysHiddenDivider) else { return "always_divider_not_covering_left" }
        } else {
            guard containsSlot(alwaysHiddenDivider) else { return "always_divider_not_in_slot" }
        }
        return alwaysHiddenDivider.maxX <= hiddenDivider.minX ? nil : "always_divider_right_of_hidden_minX"
    }

    var diagnosticSummary: String {
        func box(_ rect: CGRect?) -> String {
            guard let r = rect else { return "nil" }
            return "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))"
        }
        return "displayMinX=\(Int(displayMinX)) area=[\(box(area))] control=[\(box(control))] hidden=[\(box(hiddenDivider))] always=[\(box(alwaysHiddenDivider))] protected=[\(box(protectedItem))]"
    }

    static func hidingWidth(screenWidths: [CGFloat]) -> CGFloat {
        let widest = screenWidths.filter { $0.isFinite && $0 > 0 }.max() ?? 0
        // AppKit can normalize a requested long item. Leave room for that
        // overhead while still asking for a finite width on every display.
        return min(10_000, max(1, widest * 2))
    }

    /// True while macOS has slid the menu bar off the top edge of its display
    /// (for example, in full screen or with auto-hide enabled). The control
    /// window stays horizontally on its screen while its vertical frame moves
    /// above `screen.maxY`. This is transient hiding, not broken placement:
    /// unplaced items park near `(0, 0)` or below the menu bar band instead.
    static func isMenuBarSlidOffTop(control: CGRect, screens: [CGRect]) -> Bool {
        guard !control.isEmpty,
              control.minX.isFinite, control.minY.isFinite,
              control.maxX.isFinite, control.maxY.isFinite else { return false }
        let band = max(control.height, 24)
        return screens.contains { screen in
            control.midX >= screen.minX && control.midX <= screen.maxX
                && control.maxY > screen.maxY
                && control.minY >= screen.maxY - band
                && control.minY <= screen.maxY + band + 12
        }
    }

    private func coversLeftOfDisplay(_ frame: CGRect) -> Bool {
        containsEdge(frame) && frame.minX <= displayMinX
    }

    private func containsSlot(_ frame: CGRect) -> Bool {
        containsEdge(frame) && frame.minX >= area.minX
    }

    private func containsEdge(_ frame: CGRect) -> Bool {
        !frame.isEmpty && frame.maxX.isFinite && frame.minY.isFinite && frame.maxY.isFinite
            && frame.maxX > area.minX && frame.maxX <= area.maxX
            && frame.minY >= area.minY && frame.maxY <= area.maxY
    }
}

enum MenuBarOrganizerSection: String, Codable, CaseIterable, Identifiable, Sendable {
    case visible
    case hidden
    case alwaysHidden

    var id: String { rawValue }
}

/// Cross-launch identity for a menu bar status item. Combines the owning
/// bundle (or process name), the static CGWindow title when available, and a
/// left-to-right index to distinguish multiple items from the same app.
struct MenuBarOrganizerItemID: Codable, Hashable, Sendable {
    let bundleID: String
    let itemName: String
    let occurrence: Int

    var storageID: String { "\(bundleID)|\(itemName)|\(occurrence)" }
}

struct MenuBarOrganizerSavedItem: Codable, Equatable, Identifiable, Sendable {
    let identity: MenuBarOrganizerItemID
    let displayName: String

    var id: String { identity.storageID }
}

/// Persisted menu bar arrangement across the three organizer sections.
/// Items within each section are stored in left-to-right display order.
struct MenuBarOrganizerSavedLayout: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int = currentVersion
    var visible: [MenuBarOrganizerSavedItem] = []
    var hidden: [MenuBarOrganizerSavedItem] = []
    var alwaysHidden: [MenuBarOrganizerSavedItem] = []

    var isEmpty: Bool {
        visible.isEmpty && hidden.isEmpty && alwaysHidden.isEmpty
    }

    var totalItemCount: Int {
        visible.count + hidden.count + alwaysHidden.count
    }

    var hasHiddenItems: Bool {
        !hidden.isEmpty || !alwaysHidden.isEmpty
    }

    func items(in section: MenuBarOrganizerSection) -> [MenuBarOrganizerSavedItem] {
        switch section {
        case .visible: return visible
        case .hidden: return hidden
        case .alwaysHidden: return alwaysHidden
        }
    }

    mutating func setItems(_ items: [MenuBarOrganizerSavedItem], in section: MenuBarOrganizerSection) {
        switch section {
        case .visible: visible = items
        case .hidden: hidden = items
        case .alwaysHidden: alwaysHidden = items
        }
    }

    func section(for itemID: String) -> MenuBarOrganizerSection? {
        if visible.contains(where: { $0.id == itemID }) { return .visible }
        if hidden.contains(where: { $0.id == itemID }) { return .hidden }
        if alwaysHidden.contains(where: { $0.id == itemID }) { return .alwaysHidden }
        return nil
    }

    func item(withID itemID: String) -> MenuBarOrganizerSavedItem? {
        (visible + hidden + alwaysHidden).first { $0.id == itemID }
    }

    func moving(itemID: String, to targetSection: MenuBarOrganizerSection,
                before targetItemID: String? = nil) -> Self {
        guard let item = item(withID: itemID) else { return self }
        if let targetItemID, targetItemID == itemID { return self }
        var copy = removing(itemID: itemID)
        var target = copy.items(in: targetSection)
        if let targetItemID, let idx = target.firstIndex(where: { $0.id == targetItemID }) {
            target.insert(item, at: idx)
        } else {
            target.append(item)
        }
        copy.setItems(target, in: targetSection)
        return copy
    }

    /// Live-reordering step used while dragging an item across the Ice-style
    /// section strips. Moving right within the same section places the dragged
    /// item after `overTargetID`; moving left or crossing from another section
    /// places it before `overTargetID`. Dropping onto a section strip itself
    /// (`overTargetID == nil`) appends when entering from another section.
    func reorderingForDrag(itemID: String,
                           to targetSection: MenuBarOrganizerSection,
                           overTargetID: String? = nil) -> Self {
        guard item(withID: itemID) != nil,
              let sourceSection = section(for: itemID) else { return self }
        if let overTargetID {
            guard overTargetID != itemID else { return self }
            var copy = self
            if sourceSection == targetSection {
                var list = copy.items(in: targetSection)
                guard let from = list.firstIndex(where: { $0.id == itemID }),
                      let to = list.firstIndex(where: { $0.id == overTargetID }) else { return self }
                let element = list.remove(at: from)
                list.insert(element, at: to)
                copy.setItems(list, in: targetSection)
                return copy
            }
            return moving(itemID: itemID, to: targetSection, before: overTargetID)
        }
        guard sourceSection != targetSection else { return self }
        return moving(itemID: itemID, to: targetSection, before: nil)
    }

    /// Rebuilds the saved layout from explicit per-section item ID sequences
    /// (such as the arranged item views in the AppKit layout bars after a drag),
    /// preserving all saved metadata and deduplicating defensively.
    func rebuilding(visibleIDs: [String], hiddenIDs: [String], alwaysHiddenIDs: [String]) -> Self {
        let lookup = Dictionary((visible + hidden + alwaysHidden).map { ($0.id, $0) },
                                uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        func resolve(_ ids: [String]) -> [MenuBarOrganizerSavedItem] {
            ids.compactMap { id in
                guard seen.insert(id).inserted else { return nil }
                return lookup[id]
            }
        }
        var rebuilt = Self(
            version: version,
            visible: resolve(visibleIDs),
            hidden: resolve(hiddenIDs),
            alwaysHidden: resolve(alwaysHiddenIDs)
        )
        // Preserve any item missing from the view arrays (defensive guard).
        for section in MenuBarOrganizerSection.allCases {
            var list = rebuilt.items(in: section)
            for item in items(in: section) where seen.insert(item.id).inserted {
                list.append(item)
            }
            rebuilt.setItems(list, in: section)
        }
        return rebuilt
    }

    func shifting(itemID: String, by delta: Int) -> Self {
        guard delta != 0, let currentSection = section(for: itemID) else { return self }
        var copy = self
        var list = copy.items(in: currentSection)
        guard let index = list.firstIndex(where: { $0.id == itemID }) else { return self }
        let destination = min(max(index + delta, 0), list.count - 1)
        guard destination != index else { return self }
        let element = list.remove(at: index)
        list.insert(element, at: destination)
        copy.setItems(list, in: currentSection)
        return copy
    }

    func removing(itemID: String) -> Self {
        var copy = self
        copy.visible.removeAll { $0.id == itemID }
        copy.hidden.removeAll { $0.id == itemID }
        copy.alwaysHidden.removeAll { $0.id == itemID }
        return copy
    }

    /// Replaces positions of currently running items with the live menu bar
    /// snapshot while preserving offline items from the prior saved layout.
    func mergingLiveSnapshot(_ live: Self) -> Self {
        var result = live
        let liveIDs = Set((live.visible + live.hidden + live.alwaysHidden).map(\.id))
        let liveLooseKeys = Set((live.visible + live.hidden + live.alwaysHidden).map {
            "\($0.identity.bundleID)|\($0.identity.occurrence)"
        })
        for section in MenuBarOrganizerSection.allCases {
            var merged = result.items(in: section)
            for saved in items(in: section) {
                let looseKey = "\(saved.identity.bundleID)|\(saved.identity.occurrence)"
                if !liveIDs.contains(saved.id) && !liveLooseKeys.contains(looseKey) {
                    merged.append(saved)
                }
            }
            result.setItems(merged, in: section)
        }
        return result
    }

    /// Keeps every saved item in its configured section and order, updates
    /// matching live display names/identities, and appends newly seen live
    /// items into their current live section.
    func reconcilingWithLive(_ live: Self) -> Self {
        let allLive = MenuBarOrganizerSection.allCases.flatMap { section in
            live.items(in: section).map { (item: $0, section: section) }
        }
        var consumedLive = Set<Int>()
        var result = Self()

        func matchLiveIndex(for saved: MenuBarOrganizerSavedItem) -> Int? {
            if let exact = allLive.indices.first(where: { !consumedLive.contains($0) && allLive[$0].item.identity == saved.identity }) {
                return exact
            }
            return allLive.indices.first(where: {
                !consumedLive.contains($0)
                    && allLive[$0].item.identity.bundleID == saved.identity.bundleID
                    && allLive[$0].item.identity.occurrence == saved.identity.occurrence
            })
        }

        for section in MenuBarOrganizerSection.allCases {
            var kept: [MenuBarOrganizerSavedItem] = []
            var seen = Set<String>()
            for saved in items(in: section) {
                if let idx = matchLiveIndex(for: saved) {
                    consumedLive.insert(idx)
                    let liveItem = allLive[idx].item
                    if seen.insert(liveItem.id).inserted {
                        kept.append(liveItem)
                    }
                } else if seen.insert(saved.id).inserted {
                    kept.append(saved)
                }
            }
            result.setItems(kept, in: section)
        }

        for idx in allLive.indices where !consumedLive.contains(idx) {
            let entry = allLive[idx]
            var target = result.items(in: entry.section)
            if !target.contains(where: { $0.id == entry.item.id }) {
                target.append(entry.item)
                result.setItems(target, in: entry.section)
            }
        }
        return result
    }

    func encode() -> String {
        guard !isEmpty else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self),
              let string = String(data: data, encoding: .utf8) else { return "" }
        return string
    }

    static func decode(_ raw: String?) -> Self {
        guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self()
        }
        // Deduplicate defensively so malformed backups never double-list an item.
        var seen = Set<String>()
        for section in MenuBarOrganizerSection.allCases {
            let unique = decoded.items(in: section).filter { seen.insert($0.id).inserted }
            decoded.setItems(unique, in: section)
        }
        return decoded
    }
}

enum MenuBarOrganizerLayoutNotice: Equatable {
    case missingPermission
    case layoutUnavailable
    case partialApply
}

/// Pure snapshot classification and move planning for the persistent menu bar
/// layout. Kept independent of AppKit/CGEvent so unit tests cover every case.
enum MenuBarOrganizerLayoutPlanner {
    struct ClassifiedItem: Equatable, Sendable {
        let saved: MenuBarOrganizerSavedItem
        let window: MenuBarOrganizerFloatingItems.Window
        let section: MenuBarOrganizerSection
    }

    private static let controlCenterBundleID = "com.apple.controlcenter"
    private static let immovableControlCenterNames: Set<String> = ["Clock", "BentoBox", "BentoBox-0"]

    static func classify(windows: [MenuBarOrganizerFloatingItems.Window],
                         bundleIDs: [pid_t: String],
                         ownerPID: pid_t,
                         hiddenDivider: CGWindowID,
                         alwaysHiddenDivider: CGWindowID,
                         menuBar: CGRect) -> [ClassifiedItem] {
        guard let hidden = windows.first(where: { $0.id == hiddenDivider && $0.pid == ownerPID }),
              let always = windows.first(where: { $0.id == alwaysHiddenDivider && $0.pid == ownerPID }),
              matchesMenuBar(hidden.frame, menuBar: menuBar),
              matchesMenuBar(always.frame, menuBar: menuBar),
              always.frame.maxX <= hidden.frame.minX + 1 else {
            return []
        }

        let candidates = windows.filter { item in
            guard item.pid > 0, item.pid != ownerPID,
                  item.frame.width >= 2, item.frame.width <= 512,
                  matchesMenuBar(item.frame, menuBar: menuBar) else { return false }
            // Ghost status items parked off-screen at x >= menuBar.minX are not
            // placed in any organizer section.
            if !item.onScreen && item.frame.minX >= menuBar.minX - 1 { return false }
            return true
        }.sorted { $0.frame.minX < $1.frame.minX }

        let immovableIDs = immovableWindowIDs(in: candidates, bundleIDs: bundleIDs)
        let movable = candidates.filter { !immovableIDs.contains($0.id) }

        var counts: [String: Int] = [:]
        var result: [ClassifiedItem] = []
        for window in movable {
            let bundle = bundleIDs[window.pid].flatMap { $0.isEmpty ? nil : $0 }
                ?? (window.owner.isEmpty ? "pid.\(window.pid)" : window.owner)
            let name = window.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let counterKey = "\(bundle)|\(name)"
            let occurrence = counts[counterKey, default: 0]
            counts[counterKey] = occurrence + 1

            let identity = MenuBarOrganizerItemID(bundleID: bundle, itemName: name, occurrence: occurrence)
            let displayName = displayLabel(owner: window.owner, windowName: name, bundleID: bundle)
            let section: MenuBarOrganizerSection
            if window.frame.maxX <= always.frame.minX + 1 {
                section = .alwaysHidden
            } else if window.frame.maxX <= hidden.frame.minX + 1 {
                section = .hidden
            } else {
                section = .visible
            }
            result.append(ClassifiedItem(
                saved: MenuBarOrganizerSavedItem(identity: identity, displayName: displayName),
                window: window,
                section: section
            ))
        }
        return result
    }

    static func snapshot(from classified: [ClassifiedItem]) -> MenuBarOrganizerSavedLayout {
        var layout = MenuBarOrganizerSavedLayout()
        for entry in classified {
            var list = layout.items(in: entry.section)
            list.append(entry.saved)
            layout.setItems(list, in: entry.section)
        }
        return layout
    }

    /// Matches each item in `desired` to a currently live classified item,
    /// preferring exact `(bundleID, itemName, occurrence)` matches and falling
    /// back to `(bundleID, occurrence)` when Screen Recording toggles.
    static func matchLiveWindows(desired: MenuBarOrganizerSavedLayout,
                                 classified: [ClassifiedItem]) -> [MenuBarOrganizerSection: [MenuBarOrganizerFloatingItems.Window]] {
        var used = Set<CGWindowID>()
        var matched: [MenuBarOrganizerSection: [MenuBarOrganizerFloatingItems.Window]] = [
            .visible: [], .hidden: [], .alwaysHidden: []
        ]
        for section in MenuBarOrganizerSection.allCases {
            var windows: [MenuBarOrganizerFloatingItems.Window] = []
            for saved in desired.items(in: section) {
                let exact = classified.first {
                    !used.contains($0.window.id) && $0.saved.identity == saved.identity
                }
                let fallback = exact ?? classified.first {
                    !used.contains($0.window.id)
                        && $0.saved.identity.bundleID == saved.identity.bundleID
                        && $0.saved.identity.occurrence == saved.identity.occurrence
                }
                if let hit = fallback {
                    used.insert(hit.window.id)
                    windows.append(hit.window)
                }
            }
            matched[section] = windows
        }
        return matched
    }

    /// Checks whether `item` is already in `sectionBounds` and positioned to
    /// the left of `anchor` (strictly adjacent for hidden/always-hidden or when
    /// `requireAdjacent` is true; order-preserving within the visible section
    /// when `requireAdjacent` is false so items sitting to the right of Tina's
    /// control icon are not unnecessarily dragged).
    static func isAlreadyPlaced(_ item: MenuBarOrganizerFloatingItems.Window,
                                leftOf anchor: MenuBarOrganizerFloatingItems.Window?,
                                in windows: [MenuBarOrganizerFloatingItems.Window],
                                sectionBounds: ClosedRange<CGFloat>,
                                movingAwayIDs: Set<CGWindowID>,
                                requireAdjacent: Bool) -> Bool {
        guard item.frame.minX >= sectionBounds.lowerBound - 2,
              item.frame.maxX <= sectionBounds.upperBound + 2 else { return false }
        guard let anchor else { return true }
        guard item.frame.maxX <= anchor.frame.minX + 2 else { return false }
        guard requireAdjacent else { return true }
        let between = windows.contains { other in
            other.id != item.id && other.id != anchor.id
                && !movingAwayIDs.contains(other.id)
                && other.frame.width >= 2
                && abs(other.frame.minY - anchor.frame.minY) <= 2
                && other.frame.midX > item.frame.maxX - 1
                && other.frame.midX < anchor.frame.minX + 1
        }
        return !between
    }

    private static func immovableWindowIDs(in candidates: [MenuBarOrganizerFloatingItems.Window],
                                           bundleIDs: [pid_t: String]) -> Set<CGWindowID> {
        var excluded = Set<CGWindowID>()
        let ccWindows = candidates.filter { bundleIDs[$0.pid] == controlCenterBundleID }
        var namedFound = false
        for window in ccWindows {
            let trimmed = window.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                namedFound = true
                if immovableControlCenterNames.contains(trimmed) || trimmed.hasPrefix("BentoBox") {
                    excluded.insert(window.id)
                }
            }
        }
        // Without Screen Recording, Control Center window names are blank;
        // Clock and Control Center sit at the rightmost two slots and cannot be dragged.
        if !namedFound {
            let onScreenCC = ccWindows.filter(\.onScreen).sorted { $0.frame.minX < $1.frame.minX }
            for immovable in onScreenCC.suffix(2) {
                excluded.insert(immovable.id)
            }
        }
        return excluded
    }

    private static func displayLabel(owner: String, windowName: String, bundleID: String) -> String {
        let cleanOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = windowName.trimmingCharacters(in: .whitespacesAndNewlines)
        if bundleID == controlCenterBundleID, !cleanName.isEmpty, !cleanName.hasPrefix("Item-") {
            return cleanName
        }
        if !cleanOwner.isEmpty {
            return cleanOwner
        }
        if !cleanName.isEmpty {
            return cleanName
        }
        return bundleID.components(separatedBy: ".").last ?? bundleID
    }

    private static func matchesMenuBar(_ frame: CGRect, menuBar: CGRect) -> Bool {
        !frame.isEmpty && frame.minX.isFinite && frame.maxX.isFinite
            && abs(frame.minY - menuBar.minY) <= 2
            && abs(frame.height - menuBar.height) <= 3
    }
}

/// Preview image and sizing metadata for an item shown in the visual menu bar
/// layout editor. Distinguishes real ScreenCaptureKit status-bar captures from
/// square fallback application icons so wide widgets keep their native aspect.
struct MenuBarOrganizerItemPreview {
    let image: NSImage
    let isMenuBarCapture: Bool
    let naturalSize: CGSize

    func displaySize(maxHeight: CGFloat = 40, maxWidth: CGFloat = 180) -> CGSize {
        guard isMenuBarCapture else {
            return CGSize(width: 22, height: 22)
        }
        let rawWidth = naturalSize.width > 0 ? naturalSize.width : image.size.width
        let rawHeight = naturalSize.height > 0 ? naturalSize.height : image.size.height
        guard rawWidth > 0, rawHeight > 0 else {
            return CGSize(width: 24, height: 24)
        }
        var scale: CGFloat = rawHeight > maxHeight ? (maxHeight / rawHeight) : 1
        if rawWidth * scale > maxWidth {
            scale = maxWidth / rawWidth
        }
        let width = max(18, (rawWidth * scale).rounded(.toNearestOrAwayFromZero))
        let height = max(18, (rawHeight * scale).rounded(.toNearestOrAwayFromZero))
        return CGSize(width: width, height: height)
    }
}

/// Background color sampled from the user's real menu bar strip (with contrast
/// safeguards against captured icon luminance) so light/white or dark menu bar
/// icons remain crisp and legible inside the layout editor.
struct MenuBarOrganizerBackdrop: Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case menuBarWindow
        case desktopWallpaper
        case displayComposite
        case fallback
    }

    let red: Double
    let green: Double
    let blue: Double
    let source: Source

    init(red: Double, green: Double, blue: Double, source: Source = .fallback) {
        self.red = red
        self.green = green
        self.blue = blue
        self.source = source
    }

    static let fallbackDark = Self(red: 0.17, green: 0.18, blue: 0.21, source: .fallback)
    static let fallbackLight = Self(red: 0.89, green: 0.90, blue: 0.92, source: .fallback)

    /// Relative luminance in sRGB [0, 1].
    var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    /// Matches Ice's brightness threshold (~0.65) for choosing white vs black
    /// foreground glyphs on top of the simulated menu bar strip.
    var isDark: Bool {
        luminance < 0.65
    }

    /// Soft-light bar material opacity matching Ice's LayoutBarStyle.
    var materialOverlayOpacity: Double {
        switch source {
        case .menuBarWindow: return 0.20
        case .desktopWallpaper: return 0.50
        case .displayComposite: return 0.18
        case .fallback: return 0.12
        }
    }

    static func resolved(captured: Self?, glyphLuminance: Double?, systemIsDark: Bool) -> Self {
        if let captured {
            if let glyphLuminance {
                if glyphLuminance >= 0.65 && captured.luminance > 0.70 {
                    return fallbackDark
                }
                if glyphLuminance <= 0.35 && captured.luminance < 0.30 {
                    return fallbackLight
                }
            }
            return captured
        }
        if let glyphLuminance {
            return glyphLuminance >= 0.50 ? fallbackDark : fallbackLight
        }
        return systemIsDark ? fallbackDark : fallbackLight
    }

    static func averageColor(from cgImage: CGImage, source: Source = .menuBarWindow) -> Self? {
        let width = 16
        let height = 4
        guard let bytes = rgbaBytes(from: cgImage, width: width, height: height) else { return nil }
        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var totalWeight = 0.0
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            let alpha = Double(bytes[offset + 3])
            guard alpha > 0 else { continue }
            let weight = alpha / 255.0
            sumR += min(1, Double(bytes[offset]) / alpha) * weight
            sumG += min(1, Double(bytes[offset + 1]) / alpha) * weight
            sumB += min(1, Double(bytes[offset + 2]) / alpha) * weight
            totalWeight += weight
        }
        guard totalWeight > 0 else { return nil }
        return Self(red: sumR / totalWeight, green: sumG / totalWeight, blue: sumB / totalWeight, source: source)
    }

    static func hasVisiblePixels(_ cgImage: CGImage) -> Bool {
        let width = min(max(1, cgImage.width), 64)
        let height = min(max(1, cgImage.height), 32)
        guard let bytes = rgbaBytes(from: cgImage, width: width, height: height) else { return false }
        for offset in stride(from: 3, to: bytes.count, by: 4) where bytes[offset] >= 16 {
            return true
        }
        return false
    }

    static func averageGlyphLuminance(of cgImages: [CGImage]) -> Double? {
        var weightedLum = 0.0
        var totalWeight = 0.0
        for cgImage in cgImages.prefix(16) {
            let width = min(max(1, cgImage.width), 48)
            let height = min(max(1, cgImage.height), 24)
            guard let bytes = rgbaBytes(from: cgImage, width: width, height: height) else { continue }
            for offset in stride(from: 0, to: bytes.count, by: 4) {
                let alpha = bytes[offset + 3]
                guard alpha >= 40 else { continue }
                let a = Double(alpha)
                let r = min(1, Double(bytes[offset]) / a)
                let g = min(1, Double(bytes[offset + 1]) / a)
                let b = min(1, Double(bytes[offset + 2]) / a)
                let weight = a / 255.0
                weightedLum += (0.2126 * r + 0.7152 * g + 0.0722 * b) * weight
                totalWeight += weight
            }
        }
        return totalWeight > 0 ? weightedLum / totalWeight : nil
    }

    private static func rgbaBytes(from cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        guard width > 0, height > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let drawn = bytes.withUnsafeMutableBytes { ptr -> Bool in
            guard let base = ptr.baseAddress,
                  let ctx = CGContext(data: base, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: colorSpace, bitmapInfo: bitmapInfo) else {
                return false
            }
            ctx.interpolationQuality = .medium
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? bytes : nil
    }
}
