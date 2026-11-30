// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// A local handoff, not a summary generator. Export must succeed before a
/// prompt is offered or the clipboard is touched. The transcript stays in
/// the exported file; only instructions and its exact path are copied.
struct CaptionMeetingNotesHandoff {
    enum PreparationError: Error {
        case noExport
    }

    let fileURL: URL
    let prompt: String
    private(set) var copied: Bool

    static func prepare(
        strings: CaptionMeetingNotesStrings,
        exportMarkdown: () throws -> URL?,
        copy: (String) -> Bool
    ) throws -> Self {
        guard let url = try exportMarkdown() else { throw PreparationError.noExport }
        let prompt = "\(strings.promptInstructions)\n\n\(strings.pathLabel)\n\(url.path)"
        return Self(fileURL: url, prompt: prompt, copied: copy(prompt))
    }

    /// Used both by the initial handoff and the popup's manual retry. A
    /// failed retry clears an earlier success, so feedback stays truthful.
    @discardableResult
    mutating func copy(using write: (String) -> Bool) -> Bool {
        copied = write(prompt)
        return copied
    }
}
