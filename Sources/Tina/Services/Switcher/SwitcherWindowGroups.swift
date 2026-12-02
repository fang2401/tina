// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// A window-server ID is only an action target, never a saved identity. Use
/// exact, trimmed titles; a plausible substring is not evidence of identity.
struct SwitcherGroupMember: Codable, Hashable, Identifiable {
    let bundleIdentifier: String
    let title: String
    var id: Self { self }

    init?(bundleIdentifier: String, title: String) {
        let bundleIdentifier = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleIdentifier.isEmpty, bundleIdentifier.utf8.count <= 512,
              !title.isEmpty, title.utf8.count <= 4096 else { return nil }
        self.bundleIdentifier = bundleIdentifier
        self.title = title
    }

    static func uniqueTargets<T>(
        _ candidates: [T], identity: (T) -> Self
    ) -> [Self: T] {
        Dictionary(grouping: candidates, by: identity)
            .compactMapValues { $0.count == 1 ? $0[0] : nil }
    }
}

/// A partially successful AX batch is not evidence that a sibling cannot
/// match. Keep indeterminate readings distinct from explicitly excluded ones.
enum SwitcherGroupWindowReading: Equatable {
    case unreadable
    case ineligible
    case identified(SwitcherGroupMember)

    static func classify(bundleIdentifier: String, isWindow: Bool?, isFullscreen: Bool?,
                         title: String?) -> Self {
        guard let isWindow else { return .unreadable }
        guard isWindow else { return .ineligible }
        guard let isFullscreen else { return .unreadable }
        guard !isFullscreen else { return .ineligible }
        guard let title else { return .unreadable }
        guard let member = SwitcherGroupMember(bundleIdentifier: bundleIdentifier, title: title)
        else { return .ineligible }
        return .identified(member)
    }

    static func collect<T>(_ windows: [T], read: (T) -> Self) -> [(T, SwitcherGroupMember)]? {
        var identities: [(T, SwitcherGroupMember)] = []
        for window in windows {
            switch read(window) {
            case .unreadable: return nil
            case .ineligible: continue
            case .identified(let member): identities.append((window, member))
            }
        }
        return identities
    }

    static func confirm(_ expected: SwitcherGroupMember, read: () -> Self, isVisible: () -> Bool) -> Bool {
        read() == .identified(expected) && isVisible()
    }
}

struct SwitcherWindowGroup: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var members: [SwitcherGroupMember]

    init(id: UUID = UUID(), name: String = "", members: [SwitcherGroupMember] = []) {
        self.id = id
        self.name = name
        self.members = members
    }
}

/// The payload contains private window titles, so it never participates in
/// portable backup or import. Only explicit edits write it to UserDefaults.
enum SwitcherWindowGroups {
    static let maxGroups = 16
    static let maxMembers = 16
    static let maxNameLength = 80

    static func containsWindow(_ frame: CGRect, on display: CGRect,
                               scope: (bounds: [CGRect], targetIndex: Int)?) -> Bool {
        if let scope {
            return SwitcherSupport.displayIndex(showingMostOf: frame, displayBounds: scope.bounds) == scope.targetIndex
        }
        return display.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    static func sanitized(_ groups: [SwitcherWindowGroup]) -> [SwitcherWindowGroup] {
        var ids = Set<UUID>()
        return groups.prefix(maxGroups).compactMap { group in
            let name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= maxNameLength,
                  ids.insert(group.id).inserted else { return nil }
            var members = Set<SwitcherGroupMember>()
            let ordered = group.members.prefix(maxMembers).compactMap { stored -> SwitcherGroupMember? in
                guard let member = SwitcherGroupMember(bundleIdentifier: stored.bundleIdentifier,
                                                      title: stored.title),
                      members.insert(member).inserted else { return nil }
                return member
            }
            return SwitcherWindowGroup(id: group.id, name: name, members: ordered)
        }
    }

    static func decode(_ data: Data) -> [SwitcherWindowGroup] {
        guard !data.isEmpty, data.count <= 8 * 1024 * 1024,
              let groups = try? JSONDecoder().decode([SwitcherWindowGroup].self, from: data) else { return [] }
        return sanitized(groups)
    }

    static func encode(_ groups: [SwitcherWindowGroup]) -> Data? {
        try? JSONEncoder().encode(sanitized(groups))
    }

    static func moving<T>(_ values: [T], at index: Int, toward offset: Int) -> [T] {
        guard values.indices.contains(index), offset == -1 || offset == 1,
              values.indices.contains(index + offset) else { return values }
        var result = values
        result.swapAt(index, index + offset)
        return result
    }

    static func removing(_ member: SwitcherGroupMember, from group: SwitcherWindowGroup) -> SwitcherWindowGroup {
        var result = group
        result.members.removeAll { $0 == member }
        return result
    }

    /// Resolve immediately before each write: eligibility can change while a
    /// prior app raises a window. Start no more work after cancellation.
    static func visit<T>(_ group: SwitcherWindowGroup, isCurrent: () -> Bool,
                         resolve: (SwitcherGroupMember) -> T?, activate: (T) -> Void) {
        for member in group.members {
            guard isCurrent() else { return }
            guard let target = resolve(member) else { continue }
            guard isCurrent() else { return }
            activate(target)
        }
    }
}
