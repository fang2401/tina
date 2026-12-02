// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics

/// A selection from the published AX windows on one display. This feature
/// never sends Space shortcuts, restores hidden/minimized windows, moves
/// frames, or uses the switcher's ordinary cross-Space activation path.
enum SwitcherWindowGroupActions {
    struct Choice: Identifiable {
        let id: SwitcherGroupMember
        let appName: String
    }

    struct Context {
        let windowIDs: [pid_t: [AXUIElement: CGWindowID]]
        let displayBounds: CGRect
        let scope: WindowEnumerator.DisplayScope?

        init(inventory: WindowEnumerator.WindowList, displayBounds: CGRect, scope: WindowEnumerator.DisplayScope?) {
            var windowIDs: [pid_t: [AXUIElement: CGWindowID]] = [:]
            for item in inventory.items {
                guard let id = item.windowID, let element = inventory.accessibilityElements[id],
                      item.pid == item.windowOwnerPID, !item.isFullscreen,
                      !item.isMinimized, !item.isAppHidden else { continue }
                windowIDs[item.pid, default: [:]][element] = id
            }
            self.windowIDs = windowIDs
            self.displayBounds = displayBounds
            self.scope = scope
        }
    }

    private struct Target {
        let choice: Choice
        let id: CGWindowID?
        let pid: pid_t
        let window: AXUIElement
        let app: AXUIElement
    }

    private static let queue = DispatchQueue(label: "com.tina.switcher.window-groups", qos: .userInitiated)
    private static let perAppBudget: TimeInterval = 0.25
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static var appRules: [String: SwitcherAppRule] {
        SwitcherAppRule.rules(storedValue: UserDefaults.standard.dictionary(forKey: DefaultsKey.switcherAppRules))
    }

    static func choices(in context: Context, isAllowed: @escaping () -> Bool,
                        completion: @escaping ([Choice]?) -> Void) {
        queue.async {
            let matches = targets(in: context, bundle: nil, deadline: now + 2, isCurrent: isAllowed)
            let choices = matches?.values.map(\.choice).sorted {
                let appOrder = $0.appName.localizedStandardCompare($1.appName)
                if appOrder != .orderedSame { return appOrder == .orderedAscending }
                let titleOrder = $0.id.title.localizedStandardCompare($1.id.title)
                if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
                return $0.id.bundleIdentifier < $1.id.bundleIdentifier
            }
            DispatchQueue.main.async { completion(isAllowed() ? choices : nil) }
        }
    }

    static func activate(_ group: SwitcherWindowGroup, in context: Context,
                         isAllowed: @escaping () -> Bool) {
        let guardForInput = SwitcherActivationWriteGuard()
        let center = NSWorkspace.shared.notificationCenter
        let spaceObservation = center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                  object: nil, queue: nil) { _ in guardForInput.invalidate() }
        let screenObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil,
            queue: nil) { _ in guardForInput.invalidate() }
        queue.async {
            defer {
                center.removeObserver(spaceObservation)
                NotificationCenter.default.removeObserver(screenObservation)
            }
            let deadline = now + 4
            func isCurrent() -> Bool { guardForInput.isActive && now < deadline && isAllowed() }
            SwitcherWindowGroups.visit(group, isCurrent: isCurrent, resolve: { member in
                targets(in: context, bundle: member.bundleIdentifier,
                        deadline: deadline, isCurrent: isCurrent)?[member]
            }, activate: { target in
                let writeDeadline = min(deadline, now + perAppBudget)
                func ready(_ element: AXUIElement) -> Bool {
                    isCurrent() && AXWindowResolver.prepareForRequest(element, deadline: writeDeadline)
                }
                guard let id = target.id, isCurrent() else { return }
                let liveBundle = DispatchQueue.main.sync { () -> String? in
                    guard let app = NSRunningApplication(processIdentifier: target.pid),
                          !app.isTerminated, !app.isHidden, app.activationPolicy == .regular else { return nil }
                    return app.bundleIdentifier
                }
                var ownerPID: pid_t = 0
                // The app and window must still be the published objects we
                // selected, with the same fresh identity and visible CG ID.
                guard let liveBundle, !SwitcherSupport.hidesApp(bundleIdentifier: liveBundle, appRules: appRules),
                      isCurrent(),
                      AXUIElementGetPid(target.window, &ownerPID) == .success, ownerPID == target.pid,
                      publishedWindows(of: target.app, deadline: writeDeadline)?.contains(target.window) == true,
                      SwitcherGroupWindowReading.confirm(target.choice.id, read: {
                          readWindow(target.window, bundleIdentifier: liveBundle, deadline: writeDeadline)
                      }, isVisible: {
                          isCurrent() && onscreenWindows(in: context)?[target.pid]?.contains(id) == true
                      }),
                      ready(target.window),
                      AXUIElementPerformAction(target.window, kAXRaiseAction as CFString) == .success else { return }
                // Make the exact, already-raised window the main one before
                // making its owner frontmost. Never activate an app fallback.
                guard ready(target.window),
                      AXUIElementSetAttributeValue(target.window, kAXMainAttribute as CFString, kCFBooleanTrue) == .success,
                      ready(target.app),
                      AXUIElementSetAttributeValue(target.app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) == .success,
                      ready(target.window) else { return }
                AXUIElementSetAttributeValue(target.window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            })
        }
    }

    private static func targets(in context: Context, bundle: String?, deadline: TimeInterval,
                                isCurrent: () -> Bool) -> [SwitcherGroupMember: Target]? {
        guard isCurrent(), let visible = onscreenWindows(in: context) else { return nil }
        let rules = appRules
        let apps = DispatchQueue.main.sync { WindowEnumerator.runningApplications() }.filter { app in
            app.isRegular && app.pid != ProcessInfo.processInfo.processIdentifier
                && app.bundleIdentifier != nil && (bundle == nil || app.bundleIdentifier == bundle)
                && !SwitcherSupport.hidesApp(bundleIdentifier: app.bundleIdentifier, appRules: rules)
                && visible[app.pid] != nil
        }
        var matches: [Target] = []
        var unreadableBundles = Set<String>()
        for app in apps {
            guard isCurrent(), now < deadline else { return nil }
            guard let bundleIdentifier = app.bundleIdentifier, let ids = visible[app.pid] else { continue }
            // Comparing AX references preserves the existing inventory's
            // correlation. Unindexed windows can veto an ambiguous match,
            // but are never acted on, even if their title looks right.
            if let candidates = publishedTargets(app: app, bundleIdentifier: bundleIdentifier, visible: ids,
                                                 knownIDs: context.windowIDs[app.pid] ?? [:],
                                                 deadline: min(deadline, now + perAppBudget)) {
                matches.append(contentsOf: candidates)
            } else {
                // Even a different running instance can make the title ambiguous.
                unreadableBundles.insert(bundleIdentifier)
            }
        }
        return SwitcherGroupMember.uniqueTargets(matches, identity: { $0.choice.id })
            .filter { $0.value.id != nil && !unreadableBundles.contains($0.key.bundleIdentifier) }
    }

    private static func publishedTargets(app: WindowEnumerator.AppSnapshot, bundleIdentifier: String,
                                         visible: Set<CGWindowID>, knownIDs: [AXUIElement: CGWindowID],
                                         deadline: TimeInterval) -> [Target]? {
        let appElement = AXUIElementCreateApplication(app.pid)
        guard let windows = publishedWindows(of: appElement, deadline: deadline) else { return nil }
        var seen = Set<AXUIElement>()
        let candidates = windows.filter { window in
            guard seen.insert(window).inserted else { return false }
            return knownIDs[window].map(visible.contains) ?? true
        }
        return SwitcherGroupWindowReading.collect(candidates) {
            readWindow($0, bundleIdentifier: bundleIdentifier, deadline: deadline)
        }?.map { window, identity in
            Target(choice: Choice(id: identity, appName: app.localizedName ?? bundleIdentifier),
                   id: knownIDs[window], pid: app.pid, window: window, app: appElement)
        }
    }

    private static func publishedWindows(of app: AXUIElement, deadline: TimeInterval) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXWindowResolver.prepareForRequest(app, deadline: deadline),
              AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success
        else { return nil }
        return value as? [AXUIElement]
    }

    private static func readWindow(_ window: AXUIElement, bundleIdentifier: String,
                                   deadline: TimeInterval) -> SwitcherGroupWindowReading {
        var values: CFArray?
        let attributes = [kAXRoleAttribute, "AXFullScreen", kAXTitleAttribute] as CFArray
        guard AXWindowResolver.prepareForRequest(window, deadline: deadline),
              AXUIElementCopyMultipleAttributeValues(window, attributes, [], &values) == .success,
              let fields = values as? [Any], fields.count == 3 else { return .unreadable }
        // With options [], an individual value may be CFNull or an AXError
        // wrapped as AXValue even though the batch itself returned success.
        let isWindow = (fields[0] as? String).map { $0 == kAXWindowRole }
        let fullscreen: Bool? = CFGetTypeID(fields[1] as CFTypeRef) == CFBooleanGetTypeID()
            ? fields[1] as? Bool : nil
        return .classify(bundleIdentifier: bundleIdentifier, isWindow: isWindow,
                         isFullscreen: fullscreen, title: fields[2] as? String)
    }

    private static func onscreenWindows(in context: Context) -> [pid_t: Set<CGWindowID>]? {
        // Public proof of visibility; window titles come only from the existing
        // Accessibility grant, not screen recording or window-server names.
        guard let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                   kCGNullWindowID) as? [[String: Any]] else { return nil }
        var result: [pid_t: Set<CGWindowID>] = [:]
        let scope = context.scope.map { (bounds: $0.bounds, targetIndex: $0.targetIndex) }
        for row in rows {
            guard (row[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let owner = (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let id = (row[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  SwitcherWindowGroups.containsWindow(frame, on: context.displayBounds, scope: scope)
            else { continue }
            result[owner, default: []].insert(id)
        }
        return result
    }
}
