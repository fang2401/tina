// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import Security

/// Legacy Keychain store used by earlier versions of Tina. Kept as a read-only
/// migration fallback (and best-effort cleanup on delete) so existing accounts
/// move cleanly into `TOTPFileSecretStore` without forcing users to re-add them.
struct TOTPKeychainStore: TOTPSecretStore {
    static var defaultService: String {
        "\(Bundle.main.bundleIdentifier ?? "com.tina.utils").totp"
    }

    let service: String

    init(service: String = TOTPKeychainStore.defaultService) {
        self.service = service
    }

    private func baseQuery(for id: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
            kSecAttrSynchronizable as String: false,
        ]
    }

    func secret(for id: UUID) -> Data? {
        var query = baseQuery(for: id)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return data
    }

    func save(_ secret: Data, for id: UUID) -> Bool {
        let query = baseQuery(for: id)
        let attributes: [String: Any] = [kSecValueData as String: secret]
        let updated = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else { return false }

        var insertion = query
        insertion[kSecValueData as String] = secret
        insertion[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(insertion as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    func delete(_ id: UUID) -> Bool {
        let status = SecItemDelete(baseQuery(for: id) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

/// Owner-only local JSON file store under Tina's Application Support container
/// (`~/Library/Application Support/<bundle id>/totp-secrets.json`). Avoids
/// macOS login-keychain ACL prompts on app upgrades and restarts while keeping
/// the file restricted to the current user (`0700` directory, `0600` file).
final class TOTPFileSecretStore: TOTPSecretStore {
    static let fileName = "totp-secrets.json"

    static var defaultFileURL: URL? {
        PrivateFileStore.containerURL?.appendingPathComponent(fileName, isDirectory: false)
    }

    private let fileURL: URL?
    private let containerURL: URL?
    private let lock = NSLock()
    private var cache: [UUID: Data] = [:]
    private var loaded = false

    init(fileURL: URL? = TOTPFileSecretStore.defaultFileURL,
         containerURL: URL? = PrivateFileStore.containerURL) {
        self.fileURL = fileURL
        self.containerURL = containerURL
    }

    func secret(for id: UUID) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        loadIfNeededLocked()
        return cache[id]
    }

    func save(_ secret: Data, for id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        loadIfNeededLocked()
        let previous = cache[id]
        cache[id] = secret
        guard writeLocked() else {
            cache[id] = previous
            return false
        }
        return true
    }

    @discardableResult
    func delete(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        loadIfNeededLocked()
        guard let previous = cache.removeValue(forKey: id) else {
            return true
        }
        guard writeLocked() else {
            cache[id] = previous
            return false
        }
        return true
    }

    private func loadIfNeededLocked() {
        guard !loaded else { return }
        loaded = true
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let raw = try? JSONDecoder().decode([String: String].self, from: data)
        else { return }
        var decoded: [UUID: Data] = [:]
        decoded.reserveCapacity(raw.count)
        for (key, value) in raw {
            guard let id = UUID(uuidString: key),
                  let bytes = TOTPSupport.base32Decode(value)
            else { continue }
            decoded[id] = bytes
        }
        cache = decoded
    }

    private func writeLocked() -> Bool {
        guard let fileURL else { return false }
        let directory = fileURL.deletingLastPathComponent()
        guard PrivateFileStore.createDirectory(at: directory, container: containerURL ?? directory) else {
            return false
        }
        var payload: [String: String] = [:]
        payload.reserveCapacity(cache.count)
        for (id, bytes) in cache {
            payload[id.uuidString] = TOTPSupport.base32Encode(bytes)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return false }
        return PrivateFileStore.write(data, to: fileURL)
    }
}

/// Reads and writes TOTP secrets in `primary` (`TOTPFileSecretStore`). When an
/// existing account from an older Tina version is not yet in `primary`, reads it
/// once from `legacy` (`TOTPKeychainStore`) and copies it into `primary` so
/// future launches and upgrades never touch the Keychain again.
final class TOTPMigratingSecretStore: TOTPSecretStore {
    private let primary: TOTPSecretStore
    private let legacy: TOTPSecretStore?

    init(primary: TOTPSecretStore = TOTPFileSecretStore(),
         legacy: TOTPSecretStore? = TOTPKeychainStore()) {
        self.primary = primary
        self.legacy = legacy
    }

    func secret(for id: UUID) -> Data? {
        if let local = primary.secret(for: id) {
            return local
        }
        guard let migrated = legacy?.secret(for: id) else { return nil }
        _ = primary.save(migrated, for: id)
        return migrated
    }

    func save(_ secret: Data, for id: UUID) -> Bool {
        primary.save(secret, for: id)
    }

    @discardableResult
    func delete(_ id: UUID) -> Bool {
        guard primary.delete(id) else { return false }
        _ = legacy?.delete(id)
        return true
    }
}
