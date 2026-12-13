// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI
import UniformTypeIdentifiers

final class ScreenshotAutomation: ObservableObject {
    typealias Capture = ScreenshotSelectionController.Capture
    static let shared = ScreenshotAutomation()
    static let portableKey = DefaultsKey.screenshotAutomationPresets
    private static let localKey = "screenshotAutomationLocal"
    struct Local: Codable {
        var corners: [String: UUID] = [:]
        var regions: [UUID: ScreenshotTriggerRegion] = [:]
        var directories: [UUID: ScreenshotAutomationTarget]?
        var receivers: [UUID: ScreenshotAutomationTarget]?
        var pinGroups: [UUID: Int]?
        var external = false
        var grants: [UUID: Data] = [:]
    }

    @Published var config: ScreenshotPresetConfiguration {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: Self.portableKey)
            changed()
        }
    }
    @Published var local: Local {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(local), forKey: Self.localKey)
            changed()
        }
    }
    @Published private(set) var latest: ScreenshotPresetTask?
    @Published private(set) var portFailed = false
    let triggers = ScreenshotTrigger()
    private let cli = ScreenshotAutomationCLI()
    private var panel: NSPanel?
    private var running = false
    private var active: UUID?
    private(set) var activePreset: ScreenshotPreset?
    private struct Retry {
        let prefix: String
        let image: Capture
        let keys: Set<String>
    }
    private var retries: [Retry] = []
    private var retryQueue: [Retry] = []
    private var repairing = false
    private var displays: [Capture] = []
    private var layout: [ScreenshotTriggerRegion]?
    private var retryExpiry: DispatchWorkItem?
    private var externalTask: UUID?
    private var windowCompletion: ((String) -> Void)?
    private var history: [ScreenshotPresetTask] = []
    private var timeoutTimer: Timer?
    private weak var outputEditor: ScreenshotEditorController?
    private var clipboardRevision: Int?
    private var deadline = 0.0
    private var files: [URL] = []
    private var fileIndex = 0
    private var resultPrefix: String {
        retryQueue.first?.prefix ?? (max(files.count, displays.count) > 1 ? "\(fileIndex + 1):" : "")
    }
    @Published private(set) var lastRegion: ScreenshotTriggerRegion?
    private var picker: NSOpenPanel?
    private var alert: NSAlert?
    private var captureWork: Task<Void, Never>?

    private init() {
        let defaults = UserDefaults.standard
        config = Self.load()
        local = defaults.data(forKey: Self.localKey).flatMap {
            try? JSONDecoder().decode(Local.self, from: $0)
        } ?? Local()
    }

    private static func load() -> ScreenshotPresetConfiguration {
        UserDefaults.standard.data(forKey: portableKey).flatMap {
            try? JSONDecoder().decode(ScreenshotPresetConfiguration.self, from: $0)
        } ?? ScreenshotPresetConfiguration()
    }

    func sync() {
        guard AppFeature.screenshot.isAvailable else { stop(); return }
        let saved = Self.load()
        if saved != config { config = saved }
        running = true
        refresh()
    }

    private func changed() {
        if !repairing { clearRetry() }
        if active != nil && !ScreenshotWorkspaceAction.changingTriggers { finish("cancelled") }
        if running { refresh() }
    }

    private func refresh() {
        portFailed = !cli.listen(local.external)
        triggers.sync(self)
    }

    func stop() {
        running = false
        picker?.cancel(nil)
        lastRegion = nil
        clearRetry()
        triggers.stop()
        _ = cli.listen(false)
        finish("cancelled")
        history.removeAll()
        latest = nil
        panel?.close()
        panel = nil
    }

    func showPresets() {
        guard AppFeature.screenshot.isAvailable else { return }
        sync()
        if panel == nil {
            let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 580, height: 580),
                                 styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = ScreenshotAutomationStrings().presets
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ScrollView { ScreenshotAutomationSettings().padding() })
            window.center()
            panel = window
        }
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
    }

    func runDefault(capture: Capture) {
        runDefault(captures: [capture])
    }

    func runDefault(captures: [Capture]) {
        guard let first = captures.first,
              let plan = config.presets.first(where: { $0.valid && $0.workspace == nil }),
              captures.count == 1 || plan.allowsBatch,
              run(plan, capture: first, batch: captures.count > 1 ? captures : []) else {
            QuickToolHUD.show(icon: "exclamationmark.triangle", message: ScreenshotAutomationStrings().shot.captureFailed)
            showPresets()
            return
        }
    }

    // Continue the workspace job with the same task ID. The window is
    // already captured, so the destination preset must not acquire it again.
    func deliverWindow(_ capture: Capture, completion: @escaping (String) -> Void) {
        guard let id = active, activePreset?.workspace == "window", externalTask == nil,
              let plan = config.presets.first(where: { $0.valid && $0.workspace == nil }) else {
            completion("failed")
            return
        }
        var image = capture
        if image.outputOverride == nil && UserDefaults.standard.bool(forKey: DefaultsKey.screenshotAnnotateFirst) {
            image.outputOverride = .edit
        }
        windowCompletion = completion
        activePreset = plan
        deadline = .infinity
        layout = ScreenshotTriggerRegion.layout
        latest = ScreenshotPresetTask(plan, id: id)
        deliver(image, id, plan)
    }

    /// Call for successful, fresh region selections only. Never retain the image.
    func rememberRegion(_ rect: CGRect) {
        guard running, AppFeature.screenshot.isAvailable else { return }
        lastRegion = NSScreen.screens.first(where: { $0.frame.contains(rect) }).flatMap {
            let region = ScreenshotTriggerRegion(screen: $0, rect: rect)
            return region.valid ? region : nil
        }
    }

    func ready(_ plan: ScreenshotPreset) -> Bool {
        guard plan.valid else { return false }
        if let key = plan.workspace { return ScreenshotWorkspaceAction(rawValue: key)?.available == true }
        guard ["fixed", "last"].contains(plan.source) else { return true }
        let region = plan.source == "last" ? lastRegion : local.regions[plan.id]
        return region?.valid == true && region?.screen != nil
            && (plan.source != "fixed" || region?.fits(plan.aspect) == true)
    }

    func directory(_ plan: ScreenshotPreset) -> URL? {
        plan.needsDirectory ? local.directories?[plan.id]?.resolve(application: false) : nil
    }

    func pinGroup(_ plan: ScreenshotPreset) -> Int? {
        guard plan.needsPinGroup, let id = local.pinGroups?[plan.id],
              ScreenshotPinController.shared.groups[id] != nil else { return nil }
        return id
    }

    func setPinGroup(_ plan: ScreenshotPreset, group: Int?) {
        guard let index = config.presets.firstIndex(of: plan) else { return }
        repairing = latest?.preset == plan.id
        defer { repairing = false }
        var updated = local
        if updated.pinGroups == nil { updated.pinGroups = [:] }
        updated.pinGroups?[plan.id] = group
        local = updated
        config.presets[index].customPinGroup = group == nil ? nil : true
    }

    func receiver(_ plan: ScreenshotPreset) -> URL? {
        plan.destinations.contains("open") ? local.receivers?[plan.id]?.resolve(application: true) : nil
    }

    func chooseTarget(_ plan: ScreenshotPreset, application: Bool) {
        guard running, active == nil, picker == nil, AppFeature.screenshot.isAvailable else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = !application
        panel.canChooseFiles = application
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = !application
        if application { panel.allowedContentTypes = [.applicationBundle] }
        picker = panel
        defer { picker = nil }
        guard panel.runModal() == .OK, running, AppFeature.screenshot.isAvailable, active == nil,
              let index = config.presets.firstIndex(of: plan), let url = panel.url else { return }
        guard let target = ScreenshotAutomationTarget(url, application: application) else {
            QuickToolHUD.show(icon: "exclamationmark.triangle", message: ScreenshotAutomationStrings().shot.captureFailed)
            return
        }
        repairing = latest?.preset == plan.id
        defer { repairing = false }
        var revised = local
        if application {
            if revised.receivers == nil { revised.receivers = [:] }
            revised.receivers?[plan.id] = target
        } else {
            if revised.directories == nil { revised.directories = [:] }
            revised.directories?[plan.id] = target
            if !plan.needsDirectory { config.presets[index].customDirectory = true }
        }
        local = revised
    }

    func preview(_ plan: ScreenshotPreset) -> String {
        let t = ScreenshotAutomationStrings()
        var lines = [t.preview(plan)]
        if plan.source == "fixed", let area = local.regions[plan.id] {
            lines.append((area.screen?.localizedName ?? "⚠") + " " + NSStringFromRect(area.rect))
        }
        if plan.needsPinGroup {
            let group = pinGroup(plan).map { ScreenshotPinController.shared.groupName($0) }
            lines.append(t.shot.pinButton + " · " + (group ?? "⚠"))
        }
        if plan.needsDirectory { lines.append(t.shot.folderLabel + " · " + (directory(plan)?.path ?? "⚠")) }
        if plan.destinations.contains("open") { lines.append(t.label("open") + " · " + (receiver(plan)?.path ?? "⚠")) }
        return lines.joined(separator: "\n")
    }

    func grant(_ plan: ScreenshotPreset) -> Data? {
        guard plan.permitsGrant, plan.source != "fixed" || ready(plan) else { return nil }
        let base = directory(plan)
        guard plan.unavailableOutputs(directory: base, receiver: receiver(plan)).isEmpty else { return nil }
        var save: ScreenshotPresetSaveGrant?
        if plan.destinations.contains("save") {
            let defaults = UserDefaults.standard
            let folder = base?.path ?? defaults.string(forKey: DefaultsKey.screenshotSaveFolder) ?? ""
            let pattern = defaults.string(forKey: DefaultsKey.screenshotSaveSubfolder) ?? ""
            let expanded = ScreenshotSupport.expandSaveSubfolder(pattern, date: Date())
            guard let binding = ScreenshotPresetSaveBinding(folder: folder, subfolder: pattern, expanded: expanded)
            else { return nil }
            save = ScreenshotPresetSaveGrant(binding)
        }
        return plan.grantData(region: local.regions[plan.id], save: save,
                              directory: local.directories?[plan.id], receiver: local.receivers?[plan.id],
                              displays: plan.source == "each" ? ScreenshotTriggerRegion.layout : nil, pinGroup: pinGroup(plan))
    }

    func authorized(_ plan: ScreenshotPreset) -> Bool {
        guard let stored = local.grants[plan.id] else { return false }
        return stored == grant(plan)
    }

    @discardableResult
    func invoke(action: String) -> String {
        let denied = #"{"state":"denied"}"#
        guard running, AppFeature.screenshot.isAvailable, local.external,
              let command = ScreenshotAutomationCommand(action) else { return denied }
        func encode<T: Encodable>(_ value: T) -> String {
            guard let data = try? JSONEncoder().encode(value) else { return denied }
            return String(decoding: data, as: UTF8.self)
        }
        switch command {
        case .list: return encode(config.presets.filter(authorized).map(\.id))
        case .run(let id, let timeout):
            guard let plan = config.preset(id), authorized(plan),
                  run(plan, timeout: timeout, external: true), let latest else { return denied }
            return encode(latest)
        case .status(let id), .cancel(let id):
            if command == .cancel(id), externalTask == id { finish("cancelled") }
            guard let result = history.first(where: { $0.id == id })
                    ?? (externalTask == id ? latest : nil),
                  let plan = config.preset(result.preset), authorized(plan) else { return denied }
            return encode(result)
        }
    }

    var available: Bool {
        running && AppFeature.screenshot.isAvailable && active == nil && picker == nil && ScreenshotTrigger.allowed
    }

    @discardableResult
    func run(_ plan: ScreenshotPreset, capture: Capture? = nil, batch: [Capture] = [], region: ScreenshotTriggerRegion? = nil,
             timeout: Double = 120, external: Bool = false) -> Bool {
        guard plan.valid, running, AppFeature.screenshot.isAvailable, active == nil, picker == nil,
              !ScreenshotTrigger.locked,
              batch.isEmpty || (capture != nil && plan.allowsBatch && region == nil),
              !external || (local.external && authorized(plan) && capture == nil && region == nil),
              capture != nil || region != nil || ready(plan),
              capture != nil || ScreenshotTrigger.permits(workspace: plan.workspace) else { return false }
        let captureRegion = region ?? (plan.source == "last" ? lastRegion : local.regions[plan.id])
        clearRetry()
        if let key = plan.workspace {
            guard region == nil, capture == nil, let action = ScreenshotWorkspaceAction(rawValue: key),
                  action.available else { return false }
            let job = ScreenshotPresetTask(plan)
            active = job.id
            activePreset = plan
            externalTask = external ? job.id : nil
            latest = job
            latest?.results = [key: "pending"]
            action.perform { [weak self] result in
                guard let self, self.active == job.id else { return }
                self.finish(result)
            }
            return true
        }
        let windowJob = capture == nil && region == nil && plan.source == "window"
        let target = windowJob ? ScreenshotWorkspaceTarget.front() : nil
        guard !windowJob || target != nil else { return false }
        if capture == nil && region == nil && plan.source == "clipboard" {
            clipboardRevision = NSPasteboard.general.changeCount
        }
        panel?.orderOut(nil)
        if capture == nil && (region != nil || !plan.localInput) { layout = ScreenshotTriggerRegion.layout }
        var pending = ScreenshotPresetTask(plan)
        if batch.count > 1 {
            displays = batch
            layout = ScreenshotTriggerRegion.layout
            pending.beginBatch(count: batch.count)
        }
        if !retryQueue.isEmpty {
            pending.results = [:]
            for retry in retryQueue {
                for key in retry.keys { pending.results[retry.prefix + key] = "pending" }
            }
        }
        activePreset = plan
        let job = pending
        active = job.id
        externalTask = external ? job.id : nil
        latest = job
        deadline = ProcessInfo.processInfo.systemUptime + timeout
        if external {
            scheduleTimeout(job.id, after: timeout)
        } else {
            // A local editor or panel can remain open for as long as the user needs.
            deadline = .infinity
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (capture == nil ? plan.delay : 0)) { [weak self] in
            self?.beginCapture(plan, id: job.id, capture: capture, region: region,
                               captureRegion: captureRegion, target: target)
        }
        return true
    }

    private func scheduleTimeout(_ id: UUID, after timeout: Double) {
        let expire = Timer(timeInterval: timeout, repeats: false) { [weak self] _ in
            if self?.active == id { self?.finish("timeout") }
        }
        timeoutTimer = expire
        RunLoop.main.add(expire, forMode: .common)
        RunLoop.main.add(expire, forMode: .modalPanel)
    }

    private func beginCapture(_ plan: ScreenshotPreset, id: UUID, capture: Capture?,
                              region: ScreenshotTriggerRegion?, captureRegion: ScreenshotTriggerRegion?,
                              target: ScreenshotWorkspaceTarget?) {
        guard self.check(id, plan) else { return }
        if let capture { self.deliver(capture, id, plan); return }
        guard ScreenshotTrigger.allowed else { self.finish("denied"); return }
        if plan.localInput && region == nil {
            self.importInput(plan, id: id)
        } else if region != nil || ["fixed", "last", "all", "each"].contains(plan.source) {
            guard Permissions.shared.screenRecording else {
                Permissions.shared.requestScreenRecording()
                self.finish("denied")
                return
            }
            self.captureWork = Task { @MainActor in
                guard self.check(id, plan) else { return }
                let images = await ScreenshotTriggerRegion.capture(captureRegion,
                    all: region == nil && plan.source == "all", separate: region == nil && plan.source == "each",
                    includePointer: plan.includePointer)
                guard self.check(id, plan) else { return }
                guard Permissions.shared.screenRecording, CGPreflightScreenCaptureAccess() else {
                    self.finish("denied")
                    return
                }
                guard let images, let image = images.first else { self.finish("failed"); return }
                if images.count > 1 {
                    self.displays = images
                    self.latest?.beginBatch(count: images.count)
                }
                if let region { self.lastRegion = region }
                self.deliver(image, id, plan)
            }
        } else {
            ScreenshotService.shared.requestPresetCapture(source: plan.source, target: target) { image in
                guard self.check(id, plan) else { return }
                guard let image else {
                    self.finish(Permissions.shared.screenRecording ? "cancelled" : "denied")
                    return
                }
                if plan.source == "region" { self.rememberRegion(image.anchorRect) }
                self.deliver(image, id, plan)
            }
        }
    }

    private func check(_ id: UUID, _ plan: ScreenshotPreset) -> Bool {
        guard active == id else { return false }
        guard ProcessInfo.processInfo.systemUptime < deadline else { finish("timeout"); return false }
        if let layout, layout != ScreenshotTriggerRegion.layout {
            finish("cancelled")
            return false
        }
        if let clipboardRevision, NSPasteboard.general.changeCount != clipboardRevision {
            finish("denied")
            return false
        }
        guard running, AppFeature.screenshot.isAvailable, !ScreenshotTrigger.locked,
              externalTask == nil || (local.external && authorized(plan)) else { finish("denied"); return false }
        return true
    }

    private func deliver(_ input: Capture, _ id: UUID, _ plan: ScreenshotPreset) {
        guard check(id, plan) else { return }
        var image = input
        if !input.anchorRect.isEmpty, input.naming == .empty {
            image.naming = ScreenshotCaptureEngine.namingSource(anchorRect: input.anchorRect,
                                                               refreshOrigin: input.refreshOrigin)
        }
        if plan.confirm || plan.localInput {
            let dialog = NSAlert()
            dialog.messageText = resultPrefix + plan.name
            dialog.informativeText = preview(plan)
            let thumbnail = NSImageView(frame: CGRect(x: 0, y: 0, width: 300, height: 180))
            thumbnail.image = NSImage(cgImage: image.image, size: .zero)
            dialog.accessoryView = thumbnail
            dialog.addButton(withTitle: ScreenshotAutomationStrings().run)
            dialog.addButton(withTitle: FeatureStrings.screenshot(L10n.shared.language).cancel)
            alert = dialog
            NSApp.activate()
            let response = dialog.runModal()
            guard check(id, plan) else { return }
            alert = nil
            guard response == .alertFirstButtonReturn else { finish("cancelled"); return }
        }
        guard plan.requiresEditor(overrideEdit: image.outputOverride == .edit) else {
            dispatchApproved(image, id, plan)
            return
        }
        let naming = image.naming
        guard let editor = ScreenshotService.shared.editForOutput(
            image: image.image, scale: image.scale, refreshOrigin: image.refreshOrigin,
            onConfirm: { [weak self] flattened, scale in
                guard let self, self.check(id, plan), let editor = self.outputEditor else { return false }
                var approved = Capture(image: flattened, scale: scale, anchorRect: .zero)
                approved.naming = naming
                if plan.finalOutputs.contains("pin") {
                    approved.pinDocument = PinDocument(editor.model, withBackdrop: true)
                    if approved.pinDocument != nil { approved.refreshOrigin = editor.refreshOrigin }
                    let group = self.pinGroup(plan)
                    guard !plan.needsPinGroup || group != nil,
                          ScreenshotService.shared.pinCapture(approved, group: group, position: plan.pinPosition)
                    else { return false }
                    guard self.active == id else { return false }
                    self.latest?.record(self.resultPrefix + "pin", success: true)
                }
                editor.onOutputCancel = nil
                self.outputEditor = nil
                self.latest?.record(self.resultPrefix + "edit", success: true)
                self.dispatchApproved(approved, id, plan)
                return true
            }) else { finish("failed"); return }
        outputEditor = editor
        editor.onOutputCancel = { [weak self] in
            guard let self, self.active == id else { return }
            self.outputEditor = nil
            self.finish("cancelled")
        }
    }

    private func dispatchApproved(_ image: Capture, _ id: UUID, _ plan: ScreenshotPreset) {
        guard check(id, plan) else { return }
        // A copy destination may itself advance the pasteboard; the clipboard
        // source was already consumed when it was read.
        clipboardRevision = nil
        let pending = latest?.pendingOutputs(plan, prefix: resultPrefix) ?? []
        let first = pending.subtracting(["ocr"])
        output(image, id, plan, keys: first.isEmpty ? pending : first)
    }

    private func output(_ image: Capture, _ id: UUID, _ plan: ScreenshotPreset, keys: Set<String>) {
        let prefix = resultPrefix
        var completed = false
        // Only the live pin needs editable layers. OCR and retries retain the raster alone.
        let raster = image.rasterOnly
        let base = directory(plan)
        let app = local.receivers?[plan.id]
        var missing = plan.unavailableOutputs(directory: base, receiver: app?.resolve(application: true))
        let group = pinGroup(plan)
        if plan.needsPinGroup && group == nil { missing.insert("pin") }
        ScreenshotService.shared.performOutputs(image, destinations: keys.subtracting(missing),
            directory: base, receiver: app, pinGroup: group, pinPosition: plan.pinPosition,
            isCurrent: { [weak self] in !completed && self?.check(id, plan) == true },
            progress: { [weak self] key, result in
                guard let self, !completed, self.active == id, keys.contains(key) else { return }
                self.latest?.record(prefix + key, result: result)
                _ = self.check(id, plan)
            }) { [raster] results in
            guard !completed, self.check(id, plan), prefix == self.resultPrefix else { return }
            completed = true
            for key in keys {
                self.latest?.record(prefix + key, result: results[key] ?? .failed)
            }
            if self.latest?.results[self.resultPrefix + "ocr"] == "pending" {
                self.output(raster, id, plan, keys: ["ocr"])
                return
            }
            let failures = plan.finalOutputs.filter { self.latest?.results[prefix + $0] == "failed" }
            if !failures.isEmpty, self.externalTask == nil, (!self.displays.isEmpty || self.retries.count < 8) {
                self.retries.append(Retry(prefix: prefix, image: raster, keys: failures))
            }
            if !self.retryQueue.isEmpty {
                self.retryQueue.removeFirst()
                if let next = self.retryQueue.first {
                    self.deliverRetry(next, id, plan)
                    return
                }
            } else if self.files.count > 1 {
                self.advanceFile(id, plan)
                return
            } else if self.fileIndex + 1 < self.displays.count {
                self.fileIndex += 1
                self.deliver(self.displays[self.fileIndex], id, plan)
                return
            }
            self.finish(self.latest?.outcome ?? "failed")
        }
    }

    private func clearRetry() {
        retryExpiry?.cancel()
        retryExpiry = nil
        if !retries.isEmpty {
            retries.removeAll()
            objectWillChange.send()
        }
    }

    var canRetry: Bool { active == nil && !retries.isEmpty }

    var retryTargets: [String] {
        retries.flatMap { retry in retry.keys.map { retry.prefix + $0 } }.sorted()
    }

    private func deliverRetry(_ retry: Retry, _ id: UUID, _ plan: ScreenshotPreset) {
        var revised = plan
        revised.destinations = retry.keys
        deliver(retry.image, id, revised)
    }

    func retry(_ target: String? = nil) {
        guard available, let latest, var plan = config.preset(latest.preset) else { return }
        var deferred: [Retry] = []
        for item in retries {
            let selected = item.keys.filter { target == nil || target == item.prefix + $0 }
            let remaining = item.keys.subtracting(selected)
            if !selected.isEmpty {
                retryQueue.append(Retry(prefix: item.prefix, image: item.image, keys: selected))
            }
            if !remaining.isEmpty {
                deferred.append(Retry(prefix: item.prefix, image: item.image, keys: remaining))
            }
        }
        guard let first = retryQueue.first else { return }
        plan.destinations = first.keys
        plan.confirm = true
        if run(plan, capture: first.image) {
            retries = deferred
        } else {
            retryQueue.removeAll()
        }
    }

    private func importInput(_ plan: ScreenshotPreset, id: UUID) {
        let strings = ScreenshotAutomationStrings()
        let dialog = NSAlert()
        dialog.messageText = plan.name
        dialog.informativeText = preview(plan)
        dialog.addButton(withTitle: strings.run)
        dialog.addButton(withTitle: strings.shot.cancel)
        let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 320, height: 60))
        field.isAutomaticTextCompletionEnabled = false
        if ["text", "html"].contains(plan.source) { dialog.accessoryView = field }
        NSApp.activate()
        if plan.source == "file" {
            let open = NSOpenPanel()
            open.allowedContentTypes = [.image]
            open.allowsMultipleSelection = plan.allowsMultipleFiles
            open.canChooseDirectories = false
            open.canChooseFiles = true
            picker = open
            open.begin { [weak self] response in
                guard let self, self.check(id, plan) else { return }
                self.picker = nil
                guard response == .OK, !open.urls.isEmpty else { self.finish("cancelled"); return }
                let urls = open.urls
                guard urls.count == 1 || plan.allowsMultipleFiles,
                      urls.allSatisfy({ $0.isFileURL && $0.host?.isEmpty != false }) else {
                    self.finish("denied")
                    return
                }
                self.files = urls
                self.latest?.beginBatch(count: urls.count)
                self.readFile(id, plan)
            }
            return
        }
        alert = dialog
        let response = dialog.runModal()
        guard check(id, plan) else { return }
        alert = nil
        guard response == .alertFirstButtonReturn else { finish("cancelled"); return }
        var text = field.stringValue
        if plan.source == "clipboard" {
            let board = NSPasteboard.general
            guard let count = clipboardRevision, board.changeCount == count else { finish("denied"); return }
            guard let types = board.types, ScreenshotPinInput.permits(types.map(\.rawValue)),
                  let items = board.pasteboardItems, items.count == 1, let item = items.first,
                  ScreenshotPinInput.permits(item.types.map(\.rawValue)),
                  !item.types.contains(.fileURL), board.changeCount == count else { finish("denied"); return }
            if let type = item.types.first(where: { [.png, .tiff, .init("public.jpeg"), .init("public.heic")].contains($0) }),
               let data = item.data(forType: type), board.changeCount == count {
                // The snapshot is consumed. Later clipboard changes, including
                // one made while an editor is open, no longer invalidate the run.
                clipboardRevision = nil
                decode(ScreenshotImageImport(data: data), id: id, plan: plan)
                return
            }
            text = item.string(forType: .string) ?? ""
            guard board.changeCount == count else { finish("denied"); return }
            clipboardRevision = nil
        }
        guard text.utf8.count <= 20000 else { finish("failed"); return }
        if plan.source == "html" { text = ScreenshotPinInput.sanitized(text).text }
        guard !text.isEmpty else { finish("failed"); return }
        let body = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor.black
        ])
        let bounds = body.boundingRect(with: CGSize(width: 720, height: CGFloat.greatestFiniteMagnitude),
                                      options: [.usesLineFragmentOrigin, .usesFontLeading]).integral
        guard bounds.height < 6000 else { finish("failed"); return }
        let image = NSImage(size: CGSize(width: bounds.width + 36, height: bounds.height + 36),
                            flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            body.draw(in: rect.insetBy(dx: 18, dy: 18))
            return true
        }
        guard let capture = ScreenshotService.imageCapture(from: image) else { finish("failed"); return }
        deliver(capture, id, plan)
    }

    private func readFile(_ id: UUID, _ plan: ScreenshotPreset) {
        guard check(id, plan) else { return }
        let url = files[fileIndex]
        captureWork = Task { @MainActor in
            guard check(id, plan) else { return }
            let result = await Task.detached(priority: .userInitiated) { () -> (image: CGImage, scale: CGFloat)? in
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .volumeIsLocalKey]),
                      values.isRegularFile == true, values.volumeIsLocal == true,
                      let input = ScreenshotImageImport(url: url) else { return nil }
                return input.decode()
            }.value
            guard check(id, plan) else { return }
            guard let result else {
                for key in plan.destinations { latest?.results[resultPrefix + key] = "failed" }
                advanceFile(id, plan)
                return
            }
            deliver(.init(image: result.image, scale: result.scale, anchorRect: .zero), id, plan)
        }
    }

    private func advanceFile(_ id: UUID, _ plan: ScreenshotPreset) {
        guard check(id, plan) else { return }
        fileIndex += 1
        if fileIndex < files.count {
            readFile(id, plan)
        } else {
            finish(latest?.outcome ?? "failed")
        }
    }

    private func decode(_ input: ScreenshotImageImport?, id: UUID, plan: ScreenshotPreset) {
        guard let input else { finish("failed"); return }
        captureWork = Task { @MainActor in
            guard check(id, plan) else { return }
            let result = await Task.detached(priority: .userInitiated) { input.decode() }.value
            guard check(id, plan) else { return }
            guard let result else { finish("failed"); return }
            deliver(.init(image: result.image, scale: result.scale, anchorRect: .zero), id, plan)
        }
    }

    func cancel() { finish("cancelled") }

    private func finish(_ reason: String) {
        guard active != nil else { return }
        let workspace = activePreset?.workspace.flatMap { ScreenshotWorkspaceAction(rawValue: $0) }
        active = nil
        activePreset = nil
        files.removeAll()
        displays.removeAll()
        layout = nil
        retryQueue.removeAll()
        if ["failed", "success"].contains(reason), !retries.isEmpty {
            let expiry = DispatchWorkItem { [weak self] in self?.clearRetry() }
            retryExpiry = expiry
            DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: expiry)
        } else { clearRetry() }
        fileIndex = 0
        if ["cancelled", "timeout", "denied"].contains(reason) {
            if let workspace {
                MainActor.assumeIsolated { workspace.cancelPending() }
            } else {
                ScreenshotService.shared.cancelPresetWork()
            }
        }
        picker?.cancel(nil)
        picker = nil
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        clipboardRevision = nil
        outputEditor?.onOutputCancel = nil
        // Detach expired or cancelled destinations. Preserve an in-progress
        // document as an ordinary editor, including its unsaved-change prompt.
        outputEditor?.onConfirm = nil
        outputEditor = nil
        captureWork?.cancel()
        captureWork = nil
        if let alert {
            if NSApp.modalWindow === alert.window { NSApp.abortModal() }
            alert.window.orderOut(nil)
            self.alert = nil
        }
        latest?.finish(reason)
        if let latest, let plan = config.preset(latest.preset), plan.workspace == nil,
           reason == "failed" || (reason == "success" && plan.silent == false) {
            let strings = ScreenshotAutomationStrings()
            let summary = latest.results.keys.sorted().map {
                strings.label($0) + latest.indicator(for: $0)
            }.joined(separator: " · ")
            QuickToolHUD.show(icon: "camera.viewfinder", message: summary)
        }
        if externalTask != nil, let latest {
            history.insert(latest, at: 0)
            history = Array(history.prefix(64))
        }
        externalTask = nil
        let completion = windowCompletion
        windowCompletion = nil
        completion?(reason)
    }
}
