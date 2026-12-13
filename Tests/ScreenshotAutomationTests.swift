// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import CoreGraphics

enum ScreenshotAutomationTests {
    static func run(_ suite: TestSuite) {
        var config = ScreenshotPresetConfiguration()
        suite.expect(!config.corners && !config.drag && config.dwell == 0.5, "optional triggers start off")
        var plan = ScreenshotPreset(name: "test")
        plan.destinations = Set(["copy", "copy", "pin"])
        suite.expect(plan.valid && plan.destinations.count == 2, "deduplicate targets")
        plan.destinations.insert("ocr")
        suite.expect(!plan.valid, "two clipboard writers cannot compete")
        plan.destinations = []
        suite.expect(!plan.valid, "output required")
        plan.destinations = ["shell"]
        suite.expect(!plan.valid, "reject unknown output")
        plan.destinations = ["history", "save"]
        plan.source = "https://example.invalid/"
        suite.expect(!plan.valid, "reject arbitrary source")
        for source in ["text", "html", "clipboard", "file"] {
            plan.source = source
            suite.expect(plan.valid && plan.localInput, "local input requires review")
        }
        suite.expect(plan.allowsMultipleFiles && plan.permitsGrant, "foreground file selection permits batch save")
        suite.expect(!plan.requiresEditor(overrideEdit: false) && plan.requiresEditor(overrideEdit: true),
                     "selection override forces review even without an edit destination")
        var review = plan
        review.destinations.insert("edit")
        suite.expect(review.valid && review.requiresEditor(overrideEdit: false) && review.finalOutputs == plan.destinations,
                     "edit gates every output and never runs again as a destination")
        review.destinations = ["edit"]
        suite.expect(!review.valid && !review.permitsGrant && review.finalOutputs.isEmpty,
                     "edit alone cannot run or receive a CLI grant")
        testSaveBinding(suite)
        var batch = ScreenshotPresetTask(plan)
        batch.beginBatch(count: 2)
        batch.results["1:save"] = "success"
        batch.finish("cancelled")
        suite.expect(batch.results.count == 4 && batch.results["1:save"] == "success"
                     && batch.results["2:save"] == "cancelled", "batch cancellation preserves completed output")
        var input = plan
        input.destinations = ["copy"]
        suite.expect(!input.allowsMultipleFiles, "no competing clipboard writes across files")
        input.source = "clipboard"
        suite.expect(!input.permitsGrant, "CLI cannot authorize private clipboard reads")
        input.source = "last"
        suite.expect(input.valid && !input.permitsGrant, "last region is session-only")
        input.workspace = "files"
        suite.expect(!input.permitsGrant, "CLI cannot bypass preset review via workspace")
        input.workspace = "visibility"
        input.shortcut = "shortcut"
        input.excluded = "blocked"
        suite.expect(input.permitsGrant && config.shortcutEnabled(input, app: "allowed"), "workspace shortcut enabled")
        suite.expect(!config.shortcutEnabled(input, app: "blocked") && !config.shortcutEnabled(input, app: nil),
                     "excluded or unknown foreground app")
        config.shortcuts = false
        suite.expect(!config.shortcutEnabled(input, app: "allowed"), "global disable suppresses workspace trigger")
        let frame = CGRect(x: -1024, y: -120, width: 1024, height: 768)
        var area = ScreenshotTriggerRegion(display: "left", frame: frame, rect: frame)
        suite.expect(area.valid && area.matches(display: "left", frame: frame), "exact negative-origin display")
        suite.expect(!area.matches(display: "right", frame: frame)
                     && !area.matches(display: "left", frame: frame.offsetBy(dx: 1, dy: 0)), "no retargeting")
        area.rect.origin.x += 1
        suite.expect(!area.valid, "cross-display region rejected")
        area.rect = CGRect(x: -500, y: 0, width: -4, height: 12)
        suite.expect(!area.valid, "negative size rejected before CGRect normalization")
        area.rect.size.width = .nan
        suite.expect(!area.valid, "invalid coordinate rejected")
        plan.delay = 0.25
        config.presets = [plan]
        let data = try? JSONEncoder().encode(config)
        let saved = data.flatMap { try? JSONDecoder().decode(ScreenshotPresetConfiguration.self, from: $0) }
        suite.expect(saved?.preset(plan.id) == plan, "fractional delay and preset identity survive restore")
        config.presets[0].enabled = false
        suite.expect(config.preset(plan.id) == nil, "disabled preset cannot run")
        suite.expect(ScreenshotPreset.excluded("a, b", app: "b"), "exclude exact bundle")
        suite.expect(!ScreenshotPreset.excluded("a, b", app: "ba"), "unrelated bundle allowed")
        var visit = ScreenshotTriggerVisit()
        func fires(_ time: Double, _ key: String? = "top", allowed: Bool = true) -> Bool {
            visit.enter(key, at: time, dwell: 0.5, allowed: allowed)
        }
        suite.expect(!fires(0) && !fires(0.49) && fires(0.5), "dwell threshold")
        suite.expect(!fires(1) && !fires(2, allowed: false) && !fires(3), "must leave after trigger")
        suite.expect(!fires(4, nil) && !fires(5) && fires(5.5), "reenter")
        suite.expect(!fires(6, "other") && !fires(7, "other", allowed: false)
                     && !fires(7.25, "other"), "blocked dwell reset")
        let id = plan.id.uuidString
        suite.expect(ScreenshotAutomationCommand("run \(id) 2.5") == .run(plan.id, 2.5), "bounded timeout")
        suite.expect(ScreenshotAutomationCommand("cancel \(id)") == .cancel(plan.id), "task cancellation")
        for invalid in ["run x", "list more", "run \(id) NaN", "run \(id) 3601", "run \(id) -1",
                        "status \(id) more", "run \(id) --silent", "exec /bin/sh"] {
            suite.expect(ScreenshotAutomationCommand(invalid) == nil, "reject malformed command")
        }
        var job = ScreenshotPresetTask(plan)
        job.record("save", success: true)
        job.record("save", success: false)
        job.record("copy", success: true)
        suite.expect(job.results == ["save": "success", "history": "pending"],
                     "progress records only the first result of a requested destination")
        var partial = job
        partial.record("history", success: false)
        suite.expect(partial.failedDestinations == ["history"], "retry only failed destinations")
        job.finish("timeout")
        job.record("history", success: true)
        job.finish("success")
        suite.expect(job.results == ["save": "success", "history": "timeout"] && job.state == "timeout",
                     "late completion cannot overwrite terminal result")
    }

    private static func testSaveBinding(_ suite: TestSuite) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let link = root.appendingPathComponent("out")
        func binding() -> ScreenshotPresetSaveBinding? {
            ScreenshotPresetSaveBinding(folder: root.path, subfolder: "out/new", expanded: "out/new")
        }
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? fm.removeItem(at: root) }
            for name in ["a", "b"] {
                try fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: false)
            }
            try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "a")
            let original = binding()
            suite.expect(original != nil && original == binding(), "stable grant with missing dated child")
            try fm.removeItem(at: link)
            try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "b")
            suite.expect(binding() != nil && original != binding(), "retargeted ancestor invalidates grant")
            try fm.removeItem(at: root.appendingPathComponent("b"))
            suite.expect(binding() == nil, "dangling directory link cannot receive a grant")
        } catch {
            suite.expect(false, "could not prepare local grant fixture")
        }
    }
}
