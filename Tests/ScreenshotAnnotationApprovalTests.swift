// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

enum ScreenshotAnnotationApprovalTests {
    static func run(_ suite: TestSuite) {
        var approval = ScreenshotAnnotationApproval(requested: .pin, automatic: true)
        var copies = 0
        var pins = 0
        func copy() -> Bool { copies += 1; return true }
        func pin() -> Bool { pins += 1; return pins == 2 }

        suite.expect(approval.outputOverride == nil, "automatic shelf and copy remain eligible")
        suite.expect(!approval.confirmPin(autoCopy: true, copy: copy, pin: pin), "failed pin retains editor")
        suite.expect(copies == 0 && !approval.copied, "failed approval cannot expose an earlier raster")
        var copiedRevision = 0
        suite.expect(approval.confirmPin(autoCopy: true, copy: { copiedRevision = 2; return copy() }, pin: pin),
                     "retry accepts visible pin")
        suite.expect(copiedRevision == 2, "only the newly confirmed redacted revision reaches the clipboard")
        suite.expect(!approval.confirmPin(autoCopy: true, copy: copy, pin: pin), "duplicate confirmation ignored")
        suite.expect(copies == 1 && pins == 2, "retry preserves clipboard and creates only one visible pin")

        var plain = ScreenshotAnnotationApproval(requested: .pin, automatic: true)
        suite.expect(plain.confirmPin(autoCopy: false, copy: copy, pin: { true }) && copies == 1,
                     "pin alone respects disabled auto-copy")
        var combined = ScreenshotAnnotationApproval(requested: .copyAndPin, automatic: true)
        suite.expect(!combined.confirmPin(autoCopy: false, copy: { false }, pin: { false }),
                     "both failures keep edits")
        suite.expect(combined.confirmPin(autoCopy: false, copy: copy, pin: { true }) && copies == 2,
                     "explicit combined action retries a failed copy")
        var partial = ScreenshotAnnotationApproval(requested: .copyAndPin, automatic: true)
        suite.expect(partial.confirmPin(autoCopy: true, copy: { false }, pin: { true }) && !partial.copied,
                     "successful pin leaves only copy for preview recovery")
        let edit = ScreenshotAnnotationApproval(requested: .edit, automatic: true)
        suite.expect(edit.action == .none && edit.outputOverride == nil, "avoid reopening editor while retaining defaults")
        let explicit = ScreenshotAnnotationApproval(requested: .edit, automatic: false)
        suite.expect(explicit.outputOverride == ScreenshotDefaultAction.none, "manual edit suppresses automatic outputs")
        let save = ScreenshotAnnotationApproval(requested: .saveAndCopy, automatic: true)
        suite.expect(save.action == .saveAndCopy && save.outputOverride == nil, "retain save policy after approval")
    }
}
