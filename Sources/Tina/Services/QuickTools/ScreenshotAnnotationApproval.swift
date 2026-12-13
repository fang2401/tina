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
        guard !pinned else { return false }
        if !copied && action.resolvingAutoCopy(outputOverride == nil && autoCopy) == .copyAndPin {
            copied = copy()
        }
        pinned = pin()
        return pinned
    }
}
