// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import Combine
import Foundation

/// One enabled keyboard input source, as the page and the panel present it.
struct AutoInputSourceOption: Identifiable, Equatable {
    let id: String
    let name: String
    let code: String
    let isLayout: Bool
}

/// Watches app activation and applies the input source the rules ask for.
///
/// The service only listens: it never taps the keyboard, so a switch happens
/// after an app becomes active and never while a key is being handled. System
/// password prompts suppress switching while Secure Event Input is active,
/// without letting a background secure-input holder block switching for other
/// apps. While the feature is off in the hub or its own toggle is off, nothing
/// is observed.
final class AutoInputSourceService: ObservableObject {
    static let shared = AutoInputSourceService()

    /// True while automatic switching is active.
    @Published private(set) var isRunning = false
    /// True while the switch indicator HUD is active.
    @Published private(set) var isIndicatorRunning = false
    @Published private(set) var configuration: AutoInputSourceConfiguration = .empty
    @Published private(set) var currentSource: InputSourceSelection.Reading?
    @Published private(set) var sources: [AutoInputSourceOption] = []

    private let defaults: UserDefaults
    private let workspace: NSWorkspace
    private let ownBundleID: String?

    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var defaultsObserver: NSObjectProtocol?

    /// Apps whose first activation has already been seen. Running apps are
    /// seeded here when observation starts, so returning to an app that was
    /// already open counts as a reactivation, not as a launch.
    private var seenActive: Set<String> = []
    private var lastSources: [String: String] = [:]
    private var storedConfiguration: String?
    private var lastReportedSourceID: String?
    private var indicatorRequestToken = 0

    init(defaults: UserDefaults = .standard,
         workspace: NSWorkspace = .shared,
         ownBundleID: String? = Bundle.main.bundleIdentifier) {
        self.defaults = defaults
        self.workspace = workspace
        self.ownBundleID = ownBundleID
    }

    // MARK: - Lifecycle

    func syncWithPreferences() {
        // The rules are read whether or not switching is on: the Settings
        // page still edits them while the toggle is off, and a later enable
        // must not present an empty list.
        reloadConfiguration()
        reloadLastSources()
        let available = AppFeature.autoInputSource.isAvailable
        let switchingEnabled = available
            && defaults.bool(forKey: DefaultsKey.autoInputSourceEnabled)
        let indicatorEnabled = available
            && defaults.bool(forKey: DefaultsKey.autoInputSourceIndicatorEnabled)

        let wasRunning = isRunning
        let wasIndicatorRunning = isIndicatorRunning
        if switchingEnabled || indicatorEnabled {
            startObserving()
            refresh()
            if lastReportedSourceID == nil {
                lastReportedSourceID = currentSource?.id
            }
            isRunning = switchingEnabled
            isIndicatorRunning = indicatorEnabled
        } else {
            stopObserving()
            isRunning = false
            isIndicatorRunning = false
            refresh()
        }
        if isRunning != wasRunning || isIndicatorRunning != wasIndicatorRunning {
            AppLog.notice(.autoInputSource,
                          "state_changed switching=\(isRunning) indicator=\(isIndicatorRunning) sources=\(sources.count)")
        }
        if !indicatorEnabled {
            indicatorRequestToken += 1
            AutoInputSourceIndicatorHUD.dismissImmediately()
        }
    }

    /// Reads the rules and the current source again without changing whether
    /// observation is on. Surfaces call this when they open.
    func reload() {
        reloadConfiguration()
        reloadLastSources()
        refresh()
    }

    /// Reads the current source and the enabled list again. The panel calls
    /// this when it opens, whether or not automatic switching is on, so it
    /// can still offer a manual choice.
    func refresh() {
        sources = Self.readOptions()
        currentSource = InputSourceSelection.currentReading()
        if currentSource == nil {
            AppLog.warning(.autoInputSource, "input_source_current_unavailable",
                           rateLimitKey: "cur-src-nil", interval: 60)
        }
        let pruned = AutoInputSourceSupport.pruned(lastSources,
                                                   enabledSourceIDs: Set(sources.map(\.id)))
        if pruned != lastSources {
            lastSources = pruned
            persistLastSources()
        }
    }

    private func startObserving() {
        guard workspaceObservers.isEmpty else { return }
        seenActive = Set(workspace.runningApplications.compactMap(\.bundleIdentifier))

        let center = workspace.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            self?.appDidActivate(note.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication)
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication)?.bundleIdentifier else { return }
            // A relaunch starts the app's first-activation window again even
            // if an earlier process had already been seen.
            self?.seenActive.remove(bundleID)
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication)?.bundleIdentifier else { return }
            self?.seenActive.remove(bundleID)
        })

        let distributed = DistributedNotificationCenter.default()
        distributedObservers.append(distributed.addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, queue: .main
        ) { [weak self] _ in self?.sourceDidChange() })
        distributedObservers.append(distributed.addObserver(
            forName: NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() })

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.configurationDidChange() }
    }

    private func stopObserving() {
        let center = workspace.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
        let distributed = DistributedNotificationCenter.default()
        distributedObservers.forEach { distributed.removeObserver($0) }
        distributedObservers.removeAll()
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
            self.defaultsObserver = nil
        }
        seenActive.removeAll()
        lastReportedSourceID = nil
    }

    // MARK: - Activation

    private func appDidActivate(_ app: NSRunningApplication?) {
        guard let bundleID = app?.bundleIdentifier, !bundleID.isEmpty else { return }
        let isFirst = !seenActive.contains(bundleID)
        seenActive.insert(bundleID)

        let previousReported = lastReportedSourceID
        let initialReading = InputSourceSelection.currentReading()
        currentSource = initialReading

        guard bundleID != ownBundleID else { return }

        var switchedByRule = false
        let secureInput = IsSecureEventInputEnabled()
        if isRunning {
            if AutoInputSourceSupport.shouldSuppressSwitch(bundleID: bundleID,
                                                           secureInputEnabled: secureInput) {
                AppLog.notice(.autoInputSource,
                              "switch_suppressed reason=secure_input_prompt bundle=\(bundleID)",
                              rateLimitKey: "suppressed:\(bundleID)", interval: 30)
            } else {
                let decision = AutoInputSourceSupport.decision(
                    bundleID: bundleID,
                    firstActivation: isFirst,
                    configuration: configuration,
                    lastSources: lastSources,
                    enabledSourceIDs: Set(sources.map(\.id)),
                    currentSourceID: initialReading?.id)
                if let sourceID = decision.sourceID {
                    switchedByRule = select(sourceID: sourceID)
                    if switchedByRule {
                        AppLog.debug(.autoInputSource,
                                     "switch_applied bundle=\(bundleID) target=\(sourceID) secureInput=\(secureInput)")
                    } else {
                        AppLog.warning(.autoInputSource,
                                       "switch_failed bundle=\(bundleID) target=\(sourceID) secureInput=\(secureInput)",
                                       rateLimitKey: "switch-fail:\(sourceID)", interval: 30)
                    }
                }
            }
        }

        let finalReading = currentSource ?? InputSourceSelection.currentReading()
        let changed = switchedByRule || (finalReading?.id != nil && finalReading?.id != previousReported)
        if let id = finalReading?.id {
            lastReportedSourceID = id
        }

        if isIndicatorRunning, let reading = finalReading {
            presentIndicatorIfNeeded(reading: reading,
                                     trigger: .appActivated(sourceChanged: changed),
                                     processID: app?.processIdentifier ?? 0)
        }
    }

    /// Records what the frontmost app is typing with. The system posts this
    /// notification for manual switches and for Tina's own, so "remember
    /// last source" needs no separate bookkeeping.
    private func sourceDidChange() {
        let reading = InputSourceSelection.currentReading()
        currentSource = reading
        let previousReported = lastReportedSourceID
        let changed = reading?.id != nil && reading?.id != previousReported
        if let id = reading?.id {
            lastReportedSourceID = id
        }

        if isRunning,
           let bundleID = workspace.frontmostApplication?.bundleIdentifier,
           !bundleID.isEmpty, bundleID != ownBundleID,
           let sourceID = reading?.id,
           lastSources[bundleID] != sourceID {
            lastSources[bundleID] = sourceID
            persistLastSources()
        }

        if isIndicatorRunning, changed, let reading {
            let pid = workspace.frontmostApplication?.processIdentifier ?? 0
            presentIndicatorIfNeeded(reading: reading,
                                     trigger: .sourceChanged,
                                     processID: pid)
        }
    }

    /// Shows a live preview of the indicator using the current input source
    /// when adjusting indicator preferences in Settings.
    func previewIndicator() {
        guard AppFeature.autoInputSource.isAvailable else { return }
        let settings = AutoInputSourceIndicatorSettings.load(from: defaults)
        guard settings.enabled, let reading = InputSourceSelection.currentReading() else { return }
        var previewSettings = settings
        previewSettings.caretOnly = false
        previewSettings.preferCaret = false
        AutoInputSourceIndicatorHUD.show(
            reading: reading,
            iconURL: InputSourceSelection.currentIconURL(),
            settings: previewSettings,
            caretRect: nil
        )
    }

    private func presentIndicatorIfNeeded(reading: InputSourceSelection.Reading,
                                          trigger: AutoInputSourceIndicatorTrigger,
                                          processID: pid_t) {
        let settings = AutoInputSourceIndicatorSettings.load(from: defaults)
        guard settings.enabled else { return }
        if !AutoInputSourceSupport.shouldShowIndicator(
            settings: settings, trigger: trigger, hasCaret: true) {
            return
        }

        let iconURL = InputSourceSelection.currentIconURL()
        let wantsCaret = (settings.preferCaret || settings.caretOnly) && !IsSecureEventInputEnabled()
        indicatorRequestToken += 1
        let token = indicatorRequestToken

        if wantsCaret, processID > 0 {
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            AutoInputSourceCaretLocator.locate(processID: processID,
                                               primaryScreenHeight: primaryHeight) { [weak self] caretRect in
                guard let self, self.indicatorRequestToken == token, self.isIndicatorRunning else { return }
                guard AutoInputSourceSupport.shouldShowIndicator(
                    settings: settings, trigger: trigger, hasCaret: caretRect != nil) else { return }
                AutoInputSourceIndicatorHUD.show(reading: reading,
                                                 iconURL: iconURL,
                                                 settings: settings,
                                                 caretRect: caretRect)
            }
        } else {
            guard AutoInputSourceSupport.shouldShowIndicator(
                settings: settings, trigger: trigger, hasCaret: false) else { return }
            AutoInputSourceIndicatorHUD.show(reading: reading,
                                             iconURL: iconURL,
                                             settings: settings,
                                             caretRect: nil)
        }
    }

    @discardableResult
    func select(sourceID: String) -> Bool {
        guard InputSourceSelection.select(sourceID: sourceID) else { return false }
        currentSource = InputSourceSelection.currentReading()
        return true
    }

    // MARK: - Editing

    func addRule(bundleID: String, appName: String) {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AutoInputSourceSupport.isValidBundleID(id),
              !configuration.rules.contains(where: { $0.bundleID == id }) else { return }
        configuration.rules.append(AutoInputSourceRule(
            bundleID: id,
            appName: appName.trimmingCharacters(in: .whitespacesAndNewlines),
            timings: AutoInputSourceTimings(firstActivation: .followGlobal,
                                            reactivation: .followGlobal)))
        persistConfiguration()
    }

    func removeRule(bundleID: String) {
        configuration.rules.removeAll { $0.bundleID == bundleID }
        persistConfiguration()
    }

    func updateRule(bundleID: String, firstActivation: Bool,
                    behavior: AutoInputSourceBehavior) {
        guard let index = configuration.rules.firstIndex(where: { $0.bundleID == bundleID })
        else { return }
        if firstActivation {
            configuration.rules[index].timings.firstActivation = behavior
        } else {
            configuration.rules[index].timings.reactivation = behavior
        }
        persistConfiguration()
    }

    func updateGlobal(firstActivation: Bool, behavior: AutoInputSourceBehavior) {
        // The global default has nothing above it to follow.
        let behavior = behavior.withoutFollowGlobal
        if firstActivation {
            configuration.global.firstActivation = behavior
        } else {
            configuration.global.reactivation = behavior
        }
        persistConfiguration()
    }

    func addExclusion(bundleID: String) {
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AutoInputSourceSupport.isValidBundleID(id),
              !configuration.excludedBundleIDs.contains(id) else { return }
        configuration.excludedBundleIDs.append(id)
        persistConfiguration()
    }

    func removeExclusion(bundleID: String) {
        configuration.excludedBundleIDs.removeAll { $0 == bundleID }
        persistConfiguration()
    }

    func replaceConfiguration(with new: AutoInputSourceConfiguration) {
        configuration = AutoInputSourceSupport.sanitized(new)
        persistConfiguration()
    }

    // MARK: - Rules file

    func exportData() -> Data {
        AutoInputSourceSupport.exportData(configuration)
    }

    func importConfiguration(from data: Data)
        -> Result<AutoInputSourceConfiguration, AutoInputSourceSupport.ImportFailure> {
        let result = AutoInputSourceSupport.importConfiguration(from: data)
        if case .success(let imported) = result {
            replaceConfiguration(with: imported)
        }
        return result
    }

    // MARK: - Storage

    private func reloadConfiguration() {
        let raw = defaults.string(forKey: DefaultsKey.autoInputSourceData)
        guard raw != storedConfiguration else { return }
        configuration = AutoInputSourceSupport.decodeConfiguration(raw)
        storedConfiguration = raw
    }

    private func reloadLastSources() {
        lastSources = AutoInputSourceSupport.decodeLastSources(
            defaults.string(forKey: DefaultsKey.autoInputSourceLastSources))
    }

    /// Picks up changes made outside this service, such as a settings import
    /// from Tina's own settings backup.
    private func configurationDidChange() {
        let before = storedConfiguration
        reloadConfiguration()
        // Enabled input sources have their own notification; only a changed
        // rules blob needs the current source and list read again here.
        if before != storedConfiguration { refresh() }
    }

    private func persistConfiguration() {
        configuration = AutoInputSourceSupport.sanitized(configuration)
        let raw = AutoInputSourceSupport.encodeConfiguration(configuration)
        storedConfiguration = raw
        defaults.set(raw, forKey: DefaultsKey.autoInputSourceData)
    }

    private func persistLastSources() {
        defaults.set(AutoInputSourceSupport.encodeLastSources(lastSources),
                     forKey: DefaultsKey.autoInputSourceLastSources)
    }

    // MARK: - Text input sources

    private static func readOptions() -> [AutoInputSourceOption] {
        InputSourceSelection.selectableInputSources().compactMap { source in
            guard let id = InputSourceSelection.inputSourceString(
                source, property: kTISPropertyInputSourceID), !id.isEmpty
            else { return nil }
            return AutoInputSourceOption(
                id: id,
                name: InputSourceSelection.inputSourceString(
                    source, property: kTISPropertyLocalizedName) ?? id,
                code: InputSourceSelection.shortCode(
                    languages: InputSourceSelection.languages(of: source)),
                isLayout: InputSourceSelection.inputSourceString(
                    source, property: kTISPropertyInputSourceType)
                    == kTISTypeKeyboardLayout as String)
        }
    }
}
