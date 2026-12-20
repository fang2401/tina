// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

struct DeveloperStorageReport {
    let scan: DeveloperStorageScan
    let trees: [DeveloperWorktree]

    struct Group {
        let project: URL
        let items: [DeveloperArtifact]
        let bytes: Int64
    }

    static func read(roots: [URL], cancelled: () -> Bool) -> Self {
        let scan = DeveloperStorageScan.scan(roots: roots, cancelled: cancelled)
        var trees: [DeveloperWorktree] = []
        for url in scan.worktrees.keys.sorted(by: { $0.path < $1.path }) {
            if cancelled() { break }
            trees.append(.inspect(at: url, roots: roots))
        }
        return Self(scan: scan, trees: trees)
    }

    func groups(in tree: URL?) -> [Group] {
        let items = tree.map { url in scan.items.filter { $0.worktree == url } } ?? scan.items
        return Dictionary(grouping: items, by: \.project).map { project, artifacts in
            Group(project: project, items: artifacts, bytes: artifacts.reduce(0) { $0 + $1.bytes })
        }.sorted { $0.bytes == $1.bytes ? $0.project.path < $1.project.path : $0.bytes > $1.bytes }
    }

    var repositories: [(url: URL, trees: [DeveloperWorktree])] {
        Dictionary(grouping: trees, by: \.repository).map { ($0.key, $0.value) }
            .sorted { $0.url.path < $1.url.path }
    }

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    func treeSummary(_ tree: DeveloperWorktree, strings: DeveloperStorageStrings, agent: String?) -> String {
        let items = scan.items.filter { $0.worktree == tree.url }
        let bytes = items.reduce(0) { $0 + $1.bytes }
        let space = strings.projects + " " + Self.size(bytes) + " / " + Self.size(scan.worktrees[tree.url] ?? 0)
        let status = [
            tree.main ? strings.main : nil, tree.detached ? "HEAD" : tree.branch,
            tree.locked ? strings.locked : nil, tree.dirty == true ? strings.dirty : nil,
            tree.invalid ? strings.unknown : nil, tree.modified?.formatted(), agent, space
        ]
        return status.compactMap { $0 }.joined(separator: " · ")
    }

    /// Copy and export use exactly the same snapshot, independently of cleanup selection.
    func text(strings: DeveloperStorageStrings, tree: DeveloperWorktree? = nil, agent: String? = nil) -> String {
        let groups = groups(in: tree?.url)
        var lines = [strings.title]
        if scan.incomplete { lines.append(strings.partial) }
        if let tree {
            lines += [tree.repository.path, tree.url.path, treeSummary(tree, strings: strings, agent: agent)]
        }
        lines.append(strings.projects + " · " + Self.size(groups.reduce(0) { $0 + $1.bytes }))
        for group in groups {
            lines += ["", group.project.path + " · " + Self.size(group.bytes)]
            for item in group.items {
                lines.append("  " + item.url.path + " · " + item.description(strings))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Only the explicit manual review can initiate this operation. No Finder
    /// escalation or permanent removal when a volume refuses the Trash move.
    static func clean(_ items: [DeveloperArtifact], cancelled: () -> Bool,
                      validate: (DeveloperArtifact) -> Bool = { DeveloperStorageScan.canTrash($0) },
                      move: (URL) throws -> URL? = { url in
                          var result: NSURL?
                          try FileManager.default.trashItem(at: url, resultingItemURL: &result)
                          return result as URL?
                      }) -> CleanerRun {
        var entries: [CleanerRunEntry] = []
        for item in items {
            if cancelled() { break }
            let identity = UninstallerSupport.fileIdentity(at: item.url)
            var outcome = CleanerRunOutcome.skipped
            var trash: URL?
            if item.canTrash, identity != nil, validate(item), !cancelled(),
               UninstallerSupport.fileIdentity(at: item.url) == identity {
                do {
                    trash = try move(item.url)
                    outcome = .trashed
                } catch {
                    outcome = .failed
                }
            }
            entries.append(CleanerRunEntry(path: item.url.path, category: CleanerSupport.Category.developer.historyKey,
                                           detail: item.url.lastPathComponent, size: item.bytes, outcome: outcome,
                                           trashPath: trash?.path, trashIdentity: trash.flatMap {
                                               CleanerRunEntry.TrashIdentity(at: $0, matching: identity)
                                           }))
        }
        return CleanerRun(id: UUID(), date: Date(), origin: .manual, entries: entries)
    }
}

extension DeveloperArtifact {
    var evidence: String {
        switch kind {
        case .swiftPM: return "SwiftPM · Package.swift"
        case .cargo: return "Cargo · Cargo.toml"
        case .derivedData: return "Xcode · DerivedData/info.plist"
        case .nodeModules: return "node_modules · package.json"
        case .next, .nuxt, .nuxtOutput: return url.lastPathComponent + " · package.json"
        case .pythonCache: return "Python · __pycache__"
        case .pytestCache: return "pytest · CACHEDIR.TAG"
        case .venv: return "Python · .venv"
        case .unknown: return url.lastPathComponent
        }
    }

    func description(_ strings: DeveloperStorageStrings) -> String {
        let impact = kind == .nodeModules ? strings.download : strings.rebuild
        return [evidence, DeveloperStorageReport.size(bytes), modified?.formatted() ?? strings.unknown,
                canTrash ? impact : strings.readOnly].joined(separator: " · ")
    }
}
