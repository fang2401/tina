// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

enum SwitcherWindowGroupTests {
    static func run(_ suite: TestSuite) {
        let first = SwitcherGroupMember(bundleIdentifier: "com.example.editor", title: " Plan ")!
        let missing = SwitcherGroupMember(bundleIdentifier: "com.example.editor", title: "Old draft")!
        let duplicate = SwitcherGroupMember(bundleIdentifier: "com.example.terminal", title: "Build")!
        let last = SwitcherGroupMember(bundleIdentifier: "com.example.browser", title: "Build")!

        suite.expect(first.title == "Plan" && SwitcherGroupMember(bundleIdentifier: "", title: "Plan") == nil
                     && SwitcherGroupMember(bundleIdentifier: "com.example.editor", title: "\n") == nil,
                     "only a named application and a real title can identify a group member")

        let group = SwitcherWindowGroup(name: " Delivery ", members: [first, missing, duplicate, last, first])
        let second = SwitcherWindowGroup(name: "Other project")
        let encoded = SwitcherWindowGroups.encode([group, second, group])
        let groups = encoded.map(SwitcherWindowGroups.decode) ?? []
        suite.expect(groups.map(\.id) == [group.id, second.id] && groups.map(\.name) == ["Delivery", "Other project"],
                     "named groups keep identity and order through persistence, with no duplicate IDs")
        suite.expect(groups.first?.members == [first, missing, duplicate, last],
                     "member order survives persistence and repeated identities are removed")
        suite.expect(SwitcherWindowGroups.decode(Data("not valid".utf8)).isEmpty
                     && SwitcherWindowGroups.sanitized([.init(name: " ")]).isEmpty,
                     "corrupt storage and blank group names do not produce usable entries")
        let many = (0..<32).map { SwitcherWindowGroup(name: "Project \($0)") }
        suite.expect(SwitcherWindowGroups.sanitized(many).count == SwitcherWindowGroups.maxGroups,
                     "persisted groups are bounded")
        let manyMembers = (0..<32).compactMap { SwitcherGroupMember(bundleIdentifier: "app", title: "\($0)") }
        suite.expect(SwitcherWindowGroups.sanitized([.init(name: "Project", members: manyMembers)])
            .first?.members == Array(manyMembers.prefix(SwitcherWindowGroups.maxMembers)),
                     "group size is bounded without reordering")
        suite.expect(SwitcherWindowGroups.moving(groups, at: 1, toward: -1).map(\.id) == [second.id, group.id]
                     && SwitcherWindowGroups.moving(groups, at: 0, toward: -1) == groups,
                     "group order can be edited without wrapping or losing members")

        guard let delivery = groups.first else { return }
        let edited = SwitcherWindowGroups.removing(missing, from: delivery)
        suite.expect(edited.id == delivery.id && edited.members == [first, duplicate, last],
                     "removing a missing placeholder edits only that identity")
        let reordered = SwitcherWindowGroups.moving(edited.members, at: 1, toward: 1)
        suite.expect(reordered == [first, last, duplicate], "member reorder does not rename or drop identities")
        suite.expect(SwitcherWindowGroups.encode(groups.filter { $0.id != delivery.id })
            .map(SwitcherWindowGroups.decode) == [second], "deleting a group preserves the other group")

        func identity(_ candidates: [(SwitcherGroupMember, Int)]) -> [SwitcherGroupMember: (SwitcherGroupMember, Int)] {
            SwitcherGroupMember.uniqueTargets(candidates, identity: { $0.0 })
        }
        var candidates = identity([(duplicate, 11), (first, 5), (duplicate, 12), (last, 7)])
        suite.expect(candidates[first]?.1 == 5 && candidates[duplicate] == nil && candidates[last]?.1 == 7,
                     "same app and title is ambiguous but different apps with the same title are independent")
        let similar = SwitcherGroupMember(bundleIdentifier: first.bundleIdentifier, title: "Plan (2)")!
        suite.expect(identity([(similar, 43)])[first] == nil, "a similar title is not accepted")
        var visited: [Int] = []
        SwitcherWindowGroups.visit(delivery, isCurrent: { true }, resolve: { candidates[$0]?.1 }, activate: {
            visited.append($0)
            // Newly reopened window id; identities, not IDs, are persisted.
            if $0 == 5 { candidates[last] = (last, 57) }
        })
        suite.expect(visited == [5, 57], "activation re-resolves in saved order and skips missing or ambiguous windows")
        var isCurrent = true
        visited = []
        SwitcherWindowGroups.visit(delivery, isCurrent: { isCurrent }, resolve: { member in
            if member == first { isCurrent = false }
            return candidates[member]?.1
        }, activate: { visited.append($0) })
        suite.expect(visited.isEmpty, "scope change while resolving cancels the pending write")

        var routingGeneration: UInt64 = 7
        let groupGeneration = routingGeneration
        visited = []
        SwitcherWindowGroups.visit(delivery, isCurrent: { routingGeneration == groupGeneration },
                                   resolve: { candidates[$0]?.1 }, activate: {
            visited.append($0)
            routingGeneration += 1 // A newer Switcher shortcut supersedes this group.
        })
        suite.expect(visited == [5], "a new Switcher gesture prevents later group members from raising")

        let firstDisplay = CGRect(x: 0, y: 0, width: 1200, height: 1000)
        let secondDisplay = CGRect(x: 1200, y: 0, width: 1200, height: 600)
        let spanning = CGRect(x: 875, y: 200, width: 700, height: 700)
        let displays = [firstDisplay, secondDisplay]
        suite.expect(SwitcherWindowGroups.containsWindow(spanning, on: firstDisplay, scope: (displays, 0))
                     && !SwitcherWindowGroups.containsWindow(spanning, on: secondDisplay, scope: (displays, 1)),
                     "a scoped group assigns a spanning window to the display with the greatest overlap")
        suite.expect(SwitcherWindowGroups.containsWindow(spanning, on: secondDisplay, scope: nil)
                     && !SwitcherWindowGroups.containsWindow(spanning, on: firstDisplay, scope: nil),
                     "without a display filter the group uses the panel display and window midpoint")

        func reading(_ title: String?, bundle: String = first.bundleIdentifier,
                     role: Bool? = true, fullscreen: Bool? = false) -> SwitcherGroupWindowReading {
            .classify(bundleIdentifier: bundle, isWindow: role, isFullscreen: fullscreen, title: title)
        }
        suite.expect(SwitcherGroupWindowReading.collect([0, 1]) { window in
            // Two siblings share the title; the batch's second title slot
            // contains an AX error rather than the duplicate title.
            reading(window == 0 ? "Plan" : nil)
        } == nil, "an unreadable same-bundle sibling vetoes apparent title uniqueness")
        suite.expect(SwitcherGroupWindowReading.collect([0, 1]) { window in
            reading("Plan", role: window == 0 ? true : nil)
        } == nil, "an unreadable role cannot prove a sibling is not a window")
        suite.expect(reading("Plan", fullscreen: nil) == .unreadable
                     && SwitcherGroupWindowReading.collect([0, 1]) { window in
                         reading("Plan", fullscreen: window == 0 ? false : nil)
                     } == nil, "indeterminate fullscreen state is never eligible or silently skipped")
        suite.expect(SwitcherGroupWindowReading.collect([0, 1, 2]) { window in
            switch window {
            case 1: return reading(nil, role: false, fullscreen: nil)
            case 2: return reading(nil, fullscreen: true)
            default: return reading("Plan")
            }
        }?.map(\.1) == [first], "only known-ineligible nonwindow or fullscreen entries can be skipped")

        var fresh = reading("Plan")
        var visible = true
        var writes = 0
        func attemptWrite() {
            if SwitcherGroupWindowReading.confirm(first, read: { fresh }, isVisible: { visible }) { writes += 1 }
        }
        attemptWrite()
        fresh = reading("Retitled")
        attemptWrite()
        fresh = reading("Plan", bundle: "com.example.other-app")
        attemptWrite()
        fresh = reading("Plan", fullscreen: nil)
        attemptWrite()
        fresh = reading("Plan")
        visible = false
        attemptWrite()
        suite.expect(writes == 1, "fresh title, application, fullscreen and visible identity are required for a write")

        let groupKey = DefaultsKey.switcherWindowGroups
        suite.expect(SettingsBackupSupport.machineStateKeys.contains(groupKey)
                     && !SettingsBackupSupport.exportKeys().contains(groupKey)
                     && !SettingsBackupSupport.keysToClear(whenImporting: [groupKey: Data()]).contains(groupKey),
                     "portable exports and reloads exclude private group identities")

        func source(_ path: String) -> String {
            (try? String(contentsOfFile: "Sources/Tina/\(path)", encoding: .utf8)) ?? ""
        }
        let settings = source("UI/Settings/SwitcherSettings.swift")
        let panel = source("UI/Switcher/SwitcherView.swift")
        let switcher = source("Services/Switcher/AppSwitcher.swift")
        let actions = source("Services/Switcher/SwitcherWindowGroupActions.swift")
        suite.expect(settings.contains("SwitcherWindowGroupSettings()")
                     && panel.contains("SwitcherWindowGroupShelf(groups: groups, activate: switcher.activateWindowGroup)"),
                     "settings and all switcher layouts both expose the feature")
        suite.expect(switcher.contains("showsWindowGroupShelf, tapIsWanted")
                     && switcher.contains("sessionScope != .frontmostApp")
                     && switcher.contains("windowInventory.windowGroupContext"),
                     "group activation is a separate click entry point with switcher availability and inventory guards")
        let groupActivation = switcher.components(separatedBy: "func activateWindowGroup").dropFirst().first?
            .components(separatedBy: "func commitSession").first ?? ""
        suite.expect(groupActivation.contains("let generation = sessionOrigin?.generation")
                     && groupActivation.contains("self.sessionStartGeneration == generation"),
                     "the production write guard compares the initiating group's generation against the live tap generation")
        suite.expect(groupActivation.contains("scope: sessionOrigin?.displayScope")
                     && actions.contains("SwitcherWindowGroups.containsWindow(frame"),
                     "group activation uses the same captured display restriction as the current Switcher session")
        suite.expect(actions.contains("SwitcherSupport.hidesApp(bundleIdentifier: app.bundleIdentifier")
                     && actions.contains("SwitcherSupport.hidesApp(bundleIdentifier: liveBundle"),
                     "the group chooser and the final target revalidation honor hidden app rules")
        suite.expect(actions.contains(".optionOnScreenOnly") && actions.contains("kAXRaiseAction")
                     && actions.contains("activeSpaceDidChangeNotification")
                     && actions.contains("publishedWindows(of: target.app")
                     && actions.contains("SwitcherGroupWindowReading.confirm(target.choice.id")
                     && !actions.contains("SpaceHop.")
                     && !actions.contains("WindowActivator.activate(")
                     && !actions.contains("AXWindowResolver.windowID("),
                     "the group path verifies onscreen scope and does not use normal cross-Space activation")
    }
}
