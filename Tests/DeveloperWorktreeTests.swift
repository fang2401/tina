// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

enum DeveloperWorktreeTests {
    static func run(_ suite: TestSuite) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let main = root.appendingPathComponent("repo", isDirectory: true)
        let linked = root.appendingPathComponent("linked", isDirectory: true)
        let other = root.appendingPathComponent("other/repo", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        func git(_ args: String...) {
            let result = BoundedProcessRunner.run("/usr/bin/git", ["-C", main.path, "-c", "user.name=Fixture",
                "-c", "user.email=fixture@example.org"] + args, timeout: 10, maxOutputBytes: 512,
                environment: ["PATH": "/usr/bin:/bin", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null"])
            suite.expect(result.status == 0, "git fixture: \(String(decoding: result.output, as: UTF8.self))")
        }
        func inspect(_ url: URL) -> DeveloperWorktree { DeveloperWorktree.inspect(at: url, roots: [root]) }

        do {
            try fm.createDirectory(at: main, withIntermediateDirectories: true)
            git("init", "-b", "main")
            git("init", "-b", "main", other.path)
            let file = main.appendingPathComponent("tracked")
            try Data("original".utf8).write(to: file)
            git("add", "tracked")
            git("commit", "-m", "initial")
            git("worktree", "add", "--detach", "--lock", linked.path)
            let index = main.appendingPathComponent(".git/index")
            let before = try Data(contentsOf: index)
            let primary = inspect(main)
            suite.expect(primary.main && primary.branch == "main" && primary.dirty == false
                         && primary.modified != nil, "main worktree with a clean index")
            let detached = inspect(linked)
            suite.expect(detached.detached && detached.locked && !detached.main && detached.dirty == false,
                         "locked worktree in detached HEAD state")
            suite.expect(primary.repository == detached.repository && primary.repository != inspect(other).repository,
                         "repository identity uses the common git directory, never a display name")
            let external = DeveloperWorktree.inspect(at: linked, roots: [linked])
            suite.expect(external.invalid && external.dirty == nil && external.repository == linked,
                         "linked metadata outside the approved roots stays unknown")
            try Data("modified".utf8).write(to: file)
            suite.expect(inspect(main).dirty == true, "tracked changes are visible")
            let after = try Data(contentsOf: index)
            suite.expect(before == after, "inspection leaves the index unchanged")
            try Data().write(to: linked.appendingPathComponent("untracked"))
            suite.expect(inspect(linked).dirty == true, "untracked files are visible")
            git("config", "filter.fixture.clean", "false")
            suite.expect(inspect(main).dirty == nil, "repositories with local filters require manual review")
            try Data("gitdir: ../missing".utf8).write(to: linked.appendingPathComponent(".git"))
            suite.expect(inspect(linked).invalid, "a dangling gitdir cannot be treated as clean")
            let alias = root.appendingPathComponent("alias", isDirectory: true)
            try fm.createSymbolicLink(at: alias, withDestinationURL: main)
            suite.expect(inspect(alias).invalid, "metadata reached through a symlink stays unknown")
        } catch {
            suite.expect(false, "Git worktree fixture failed: \(error)")
        }
    }
}
