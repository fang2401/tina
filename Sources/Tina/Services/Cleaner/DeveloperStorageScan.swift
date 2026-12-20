// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

struct DeveloperArtifact {
    enum Kind: String, CaseIterable {
        case swiftPM, cargo, derivedData, nodeModules, next, nuxt, nuxtOutput
        case pythonCache, pytestCache, venv, unknown
    }

    let url: URL
    let project: URL
    let worktree: URL?
    let bytes: Int64
    let modified: Date?
    let kind: Kind
    let canTrash: Bool
    fileprivate let root: URL
    fileprivate let stamp: Int
}

struct DeveloperStorageScan {
    private(set) var items: [DeveloperArtifact] = []
    private(set) var worktrees: [URL: Int64] = [:]
    private(set) var incomplete = false

    static func scan(roots: [URL], cancelled: () -> Bool,
                     activity: () -> [String]? = activePaths) -> Self {
        var scan = Self()
        guard !cancelled() else { return scan }
        let active = activity()
        var visited = Set<UninstallerSupport.FileIdentity>()
        let sorted = roots.map(\.standardizedFileURL).sorted { $0.path.count < $1.path.count }
        var accepted = [URL]()
        for root in sorted {
            if cancelled() { break }
            guard root.path != "/", !root.pathComponents.contains(where: { $0.lowercased() == ".git" }),
                  root.path == root.resolvingSymlinksInPath().path,
                  let info = metadata(root), info.st_mode & S_IFMT == S_IFDIR else {
                scan.incomplete = true
                continue
            }
            if accepted.contains(where: { root.path == $0.path || root.path.hasPrefix($0.path + "/") }) { continue }
            accepted.append(root)
            var walk = Walk(root: root, device: info.st_dev, active: active, visited: visited)
            walk.visit(root, info: info, tree: nil, depth: 0, cancelled: cancelled)
            visited = walk.visited
            scan.items += walk.result.items
            scan.worktrees.merge(walk.result.worktrees, uniquingKeysWith: max)
            scan.incomplete = scan.incomplete || walk.result.incomplete
        }
        scan.items.sort { $0.bytes > $1.bytes }
        return scan
    }

    /// Recheck the actual subtree, even when the directory itself has not changed.
    static func canTrash(_ item: DeveloperArtifact, activity: () -> [String]? = activePaths) -> Bool {
        let url = item.url
        guard item.canTrash, idle(item.url, item.project, activity()),
              url.path == url.resolvingSymlinksInPath().path,
              let parent = metadata(url.deletingLastPathComponent()),
              let info = metadata(url), info.st_dev == parent.st_dev, info.st_mode & S_IFMT == S_IFDIR,
              let match = match(url, device: info.st_dev, root: item.root), match.kind == item.kind,
              match.project == item.project else { return false }
        var walk = Walk(root: item.root, device: info.st_dev, active: [])
        let current = walk.measure(url, info: info, match: match, tree: item.worktree, cancelled: { false })
        return current.canTrash && current.stamp == item.stamp
            && metadata(url)?.st_ino == info.st_ino && url.resolvingSymlinksInPath().path == url.path
    }

    private static func metadata(_ url: URL) -> stat? {
        var info = stat()
        return lstat(url.path, &info) == 0 ? info : nil
    }

    private static func idle(_ url: URL, _ project: URL, _ paths: [String]?) -> Bool {
        guard let paths else { return false }
        let target = url.path, owner = project.path
        return !paths.contains { $0 == target || $0.hasPrefix(target + "/")
            || $0 == owner || $0.hasPrefix(owner + "/") }
    }

    /// Keep open files and build tools' working directories. Unknown activity
    /// (including a truncated snapshot) leaves items available for review only.
    private static func activePaths() -> [String]? {
        let limit = 16 * 1024 * 1024
        let result = Shell.run("/usr/sbin/lsof", ["-nP", "-u", String(getuid()), "-Fpcfn"],
                               maxOutputBytes: limit)
        guard result.status == 0, result.output.utf8.count < limit else { return nil }
        let builders = ["swift", "xcode", "clang", "cargo", "rustc", "node", "npm", "pnpm", "yarn", "python", "pytest"]
        var building = false
        var cwd = false
        var paths = Set<String>()
        for field in result.output.split(separator: "\n") {
            switch field.first {
            case "c": building = builders.contains(where: field.dropFirst().lowercased().hasPrefix)
            case "f": cwd = field == "fcwd"
            case "n" where (!cwd || building) && field.hasPrefix("n/"):
                paths.insert(String(field.dropFirst()))
            default: break
            }
        }
        return paths.isEmpty ? nil : Array(paths)
    }

    private typealias Match = (kind: DeveloperArtifact.Kind, project: URL)

    // Like poo's Apple and web rules, require evidence from the enclosing
    // package and the output layout. Never offer the entire .build folder.
    private static func match(_ url: URL, device: dev_t, root: URL) -> Match? {
        let parent = url.deletingLastPathComponent()
        let name = url.lastPathComponent
        func has(_ base: URL, _ file: String, directory: Bool = false) -> Bool {
            guard let info = metadata(base.appendingPathComponent(file, isDirectory: directory)) else { return false }
            return info.st_dev == device && info.st_mode & S_IFMT == (directory ? S_IFDIR : S_IFREG)
        }
        func child(_ name: String) -> Bool { has(url, name, directory: true) }
        switch name {
        case "build", "dist": return (.unknown, parent)
        case ".venv": return (.venv, parent)
        case "target" where has(parent, "Cargo.toml") && (child("debug") || child("release"))
            && (has(url, "CACHEDIR.TAG") || has(url, ".rustc_info.json")):
            return (.cargo, parent)
        case "node_modules" where has(parent, "package.json"):
            return (.nodeModules, parent)
        case ".next" where has(parent, "package.json") && (child("server") || child("cache")):
            return (.next, parent)
        case ".nuxt" where has(parent, "package.json") && (has(url, "nuxt.json") || child("types")):
            return (.nuxt, parent)
        case ".output" where has(parent, "package.json") && has(url, "nitro.json"):
            return (.nuxtOutput, parent)
        case "__pycache__": return (.pythonCache, parent)
        case ".pytest_cache" where has(url, "CACHEDIR.TAG") && child("v"):
            return (.pytestCache, parent)
        default: break
        }
        let scratch = parent.deletingLastPathComponent()
        if scratch.lastPathComponent == ".build", ["debug", "release"].contains(name),
           parent.lastPathComponent.range(of: #"^(arm64|x86_64)-apple-macosx[0-9.]*$"#,
                                          options: .regularExpression) != nil,
           has(url, "description.json") {
            let project = scratch.deletingLastPathComponent()
            if project.pathComponents.count >= root.pathComponents.count, has(project, "Package.swift") { return (.swiftPM, project) }
        }
        if name == "Build", parent.deletingLastPathComponent().lastPathComponent == "DerivedData",
           child("Intermediates.noindex") || child("Products"),
           has(parent, "info.plist"), let info = metadata(parent.appendingPathComponent("info.plist")),
           info.st_size < 1_048_576,
           let data = try? Data(contentsOf: parent.appendingPathComponent("info.plist")),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let path = plist["WorkspacePath"] as? String, path.hasPrefix("/") {
            // Only attribute the project. Do not open paths from the plist.
            return (.derivedData, URL(fileURLWithPath: path, isDirectory: false).deletingLastPathComponent())
        }
        return nil
    }

    private struct Walk {
        let root: URL
        let device: dev_t
        let active: [String]?
        var visited = Set<UninstallerSupport.FileIdentity>()
        var result = DeveloperStorageScan()

        mutating func visit(_ url: URL, info: stat, tree: URL?, depth: Int, cancelled: () -> Bool) {
            guard depth < 96, info.st_dev == device else { result.incomplete = true; return }
            guard unique(info) else { return }
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else {
                result.incomplete = true
                return
            }
            var tree = tree
            if names.contains(where: { $0.lowercased() == ".git" }) {
                tree = url
                result.worktrees[url] = 0
            } else if depth > 0, let match = match(url, device: device, root: root) {
                let item = measure(url, info: info, match: match, tree: tree, cancelled: cancelled)
                if !cancelled() { result.items.append(item) }
                if let tree { result.worktrees[tree, default: 0] += item.bytes }
                return
            }
            for name in names where name.lowercased() != ".git" {
                if cancelled() { return }
                let child = url.appendingPathComponent(name, isDirectory: false)
                guard let entry = metadata(child), entry.st_dev == device else { result.incomplete = true; continue }
                switch entry.st_mode & S_IFMT {
                case S_IFDIR:
                    // Retained package state still contributes to worktree usage, but
                    // its own nested builds must never become cleanup targets.
                    if isRetained(name, under: url) {
                        if let tree {
                            let size = measure(child, info: entry, match: (.unknown, url), tree: tree, retained: true,
                                               cancelled: cancelled).bytes
                            result.worktrees[tree, default: 0] += size
                        }
                        continue
                    }
                    visit(url.appendingPathComponent(name, isDirectory: true), info: entry,
                          tree: tree, depth: depth + 1, cancelled: cancelled)
                case S_IFREG:
                    if let tree, unique(entry) { result.worktrees[tree, default: 0] += entry.st_blocks * 512 }
                default: continue
                }
            }
        }

        private func isRetained(_ name: String, under parent: URL) -> Bool {
            if parent.lastPathComponent == ".build" {
                return ["checkouts", "repositories", "artifacts", "plugins", "index-build"].contains(name)
            }
            return name == "SourcePackages" && parent.deletingLastPathComponent().lastPathComponent == "DerivedData"
        }

        mutating func unique(_ info: stat) -> Bool {
            if info.st_nlink == 1 && info.st_mode & S_IFMT == S_IFREG { return true }
            return visited.insert(.init(device: UInt64(UInt32(bitPattern: device)), inode: info.st_ino)).inserted
        }

        mutating func measure(_ url: URL, info: stat, match: Match, tree: URL?, retained: Bool = false,
                              cancelled: () -> Bool) -> DeveloperArtifact {
            var bytes: Int64 = 0
            var stamp = Hasher()
            var newest = info.st_mtimespec.tv_sec
            var safe = match.kind != .unknown && match.kind != .venv
            var stack = [(url, info, retained)]
            while let (path, entry, protected) = stack.popLast() {
                if cancelled() { safe = false; break }
                stamp.combine(path.path)
                stamp.combine(entry.st_dev)
                stamp.combine(entry.st_ino)
                stamp.combine(entry.st_ctimespec.tv_sec)
                stamp.combine(entry.st_ctimespec.tv_nsec)
                newest = max(newest, entry.st_mtimespec.tv_sec)
                if entry.st_mode & S_IFMT == S_IFREG {
                    if unique(entry) { bytes += entry.st_blocks * 512 }
                    if match.kind == .pythonCache && path.pathExtension != "pyc" { safe = false }
                    continue
                }
                guard entry.st_mode & S_IFMT == S_IFDIR else { continue }
                guard let names = try? FileManager.default.contentsOfDirectory(atPath: path.path) else {
                    result.incomplete = true
                    safe = false
                    continue
                }
                if !protected, names.contains(where: { $0.lowercased() == ".git" }) {
                    safe = false
                    // A checkout inside an artifact owns its own bytes. Keep
                    // dependency checkouts in retained package state read-only.
                    if path != url {
                        visit(URL(fileURLWithPath: path.path, isDirectory: true), info: entry, tree: tree,
                              depth: path.pathComponents.count - root.pathComponents.count, cancelled: cancelled)
                    }
                    continue
                }
                for name in names.sorted() where name.lowercased() != ".git" {
                    if cancelled() { safe = false; break }
                    let child = path.appendingPathComponent(name, isDirectory: false)
                    if name.lowercased().hasPrefix(".env") || ["key", "p12", "p8", "pem", "jks", "keystore"].contains(child.pathExtension.lowercased()) {
                        safe = false
                    }
                    guard let detail = metadata(child), detail.st_dev == device else {
                        result.incomplete = true
                        safe = false
                        continue
                    }
                    let keep = protected || (detail.st_mode & S_IFMT == S_IFDIR && isRetained(name, under: path))
                    if keep { safe = false }
                    stack.append((child, detail, keep))
                }
            }
            // Bind the artifact to the chosen root and its nearest checkout.
            // A new or replaced .git marker changes ownership even if the
            // build directory itself has not changed since the scan.
            var ancestor = url.deletingLastPathComponent()
            while true {
                guard let directory = metadata(ancestor), directory.st_dev == device,
                      directory.st_mode & S_IFMT == S_IFDIR else { safe = false; break }
                stamp.combine(directory.st_ino)
                if let marker = metadata(ancestor.appendingPathComponent(".git", isDirectory: false)) {
                    if ancestor.path != tree?.path || marker.st_dev != device || marker.st_mode & S_IFMT == S_IFLNK {
                        safe = false
                    }
                    stamp.combine(marker.st_ino)
                    stamp.combine(marker.st_ctimespec.tv_sec)
                    stamp.combine(marker.st_ctimespec.tv_nsec)
                    break
                }
                if errno != ENOENT { safe = false; break }
                if ancestor.path == root.path || ancestor.path == "/" {
                    if tree != nil { safe = false }
                    break
                }
                ancestor.deleteLastPathComponent()
            }
            return DeveloperArtifact(url: url, project: match.project, worktree: tree, bytes: bytes,
                                     modified: Date(timeIntervalSince1970: TimeInterval(newest)), kind: match.kind,
                                     canTrash: safe && bytes > 0 && idle(url, match.project, active), root: root, stamp: stamp.finalize())
        }
    }
}
