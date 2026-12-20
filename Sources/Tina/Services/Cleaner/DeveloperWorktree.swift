// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads only worktrees the scanner found. In particular we never enumerate
/// a repository's registered checkouts to discover new roots.
struct DeveloperWorktree {
    let url: URL
    let repository: URL
    let branch: String?
    let detached: Bool
    let main: Bool
    let locked: Bool
    let dirty: Bool?
    let modified: Date?
    let invalid: Bool

    static func inspect(at url: URL, roots: [URL]) -> Self {
        let unknown = Self(url: url, repository: url, branch: nil, detached: false, main: false,
                           locked: false, dirty: nil, modified: nil, invalid: true)
        let fm = FileManager.default
        let roots = roots.map { $0.standardizedFileURL.path }
        func allowed(_ path: URL) -> Bool {
            guard let root = roots.first(where: { path.path == $0 || path.path.hasPrefix($0 + "/") }),
                  path.resolvingSymlinksInPath().path == path.path else { return false }
            var source = stat(), destination = stat()
            return lstat(root, &source) == 0 && lstat(path.path, &destination) == 0
                && source.st_dev == destination.st_dev
        }
        func line(_ file: URL) -> String? {
            guard allowed(file),
                  let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true, let size = values.fileSize, size <= 8192,
                  let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            let value = text.trimmingCharacters(in: .newlines)
            return value.isEmpty || value.contains("\n") ? nil : value
        }

        let marker = url.appendingPathComponent(".git")
        guard allowed(marker) else { return unknown }
        let git, common: URL
        let main = (try? marker.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        if main {
            git = marker
            common = marker
            guard !fm.fileExists(atPath: git.appendingPathComponent("commondir").path) else { return unknown }
        } else {
            guard let link = line(marker), link.hasPrefix("gitdir: ") else { return unknown }
            git = URL(fileURLWithPath: String(link.dropFirst(8)), isDirectory: true,
                      relativeTo: url).standardizedFileURL
            guard allowed(git), let parent = line(git.appendingPathComponent("commondir")),
                  let back = line(git.appendingPathComponent("gitdir")),
                  URL(fileURLWithPath: back, relativeTo: git).standardizedFileURL.path == marker.path
            else { return unknown }
            common = URL(fileURLWithPath: parent, isDirectory: true, relativeTo: git).standardizedFileURL
            guard allowed(common), git.deletingLastPathComponent().path == common.path + "/worktrees"
            else { return unknown }
        }

        let head = git.appendingPathComponent("HEAD")
        guard let ref = line(head), allowed(common.appendingPathComponent("objects")),
              allowed(common.appendingPathComponent("refs")) else { return unknown }
        let detached = [40, 64].contains(ref.count) && ref.allSatisfy(\.isHexDigit)
        let prefix = "ref: refs/heads/"
        guard detached || (ref.hasPrefix(prefix) && ref.count > prefix.count) else { return unknown }
        let index = git.appendingPathComponent("index")
        let activity = [index, head, git.appendingPathComponent("logs/HEAD")].compactMap {
            allowed($0) ? try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate : nil
        }.max()
        let config = common.appendingPathComponent("config")
        let safe = allowed(config) && (!fm.fileExists(atPath: index.path) || allowed(index))
            && (try? config.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            && !fm.fileExists(atPath: common.appendingPathComponent("objects/info/alternates").path)
        let dirty = safe ? status(url: url, git: git, config: config) : nil
        let repository = common.lastPathComponent == ".git" ? common.deletingLastPathComponent() : common
        return Self(url: url, repository: URL(fileURLWithPath: repository.path, isDirectory: true),
                    branch: detached ? nil : String(ref.dropFirst(prefix.count)), detached: detached,
                    main: main, locked: !main && fm.fileExists(atPath: git.appendingPathComponent("locked").path),
                    dirty: dirty, modified: activity, invalid: dirty == nil)
    }

    // /usr/bin/git is a shim that may show an install prompt without developer tools.
    private static let hasTools = BoundedProcessRunner.run("/usr/bin/xcode-select", ["-p"],
                                                           timeout: 2, maxOutputBytes: 0).status == 0

    /// Status can run a repository's clean filters and filesystem monitor.
    /// Refuse custom filters, includes and alternate config before asking Git.
    /// Optional locks must stay off: status otherwise refreshes the index.
    private static func status(url: URL, git: URL, config: URL) -> Bool? {
        guard hasTools, let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil),
              !volumes.contains(where: { $0.path.hasPrefix(url.path + "/") }) else { return nil }
        let environment = ["PATH": "/usr/bin:/bin", "GIT_CONFIG_NOSYSTEM": "1",
                           "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0",
                           "GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": ""]
        let keys = BoundedProcessRunner.run("/usr/bin/git", ["-C", "/", "config", "--file", config.path,
            "--no-includes", "--name-only", "--null", "--list"], timeout: 2, maxOutputBytes: 65536,
            environment: environment)
        guard keys.status == 0, keys.output.count < 65536,
              let names = String(data: keys.output, encoding: .utf8) else { return nil }
        let unsafe = ["include.", "includeif.", "filter.", "extensions.", "core.worktree",
                      "core.excludesfile", "core.attributesfile", "core.fsmonitor"]
        for key in names.lowercased().split(separator: "\0") where unsafe.contains(where: { key.hasPrefix($0) }) {
            return nil
        }
        let result = BoundedProcessRunner.run("/usr/bin/git", [
            "-C", url.path, "--git-dir", git.path, "--work-tree", url.path, "--no-optional-locks",
            "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
            "status", "--porcelain=v1", "-z", "--ignore-submodules=all", "--untracked-files=normal"
        ], timeout: 3, maxOutputBytes: 32, environment: environment)
        guard result.status == 0 else { return nil }
        if result.output.isEmpty { return false }
        // The process runner also captures stderr. A warning isn't a status entry.
        return result.output.count > 2 && result.output[2] == 32 ? true : nil
    }
}
