// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation
import Darwin

enum CaptionMeetingNotesTests {
    final class NSAlert {
        enum Style { case warning }
        final class Button {
            let title: String
            var keyEquivalent = ""
            init(_ title: String) { self.title = title }
        }
        var alertStyle = Style.warning
        var messageText = ""
        var informativeText = ""
        var buttons: [Button] = []
        func addButton(withTitle title: String) { buttons.append(Button(title)) }
    }

    enum NonModalAlert {
        enum Response { case alertFirstButtonReturn, alertSecondButtonReturn }
        static var presented: NSAlert?
        static var completion: ((Response) -> Void)?
        static func present(_ alert: NSAlert, completion: @escaping (Response) -> Void) {
            presented = alert
            self.completion = completion
        }
        static func respond(_ response: Response) {
            let callback = completion
            completion = nil
            presented = nil
            callback?(response)
        }
    }

    static func run(_ suite: TestSuite) {
        localExport(suite)
        exportRetryWiring(suite)
        defaultFolderRetry(suite)
        publicationFailure(suite)
        failuresAndRetry(suite)
        localization(suite)
    }

    private static func defaultFolderRetry(_ suite: TestSuite) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("caption-retry-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let savedStore = CaptionSessionStore(directory: root.appendingPathComponent("Custom history"))
        let defaultStore = CaptionSessionStore(directory: root.appendingPathComponent("Default exports"))
        let original = CaptionSession(localeIdentifier: "en-US",
                                      segments: [.init(start: 0, end: 1, text: "Selected transcript")])
        do {
            let originalURL = try savedStore.save(original)!
            let originalBytes = try Data(contentsOf: originalURL)
            let namespace = savedStore.directory.appendingPathComponent(".tina-caption-transactions")
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: namespace.path)
            guard let session = savedStore.loadAll().first else {
                suite.expect(false, "the custom history row is readable")
                return
            }
            let request = CaptionExportRequest(session: session, format: .markdown,
                                               saveStore: savedStore, defaultStore: defaultStore)
            var revealed: [URL] = []
            let manual = CaptionExportRequest(session: session, format: .srt, saveStore: savedStore,
                                              defaultStore: defaultStore)
            CaptionExportPrompt.resolve(manual, language: .enUS) { revealed.append($0) }
            suite.expect(NonModalAlert.presented?.buttons.first?.title
                         == FeatureStrings.captions(.enUS).retryExportInDefaultFolder
                         && !fm.fileExists(atPath: defaultStore.directory.path) && revealed.isEmpty,
                         "initial failure offers the retry and performs no automatic fallback")
            NonModalAlert.respond(.alertSecondButtonReturn)
            suite.expect(!fm.fileExists(atPath: defaultStore.directory.path) && revealed.isEmpty,
                         "cancel leaves the default folder and Finder untouched")
            CaptionExportPrompt.resolve(manual, language: .enUS) { revealed.append($0) }
            NonModalAlert.respond(.alertFirstButtonReturn)
            NonModalAlert.respond(.alertFirstButtonReturn)
            suite.expect(revealed.count == 1 && revealed.first == defaultStore.exportURL(for: session, as: .srt)
                         && (try? String(contentsOf: revealed[0], encoding: .utf8))
                             == CaptionSupport.export(session, as: .srt),
                         "confirmed manual retry reveals the selected session and format once")
            let occupiedDefault = defaultStore.exportURL(for: session, as: .markdown)
            try fm.createDirectory(at: defaultStore.directory, withIntermediateDirectories: true)
            let edited = Data("Edited default-folder export".utf8)
            try edited.write(to: occupiedDefault)
            var clipboard = "Existing clipboard"
            var handoff: CaptionMeetingNotesHandoff?
            CaptionExportPrompt.resolve(request, language: .enUS) { url in
                handoff = try? CaptionMeetingNotesHandoff.prepare(strings: FeatureStrings.captionMeetingNotes(.enUS),
                    exportMarkdown: { url },
                    copy: { clipboard = $0; return true })
            }
            suite.expect(handoff == nil && clipboard == "Existing clipboard",
                         "asking to retry leaves meeting notes and clipboard untouched")
            NonModalAlert.respond(.alertFirstButtonReturn)
            suite.expect(handoff.map {
                $0.fileURL.deletingLastPathComponent().path == defaultStore.directory.path
                    && $0.fileURL != occupiedDefault && clipboard.hasSuffix($0.fileURL.path)
            } == true,
                         "confirmation copies the path of the newly published Markdown")
            suite.expect(try Data(contentsOf: occupiedDefault) == edited
                             && Data(contentsOf: originalURL) == originalBytes && savedStore.loadAll() == [session],
                         "retry preserves the prior export and the selected history")

            let blocked = root.appendingPathComponent("Unavailable default folder")
            try Data().write(to: blocked)
            let failed = CaptionExportRequest(session: session, format: .markdown, saveStore: savedStore,
                                              defaultStore: CaptionSessionStore(directory: blocked))
            clipboard = "Existing clipboard"
            CaptionExportPrompt.resolve(failed, language: .enUS) { _ in clipboard = "Unexpected published path" }
            NonModalAlert.respond(.alertFirstButtonReturn)
            suite.expect(NonModalAlert.presented?.buttons.isEmpty == true
                         && clipboard == "Existing clipboard" && savedStore.loadAll() == [session],
                         "failed retry shows a terminal warning and leaves clipboard and history untouched")
            NonModalAlert.respond(.alertFirstButtonReturn)
        } catch {
            suite.expect(false, "default-folder retry fixture: \(error)")
        }
    }

    private static func exportRetryWiring(_ suite: TestSuite) {
        func source(_ path: String) -> String {
            (try? String(contentsOfFile: "Sources/Tina/\(path)", encoding: .utf8)) ?? ""
        }
        let panel = source("UI/MenuPanel/CaptionSection.swift")
        let prompt = source("UI/CaptionMeetingNotesPrompt.swift")
        suite.expect(panel.components(separatedBy: "CaptionExportPrompt.resolve(").count == 3,
                     "manual export and meeting notes both use the same explicit retry prompt")
        suite.expect(prompt.contains("response == .alertFirstButtonReturn")
                     && prompt.contains("request.publish(to: .defaultFolder)"),
                     "the default destination is used only after the retry action")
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
