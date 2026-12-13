// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

enum ScreenshotNamingTests {
    static func run(_ suite: TestSuite) {
        let source = ScreenshotNaming(app: "Editor", title: "Draft/Final:1")
        func name(_ pattern: String, title: Bool = false) -> String {
            ScreenshotSupport.expandFileNamePattern(pattern, date: Date(timeIntervalSince1970: 0),
                                                    number: 8, source: source, allowTitle: title)
        }
        suite.expect(name("%app %title %##", title: true) == "Editor Draft-Final-1 08",
                     "source tokens compose with the existing sequence")
        suite.expect(name("%app %title") == "Editor -", "revoking permission hides even an existing snapshot")
        suite.expect(name("Shot-%#") == "Shot-8", "no implicit source suffix")
        suite.expect(ScreenshotNaming.empty.expand("%app_%title", allowTitle: true) == "-_-",
                     "missing sources never use a live window")
        let literal = ScreenshotNaming(app: "%title", title: "%app %year %#")
        suite.expect(literal.expand("%app %title", allowTitle: true) == "%title %app %year %#",
                     "source values cannot recursively expand tokens")
        suite.expect(name("..") == "-", "dot components cannot escape the output folder")
        suite.expect(name("a/b:c\n\u{0}d") == "a-b-c--d", "control characters and separators are removed")
        let long = name(String(repeating: "图", count: 200))
        suite.expect(!long.isEmpty && long.utf8.count <= 220 && long.allSatisfy { $0 == "图" },
                     "UTF-8 truncation leaves space for extension and collision suffix")
        checkMetadata(suite)
        typealias Feedback = ScreenshotNaming.Feedback
        suite.expect(Feedback.success(silent: false, sound: false) == .hud, "default confirmation")
        suite.expect(Feedback.success(silent: false, sound: true) == .hudAndSound, "opt-in sound")
        suite.expect(Feedback.success(silent: true, sound: true) == .silent, "silent suppresses both")
    }

    private static func checkMetadata(_ suite: TestSuite) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try Data().write(to: url, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: url) }
            func marked(_ key: String) -> Bool {
                getxattr(url.path, "com.apple.metadata:" + key, nil, 0, 0, XATTR_NOFOLLOW) > 0
            }
            ScreenshotSupport.markAsScreenCapture(url, includeCreator: false)
            suite.expect(marked("kMDItemIsScreenCapture"), "classification survives metadata opt-out")
            suite.expect(!marked("kMDItemCreator"), "creator is opt-in")
            ScreenshotSupport.markAsScreenCapture(url, includeCreator: true)
            suite.expect(marked("kMDItemCreator"), "opt-in writes creator metadata")
        } catch {
            suite.expect(false, "could not create synthetic metadata fixture")
        }
    }
}
