// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine

/// The main run loop owns settings, environment gates and audio operations.
/// A tap owns its own short-lived held state; replacing it invalidates every
/// queued sample from the old session, app or configuration.
final class TypingSoundService {
    static let shared = TypingSoundService()
    static let statusDidChange = Notification.Name("tina.typingSoundsStatusDidChange")

    enum Status: String {
        case muted, paused, active
    }

    static var menuBarStatus: Status? {
        guard AppFeature.typingSounds.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.typingSoundsShowStatus) else { return nil }
        return shared.status
    }

    private(set) var status: Status = .muted {
        didSet {
            guard oldValue != status else { return }
            NotificationCenter.default.post(name: Self.statusDidChange, object: nil)
        }
    }

    private struct Selection: Equatable {
        let keyboard: String
        let mouse: String
        let device: String?
    }

    private let defaults = UserDefaults.standard
    private let playback = TypingSoundPlayback()
    private let media = TypingSoundMedia()
    private let store = TypingSoundPackStore()
    private let hotkey = QuickToolHotkey(id: 83)
    private var tap: TypingSoundEventTap?
    private var tapReady = false
    private var tapOptions: (modifiers: Bool, mouse: Bool)?
    private var tapApp: pid_t?
    private var sleeping = false
    private var locked = false
    private var mediaPlaying: Bool?
    private var selection: Selection?
    private var keyboardPack: TypingSoundPack?
    private var mousePack: TypingSoundPack?
    private var refreshScheduled = false
    private var secureRecheck: DispatchWorkItem?
    private var observers: [AnyCancellable] = []
    private lazy var secureInput = SecureInputWatch { [weak self] _ in self?.syncWithPreferences() }

    private init() {
        locked = KeepAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: CGSessionCopyCurrentDictionary() as? [String: Any])
        hotkey.onPress = { [weak self] in self?.toggle() }
        media.onChange = { [weak self] playing in
            guard let self, playing != self.mediaPlaying else { return }
            self.mediaPlaying = playing
            self.syncWithPreferences()
        }
        SessionActivity.shared.onChange { [weak self] _ in self?.syncWithPreferences() }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncWithPreferences() }
            .store(in: &observers)
        workspace.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                self?.sleeping = true
                self?.syncWithPreferences()
            }.store(in: &observers)
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.sleeping = false
                self?.syncWithPreferences()
            }.store(in: &observers)
        observeLockNotification("com.apple.screenIsLocked", locked: true)
        observeLockNotification("com.apple.screenIsUnlocked", locked: false)
        CleaningModeManager.shared.$isActive.dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncWithPreferences() }
            .store(in: &observers)
        NotificationCenter.default.publisher(for: TypingSoundPlayback.outputDevicesDidChange, object: playback)
            .sink { [weak self] _ in
                self?.suspendTap()
                self?.syncWithPreferences()
            }
            .store(in: &observers)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRefresh() }
            .store(in: &observers)
    }

    private func observeLockNotification(_ name: String, locked: Bool) {
        // These are the app's existing lock-screen notifications. Check the
        // live session dictionary as well, including for app launch at lock.
        DistributedNotificationCenter.default().publisher(for: Notification.Name(name))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.locked = locked
                self?.syncWithPreferences()
            }.store(in: &observers)
    }

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshScheduled = false
            self.syncWithPreferences()
        }
    }

    private var sessionIsUsable: Bool {
        SessionActivity.shared.isActive && !sleeping && !locked && !CleaningModeManager.shared.isActive
            && !KeepAwakeAutomationSupport.isScreenLocked(
                sessionDictionary: CGSessionCopyCurrentDictionary() as? [String: Any])
    }

    private var wanted: Bool {
        AppFeature.typingSounds.isAvailable && defaults.bool(forKey: DefaultsKey.typingSoundsEnabled)
    }

    private func toggle() {
        guard AppFeature.typingSounds.isAvailable, sessionIsUsable,
              !ShortcutCapture.isCapturing, AXIsProcessTrusted(), !IsSecureEventInputEnabled() else { return }
        defaults.set(!wanted, forKey: DefaultsKey.typingSoundsEnabled)
        syncWithPreferences()
    }

    func refreshPacks() {
        selection = nil
        suspendTap()
        playback.stop()
        syncWithPreferences()
    }

    func syncWithPreferences() {
        // Unlike the playback toggle, the shortcut is allowed while muted;
        // it has its own opt-in and uses the normal recorder suspension.
        let available = AppFeature.typingSounds.isAvailable
        let trusted = available && AXIsProcessTrusted()
        let activeSession = trusted && sessionIsUsable
        let role = GlobalShortcutRole.typingSounds
        if activeSession && !ShortcutCapture.isCapturing
            && role.requiredEnableKeys.allSatisfy({ defaults.bool(forKey: $0) }),
           let shortcut = role.assignedShortcut() {
            hotkey.sync(enabled: true, shortcut: shortcut, storageKey: role.storageKey)
        } else if hotkey.isRegistered || ShortcutRegistrationAudit.shared.isFailed(role.storageKey) {
            hotkey.unregister()
        }

        guard wanted, activeSession else {
            secureInput.stop()
            setSecureRecheck(false)
            media.setEnabled(false)
            mediaPlaying = nil
            suspendTap()
            if selection != nil {
                selection = nil
                keyboardPack = nil
                mousePack = nil
                playback.stop()
            }
            status = wanted ? .paused : .muted
            return
        }

        secureInput.start()
        let secure = IsSecureEventInputEnabled()
        setSecureRecheck(secure)
        let pauseOnMedia = defaults.bool(forKey: DefaultsKey.typingSoundsPauseOnMedia)
        media.setEnabled(pauseOnMedia && !secure)
        if !pauseOnMedia || secure { mediaPlaying = nil }
        let front = NSWorkspace.shared.frontmostApplication
        guard !secure, !isExcluded(front), !pauseOnMedia || mediaPlaying == false else {
            suspendTap()
            status = .paused
            return
        }

        let storedDevice = defaults.string(forKey: DefaultsKey.typingSoundsOutputUID) ?? ""
        let next = Selection(keyboard: defaults.string(forKey: DefaultsKey.typingSoundsKeyboardPackID) ?? "",
                             mouse: defaults.string(forKey: DefaultsKey.typingSoundsMousePackID) ?? "",
                             device: storedDevice.isEmpty ? nil : storedDevice)
        if next != selection {
            suspendTap()
            selection = next
            let packs = store.packs()
            keyboardPack = packs.first { $0.category == .keyboard && $0.id == next.keyboard }
                ?? packs.first { $0.id == TypingSoundPack.bundledID }
            mousePack = packs.first { $0.category == .mouse && $0.id == next.mouse }
                ?? packs.first { $0.id == TypingSoundPack.bundledMouseID }
            playback.configure(deviceUID: next.device,
                               sampleURLs: (keyboardPack?.sampleURLs ?? []) + (mousePack?.sampleURLs ?? []))
        }

        let modifiers = defaults.bool(forKey: DefaultsKey.typingSoundsModifiers)
        let mouse = defaults.bool(forKey: DefaultsKey.typingSoundsMouse) && mousePack != nil
        if let tapOptions,
           tapOptions.modifiers != modifiers || tapOptions.mouse != mouse || tapApp != front?.processIdentifier {
            suspendTap()
        }
        guard playback.isOutputAvailable else {
            suspendTap()
            status = .paused
            return
        }
        if tap == nil, keyboardPack != nil || mouse {
            beginTap(modifiers: modifiers, mouse: mouse, pid: front?.processIdentifier)
        }
        updateStatus()
    }

    private func setSecureRecheck(_ needed: Bool) {
        guard needed else {
            secureRecheck?.cancel()
            secureRecheck = nil
            return
        }
        guard secureRecheck == nil else { return }
        // The I/O registry indication may be coalesced. While already
        // suspended, recheck occasionally so an omitted unlock cannot strand
        // the tap. Nothing polls once secure input is gone.
        let recheck = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.secureRecheck = nil
            self.syncWithPreferences()
        }
        secureRecheck = recheck
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: recheck)
    }

    private func isExcluded(_ app: NSRunningApplication?) -> Bool {
        let excluded = defaults.stringArray(forKey: DefaultsKey.typingSoundsExcludedApps) ?? []
        guard !excluded.isEmpty else { return false }
        guard let app else { return true }
        return app.bundleIdentifier.map(excluded.contains) ?? false
    }

    private func beginTap(modifiers: Bool, mouse: Bool, pid: pid_t?) {
        let tap = TypingSoundEventTap(modifiers: modifiers, mouse: mouse, deliver: { [weak self] source, samples in
            self?.play(samples, from: source)
        }, ready: { [weak self] source, state in
            guard let self, self.tap === source else { return }
            self.tapReady = state == .started
            if state != .started { self.suspendTap() }
            if state == .retired {
                self.syncWithPreferences()
            } else {
                self.updateStatus()
            }
        })
        self.tap = tap
        tapOptions = (modifiers, mouse)
        tapApp = pid
        tap.start()
    }

    private func suspendTap() {
        if let tap {
            tap.stop()
            playback.silence()
        }
        tap = nil
        tapReady = false
        tapOptions = nil
        tapApp = nil
    }

    private func updateStatus() {
        status = tapReady && playback.isOutputAvailable ? .active : .paused
    }

    private func play(_ samples: [TypingSoundInput.Sample], from source: TypingSoundEventTap) {
        guard tap === source, wanted, sessionIsUsable, !IsSecureEventInputEnabled(), AXIsProcessTrusted(),
              !defaults.bool(forKey: DefaultsKey.typingSoundsPauseOnMedia) || mediaPlaying == false else { return }
        let front = NSWorkspace.shared.frontmostApplication
        guard front?.processIdentifier == tapApp, !isExcluded(front) else { return }
        let overall = defaults.double(forKey: DefaultsKey.typingSoundsVolume)
        let keyboard = TypingSoundInput.volume(overall, defaults.double(forKey: DefaultsKey.typingSoundsKeyboardVolume))
        let mouse = TypingSoundInput.volume(overall, defaults.double(forKey: DefaultsKey.typingSoundsMouseVolume))
        for sample in samples {
            let pack = sample.mouse ? mousePack : keyboardPack
            let volume = sample.mouse ? mouse : keyboard
            guard volume > 0,
                  let url = pack?.sampleURL(for: sample.key, categoryKey: sample.category, released: sample.released)
            else { continue }
            playback.play(url: url, volume: volume)
        }
        updateStatus()
    }
}
