// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

extension QuickLauncherContract {
    enum ScreenshotWorkspaceAction {
        static func showMenu() { events.append("workspace.menu") }
    }
}

extension QuickLauncherContract.Spy {
    var hasActiveCapture: Bool { QuickLauncherContract.events.contains("capturing") }
}

extension QuickLauncherContract.QuickLauncherService {
    static var isAvailable: Bool { AppFeature.quickLauncher.isAvailable(in: QuickLauncherContract.ReviewDefaults.current) }
}

func screenshotSecondaryEntryTests(_ suite: TestSuite) {
    typealias Launcher = QuickLauncherContract
    let domain = "com.tina.tests.screenshot-secondary.\(UUID())"
    let defaults = UserDefaults(suiteName: domain)!
    let previous = Launcher.ReviewDefaults.current
    Launcher.ReviewDefaults.current = defaults
    defer {
        Launcher.ReviewDefaults.current = previous
        Launcher.events.removeAll()
        defaults.removePersistentDomain(forName: domain)
    }
    defaults.set(true, forKey: AppFeature.quickLauncher.availabilityKey)
    defaults.set(true, forKey: AppFeature.screenshot.availabilityKey)
    let launcher = Launcher.Launcher()
    Launcher.events.removeAll()
    launcher.run(.screenshotWorkspace)
    Launcher.DispatchQueue.main.drain()
    suite.expect(Launcher.events == ["hide", "workspace.menu"], "workspace opens once without capturing")
    Launcher.events = ["capturing"]
    launcher.run(.screenshotWorkspace)
    Launcher.DispatchQueue.main.drain()
    suite.expect(Launcher.events == ["capturing", "hide"], "active capture blocks the menu")
    for feature in [AppFeature.screenshot, .quickLauncher] {
        Launcher.events.removeAll()
        launcher.run(.screenshotWorkspace)
        defaults.set(false, forKey: feature.availabilityKey)
        Launcher.DispatchQueue.main.drain()
        suite.expect(Launcher.events == ["hide"], "removing \(feature) during dismissal blocks the menu")
        defaults.set(true, forKey: feature.availabilityKey)
    }

    let tool = RadialMenuTool.screenshotWorkspace
    suite.expect(tool.isRunnable(isFeatureAvailable: { $0 == .screenshot })
                 && !tool.isRunnable(isFeatureAvailable: { $0 != .screenshot }),
                 "workspace slice follows screenshot availability alone")
    suite.expect(tool.id != RadialMenuTool.screenshot.id && tool.symbolName != RadialMenuTool.screenshot.symbolName,
                 "workspace has its own saved ID and symbol")
    suite.expect(NotchControlShortcut.shortcuts(for: [.music, .volume, .screenshot, .timer])
                 == [.control(.screenshot), .workspace, .control(.timer)], "workspace follows capture in the rail")
    suite.expect(NotchControlShortcut.shortcuts(for: [.timer]) == [.control(.timer)],
                 "hidden screenshot control leaves no workspace tile")
    suite.expect(AppLanguage.allCases.allSatisfy { !ScreenshotWorkspaceEntry.title($0).isEmpty },
                 "every language names the workspace")
}
