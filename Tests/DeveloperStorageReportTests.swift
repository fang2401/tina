// SPDX-License-Identifier: MIT

import Foundation

enum DeveloperStorageReportTests {
    static func run(_ suite: TestSuite) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        do {
            let repo = root.appendingPathComponent("checkout", isDirectory: true)
            let deps = repo.appendingPathComponent("node_modules", isDirectory: true)
            let build = root.appendingPathComponent("dist", isDirectory: true)
            try fm.createDirectory(at: deps, withIntermediateDirectories: true)
            try fm.createDirectory(at: build, withIntermediateDirectories: true)
            try Data("gitdir: missing".utf8).write(to: repo.appendingPathComponent(".git"))
            try Data("{}".utf8).write(to: repo.appendingPathComponent("package.json"))
            try Data(repeating: 7, count: 8192).write(to: deps.appendingPathComponent("dependency"))
            try Data([1]).write(to: build.appendingPathComponent("keep"))
            let tree = DeveloperWorktree.inspect(at: repo, roots: [root])
            let scan = DeveloperStorageScan.scan(roots: [root, root.appendingPathComponent("missing")],
                                                 cancelled: { false }, activity: { [] })
            let report = DeveloperStorageReport(scan: scan, trees: [tree])
            let strings = DeveloperStorageStrings(.zhHans)
            let all = report.text(strings: strings)
            let scoped = report.text(strings: strings, tree: tree, agent: "Codex")
            suite.expect(all.contains(build.path) && all.contains(strings.readOnly) && all.contains(strings.partial),
                         "include review-only items and incomplete results in the project report")
            suite.expect(scoped.contains(deps.path) && !scoped.contains(build.path) && scoped.contains("Codex")
                         && scoped.contains(strings.unknown) && scoped.contains(strings.download),
                         "worktree report contains only its artifacts and visible agent/status")
            suite.expect(!report.text(strings: strings, tree: tree).contains("Codex"),
                         "a disabled agent leaves no report metadata")
            let chosen = report.groups(in: tree.url).flatMap(\.items)
            suite.expect(chosen.count == 1 && chosen.first?.url.path == deps.path,
                         "worktree review cannot include other projects")
            let cancelled = DeveloperStorageReport.clean(chosen, cancelled: { true })
            suite.expect(cancelled.entries.isEmpty && fm.fileExists(atPath: deps.path), "cancel never moves files")
            let refused = DeveloperStorageReport.clean(scan.items, cancelled: { false }, validate: { _ in false },
                                                       move: { _ in suite.expect(false, "validation failed"); return nil })
            suite.expect(refused.skippedCount == 2, "skip changed and read-only items")
            let failed = DeveloperStorageReport.clean(chosen, cancelled: { false }, validate: { _ in true },
                                                      move: { _ in throw CocoaError(.fileWriteNoPermission) })
            suite.expect(failed.failedCount == 1 && fm.fileExists(atPath: deps.path), "no fallback deletion")
            let moved = DeveloperStorageReport.clean(scan.items, cancelled: { false }, validate: { _ in true }) { url in
                let dest = root.appendingPathComponent("simulatedTrash")
                try fm.moveItem(at: url, to: dest)
                return dest
            }
            suite.expect(moved.moved > 0 && moved.freed == 0 && moved.skippedCount == 1
                         && moved.entries.compactMap(\.revealableTrashURL).count == 1
                         && fm.fileExists(atPath: build.path), "record recoverable moves only for eligible items")
        } catch {
            suite.expect(false, "developer report fixture failed: \(error)")
        }
    }
}
