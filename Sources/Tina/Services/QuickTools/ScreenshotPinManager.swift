// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

extension ScreenshotPinController {
    func groupName(_ id: Int) -> String { id == 0 ? "\(pinText(.group)) 0" : groups[id] ?? "" }

    func selectAll() {
        selected = Set(visible.map(\.id))
        refresh()
    }

    func switchGroup(_ id: Int) {
        guard groups[id] != nil else { return }
        solo = nil
        selected.removeAll()
        if active != id {
            previous = active
            active = id
        }
        refresh()
    }

    func managerMenu() -> NSMenu {
        let menu = NSMenu()
        let strings = L10n.shared.s
        let screens = NSScreen.screens.map(\.visibleFrame)
        let lost = pins.filter { !$0.layout.reachable(on: screens) }
        menu.addItem(
            withTitle:
                "\(pinText(.pins)) × \(pins.count) · \(pinText(.hidden)) × \(pins.filter{!$0.isVisible}.count)",
            action: nil, keyEquivalent: "")
        menu.pinAction("\(pinText(.hidden)) ⇄ \(pinText(.show))") { self.toggleVisibility() }
        menu.pinAction(pinStrings.pinClickThrough + " · " + shortcut.displayString, throughKey.isRegistered) {
            self.toggleThroughShortcut()
        }
        menu.pinAction(pinText(.unlock)) { self.unlockAll() }
        menu.pinAction("\(pinText(.find)) × \(lost.count)") {
            for pin in lost {
                let frame = NSScreen.pointerVisibleFrame
                pin.expand()
                pin.place(
                    CGRect(
                        x: frame.midX - pin.frame.width / 2, y: frame.midY - pin.frame.height / 2,
                        width: pin.frame.width, height: pin.frame.height))
            }
            self.refresh()
        }
        if canUndo { menu.pinAction(strings.menuUndo + " · " + strings.menuClose) { self.undoClose() } }
        if !pins.isEmpty {
            menu.pinAction(pinStrings.pinCloseAll) {
                self.remove(self.pins, scope: pinStrings.pinCloseAll, batch: true)
            }
        }
        menu.pinAction(strings.menuSelectAll) { self.selectAll() }
        if solo != nil || !chosen.isEmpty {
            menu.pinAction("Solo", solo != nil) {
                self.solo = self.solo == nil ? Set(self.chosen.map(\.id)) : nil
                self.refresh()
            }
        }
        if !chosen.isEmpty {
            let batch = menu.pinSub("\(pinText(.select)) × \(chosen.count)")
            controls(batch, chosen)
            batch.pinAction(pinStrings.saveAsButton) { self.export(self.chosen) }
        }
        let groupsMenu = menu.pinSub(pinText(.group) + " · " + groupName(active))
        groupsMenu.pinAction("+ " + pinText(.group)) {
            guard let name = pinPrompt(pinText(.group), ""), !name.isEmpty else { return }
            let id = Int.random(in: 1...Int.max)
            self.groups[id] = String(name.prefix(80))
            self.order.append(id)
            self.switchGroup(id)
        }
        groupsMenu.pinAction(strings.actionBack + " · " + groupName(previous)) { self.switchGroup(self.previous) }
        if order.count > 1 {
            groupsMenu.pinAction("↕ " + pinText(.group)) {
                let list = PinGroupOrder(self.order)
                let alert = NSAlert()
                alert.messageText = "↕ " + pinText(.group)
                alert.accessoryView = list
                alert.addButton(withTitle: "OK")
                alert.addButton(withTitle: pinStrings.cancel)
                if alert.runModal() == .alertFirstButtonReturn, Set(list.ids) == Set(self.order) {
                    self.order = list.ids
                }
            }
        }
        for (index, id) in order.enumerated() {
            let members = pins.filter { $0.layout.group == id }
            let title = "\(groupName(id)) × \(members.count)"
            groupsMenu.pinAction(title, id == active) { self.switchGroup(id) }
            let sub = groupsMenu.pinSub("⋯ " + title)
            if id != 0 {
                sub.pinAction(pinText(.rename)) {
                    if let name = pinPrompt(pinText(.rename), self.groupName(id)), !name.isEmpty {
                        self.groups[id] = String(name.prefix(80))
                    }
                }
                sub.pinAction(strings.actionRemove + " → " + groupName(0)) {
                    members.forEach { $0.layout.group = 0 }
                    self.groups[id] = nil
                    self.order.removeAll { $0 == id }
                    if self.active == id { self.switchGroup(0) }
                    if self.previous == id { self.previous = 0 }
                    self.session.scope?.remove(id)
                    self.refresh()
                }
            }
            if index > 0 { sub.pinAction("↑") { self.order.swapAt(index, index - 1) } }
            if index + 1 < order.count { sub.pinAction("↓") { self.order.swapAt(index, index + 1) } }
            if !members.isEmpty {
                sub.pinAction(pinText(.destroy)) { self.remove(members, destroy: true, scope: title) }
            }
        }
        sessionMenu(menu.pinSub(pinText(.session)))
        menu.addItem(.separator())
        for pin in pins {
            let item = menu.addItem(
                withTitle: "\(groupName(pin.layout.group)) · \(pin.label)"
                    + (pin.isVisible ? "" : " · " + pinText(.hidden)), action: nil, keyEquivalent: "")
            item.submenu = pin.actions(manager: true)
        }
        return menu
    }

    func controls(_ menu: NSMenu, _ items: [ScreenshotPinWindow]) {
        guard let first = items.first else { return }
        let s = pinStrings
        let scope = items.map(\.label).joined(separator: ", ")
        func toggle(_ name: String, _ key: WritableKeyPath<ScreenshotPinLayout, Bool>) {
            let value = first.layout[keyPath: key]
            menu.pinAction(name, value) {
                items.forEach { $0.layout[keyPath: key] = !value }
                self.refresh()
            }
        }
        toggle(pinText(.top), \.floating)
        toggle(s.shadowLabel, \.shadow)
        toggle(s.pinClickThrough, \.through)
        toggle(pinText(.spaces), \.allSpaces)
        menu.pinAction("→ " + L10n.shared.s.menuWindow) {
            for item in items {
                item.layout.allSpaces = false
                item.orderOut(nil)
                item.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
                if self.visible.contains(item) { item.orderFrontRegardless() }
            }
            self.refresh()
        }
        let opacity = menu.pinSub(s.pinOpacity)
        for value in [100, 85, 70, 50, 30, 10] {
            opacity.pinAction("\(value)%", Int(first.layout.opacity * 100) == value) {
                items.forEach { $0.layout.opacity = CGFloat(value) / 100 }
                self.refresh()
            }
        }
        let zoom = menu.pinSub(L10n.shared.s.menuZoom)
        for unit in ["%", "↔ px", "↕ px"] {
            zoom.pinAction(unit) {
                guard let raw = pinPrompt(unit, ""), let n = Double(raw), n.isFinite, n > 0 else { return }
                for item in items {
                    item.expand()
                    let scale =
                        unit == "%"
                        ? n / 100 / item.layout.scale
                        : n / CGFloat(unit == "↔ px" ? item.image.width : item.image.height)
                    item.resize(to: scale)
                }
            }
        }
        let group = menu.pinSub(pinText(.group))
        for id in order {
            group.pinAction(groupName(id), first.layout.group == id) {
                for item in items where item.layout.group != id {
                    item.layout.group = id
                    self.solo?.remove(item.id)
                    self.selected.remove(item.id)
                }
                self.refresh()
            }
        }
        menu.pinAction(L10n.shared.s.menuClose) { self.remove(items, scope: scope) }
        menu.pinAction(pinText(.destroy)) { self.remove(items, destroy: true, scope: scope) }
    }

    func export(_ items: [ScreenshotPinWindow]) {
        let frozen = items.map { ($0, $0.movie, $0.revision) }
        for (item, movie, _) in frozen {
            movie?.freeze()
            item.schedule()
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        let token = generation
        panel.begin { response in
            defer {
                for (item, movie, _) in frozen {
                    movie?.thaw()
                    item.schedule()
                }
            }
            guard !self.locked, response == .OK, let folder = panel.url, token == self.generation,
                AppFeature.screenshot.isAvailable
            else { return }
            var failed = [ScreenshotPinWindow]()
            var rows = [String]()
            let defaults = UserDefaults.standard
            let pattern =
                defaults.string(forKey: DefaultsKey.screenshotFileNamePattern)?.trimmingCharacters(
                    in: .whitespacesAndNewlines) ?? ""
            let numbered = ScreenshotSupport.fileNamePatternUsesNumber(pattern)
            for (item, _, revision) in frozen {
                guard self.pins.contains(item), item.revision == revision, !item.editing else {
                    rows.append("– " + item.label)
                    continue
                }
                do {
                    guard let data = ScreenshotRenderer.pngData(from: item.result, scale: item.layout.scale) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    let number = defaults.integer(forKey: DefaultsKey.screenshotFileNumberNext)
                    let name =
                        pattern.isEmpty
                        ? ScreenshotSupport.fileName(prefix: pinStrings.fileNamePrefix, date: Date())
                        : ScreenshotSupport.expandFileNamePattern(pattern, date: Date(), number: number) + ".png"
                    let unique = ScreenshotSupport.uniqueFileName((name as NSString).lastPathComponent) {
                        candidate in
                        FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path)
                    }
                    try data.write(to: folder.appendingPathComponent(unique), options: .withoutOverwriting)
                    if numbered && number < Int.max {
                        defaults.set(number + 1, forKey: DefaultsKey.screenshotFileNumberNext)
                    }
                    rows.append("✓ " + item.label)
                } catch {
                    failed.append(item)
                    rows.append("⚠︎ " + item.label)
                }
            }
            if pinPrompt(
                rows.joined(separator: "\n"), accept: failed.isEmpty ? "OK" : "↻ " + pinStrings.saveAsButton)
                != nil, !failed.isEmpty
            {
                self.export(failed)
            }
        }
    }
}

private final class PinGroupOrder: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    var ids: [Int]
    private let dragType = NSPasteboard.PasteboardType("tina.pin-group")

    init(_ order: [Int]) {
        ids = order
        super.init(frame: CGRect(x: 0, y: 0, width: 300, height: min(320, order.count * 28)))
        let table = NSTableView(frame: bounds)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Group"))
        column.width = 280
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 26
        table.delegate = self
        table.dataSource = self
        table.registerForDraggedTypes([dragType])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        hasVerticalScroller = true
        documentView = table
        table.reloadData()
    }

    required init?(coder: NSCoder) { nil }
    func numberOfRows(in tableView: NSTableView) -> Int { ids.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        NSTextField(labelWithString: "☰  " + ScreenshotPinController.shared.groupName(ids[row]))
    }
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: dragType)
        return item
    }
    func tableView(
        _ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
        proposedDropOperation operation: NSTableView.DropOperation
    ) -> NSDragOperation {
        guard info.draggingSource as? NSTableView === tableView, (0...ids.count).contains(row) else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }
    func tableView(
        _ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        guard info.draggingSource as? NSTableView === tableView,
            let raw = info.draggingPasteboard.string(forType: dragType),
            let old = Int(raw), ids.indices.contains(old), (0...ids.count).contains(row)
        else { return false }
        let id = ids.remove(at: old)
        ids.insert(id, at: old < row ? row - 1 : row)
        tableView.reloadData()
        return true
    }
}
