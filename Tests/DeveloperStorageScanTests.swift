// SPDX-License-Identifier: MIT

import Foundation

func testDeveloperStorageScan(_ suite: TestSuite) {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.resolvingSymlinksInPath()
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? fm.removeItem(at: root) }
    func path(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: false) }
    func write(_ name: String) throws {
        let file = path(name)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 78, count: 32_768).write(to: file)
    }
    do {
        for name in [".git/config", "Package.swift", ".build/arm64-apple-macosx/debug/description.json",
                     ".build/old-release-backup/debug/code.o", ".build/old-release-backup/private",
                     ".build/checkouts/lib/Package.swift", ".build/checkouts/lib/dist/data",
                     "web/.git", "web/package.json", "web/node_modules/lib/index.js",
                     "web/.next/server/output", "build/confidential", "dist/manual", "target/private",
                     "backup/node_modules/data", "python/__pycache__/source.py", ".venv/bin/python",
                     "secret/package.json", "secret/node_modules/.env", "cargo/Cargo.toml",
                     "cargo/target/debug/lib", "cargo/target/CACHEDIR.TAG"] { try write(name) }
        try write(".build/plugins/tool/dist/data")
        try write("DerivedData/Example/SourcePackages/package/dist/data")
        try write("DerivedData/Example/Build/Products/Debug/a.o")
        let plist = try PropertyListSerialization.data(fromPropertyList: ["WorkspacePath": path("App/App.xcodeproj").path],
                                                       format: .binary, options: 0)
        try plist.write(to: path("DerivedData/Example/info.plist"))
        try fm.linkItem(at: path("web/node_modules/lib/index.js"), to: path("web/node_modules/lib/hardlink.js"))
        try fm.createSymbolicLink(at: path("web/node_modules/lib/alias"), withDestinationURL: path("dist"))
        try fm.createSymbolicLink(at: path("alias"), withDestinationURL: path("web"))
        let scan = DeveloperStorageScan.scan(roots: [path("web"), root, root], cancelled: { false }, activity: { [] })
        suite.expect(scan.worktrees.count == 2 && !scan.incomplete, "root and nested checkout discovered once")
        suite.expect(scan.items.filter(\.canTrash).map(\.kind.rawValue).sorted()
            == ["cargo", "derivedData", "next", "nodeModules", "swiftPM"], "only known outputs with matching context are selectable")
        suite.expect(scan.items.count == 10, "excluded SwiftPM state, symlinks, ambiguous target and orphan dependencies")
        suite.expect(scan.items.filter { $0.kind == .unknown }.allSatisfy { !$0.canTrash }, "build and dist stay read-only")
        let xcode = scan.items.first { $0.kind == .derivedData }
        suite.expect(xcode?.url.lastPathComponent == "Build" && xcode?.project.lastPathComponent == "App",
                     "DerivedData keeps SourcePackages and attributes only build output")
        let isolated = DeveloperStorageScan.scan(roots: [path(".build"), path(".git")],
                                                cancelled: { false }, activity: { [] })
        suite.expect(isolated.items.isEmpty && isolated.incomplete, "no package discovery outside a selected output root")
        guard let node = scan.items.first(where: { $0.kind == .nodeModules && $0.canTrash }),
              let tree = node.worktree else { suite.expect(false, "missing node_modules"); return }
        suite.expect(tree.path == path("web").path && scan.worktrees[tree] == 3 * node.bytes,
                     "link metadata is excluded from the nested checkout")
        suite.expect(node.bytes == scan.items.first(where: { $0.kind == .next })?.bytes,
                     "hard links count once and a nested symlink never contributes its target's bytes")
        suite.expect(DeveloperStorageScan.canTrash(node, activity: { [] }), "unchanged, idle output passes")
        suite.expect(!DeveloperStorageScan.canTrash(node, activity: { nil }), "unknown activity fails closed")
        suite.expect(!DeveloperStorageScan.canTrash(node, activity: { [path("web/node_modules/lib/index.js").path] }),
                     "a newly active build prevents cleanup")
        let mutated = DeveloperStorageScan.canTrash(node, activity: {
            try? write("web/node_modules/lib/during-activity.js")
            return []
        })
        suite.expect(!mutated, "revalidate nested changes after the activity query finishes")
        try write("web/node_modules/lib/new.js")
        suite.expect(!DeveloperStorageScan.canTrash(node, activity: { [] }), "nested writes invalidate the scan")
        try fm.moveItem(at: node.url, to: path("web/original"))
        try write("web/node_modules/lib/index.js")
        suite.expect(!DeveloperStorageScan.canTrash(node, activity: { [] }), "a replacement at the same path is rejected")
        try write("retained/.git/config")
        try write("retained/.build/checkouts/dependency/dist/user-data")
        let retained = DeveloperStorageScan.scan(roots: [path("retained")], cancelled: { false }, activity: { [] })
        suite.expect(retained.items.isEmpty && retained.worktrees.values.first == node.bytes,
                     "retained package state contributes to space without becoming eligible for cleanup")
        try write("other/package.json")
        try write("other/.nuxt/nuxt.json")
        try write("other/.output/nitro.json")
        try write("other/.pytest_cache/CACHEDIR.TAG")
        try write("other/.pytest_cache/v/cache")
        try write("other/__pycache__/module.pyc")
        let other = DeveloperStorageScan.scan(roots: [path("other")], cancelled: { false }, activity: { [] })
        suite.expect(Set(other.items.filter(\.canTrash).map(\.kind)) == [.nuxt, .nuxtOutput, .pytestCache, .pythonCache],
                     "recognized Nuxt and Python output is available for explicit review")
        try write("nested/.git/config")
        try write("nested/sub/package.json")
        try write("nested/sub/node_modules/index.js")
        try write("nested/dist/checkout/.git/config")
        try write("nested/dist/checkout/package.json")
        try write("nested/dist/checkout/node_modules/index.js")
        let nested = DeveloperStorageScan.scan(roots: [path("nested")], cancelled: { false }, activity: { [] })
        suite.expect(nested.worktrees.count == 2 && nested.worktrees.values.allSatisfy { $0 == 2 * node.bytes }
                     && nested.items.filter(\.canTrash).count == 2, "an embedded checkout is measured separately")
        guard let sub = nested.items.first(where: { $0.project.lastPathComponent == "sub" }) else {
            suite.expect(false, "nested project is missing"); return
        }
        try write("nested/sub/.git/config")
        suite.expect(!DeveloperStorageScan.canTrash(sub, activity: { [] }), "new git boundary after review fails closed")
        try write("protected/dist/.build/checkouts/lib/.git/config")
        try write("protected/dist/.build/checkouts/lib/package.json")
        try write("protected/dist/.build/checkouts/lib/node_modules/index.js")
        let protected = DeveloperStorageScan.scan(roots: [path("protected")], cancelled: { false }, activity: { [] })
        suite.expect(protected.worktrees.isEmpty && protected.items.map(\.kind) == [.unknown],
                     "package checkouts within an output folder are measured but never offered for cleanup")
        let incomplete = DeveloperStorageScan.scan(roots: [path("alias"), path("missing")],
                                                    cancelled: { false }, activity: { [] })
        suite.expect(incomplete.incomplete && incomplete.items.isEmpty, "missing and symlink roots stay out of scope")
        let cancelled = DeveloperStorageScan.scan(roots: [root], cancelled: { true }, activity: { [] })
        suite.expect(cancelled.items.isEmpty, "cancellation stops discovery")
    } catch {
        suite.expect(false, "developer storage fixture: \(error)")
    }
}
