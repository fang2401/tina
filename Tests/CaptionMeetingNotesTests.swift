// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import Darwin

enum CaptionMeetingNotesTests {
    static func run(_ suite: TestSuite) {
        localExport(suite)
        publicationFailure(suite)
        failuresAndRetry(suite)
        localization(suite)
    }

    private static func publicationFailure(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("caption-notes-failure-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = CaptionSession(localeIdentifier: "en-US",
                                     segments: [CaptionSegment(start: 0, end: 1, text: "Transcript")])
        var intercepted = false
        let store = CaptionSessionStore(directory: root, fileIOHook: { event in
            guard event.operation == .publish, event.moment == .before else { return }
            intercepted = unlinkat(event.sourceDirectoryFD, event.sourceName, 0) == 0
        })
        var copied = false
        do {
            _ = try CaptionMeetingNotesHandoff.prepare(strings: FeatureStrings.captionMeetingNotes(.enUS),
                exportMarkdown: { try store.export(session, as: .markdown) },
                copy: { _ in copied = true; return true })
            suite.expect(false, "a failed publication cannot produce a handoff")
        } catch {
            let files = FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []
            suite.expect(intercepted && !copied, "publication failure leaves the clipboard untouched")
            suite.expect(files.allSatisfy { !$0.contains("/") && !$0.hasSuffix(".md") },
                         "publication failure cleans staging and leaves no export")
        }
    }

    private static func localExport(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("caption-notes-\(UUID().uuidString)/会议 notes #1", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let store = CaptionSessionStore(directory: root)
        let session = CaptionSession(
            localeIdentifier: "en-US",
            segments: [
                CaptionSegment(start: 1, end: 2, text: "Private meeting words")
            ])
        let strings = FeatureStrings.captionMeetingNotes(.enUS)
        var copiedText: String?
        var exportFinished = false
        do {
            let editedURL = try store.export(session, as: .markdown)!
            let edits = Data("User-edited meeting notes".utf8)
            try edits.write(to: editedURL)
            let handoff = try CaptionMeetingNotesHandoff.prepare(
                strings: strings,
                exportMarkdown: {
                    let url = try store.export(session, as: .markdown)
                    exportFinished = true
                    return url
                },
                copy: { text in
                    suite.expect(exportFinished, "export finishes before clipboard access")
                    copiedText = text
                    return true
                })
            suite.expect(
                handoff.fileURL != editedURL && (try? Data(contentsOf: editedURL)) == edits,
                "the handoff preserves an edited export and uses a fresh URL")
            suite.expect(handoff.fileURL.pathExtension == "md", "handoff exports Markdown")
            let markdown = try String(contentsOf: handoff.fileURL, encoding: .utf8)
            suite.expect(
                markdown.contains("- **[00:00:01]** Private meeting words"),
                "the existing exporter writes the timestamped local transcript")
            suite.expect(
                handoff.prompt.hasSuffix(handoff.fileURL.path),
                "prompt includes the exact path, preserving spaces, Unicode and #")
            suite.expect(!handoff.prompt.contains("file://"), "path is not URL-encoded")
            suite.expect(handoff.prompt.contains(strings.promptInstructions), "prompt includes instructions")
            suite.expect(handoff.prompt.contains(strings.pathLabel), "path has a localized label")
            suite.expect(
                !handoff.prompt.contains("Private meeting words"),
                "clipboard contains the prompt, not private transcript content")
            suite.expect(
                handoff.copied && copiedText == handoff.prompt,
                "success reflects the clipboard result for exactly the displayed prompt")
        } catch {
            suite.expect(false, "local handoff should succeed: \(error)")
        }
    }

    private static func failuresAndRetry(_ suite: TestSuite) {
        let strings = FeatureStrings.captionMeetingNotes(.enUS)
        var copyCalls = 0
        let copy: (String) -> Bool = { _ in
            copyCalls += 1
            return true
        }
        do {
            _ = try CaptionMeetingNotesHandoff.prepare(strings: strings, exportMarkdown: { nil }, copy: copy)
            suite.expect(false, "missing export must not produce a handoff")
        } catch {
            suite.expect(copyCalls == 0, "missing export leaves clipboard unchanged")
        }
        enum ExportFailure: Error { case denied }
        do {
            _ = try CaptionMeetingNotesHandoff.prepare(
                strings: strings,
                exportMarkdown: { throw ExportFailure.denied }, copy: copy)
            suite.expect(false, "failed export must not produce a handoff")
        } catch {
            suite.expect(error is ExportFailure, "the export failure is preserved")
            suite.expect(copyCalls == 0, "failed export leaves clipboard unchanged")
        }
        let path = URL(fileURLWithPath: "/tmp/会议 notes #1.md")
        guard
            var handoff = try? CaptionMeetingNotesHandoff.prepare(
                strings: strings,
                exportMarkdown: { path }, copy: { _ in false })
        else {
            suite.expect(false, "copy failure must still leave a manually copyable prompt")
            return
        }
        suite.expect(
            !handoff.copied && !handoff.prompt.isEmpty,
            "clipboard failure shows no false success and retains the prompt")
        let originalPrompt = handoff.prompt
        suite.expect(handoff.copy { $0 == originalPrompt }, "manual retry copies the same prompt")
        suite.expect(handoff.copied, "successful retry updates confirmation")
        suite.expect(
            !handoff.copy { _ in false } && !handoff.copied,
            "a later clipboard failure clears stale success feedback")
        suite.expect(
            handoff.fileURL == path && handoff.prompt == originalPrompt,
            "copy retries do not re-export or change the handoff")
    }

    private static func localization(_ suite: TestSuite) {
        var translatedInstructions = Set<String>()
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.captionMeetingNotes(language)
            for field in Mirror(reflecting: strings).children {
                suite.expect(
                    !(field.value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "\(language.rawValue) meeting notes \(field.label ?? "field") is translated")
            }
            translatedInstructions.insert(strings.promptInstructions)
            let path = URL(fileURLWithPath: "/tmp/Meeting Notes 会议.md")
            let handoff = try? CaptionMeetingNotesHandoff.prepare(
                strings: strings,
                exportMarkdown: { path }, copy: { _ in false })
            suite.expect(
                handoff?.prompt.hasSuffix(path.path) == true,
                "\(language.rawValue) preserves the exact exported path")
        }
        suite.expect(translatedInstructions.count >= 14, "all locales have localized prompt instructions")
    }
}
