// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// Live captions: the timeline, the three export formats, the session store
/// and the catalog/localization contract. Nothing here needs a microphone,
/// a window or Speech, so the suite runs in CI.
enum CaptionTests {
    static func run(_ suite: TestSuite) {
        CaptionLifecycleTests.run(suite)
        CaptionRecognizerLifecycleTests.run(suite)
        CaptionTranslationTests.run(suite)
        textAndTimeline(suite)
        distinctUtterances(suite)
        recognitionFinals(suite)
        exports(suite)
        reviewExports(suite)
        reviewEdits(suite)
        phrasesAndSpeakers(suite)
        store(suite)
        CaptionSessionStoreTests.run(suite)
        CaptionSessionStoreRaceTests.run(suite)
        CaptionPersistenceTests.run(suite)
        catalog(suite)
        localization(suite)
        backup(suite)
    }

    // MARK: - Text and timeline

    private static func textAndTimeline(_ suite: TestSuite) {
        suite.expect(CaptionSupport.normalizedText("  hello\n  there\tfriend ")
                     == "hello there friend",
                     "whitespace collapses to single spaces")
        suite.expect(CaptionSupport.normalizedText("\n\t ") == "", "whitespace-only is empty")

        let first = CaptionSegment(start: 1, end: 2, text: "Hello")
        let duplicate = CaptionSegment(start: 1.5, end: 3, text: "Hello")
        let second = CaptionSegment(start: 3, end: 4, text: "World")
        let appended = CaptionSupport.appending([first, duplicate, second], to: [])
        suite.expect(appended.count == 2, "an overlapping duplicate final is merged, got \(appended.count)")
        suite.expect(appended.first?.end == 3, "a merged line grows to the newer end")
        suite.expect(CaptionSupport.speechKey("Hello, world!") == "hello world",
                     "case and punctuation do not make a new line")

        let prefix = CaptionSegment(start: 0, end: 1, text: "hello")
        let continued = CaptionSegment(start: 0.5, end: 2, text: "hello there")
        let merged = CaptionSupport.appending([continued], to: [prefix])
        suite.expect(merged.count == 1 && merged.first?.text == "hello there",
                     "a fuller copy replaces the partial it continues")

        suite.expect(CaptionSupport.clock(0) == "00:00:00", "zero clock")
        suite.expect(CaptionSupport.clock(3661.9) == "01:01:01", "clock floors seconds")
        for invalid in [Double.infinity, .nan, 1e300, Double(Int.max)] {
            suite.expect(CaptionSupport.clock(invalid) == "00:00:00"
                         && CaptionSupport.srtTimestamp(invalid) == "00:00:00,000",
                         "time formatting handles values outside representable seconds")
        }
        suite.expect(CaptionSupport.srtTimestamp(3661.257) == "01:01:01,257",
                     "SRT timestamp keeps milliseconds")
        suite.expect(CaptionSupport.srtTimestamp(-4) == "00:00:00,000",
                     "negative times clamp to zero")

        let pieces = [
            CaptionSpeechSegment(timestamp: 0.5, duration: 1.0, text: "  one "),
            CaptionSpeechSegment(timestamp: 2.0, duration: 0.25, text: "two"),
        ]
        let mapped = CaptionSupport.segments(from: pieces, base: 10, measuredFrom: 0)
        suite.expect(mapped.count == 2, "two speech pieces become two segments")
        suite.expect(mapped.first?.start == 10.5 && mapped.first?.end == 11.5,
                     "speech timing moves onto the session clock")
        suite.expect(mapped.first?.text == "one", "speech text is normalized")

        let shifted = CaptionSupport.segments(from: pieces, base: 0, measuredFrom: 5)
        suite.expect(shifted.first?.start == 5, "a segment overlapping the last end shifts later")

        let fallback = CaptionSupport.fallbackSegment(text: "  last words ", start: 3, end: 3)
        suite.expect(fallback?.text == "last words", "fallback normalizes text")
        suite.expect(fallback?.end == 3.5, "fallback grows a zero-length line")
        suite.expect(CaptionSupport.fallbackSegment(text: " ", start: 0, end: 1) == nil,
                     "an empty fallback is no line")

        suite.expect(CaptionSupport.shouldRotate(requestStartedAt: Date(timeIntervalSince1970: 0),
                                                 now: Date(timeIntervalSince1970: 50)),
                     "a request rotates at the limit")
        suite.expect(!CaptionSupport.shouldRotate(requestStartedAt: Date(timeIntervalSince1970: 0),
                                                  now: Date(timeIntervalSince1970: 49.9)),
                     "a request below the limit keeps running")

        suite.expect(CaptionSupport.sanitizedFontSize(2) == 12, "font size clamps low")
        suite.expect(CaptionSupport.sanitizedFontSize(99) == 36, "font size clamps high")
        suite.expect(CaptionSupport.sanitizedFontSize(.nan) == 20, "NaN font size falls back")
        suite.expect(CaptionSupport.sanitizedMaxLines(0) == 1, "line count clamps low")
        suite.expect(CaptionSupport.sanitizedMaxLines(9) == 4, "line count clamps high")
    }

    private static func distinctUtterances(_ suite: TestSuite) {
        let agreed = CaptionSegment(start: 1, end: 2, text: "Agreed.")
        for start in [2.0, 2.001, 61.0] {
            let repeated = CaptionSegment(start: start, end: start + 1, text: "Agreed.")
            let result = CaptionSupport.appending([repeated], to: [agreed])
            suite.expect(result == [agreed, repeated],
                         "a separate identical utterance at \(start) keeps both captions and timings")
        }

        let agree = CaptionSegment(start: 1, end: 2, text: "Agree")
        let correction = CaptionSegment(start: 1.5, end: 3, text: "Agree.")
        let corrected = CaptionSupport.appending([correction], to: [agree])
        suite.expect(corrected.count == 1 && corrected.first?.start == 1 && corrected.first?.end == 3
                     && corrected.first?.text == "Agree.",
                     "an overlapping punctuation correction remains one caption")

        let one = CaptionSegment(start: 1, end: 2, text: "one")
        for start in [1.5, 2.0, 61.0] {
            let onerous = CaptionSegment(start: start, end: start + 1, text: "onerous")
            suite.expect(CaptionSupport.appending([onerous], to: [one]) == [one, onerous],
                         "a shared character prefix is not a word continuation at \(start)")
        }
        let fuller = CaptionSegment(start: 1.5, end: 3, text: "one more")
        let continued = CaptionSupport.appending([fuller], to: [one])
        suite.expect(continued.count == 1 && continued.first?.text == "one more",
                     "overlapping whole-word continuation replaces its shorter copy")
        let later = CaptionSegment(start: 2, end: 3, text: "one more")
        suite.expect(CaptionSupport.appending([later], to: [one]) == [one, later],
                     "a later sentence is not a correction merely because it shares words")

        let chinese = CaptionSegment(start: 1, end: 2, text: "同意。")
        let chineseRepeat = CaptionSegment(start: 2, end: 3, text: "同意。")
        suite.expect(CaptionSupport.appending([chineseRepeat], to: [chinese]) == [chinese, chineseRepeat],
                     "adjacent Chinese utterances remain separate")
        let chineseCorrection = CaptionSegment(start: 1.5, end: 3, text: "同意！")
        suite.expect(CaptionSupport.appending([chineseCorrection], to: [chinese]).count == 1,
                     "overlapping Chinese punctuation corrections remain one caption")
        let meeting = CaptionSegment(start: 1, end: 2, text: "会议")
        let room = CaptionSegment(start: 1.5, end: 3, text: "会议室")
        suite.expect(CaptionSupport.appending([room], to: [meeting]) == [meeting, room],
                     "an unspaced CJK prefix alone does not prove a continuation")

        let repeated = CaptionSegment(start: 61, end: 62, text: "Agreed.")
        let session = CaptionSession(localeIdentifier: "en-US",
                                     segments: CaptionSupport.appending([agreed, repeated], to: []))
        suite.expect(CaptionSupport.srt(session) ==
                     "1\n00:00:01,000 --> 00:00:02,000\nAgreed.\n\n2\n00:01:01,000 --> 00:01:02,000\nAgreed.\n\n",
                     "SRT preserves distinct identical lines without stretching across the silence")
        suite.expect(CaptionSupport.plainText(session) == "Agreed.\nAgreed.\n",
                     "plain text retains a genuinely repeated line")
        suite.expect(CaptionSupport.markdown(session).contains("- **[00:01:01]** Agreed."),
                     "Markdown retains the later repeated line timestamp")
        suite.expect(session.spokenText == "Agreed. Agreed.",
                     "copying a session retains the repeated utterance")
    }

    private static func recognitionFinals(_ suite: TestSuite) {
        var filter = CaptionFinalDeduplicator()
        let first = [CaptionSpeechSegment(timestamp: 1, duration: 1, text: "Agreed.")]
        suite.expect(filter.newFinalPieces(text: "Agreed.", pieces: first) != nil, "first final is accepted")
        suite.expect(filter.newFinalPieces(text: "Agreed.", pieces: first) == nil,
                     "the same timed final callback is ignored")
        let correction = [CaptionSpeechSegment(timestamp: 1, duration: 1.1, text: "Agreed!")]
        suite.expect(filter.newFinalPieces(text: "Agreed!", pieces: correction) == nil,
                     "punctuation or duration changes alone do not create a second final")
        let later = [CaptionSpeechSegment(timestamp: 3, duration: 1, text: "Agreed.")]
        suite.expect(filter.newFinalPieces(text: "Agreed.", pieces: later) != nil,
                     "identical text with later raw timing in one request is new speech")
        suite.expect(!filter.acceptPartial(text: "Agreed."), "a final is not flushed again as partial")

        filter = CaptionFinalDeduplicator()
        suite.expect(filter.newFinalPieces(text: "Agreed.", pieces: first) != nil,
                     "a fresh recognition request accepts the same words and relative timing")
        suite.expect(filter.newFinalPieces(text: " ", pieces: []) == nil, "empty finals are never committed")
        suite.expect(!filter.acceptPartial(text: " "), "empty partials are never committed")

        var cumulativeFilter = CaptionFinalDeduplicator()
        var timeline: [CaptionSegment] = []
        let words = [
            CaptionSpeechSegment(timestamp: 1, duration: 1, text: "hello"),
            CaptionSpeechSegment(timestamp: 2, duration: 1, text: "there"),
            CaptionSpeechSegment(timestamp: 3, duration: 1, text: "hello"),
        ]
        for count in 1...words.count {
            let pieces = Array(words.prefix(count))
            let text = pieces.map(\.text).joined(separator: " ")
            if let newPieces = cumulativeFilter.newFinalPieces(text: text, pieces: pieces) {
                let mapped = CaptionSupport.segments(from: newPieces, base: 0,
                                                     measuredFrom: timeline.last?.end ?? 0)
                timeline = CaptionSupport.appending(mapped, to: timeline)
            }
        }
        suite.expect(timeline.map(\.text) == ["hello", "there", "hello"],
                     "cumulative finals append only new words while retaining a later repeat")
        suite.expect(timeline.map(\.start) == [1, 2, 3] && timeline.map(\.end) == [2, 3, 4],
                     "cumulative finals do not shift already-committed words into the future")

        filter = CaptionFinalDeduplicator()
        suite.expect(filter.newFinalPieces(text: "同意。", pieces: []) != nil, "untimed final is accepted")
        suite.expect(filter.newFinalPieces(text: "同意！", pieces: []) == nil,
                     "untimed duplicates in one request are suppressed conservatively")
        filter = CaptionFinalDeduplicator()
        suite.expect(filter.acceptPartial(text: "同意。"),
                     "a fresh request can flush words also spoken in an earlier request")
        suite.expect(!filter.acceptPartial(text: "同意。"), "the same partial is flushed only once")
    }

    // MARK: - Exports

    private static func session() -> CaptionSession {
        CaptionSession(
            id: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            endedAt: Date(timeIntervalSince1970: 1_700_000_010),
            localeIdentifier: "en-US",
            segments: [
                CaptionSegment(start: 1, end: 2.5, text: "Hello"),
                CaptionSegment(start: 3661.25, end: 3662, text: "World"),
            ]
        )
    }

    private static func exports(_ suite: TestSuite) {
        let session = session()
        let srt = CaptionSupport.srt(session)
        suite.expect(srt.contains("1\n00:00:01,000 --> 00:00:02,500\nHello"),
                     "SRT writes its first cue")
        suite.expect(srt.contains("2\n01:01:01,250 --> 01:01:02,000\nWorld"),
                     "SRT writes the later cue on the hour")
        suite.expect(srt.hasSuffix("\n\n"), "SRT ends with the blank line between cues")

        let markdown = CaptionSupport.markdown(session)
        suite.expect(markdown.hasPrefix("# "), "Markdown starts with a title")
        suite.expect(markdown.contains("- **[00:00:01]** Hello"), "Markdown carries timestamps")
        suite.expect(markdown.contains("- **[01:01:01]** World"), "Markdown keeps every cue")

        let plain = CaptionSupport.plainText(session)
        suite.expect(plain == "Hello\nWorld\n", "plain text is one line per cue")

        let empty = CaptionSession(localeIdentifier: "en-US")
        suite.expect(CaptionSupport.srt(empty).isEmpty, "an empty session has no SRT")
        suite.expect(CaptionSupport.plainText(empty).isEmpty, "an empty session has no plain text")
        suite.expect(CaptionSupport.export(empty, as: .srt).isEmpty,
                     "exporting an empty session produces no text")

        let name = CaptionSupport.exportBaseName(session, timeZone: TimeZone(secondsFromGMT: 0)!)
        suite.expect(name.hasPrefix("Live Captions "), "the export name is recognizable")
        suite.expect(name.contains("."), "the clock in the name uses dots")
        suite.expect(!name.contains(":"), "the clock in the name never uses a colon")
    }

    private static func reviewExports(_ suite: TestSuite) {
        var first = CaptionSegment(start: 1, end: 2, text: "Hello")
        first.speaker = "Alex"
        first.translations = ["zh": "你好", "fr": "Bonjour"]
        var second = CaptionSegment(start: 3, end: 4, text: "谢谢")
        second.translations = ["zh": "谢谢"]
        let saved = CaptionSession(localeIdentifier: "mul", segments: [first, second])
        let reviewed = CaptionSupport.reviewExport(saved, mode: .bilingual, target: "zh",
                                                   speakers: true, missingMark: nil)
        guard let reviewed else { suite.expect(false, "ready bilingual snapshot renders"); return }
        suite.expect(reviewed.segments.map(\.text) == ["[Alex] Hello\n你好", "谢谢"],
                     "bilingual cues pair the chosen target and suppress repeated same-language text")
        let srt = CaptionSupport.srt(reviewed)
        suite.expect(srt.contains("00:00:01,000 --> 00:00:02,000\n[Alex] Hello\n你好")
                     && srt.components(separatedBy: " --> ").count == 3,
                     "translations stay inside their source cue with one timestamp pair per utterance")
        suite.expect(CaptionSupport.reviewExport(saved, mode: .translated, target: "fr",
                                                 speakers: false, missingMark: nil) == nil,
                     "incomplete target language blocks a normal export")
        let partial = CaptionSupport.reviewExport(saved, mode: .translated, target: "fr",
                                                 speakers: false, missingMark: "missing")
        suite.expect(partial?.segments.map(\.text) == ["Bonjour", "[missing] 谢谢"],
                     "explicit missing marks preserve untranslated content and omit speaker labels")
        suite.expect(saved.spokenText == "Hello 谢谢", "rendering keeps the saved original intact")
    }

    private static func reviewEdits(_ suite: TestSuite) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CaptionSessionStore(directory: directory)
        do {
            let legacy = #"{"id":"72AB990D-DC21-4AE4-980C-14944583BA9D","start":0,"end":1,"text":"Yes"}"#
            let cue = try JSONDecoder().decode(CaptionSegment.self, from: Data(legacy.utf8))
            suite.expect(cue.speaker == nil && cue.source == nil && cue.translations == nil,
                         "old transcripts load without invented speaker or translation metadata")
            let saved = CaptionSession(startedAt: Date(timeIntervalSince1970: 100),
                                       localeIdentifier: "en", segments: [cue])
            try store.save(saved)
            var corrected = saved
            corrected.segments[0].speaker = "Lee"
            corrected.segments[0].source = "Meeting"
            corrected.segments[0].translations = ["zh": "是的"]
            try store.save(corrected, replacing: saved)
            suite.expect(store.loadAll() == [corrected], "review metadata survives a fresh read")
            do {
                try store.save(saved, replacing: saved)
                suite.expect(false, "a stale review must not overwrite corrections")
            } catch {
                suite.expect(store.loadAll() == [corrected], "edits survive a stale review")
            }
            try store.delete(corrected)
            do {
                try store.save(corrected, replacing: corrected)
                suite.expect(false, "a late translation must not resurrect a deleted session")
            } catch {
                suite.expect(store.loadAll().isEmpty, "a deleted reviewed session stays deleted")
            }
        } catch {
            suite.expect(false, "review compatibility and persistence: \(error)")
        }
    }

    private static func phrasesAndSpeakers(_ suite: TestSuite) {
        let first = "Ship Tena on Friday 12"
        let preferred = "Ship Tina on Friday 12"
        var notices = 0
        let fallback = CaptionPhrases.rank(first, phrases: ["Tina"], decode: {
            throw CocoaError(.executableLoad)
        }, onFailure: { notices += 1 })
        suite.expect(fallback == first && notices == 1,
                     "failed second decode keeps the primary and reports one recoverable warning")
        let retry = CaptionPhrases.rank(first, phrases: ["Tina"], decode: { preferred },
                                        onFailure: { notices += 1 })
        suite.expect(retry == preferred && notices == 1, "ranking recovers on the next line")
        suite.expect(CaptionPhrases.prefer(first, over: preferred, phrases: ["TINA"]) == preferred,
                     "a nearby candidate matching the local vocabulary wins")
        for alternate in ["Ship Tina on Friday 13", "Tina 12", ""] {
            suite.expect(CaptionPhrases.prefer(first, over: alternate, phrases: ["Tina"]) == first,
                         "term matching never overrides a changed number, unrelated or missing candidate")
        }
        suite.expect(CaptionPhrases.prefer(first, over: preferred, phrases: ["Tena", "Tina"]) == first,
                     "a candidate must preserve the primary vocabulary matches")
        suite.expect(CaptionPhrases.parse(" Tina \n API \n\n tina\n术语") == ["Tina", "API", "术语"],
                     "batch phrase input trims blanks and deduplicates while keeping original casing")
        let limit = (1...50).map { "term \($0)" }
        suite.expect(CaptionPhrases.valid(limit) && !CaptionPhrases.valid(limit + ["one more"]),
                     "phrase capacity accepts the limit and rejects overflow")
        suite.expect(!CaptionPhrases.valid(["bad\0term"]), "invalid phrase contains a null character")
        let id = UUID()
        defer { CaptionSpeakers.forget(id) }
        let speakers = CaptionSpeakers.session(id, label: FeatureStrings.captionControls(.ja).speaker)
        suite.expect(speakers.speaker(Array(repeating: 0, count: 6400)) == nil,
                     "silence cannot create a speaker label")
        func tone(_ hz: Double) -> [Float] {
            (0..<6400).map { Float(sin(Double($0) * hz * 2 * Double.pi / 16_000)) }
        }
        let a = speakers.speaker(tone(125))
        let b = speakers.speaker(tone(250))
        suite.expect(a != nil && b != nil && a != b, "distinct voiced fixtures separate on one channel")
        suite.expect(a == "話者 1" && CaptionSpeakers.session(id, label: "Speaker").speaker(tone(125)) == a,
                     "returning to the same session preserves attribution")
        CaptionSpeakers.forget(id)
        suite.expect(CaptionSpeakers.session(id, label: "Speaker").speaker(tone(250)) == "Speaker 1",
                     "forgetting a session restarts anonymous labels")
    }

    // MARK: - Store

    private static func store(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("caption-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CaptionSessionStore(directory: root)

        let empty = CaptionSession(localeIdentifier: "en-US")
        suite.expect((try? store.save(empty)) == .some(nil),
                     "a session with no finalized line is not written")

        let saved = session()
        let url = try? store.save(saved)
        suite.expect(url != nil && FileManager.default.fileExists(atPath: url!.path),
                     "a session with lines is written")

        let loaded = store.loadAll()
        suite.expect(loaded.count == 1, "the saved session reads back")
        suite.expect(loaded.first?.segments == saved.segments, "segments survive the round trip")
        suite.expect(loaded.first?.localeIdentifier == "en-US", "the language survives")
        suite.expect(loaded.first?.startedAt == saved.startedAt, "the start date survives")

        var repeated = saved
        repeated.segments = CaptionSupport.appending([
            CaptionSegment(start: 1, end: 2, text: "Agreed."),
            CaptionSegment(start: 61, end: 62, text: "Agreed."),
        ], to: [])
        do {
            try store.save(repeated)
            let reloaded = store.loadAll().first!
            suite.expect(reloaded.segments == repeated.segments,
                         "repeated finalized lines survive atomic save and reload")
            for format in CaptionExportFormat.allCases {
                let exported = try store.export(reloaded, as: format)!
                let text = try String(contentsOf: exported, encoding: .utf8)
                suite.expect(text == CaptionSupport.export(repeated, as: format),
                             "\(format) writes the complete repeated transcript after reload")
            }
            try store.save(saved)
        } catch {
            suite.expect(false, "repeated transcript persistence/export failed: \(error)")
        }

        let second = CaptionSession(startedAt: saved.startedAt.addingTimeInterval(60),
                                    localeIdentifier: "fr-FR",
                                    segments: [CaptionSegment(start: 0, end: 1, text: "Bonjour")])
        _ = try? store.save(second)
        suite.expect(store.loadAll(limit: 1).first?.localeIdentifier == "fr-FR",
                     "the newest session sorts first")
        suite.expect(store.loadAll().count == 2, "every session is listed")

        // A corrupt file is ignored rather than blocking the list.
        try? "not json".write(to: root.appendingPathComponent("broken.json"),
                              atomically: true, encoding: .utf8)
        suite.expect(store.loadAll().count == 2, "a corrupt session file is skipped")

        let exportURL = try? store.export(saved, as: .srt)
        suite.expect(exportURL?.pathExtension == "srt", "SRT export uses the srt extension")
        suite.expect((try? String(contentsOf: exportURL!, encoding: .utf8))?.contains("Hello") == true,
                     "the exported file carries the transcript")
        let markdownURL = try? store.export(saved, as: .markdown)
        suite.expect(markdownURL?.pathExtension == "md", "Markdown export uses the md extension")
        let textURL = try? store.export(saved, as: .plainText)
        suite.expect(textURL?.pathExtension == "txt", "plain export uses the txt extension")

        try? store.delete(saved)
        suite.expect(store.loadAll().count == 1, "deleting a session removes its file")

        try? store.deleteAll()
        suite.expect(store.loadAll().isEmpty, "clearing history removes every session")
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        suite.expect(leftovers.filter { $0.hasSuffix(".json") } == ["broken.json"],
                     "clearing history removes owned sessions but preserves unowned invalid JSON")
        suite.expect(!(leftovers.isEmpty),
                     "clearing history keeps the exported files the user asked for")
    }

    // MARK: - Catalog

    private static func catalog(_ suite: TestSuite) {
        let feature = AppFeature.captions
        suite.expect(feature.group == .sound, "live captions belong to Sound")
        suite.expect(!feature.symbolName.isEmpty, "the feature has a symbol")
        suite.expect(feature.permissions.contains(.audioCapture),
                     "captions read the Mac's sound")
        suite.expect(feature.permissions.contains(.speechRecognition),
                     "captions ask for Speech Recognition")
        suite.expect(!feature.installedByDefault,
                     "a new feature is installed from the hub, never by an update")
        suite.expect(feature.energyProfile == .idle,
                     "an idle caption feature costs no polling")
        suite.expect(feature.enabledKeys == [DefaultsKey.captionsEnabled],
                     "the master switch is the only enable key")

        let role = GlobalShortcutRole.captions
        suite.expect(role.storageKey == DefaultsKey.captionsShortcut,
                     "the shortcut role uses the caption key")
        suite.expect(role.defaultShortcut == .captionsDefault, "the default is the caption default")
        suite.expect(role.requiredEnableKeys == [DefaultsKey.captionsEnabled,
                                                 DefaultsKey.captionsShortcutEnabled],
                     "the shortcut follows the master and its own switch")
        suite.expect(role.feature == .captions, "the shortcut belongs to captions")

        let keys = SettingsBackupSupport.exportKeys()
        suite.expect(keys.contains(DefaultsKey.captionsEnabled), "the master switch is backed up")
        suite.expect(keys.contains(DefaultsKey.captionsShortcut), "the shortcut is backed up")
        suite.expect(keys.contains(DefaultsKey.captionsFontSize), "the caption size is backed up")
        suite.expect(!keys.contains(DefaultsKey.captionsFolderBookmark),
                     "a machine-local folder bookmark never travels in a backup")
        suite.expect(!keys.contains(DefaultsKey.captionsFolderPath),
                     "a folder path from another Mac never travels in a backup")
    }

    // MARK: - Localization

    private static func localization(_ suite: TestSuite) {
        let hub = FeatureStrings.hub(.enUS)
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.captions(language)
            suite.expect(strings.exportFailed.contains("APFS"),
                         "\(language.rawValue) export failure identifies a supported local filesystem")
            let mirror = Mirror(reflecting: strings)
            for child in mirror.children {
                let name = child.label ?? "field"
                let value = child.value as? String ?? ""
                suite.expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                             "\(language.rawValue) caption \(name) is not empty")
            }
            suite.expect(!AppFeature.captions.hubTitle(L10n.shared.s, hub: hub, language: language)
                            .isEmpty,
                         "\(language.rawValue) has a caption title")
        }
    }

    // MARK: - Backup

    private static func backup(_ suite: TestSuite) {
        let keys = SettingsBackupSupport.exportKeys()
        for key in [DefaultsKey.captionsEnabled, DefaultsKey.captionsShortcutEnabled,
                    DefaultsKey.captionsShortcut, DefaultsKey.captionsLocale,
                    DefaultsKey.captionsFontSize, DefaultsKey.captionsMaxLines,
                    DefaultsKey.captionsTranslationMode, DefaultsKey.captionsTranslationTarget,
                    DefaultsKey.captionsAutoSave, DefaultsKey.panelShowCaptions] {
            suite.expect(keys.contains(key), "\(key) travels in a settings backup")
        }
        for key in [DefaultsKey.captionsOverlayX, DefaultsKey.captionsOverlayY,
                    CaptionPhrases.key("en-US")] {
            suite.expect(!keys.contains(key), "\(key) stays on this Mac")
        }
    }
}
