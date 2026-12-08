// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import Foundation
import os

/// Owns the Carbon global hotkeys for verification-code accounts and pastes
/// the current live code into the focused app via `TransientPaste` with a
/// concealed pasteboard mark. Follows the `totpAuthenticator` feature's
/// availability and silences every key while a shortcut recorder is listening.
final class TOTPAuthenticatorHotkeyService: ObservableObject {
    static let shared = TOTPAuthenticatorHotkeyService()

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "tina",
                                    category: "totp-hotkeys")

    @Published private(set) var refusedAccountIDs: Set<UUID> = []
    /// Cached next available Command + Shift + 0-9 recommendation so 1-second
    /// countdown redraws never query WindowServer symbolic hotkeys.
    @Published private(set) var suggestedShortcut: GlobalShortcut?

    private var running = false
    private var hotkeys: [UUID: TOTPAccountHotkey] = [:]
    private var nextHotkeyID: UInt32 = 1
    private var captureObserver: NSObjectProtocol?
    private var accountsCancellable: AnyCancellable?
    /// The Accessibility prompt fires at most once per launch; later attempts
    /// without Accessibility beep instead of nagging (PastePlain's pattern).
    private var promptedForAccessibility = false

    private init() {
        captureObserver = NotificationCenter.default.addObserver(
            forName: ShortcutCapture.captureDidBeginNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.suspendShortcuts()
        }
        accountsCancellable = TOTPAuthenticatorService.shared.$accounts
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncHotkeys()
                self?.refreshSuggestedShortcut()
            }
    }

    // MARK: - Lifecycle

    /// Called by `FeatureRuntime` at launch, when feature availability changes,
    /// and after shortcut recording ends.
    func syncWithPreferences() {
        guard AppFeature.totpAuthenticator.isAvailable else {
            stop()
            return
        }
        running = true
        TOTPAuthenticatorService.shared.load()
        syncHotkeys()
        refreshSuggestedShortcut()
    }

    func stop() {
        running = false
        suspendShortcuts()
        refusedAccountIDs.removeAll()
        suggestedShortcut = nil
    }

    func suspendShortcuts() {
        for hotkey in hotkeys.values { hotkey.unregister() }
        hotkeys.removeAll()
    }

    // MARK: - Shortcut editing & conflict checks

    func refreshSuggestedShortcut() {
        guard AppFeature.totpAuthenticator.isAvailable else {
            suggestedShortcut = nil
            return
        }
        suggestedShortcut = recommendedShortcut(excluding: nil)
    }

    func recommendedShortcut(excluding accountID: UUID?) -> GlobalShortcut? {
        let liveEntries = SymbolicHotKeys.liveEntries()
        let symbolic = GlobalShortcut.systemSymbolicHotKeys
        return TOTPAuthenticatorService.shared.recommendedShortcut(excluding: accountID) { candidate in
            conflictMessage(for: candidate, excluding: accountID) == nil
                && !GlobalShortcut.conflictsWithSystemShortcut(candidate,
                                                               liveEntries: liveEntries,
                                                               symbolicHotKeys: symbolic)
        }
    }

    func conflictMessage(for shortcut: GlobalShortcut, excluding accountID: UUID?) -> String? {
        let strings = L10n.shared.s
        if let other = TOTPAuthenticatorService.shared.conflictingAccount(for: shortcut, excluding: accountID) {
            return String(format: strings.shortcutConflictFormat, other.displayName)
        }
        if let role = GlobalShortcutRole.conflict(for: shortcut, excluding: nil) {
            return String(format: strings.shortcutConflictFormat, role.title(strings))
        }
        return nil
    }

    func takeOverDecision(for shortcut: GlobalShortcut,
                          accountID: UUID?,
                          currentShortcut: GlobalShortcut?) -> RecorderTakeOverDecision {
        let takenOver = accountID.map {
            SystemShortcutTakeover.isTakenOver(TOTPAuthenticatorService.shortcutStorageKey($0),
                                               for: shortcut)
        } ?? false
        return SystemShortcutTakeoverSupport.recorderDecision(
            shortcut: shortcut,
            conflictsWithMacOS: SystemShortcutTakeover.conflictsWithMacOS(shortcut),
            takenOver: takenOver,
            current: currentShortcut)
    }

    @discardableResult
    func setShortcut(_ shortcut: GlobalShortcut?,
                     for id: UUID,
                     takeOverSystem: Bool = false) -> String? {
        guard AppFeature.totpAuthenticator.isAvailable else { return nil }
        let storageKey = TOTPAuthenticatorService.shortcutStorageKey(id)
        guard let shortcut else {
            SystemShortcutTakeover.setTakeOver(storageKey, false)
            TOTPAuthenticatorService.shared.setShortcut(nil, for: id)
            syncHotkeys()
            refreshSuggestedShortcut()
            return nil
        }
        guard shortcut.isValid else {
            return L10n.shared.s.shortcutInvalid
        }
        if let conflict = conflictMessage(for: shortcut, excluding: id) {
            return conflict
        }
        if takeOverSystem {
            SystemShortcutTakeover.setTakeOver(storageKey, true, shortcut: shortcut)
        } else {
            let current = TOTPAuthenticatorService.shared.accounts
                .first(where: { $0.id == id })?.globalShortcut
            switch takeOverDecision(for: shortcut, accountID: id, currentShortcut: current) {
            case .offer:
                return String(format: L10n.shared.s.shortcutConflictFormat, "macOS")
            case .save(let clearTakeOver):
                if clearTakeOver { SystemShortcutTakeover.setTakeOver(storageKey, false) }
            }
        }
        guard TOTPAuthenticatorService.shared.setShortcut(shortcut, for: id) else {
            return L10n.shared.s.shortcutInvalid
        }
        syncHotkeys()
        refreshSuggestedShortcut()
        return nil
    }

    /// Completes a system-shortcut take-over for an account that was just created
    /// in the Add sheet with a macOS-conflicting shortcut.
    func applySystemTakeOverIfNeeded(_ shortcut: GlobalShortcut?, for id: UUID, takeOver: Bool) {
        guard takeOver, let shortcut else { return }
        SystemShortcutTakeover.setTakeOver(TOTPAuthenticatorService.shortcutStorageKey(id),
                                           true,
                                           shortcut: shortcut)
        syncHotkeys()
        refreshSuggestedShortcut()
    }

    func clearShortcut(for id: UUID) {
        _ = setShortcut(nil, for: id)
    }

    // MARK: - Registration

    private func syncHotkeys() {
        guard running, AppFeature.totpAuthenticator.isAvailable, !ShortcutCapture.isCapturing else {
            suspendShortcuts()
            return
        }
        let accounts = TOTPAuthenticatorService.shared.accounts
        var wanted = Set<UUID>()
        var refused = Set<UUID>()
        for account in accounts {
            guard let shortcut = account.globalShortcut else { continue }
            wanted.insert(account.id)
            let hotkey: TOTPAccountHotkey
            if let existing = hotkeys[account.id] {
                hotkey = existing
            } else {
                let hotkeyID = nextHotkeyID
                nextHotkeyID &+= 1
                hotkey = TOTPAccountHotkey(id: hotkeyID)
                let accountID = account.id
                hotkey.onPress = { [weak self] in self?.pasteCode(for: accountID) }
                hotkeys[account.id] = hotkey
            }
            let storageKey = TOTPAuthenticatorService.shortcutStorageKey(account.id)
            if !hotkey.sync(enabled: true, shortcut: shortcut, storageKey: storageKey) {
                refused.insert(account.id)
                Self.log.notice("shortcut for verification code \(account.displayName, privacy: .private) was refused")
            }
        }
        let existingIDs = Set(accounts.map(\.id))
        for (id, hotkey) in hotkeys where !wanted.contains(id) {
            hotkey.unregister()
            hotkeys.removeValue(forKey: id)
            if !existingIDs.contains(id) {
                SystemShortcutTakeover.setTakeOver(TOTPAuthenticatorService.shortcutStorageKey(id), false)
            }
        }
        if refusedAccountIDs != refused {
            refusedAccountIDs = refused
        }
    }

    // MARK: - Pasting

    func pasteCode(for id: UUID) {
        guard running, AppFeature.totpAuthenticator.isAvailable, !ShortcutCapture.isCapturing else {
            return
        }
        guard let account = TOTPAuthenticatorService.shared.accounts.first(where: { $0.id == id }),
              let shortcut = account.globalShortcut
        else { return }

        let strings = FeatureStrings.totpAuthenticator(L10n.shared.language)
        guard let code = TOTPAuthenticatorService.shared.code(for: account) else {
            NSSound.beep()
            QuickToolHUD.show(icon: AppFeature.totpAuthenticator.symbolName,
                              message: strings.noSecret)
            return
        }

        // Without Accessibility the synthesized ⌘V can never be posted: prompt
        // once per launch and beep afterwards, matching PastePlainService.
        guard AXIsProcessTrusted() else {
            if promptedForAccessibility {
                NSSound.beep()
            } else {
                promptedForAccessibility = true
                Permissions.shared.requestAccessibility()
            }
            return
        }

        var releaseHotkey = false
        let willPostShortcut = { [weak self] in
            guard let self else { return }
            releaseHotkey = shortcut.isStandardPasteCommand
            if releaseHotkey { self.hotkeys[id]?.unregister() }
        }
        let restoreHotkey = { [weak self] in
            if releaseHotkey { self?.syncHotkeys() }
        }
        let started = TransientPaste.shared.paste(
            code,
            concealed: true,
            willPostShortcut: willPostShortcut,
            didPostShortcut: {
                restoreHotkey()
                QuickToolHUD.show(icon: AppFeature.totpAuthenticator.symbolName,
                                  message: strings.pasted)
            },
            didFail: {
                restoreHotkey()
                NSSound.beep()
            }
        )
        if !started {
            NSSound.beep()
        }
    }
}

/// One Carbon global hotkey per verification-code account, sharing one event
/// handler. Mirrors `DisplayPresetHotkey` with its own signature `'VUTP'`.
private final class TOTPAccountHotkey {
    private static var instances: [UInt32: TOTPAccountHotkey] = [:]
    private static var sharedHandler: EventHandlerRef?
    private static let signature: OSType = 0x5655_5450 // 'VUTP'

    private let hotKeyID: UInt32
    private var hotKeyRef: EventHotKeyRef?
    private var registeredShortcut: GlobalShortcut?
    private var claimedKey: String?
    var onPress: (() -> Void)?

    init(id: UInt32) {
        hotKeyID = id
    }

    @discardableResult
    func sync(enabled: Bool, shortcut: GlobalShortcut, storageKey: String) -> Bool {
        guard enabled else {
            unregister()
            return true
        }
        if hotKeyRef != nil, registeredShortcut == shortcut { return true }
        unregister()
        Self.installSharedHandlerIfNeeded()
        Self.instances[hotKeyID] = self
        let id = EventHotKeyID(signature: Self.signature, id: hotKeyID)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.carbonKeyCode,
                                         shortcut.carbonModifiers,
                                         id, GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else {
            registeredShortcut = nil
            Self.instances.removeValue(forKey: hotKeyID)
            return false
        }
        hotKeyRef = ref
        registeredShortcut = shortcut
        claimedKey = storageKey
        SystemShortcutTakeover.claim(storageKey, shortcut: shortcut)
        return true
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let claimedKey { SystemShortcutTakeover.release(claimedKey) }
        claimedKey = nil
        hotKeyRef = nil
        registeredShortcut = nil
        Self.instances.removeValue(forKey: hotKeyID)
    }

    private static func installSharedHandlerIfNeeded() {
        guard sharedHandler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            if let event {
                GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                  EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
            }
            guard id.signature == TOTPAccountHotkey.signature,
                  let instance = TOTPAccountHotkey.instances[id.id]
            else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { instance.onPress?() }
            return noErr
        }, 1, &spec, nil, &sharedHandler)
    }
}
