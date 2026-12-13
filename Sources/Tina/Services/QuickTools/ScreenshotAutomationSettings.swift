// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct ScreenshotAutomationSettings: View {
    @ObservedObject private var service = ScreenshotAutomation.shared
    @ObservedObject private var triggers = ScreenshotAutomation.shared.triggers
    @ObservedObject private var l10n = L10n.shared
    private var t: ScreenshotAutomationStrings { .init() }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(t.presets).font(.headline)
                Spacer()
                Menu("+ " + t.run) {
                    ForEach(ScreenshotWorkspaceAction.allCases, id: \.rawValue) { action in
                        Button(action.title(language: l10n.language)) {
                            service.config.presets.append(.init(name: action.title(language: l10n.language),
                                                                workspace: action.rawValue))
                        }
                    }
                }
                Button("+ " + t.presets) {
                    service.config.presets.append(.init(name: t.presets + " \(service.config.presets.count + 1)"))
                }
            }
            Toggle(l10n.s.quickToolShortcutToggle, isOn: $service.config.shortcuts)
            Toggle(t.external, isOn: $service.local.external)
            if service.portFailed { Text(t.shot.captureFailed).foregroundStyle(.red) }
            if let latest = service.latest {
                if latest.state == "running" {
                    Button(t.shot.cancel) { service.cancel() }
                } else {
                    if service.canRetry {
                        Button(t.retry) { service.retry() }
                        if service.retryTargets.count > 1 {
                            ForEach(service.retryTargets, id: \.self) { target in
                                Button(t.retry + " · " + t.label(target)) { service.retry(target) }
                            }
                        }
                    }
                    Text(latest.results.keys.sorted().map {
                        t.label($0) + latest.indicator(for: $0)
                    }.joined(separator: " · "))
                }
            }
            ForEach($service.config.presets) { $plan in
                DisclosureGroup {
                    editor($plan)
                } label: {
                    Text((service.config.presets.first(where: { $0.valid && $0.workspace == nil })?.id == plan.id
                          ? "★ " + t.defaultPlan + " · " : "") + plan.name)
                }
            }
            Divider()
            Toggle(t.drag, isOn: $service.config.drag)
            if service.config.drag {
                target(t.drag, $service.config.dragPreset, drag: true)
                modifiers(t.drag, $service.config.dragFlags, allowNone: false)
                TextField(t.excluded, text: $service.config.dragExcluded)
                if !AXIsProcessTrusted() || triggers.dragFailed {
                    Button(l10n.s.permissionAccessibility) { Permissions.shared.requestAccessibility() }
                    Button(t.retry) { service.sync() }
                }
            }
            Toggle(t.corners, isOn: $service.config.corners)
            if service.config.corners {
                Stepper("\(Int(service.config.dwell * 1000)) ms", value: $service.config.dwell, in: 0.1...5, step: 0.1)
                modifiers(t.corners, $service.config.cornerFlags, allowNone: true)
                TextField(t.excluded, text: $service.config.cornerExcluded)
                ForEach(NSScreen.screens, id: \.displayID) { screen in
                    Text(screen.localizedName)
                    ForEach(ScreenshotTrigger.corners, id: \.self) { corner in
                        cornerRow(screen, corner)
                    }
                }
            }
        }
        .textFieldStyle(.roundedBorder)
        .onAppear { service.sync() }
    }

    private func cornerRow(_ screen: NSScreen, _ corner: String) -> some View {
        let key = ScreenshotTriggerRegion.key(screen) + corner
        let dock = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")
        let value = dock?["wvous-" + corner + "-corner"] as? Int ?? 0
        let label = ["tl": "↖", "tr": "↗", "bl": "↙", "br": "↘"][corner] ?? corner
        return target(label + (value > 1 ? " ⚠ " + t.conflict : ""),
                      Binding(get: { service.local.corners[key] }, set: { service.local.corners[key] = $0 }))
    }

    private func target(_ title: String, _ id: Binding<UUID?>, drag: Bool = false) -> some View {
        Picker(title, selection: id) {
            Text(l10n.s.shortcutNone).tag(UUID?.none)
            ForEach(service.config.presets.filter { !drag || $0.workspace == nil }) { plan in
                Text(plan.name).tag(Optional(plan.id))
            }
        }
    }

    private func modifiers(_ title: String, _ flags: Binding<Int>, allowNone: Bool) -> some View {
        Picker(title, selection: flags) {
            if allowNone { Text(l10n.s.shortcutNone).tag(0) }
            ForEach(1..<16, id: \.self) { value in
                Text(GlobalShortcutModifiers(rawValue: value).keyCaps.joined()).tag(value)
            }
        }
    }

    @ViewBuilder private func editor(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        VStack(alignment: .leading) {
            HStack {
                Toggle(t.enabled, isOn: binding.enabled)
                TextField(t.presets, text: binding.name)
                Button(t.run) { service.run(plan) }.disabled(!service.ready(plan))
            }
            if let key = plan.workspace {
                Picker(t.run, selection: Binding(get: { key }, set: { value in
                    if let action = ScreenshotWorkspaceAction(rawValue: value) {
                        var revised = plan
                        revised.workspace = value
                        if plan.name == ScreenshotWorkspaceAction(rawValue: key)?.title(language: l10n.language) {
                            revised.name = action.title(language: l10n.language)
                        }
                        binding.wrappedValue = revised
                    }
                })) {
                    ForEach(ScreenshotWorkspaceAction.allCases, id: \.rawValue) { action in
                        Text(action.title(language: l10n.language)).tag(action.rawValue)
                    }
                }
            } else {
                captureEditor(binding)
            }
            HStack {
                ShortcutRecorderButton(shortcut: GlobalShortcut(storageValue: plan.shortcut),
                    isEnabled: true, waitingTitle: l10n.s.shortcutRecording,
                    emptyTitle: l10n.s.shortcutNone, clearAction: { binding.shortcut.wrappedValue = "" },
                    invalidAction: { NSSound.beep() }, captureAction: { binding.shortcut.wrappedValue = $0.storageValue })
                Button(l10n.s.shortcutReset) { binding.shortcut.wrappedValue = "" }
                if triggers.failures.contains(plan.id) {
                    Text(l10n.s.shortcutUnavailable).foregroundStyle(.red)
                    ForEach(service.config.presets.filter {
                        $0.enabled && $0.id != plan.id && $0.shortcut == plan.shortcut
                    }) { other in
                        Text(other.name)
                    }
                    Button(t.retry) { service.sync() }
                }
            }
            TextField(t.excluded, text: binding.excluded)
            if service.local.external {
                Toggle(t.external, isOn: Binding(get: { service.authorized(plan) }, set: { on in
                    service.local.grants[plan.id] = on ? service.grant(plan) : nil
                })).disabled(service.grant(plan) == nil)
                Text("Tina --screenshot run " + plan.id.uuidString).font(.caption).textSelection(.enabled)
            }
            controls(plan)
        }
    }

    @ViewBuilder private func captureEditor(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        Picker(t.shot.captureButton, selection: binding.source) {
            ForEach(ScreenshotPreset.sources, id: \.self) { Text(t.label($0)).tag($0) }
        }
        if plan.source == "fixed" { region(binding) }
        if plan.source == "last" || plan.source == "fixed" {
            let area = plan.source == "last" ? service.lastRegion : service.local.regions[plan.id]
            if area?.screen == nil || area?.valid != true
                || (plan.source == "fixed" && (area?.fits(plan.aspect) != true
                    || (plan.fixedRatio != nil && plan.aspect == nil))) {
                Label(t.choose + " · " + t.fixed, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if plan.source == "last", let area {
                Text((area.screen?.localizedName ?? "") + " " + NSStringFromRect(area.rect))
            }
        }
        Stepper(t.shot.delayLabel + " \(plan.delay)s", value: binding.delay, in: 0...60, step: 0.1)
        if !plan.localInput { Toggle(t.confirm, isOn: binding.confirm) }
        options(binding)
        outputEditor(binding)
    }

    @ViewBuilder private func outputEditor(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)]) {
            ForEach(ScreenshotPreset.outputs, id: \.self) { key in
                Toggle(t.label(key), isOn: Binding(get: { plan.destinations.contains(key) }, set: { on in
                    var selected = plan.destinations
                    if on {
                        if key == "copy" { selected.remove("ocr") }
                        if key == "ocr" { selected.remove("copy") }
                        selected.insert(key)
                    } else { selected.remove(key) }
                    binding.destinations.wrappedValue = selected
                }))
            }
        }
        destinationEditor(binding)
    }

    @ViewBuilder private func destinationEditor(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        if plan.destinations.contains("pin") {
            let pins = ScreenshotPinController.shared
            HStack {
                Menu(pinText(.group) + " · " + (service.pinGroup(plan).map { pins.groupName($0) }
                        ?? (plan.needsPinGroup ? "⚠" : t.defaultPlan))) {
                    Button(t.defaultPlan) { service.setPinGroup(plan, group: nil) }
                    ForEach(pins.order, id: \.self) { id in
                        Button(pins.groupName(id)) { service.setPinGroup(plan, group: id) }
                    }
                }
                Picker(pinText(.align), selection: binding.pinPosition) {
                    Text(t.defaultPlan).tag(Int?.none)
                    ForEach(0..<9, id: \.self) { index in
                        Text(["↖", "↑", "↗", "←", "◎", "→", "↙", "↓", "↘"][index]).tag(Optional(index))
                    }
                }
            }
        }
        if plan.destinations.contains("save") {
            HStack {
                Button(t.shot.folderChoose) { service.chooseTarget(plan, application: false) }
                if plan.needsDirectory {
                    Button(t.defaultPlan) {
                        binding.customDirectory.wrappedValue = nil
                        service.local.directories?[plan.id] = nil
                    }
                } else { Text(t.defaultPlan) }
            }
        }
        if plan.destinations.contains("open") {
            Button(t.label("open")) { service.chooseTarget(plan, application: true) }
        }
        if plan.source == "each", !plan.destinations.isDisjoint(with: ["copy", "ocr"]) {
            Text("⚠ \(t.label("each")) · \(t.label("copy")) / \(t.label("ocr")) ✗")
                .foregroundStyle(.orange)
        }
        Text(service.preview(plan)).font(.caption)
    }

    @ViewBuilder private func options(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        if !plan.localInput && !["scrolling", "window"].contains(plan.source) {
            option(t.shot.pointerToggle, binding.includePointer)
        }
        if plan.source == "region" { option(t.shot.freezeToggle, binding.freeze) }
        if plan.source == "window" { option(t.shot.shadowLabel, binding.includeShadow) }
        Toggle(t.silent, isOn: Binding(get: { plan.silent ?? true }, set: { binding.silent.wrappedValue = $0 }))
    }

    private func option(_ title: String, _ binding: Binding<Bool?>) -> some View {
        Picker(title, selection: binding) {
            Text(t.defaultPlan).tag(Bool?.none)
            Text("✓").tag(Optional(true))
            Text("✗").tag(Optional(false))
        }.pickerStyle(.segmented)
    }

    private func controls(_ plan: ScreenshotPreset) -> some View {
        HStack {
            Button(t.duplicate) {
                var copy = plan
                copy.id = UUID()
                copy.name += " 2"
                copy.shortcut = ""
                service.config.presets.append(copy)
                var local = service.local
                local.regions[copy.id] = local.regions[plan.id]
                local.directories?[copy.id] = service.local.directories?[plan.id]
                local.receivers?[copy.id] = service.local.receivers?[plan.id]
                local.pinGroups?[copy.id] = service.local.pinGroups?[plan.id]
                service.local = local
            }
            if let index = service.config.presets.firstIndex(where: { $0.id == plan.id }) {
                Button("↑") { service.config.presets.swapAt(index, index - 1) }.disabled(index == 0)
                Button("↓") { service.config.presets.swapAt(index, index + 1) }
                    .disabled(index + 1 == service.config.presets.count)
            }
            Button(l10n.s.actionRemove, role: .destructive) {
                service.config.presets.removeAll { $0.id == plan.id }
                service.local.grants[plan.id] = nil
                service.local.regions[plan.id] = nil
                service.local.directories?[plan.id] = nil
                service.local.receivers?[plan.id] = nil
                service.local.pinGroups?[plan.id] = nil
                service.local.corners = service.local.corners.filter { $0.value != plan.id }
                if service.config.dragPreset == plan.id { service.config.dragPreset = nil }
            }
        }
    }

    @State private var pointUnits: Set<UUID> = []

    @ViewBuilder private func region(_ binding: Binding<ScreenshotPreset>) -> some View {
        let plan = binding.wrappedValue
        let id = plan.id
        let pixels = !pointUnits.contains(id)
        Menu(service.local.regions[id]?.screen?.localizedName ?? t.choose) {
            ForEach(NSScreen.screens, id: \.displayID) { screen in
                Button(screen.localizedName) {
                    var area = ScreenshotTriggerRegion(screen: screen, rect: screen.frame)
                    let display = area.geometry(on: screen)
                    if let previous = service.local.regions[id], let scale = previous.scale, scale > 0 {
                        let old = ScreenshotRegionDisplay(id: display.id, frame: previous.frame, scale: scale)
                        area.rect = display.presetDesktop(old.presetCoordinates(previous.rect, pixels: pixels), pixels: pixels)
                    } else {
                        area.linkDimensions(plan.aspect, widthChanged: true)
                        if area.rect.height > screen.frame.height {
                            area.rect.size.height = screen.frame.height
                            area.linkDimensions(plan.aspect, widthChanged: false)
                        }
                        area.rect.origin.y = screen.frame.maxY - area.rect.height
                    }
                    service.local.regions[id] = area
                }
            }
        }
        if let region = service.local.regions[id], let screen = region.screen {
            let display = region.geometry(on: screen)
            HStack {
                Picker(ScreenshotPrecisionText.coordinates.label(), selection: Binding(get: { pixels }, set: {
                    if $0 { pointUnits.remove(id) } else { pointUnits.insert(id) }
                })) {
                    Text("px").tag(true)
                    Text("pt").tag(false)
                }.pickerStyle(.segmented).fixedSize()
                TextField("W:H", text: Binding(get: { plan.fixedRatio ?? "" }, set: { value in
                    var revised = binding.wrappedValue
                    revised.fixedRatio = value.isEmpty ? nil : value
                    binding.wrappedValue = revised
                    guard var area = service.local.regions[id] else { return }
                    let top = area.rect.maxY
                    area.linkDimensions(revised.aspect, widthChanged: true)
                    area.rect.origin.y = top - area.rect.height
                    service.local.regions[id] = area
                }))
            }
            HStack {
                coordinate("X", id, display, pixels, \.origin.x)
                coordinate("Y", id, display, pixels, \.origin.y)
                coordinate("W", id, display, pixels, \.size.width)
                coordinate("H", id, display, pixels, \.size.height)
            }.id(pixels)
            if let output = display.presetPixels(region.rect), region.valid, region.fits(plan.aspect),
               plan.fixedRatio == nil || plan.aspect != nil {
                Text("\(Int(output.width)) × \(Int(output.height)) px").font(.caption)
            } else {
                Text(ScreenshotPrecisionText.invalid.label()).foregroundStyle(.red)
            }
        }
    }

    private func coordinate(_ label: String, _ id: UUID, _ display: ScreenshotRegionDisplay, _ pixels: Bool,
                            _ key: WritableKeyPath<CGRect, CGFloat>) -> some View {
        HStack {
            Text(label)
            TextField(label, value: Binding(get: {
                guard let area = service.local.regions[id] else { return 0.0 }
                return Double(display.presetCoordinates(area.rect, pixels: pixels)[keyPath: key])
            }, set: { value in
                guard value.isFinite, var area = service.local.regions[id],
                      area.screen?.displayID == display.id else { return }
                var local = display.presetCoordinates(area.rect, pixels: pixels)
                local[keyPath: key] = CGFloat(value)
                guard local.size.width >= 0, local.size.height >= 0 else { NSSound.beep(); return }
                area.rect = display.presetDesktop(local, pixels: pixels)
                if label == "W" || label == "H" {
                    let top = area.rect.maxY
                    let aspect = service.config.presets.first(where: { $0.id == id })?.aspect
                    area.linkDimensions(aspect, widthChanged: label == "W")
                    area.rect.origin.y = top - area.rect.height
                }
                service.local.regions[id] = area
            }), format: .number.grouping(.never))
        }
    }
}
