// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

/// One editor owns the retry state. No image or editable layer is retained here.
struct ScreenshotAnnotationApproval {
    let action: ScreenshotDefaultAction
    let outputOverride: ScreenshotDefaultAction?
    private(set) var copied = false
    private var pinned = false

    init(requested: ScreenshotDefaultAction, automatic: Bool) {
        action = requested == .edit ? .none : requested
        outputOverride = automatic ? nil : action
    }

    /// A visible pin releases the editor. The recovery preview can then retry
    /// a missing copy without creating another pin.
    mutating func confirmPin(autoCopy: Bool, copy: () -> Bool, pin: () -> Bool) -> Bool {
        // Do not release a provisional raster while the document is still
        // editable. Each retry uses the newly confirmed revision.
        guard !pinned, pin() else { return false }
        pinned = true
        if action.resolvingAutoCopy(outputOverride == nil && autoCopy) == .copyAndPin {
            copied = copy()
        }
        return true
    }
}
