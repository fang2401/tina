// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// What the managed block in `/etc/hosts` currently looks like. Derived from
/// the file on every refresh rather than from a saved flag, so the page cannot
/// report an apply that never landed.
enum HostsAppliedState: Equatable {
    case unknown
    case empty
    case notApplied
    case outdated(lineCount: Int)
    case applied(lineCount: Int)
}

struct HostsBackup: Identifiable, Equatable {
    let name: String
    let url: URL
    let modifiedAt: Date
    let reason: String

    var id: String { name }
    var wasApply: Bool { reason == "apply" }
}

enum HostsProfilesFailure: Error, Equatable {
    case invalid([HostsValidationIssue])
    case readFailed
    case unbalanced
    case backupFailed
    case writeFailed
    case busy
}

/// Owns the profile list, the backups and the one privileged write. The write
/// goes through `AdminShell`, so it is one system password prompt and no
/// resident helper; every write is preceded by a backup of the whole file.
final class HostsProfilesService: ObservableObject {
    static let shared = HostsProfilesService()

    @Published private(set) var profiles: [HostsProfile] = []
    @Published private(set) var state: HostsAppliedState = .unknown
    @Published private(set) var systemHostsContent: String?
    @Published private(set) var systemHostsReadFailed = false
    @Published private(set) var backups: [HostsBackup] = []
    @Published private(set) var isWorking = false
    @Published private(set) var lastFailure: HostsProfilesFailure?

    private let defaults: UserDefaults
    private let hostsURL: URL
    private let backupDirectory: URL?
    private let work = DispatchQueue(label: "com.tina.hosts-profiles")
    private var hasLoaded = false
    /// The last file read, so edits can refresh the status without hitting the
    /// disk on every keystroke.
    private var cachedHosts: String?

    init(defaults: UserDefaults = .standard,
         hostsURL: URL = URL(fileURLWithPath: "/etc/hosts"),
         backupDirectory: URL? = PrivateFileStore.containerURL?
            .appendingPathComponent("HostsBackups", isDirectory: true)) {
        self.defaults = defaults
        self.hostsURL = hostsURL
        self.backupDirectory = backupDirectory
    }

    private var strings: HostsProfilesStrings {
        FeatureStrings.hostsProfiles(L10n.shared.language)
    }

    // MARK: - Loading

    func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        if let stored = defaults.string(forKey: DefaultsKey.hostsProfilesData) {
            profiles = HostsProfilesSupport.decodeProfiles(stored)
        } else {
            // A commented example teaches the format without changing anything
            // when it is applied.
            profiles = [HostsProfile(name: strings.sampleProfileName,
                                     content: "# 127.0.0.1 api.local\n# 127.0.0.1 app.local",
                                     isEnabled: false)]
            persist()
        }
        refresh()
    }

    // MARK: - Editing

    @discardableResult
    func addProfile() -> UUID {
        load()
        let profile = HostsProfile(name: strings.newProfileName)
        profiles.append(profile)
        persist()
        recomputeState()
        return profile.id
    }

    @discardableResult
    func duplicate(_ id: UUID) -> UUID? {
        load()
        guard let source = profiles.first(where: { $0.id == id }) else { return nil }
        let copy = HostsProfile(name: "\(source.name) 2",
                                content: source.content,
                                isEnabled: false)
        let index = (profiles.firstIndex(where: { $0.id == id }) ?? profiles.count - 1) + 1
        profiles.insert(copy, at: index)
        persist()
        recomputeState()
        return copy.id
    }

    /// Deletes a profile. If it was enabled, immediately removes its entries
    /// from `/etc/hosts` (rolling back if the write fails or is cancelled).
    func delete(_ id: UUID, completion: ((Bool) -> Void)? = nil) {
        load()
        guard let target = profiles.first(where: { $0.id == id }) else {
            completion?(false)
            return
        }
        let previous = profiles
        profiles.removeAll { $0.id == id }
        persist()
        if target.isEnabled {
            syncHosts(previousProfiles: previous, completion: completion)
        } else {
            recomputeState()
            completion?(true)
        }
    }

    /// Reorders a profile. If it is enabled and multiple profiles are enabled,
    /// immediately updates `/etc/hosts` so resolution priority stays in sync.
    func move(_ id: UUID, by offset: Int, completion: ((Bool) -> Void)? = nil) {
        load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else {
            completion?(false)
            return
        }
        let target = index + offset
        guard profiles.indices.contains(target) else {
            completion?(false)
            return
        }
        let previous = profiles
        let affectsEnabledOrder = profiles[index].isEnabled && profiles[target].isEnabled
        profiles.swapAt(index, target)
        persist()
        if affectsEnabledOrder {
            syncHosts(previousProfiles: previous, completion: completion)
        } else {
            recomputeState()
            completion?(true)
        }
    }

    /// Saves edits to a profile's name and content. If the profile is currently
    /// enabled, immediately writes `/etc/hosts` (rolling back if invalid or if
    /// the write fails). If disabled, saves locally without touching `/etc/hosts`.
    func saveProfile(_ id: UUID, name: String, content: String,
                     completion: ((Bool) -> Void)? = nil) {
        load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else {
            completion?(false)
            return
        }
        var candidate = profiles[index]
        candidate.name = name
        candidate.content = content

        if candidate.isEnabled {
            let issues = HostsProfilesSupport.validate(candidate)
            guard issues.isEmpty else {
                lastFailure = .invalid(issues)
                completion?(false)
                return
            }
        }

        let previous = profiles
        profiles[index] = candidate
        persist()
        lastFailure = nil

        if candidate.isEnabled {
            syncHosts(previousProfiles: previous, completion: completion)
        } else {
            recomputeState()
            completion?(true)
        }
    }

    /// Toggles a profile's enabled state and immediately updates `/etc/hosts`.
    /// Optionally commits pending draft edits (`pendingName`, `pendingContent`)
    /// in the same step so enabling never writes stale content.
    func setEnabled(_ id: UUID, _ enabled: Bool,
                    pendingName: String? = nil,
                    pendingContent: String? = nil,
                    completion: ((Bool) -> Void)? = nil) {
        load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else {
            completion?(false)
            return
        }

        var candidate = profiles[index]
        if let pendingName { candidate.name = pendingName }
        if let pendingContent { candidate.content = pendingContent }
        candidate.isEnabled = enabled

        if enabled {
            let issues = HostsProfilesSupport.validate(candidate)
            guard issues.isEmpty else {
                lastFailure = .invalid(issues)
                completion?(false)
                return
            }
        }

        let previous = profiles
        profiles[index] = candidate
        persist()
        lastFailure = nil
        syncHosts(previousProfiles: previous, completion: completion)
    }

    func updateName(_ id: UUID, to name: String) {
        load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = name
        persist()
        recomputeState()
    }

    func updateContent(_ id: UUID, to content: String) {
        load()
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].content = content
        persist()
        recomputeState()
    }

    func issues(for id: UUID) -> [HostsValidationIssue] {
        guard let profile = profiles.first(where: { $0.id == id }) else { return [] }
        return HostsProfilesSupport.validate(profile)
    }

    var enabledProfiles: [HostsProfile] { profiles.filter(\.isEnabled) }

    /// Whether the current enabled profiles differ from the managed block in `/etc/hosts`.
    var hasPendingChanges: Bool {
        switch state {
        case .notApplied, .outdated: return true
        case .applied, .empty, .unknown: return false
        }
    }

    // MARK: - Reading state

    func refresh() {
        load()
        work.async {
            let current = try? String(contentsOf: self.hostsURL, encoding: .utf8)
            let backups = self.readBackups()
            DispatchQueue.main.async {
                self.cachedHosts = current
                self.systemHostsContent = current
                self.systemHostsReadFailed = (current == nil)
                self.backups = backups
                guard let current else {
                    self.state = .unknown
                    return
                }
                self.updateState(current: current)
            }
        }
    }

    private func recomputeState() {
        guard let cachedHosts else { return }
        updateState(current: cachedHosts)
    }

    private func updateState(current: String) {
        let expected = HostsProfilesSupport.managedBlock(for: profiles)
        guard let actual = HostsProfilesSupport.managedBlock(in: current) else {
            state = expected.isEmpty ? .empty : .notApplied
            return
        }
        let count = HostsProfilesSupport.effectiveLineCount(of: actual)
        state = actual == expected ? .applied(lineCount: count) : .outdated(lineCount: count)
    }

    // MARK: - Sync & Apply

    /// Writes the enabled profiles to `/etc/hosts`. Rolls back `profiles` to
    /// `previousProfiles` if validation fails, the file cannot be updated, or
    /// the user cancels the one-time administrator authorization prompt.
    private func syncHosts(previousProfiles: [HostsProfile]?,
                           completion: ((Bool) -> Void)? = nil) {
        guard !isWorking else {
            if let previousProfiles {
                profiles = previousProfiles
                persist()
                recomputeState()
            }
            lastFailure = .busy
            completion?(false)
            return
        }
        load()
        let issues = HostsProfilesSupport.validate(profiles.filter(\.isEnabled))
        guard issues.isEmpty else {
            if let previousProfiles {
                profiles = previousProfiles
                persist()
                recomputeState()
            }
            lastFailure = .invalid(issues)
            completion?(false)
            return
        }

        isWorking = true
        lastFailure = nil
        let targetProfiles = self.profiles
        let prompt = strings.adminPrompt

        work.async {
            guard let current = try? String(contentsOf: self.hostsURL, encoding: .utf8) else {
                self.finish(.failure(.readFailed),
                            rollbackTo: previousProfiles,
                            completion: completion)
                return
            }
            let block = HostsProfilesSupport.managedBlock(for: targetProfiles)
            guard let updated = HostsProfilesSupport.applying(block: block, to: current) else {
                self.finish(.failure(.unbalanced),
                            rollbackTo: previousProfiles,
                            completion: completion)
                return
            }
            if updated == current {
                self.finish(.success(current),
                            rollbackTo: nil,
                            completion: completion)
                return
            }
            guard self.writeBackup(current, reason: "apply") else {
                self.finish(.failure(.backupFailed),
                            rollbackTo: previousProfiles,
                            completion: completion)
                return
            }
            self.install(updated, prompt: prompt) { result in
                switch result {
                case .success:
                    self.finish(.success(updated),
                                rollbackTo: nil,
                                completion: completion)
                case .failure(let failure):
                    self.finish(.failure(failure),
                                rollbackTo: previousProfiles,
                                completion: completion)
                }
            }
        }
    }

    func apply() {
        syncHosts(previousProfiles: nil)
    }

    // MARK: - Restore

    func restore(_ backup: HostsBackup) {
        guard !isWorking else {
            lastFailure = .busy
            return
        }
        isWorking = true
        lastFailure = nil
        let prompt = strings.adminPrompt

        work.async {
            guard let restored = try? String(contentsOf: backup.url, encoding: .utf8) else {
                self.finish(.failure(.readFailed), rollbackTo: nil, completion: nil)
                return
            }
            guard let current = try? String(contentsOf: self.hostsURL, encoding: .utf8) else {
                self.finish(.failure(.readFailed), rollbackTo: nil, completion: nil)
                return
            }
            guard self.writeBackup(current, reason: "restore") else {
                self.finish(.failure(.backupFailed), rollbackTo: nil, completion: nil)
                return
            }
            self.install(restored, prompt: prompt) { result in
                switch result {
                case .success:
                    self.finish(.success(restored), rollbackTo: nil, completion: nil)
                case .failure(let failure):
                    self.finish(.failure(failure), rollbackTo: nil, completion: nil)
                }
            }
        }
    }

    // MARK: - Direct & One-Time Privileged Write

    /// Attempts a direct in-place write first (succeeds with zero password
    /// prompts once this user has been granted write ACL on `/etc/hosts`).
    /// Falls back to one administrator authorization that writes `/etc/hosts`
    /// and attaches a per-user ACL so future toggles and saves need no prompt.
    private func install(_ content: String,
                         prompt: String,
                         completion: @escaping (Result<Void, HostsProfilesFailure>) -> Void) {
        // Fast path: write in-place (preserving inode & ACL) without elevation.
        if (try? Data(content.utf8).write(to: hostsURL, options: [])) != nil,
           let after = try? String(contentsOf: hostsURL, encoding: .utf8),
           after == content {
            completion(.success(()))
            return
        }

        // First-time elevation: write via a private temp file and grant this
        // account a narrow macOS ACL on `/etc/hosts` so future writes stay
        // password-free while keeping `0644 root:wheel`.
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("tina-hosts-\(UUID().uuidString).conf")
        do {
            try content.write(to: temp, atomically: true, encoding: .utf8)
        } catch {
            completion(.failure(.writeFailed))
            return
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: temp.path)
        let quotedTemp = Self.shellQuoted(temp.path)
        let quotedTarget = Self.shellQuoted(hostsURL.path)
        let username = NSUserName()
        let aclGrant: String
        if !username.isEmpty {
            let aclRule = Self.shellQuoted("user:\(username):allow:read,write,append")
            aclGrant = " && (/bin/chmod +a \(aclRule) \(quotedTarget) || true)"
        } else {
            aclGrant = ""
        }
        let command = "/usr/bin/install -m 0644 -o root -g wheel \(quotedTemp) \(quotedTarget)"
            + aclGrant
            + " && /bin/rm -f \(quotedTemp)"

        AdminShell.run(command, prompt: prompt) { ok in
            try? FileManager.default.removeItem(at: temp)
            guard ok,
                  let after = try? String(contentsOf: self.hostsURL, encoding: .utf8),
                  after == content
            else {
                completion(.failure(.writeFailed))
                return
            }
            completion(.success(()))
        }
    }

    private static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func finish(_ result: Result<String, HostsProfilesFailure>,
                        rollbackTo previousProfiles: [HostsProfile]?,
                        completion: ((Bool) -> Void)?) {
        DispatchQueue.main.async {
            self.isWorking = false
            switch result {
            case .success(let latestHosts):
                self.lastFailure = nil
                self.cachedHosts = latestHosts
                self.systemHostsContent = latestHosts
                self.systemHostsReadFailed = false
                self.updateState(current: latestHosts)
                self.refresh()
                completion?(true)
            case .failure(let failure):
                AppLog.error(.hosts, "hosts_profile_apply_failed reason=\(String(describing: failure))")
                if let previousProfiles {
                    self.profiles = previousProfiles
                    self.persist()
                    self.recomputeState()
                }
                self.lastFailure = failure
                completion?(false)
            }
        }
    }

    func clearFailure() {
        lastFailure = nil
    }

    // MARK: - Backups

    private func writeBackup(_ content: String, reason: String) -> Bool {
        guard let directory = backupDirectory,
              PrivateFileStore.createDirectory(at: directory)
        else { return false }
        let name = HostsProfilesSupport.backupFileName(at: Date(), reason: reason)
        let url = directory.appendingPathComponent(name)
        guard PrivateFileStore.write(Data(content.utf8), to: url) else { return false }
        pruneBackups(in: directory)
        return true
    }

    private func readBackups() -> [HostsBackup] {
        guard let directory = backupDirectory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
        else { return [] }
        return names.compactMap { name -> HostsBackup? in
            guard name.hasPrefix("hosts-"), name.hasSuffix(".bak") else { return nil }
            let url = directory.appendingPathComponent(name)
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let date = attributes[.modificationDate] as? Date
            else { return nil }
            let parts = name.split(separator: "-", maxSplits: 4, omittingEmptySubsequences: false)
            let reason = parts.count == 5
                ? String(parts[4]).replacingOccurrences(of: ".bak", with: "")
                : ""
            return HostsBackup(name: name, url: url, modifiedAt: date, reason: reason)
        }
        .sorted { $0.name > $1.name }
    }

    private func pruneBackups(in directory: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
        else { return }
        let backups = names.filter { $0.hasPrefix("hosts-") && $0.hasSuffix(".bak") }
        for name in HostsProfilesSupport.backupsToDelete(backups,
                                                         keeping: HostsProfilesSupport.maxBackups) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    // MARK: - Persistence

    private func persist() {
        guard let encoded = HostsProfilesSupport.encodeProfiles(profiles) else { return }
        defaults.set(encoded, forKey: DefaultsKey.hostsProfilesData)
    }
}
