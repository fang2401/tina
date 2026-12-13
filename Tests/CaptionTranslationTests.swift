// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

enum CaptionTranslationTests {
    static func run(_ suite: TestSuite) {
        let original = "A caption"
        let translated = "   Une\n légende   "
        let clean = "Une légende"
        suite.expect(
            CaptionTranslationMode(preference: "unknown") == .original,
            "unrecognized restored caption mode defaults to original")
        suite.expect(
            CaptionTranslationMode.original.rows(original: original, translation: translated) == [original],
            "original-only never renders a translation")
        suite.expect(
            CaptionTranslationMode.translated.rows(original: original, translation: translated) == [clean],
            "translated-only renders normalized translation once ready")
        suite.expect(
            CaptionTranslationMode.bilingual.rows(original: original, translation: translated)
                == [original, clean], "bilingual always puts original before translation")
        for mode in CaptionTranslationMode.allCases {
            suite.expect(
                mode.rows(original: original, translation: nil) == [original]
                    && mode.rows(original: original, translation: " \n\t") == [original],
                "\(mode) falls back to a readable original when translation is missing or empty")
        }
        suite.expect(
            CaptionTranslationMode.original.panelLineCount(1) == 1
                && CaptionTranslationMode.translated.panelLineCount(1) == 1
                && CaptionTranslationMode.bilingual.panelLineCount(1) == 2
                && CaptionTranslationMode.bilingual.panelLineCount(4) == 4,
            "bilingual has room for two lines without resizing original-only captions")

        let pair = CaptionTranslationPair(source: "en_US", targetPreference: "", systemLanguage: "fr-FR")
        let explicit = CaptionTranslationPair(source: "en_US", targetPreference: "ja-JP", systemLanguage: "fr-FR")
        suite.expect(
            pair?.source == CaptionTranslationPair.languageIdentifier("en-US")
                && pair?.target == CaptionTranslationPair.languageIdentifier("fr-FR")
                && pair != nil, "empty preference targets the OS language")
        suite.expect(
            explicit?.target == CaptionTranslationPair.languageIdentifier("ja-JP")
                && explicit != pair, "explicit targets override the OS language")
        suite.expect(
            CaptionTranslationPair(source: "", targetPreference: "ja", systemLanguage: nil) == nil
                && CaptionTranslationPair(source: "en", targetPreference: "?", systemLanguage: "fr") == nil
                && CaptionTranslationPair(source: "en", targetPreference: "", systemLanguage: nil) == nil,
            "invalid source, explicit target or missing OS target cannot start a translation")
        suite.expect(
            CaptionTranslationPair.languageIdentifier("zh-Hans") != nil
                && CaptionTranslationPair.languageIdentifier("zh-Hant")
                    != CaptionTranslationPair.languageIdentifier("zh-Hans"),
            "canonical translation identities preserve materially different scripts")

        let states: [CaptionTranslationModels] = [.checking, .needsDownload, .preparing, .ready, .unavailable, .failed]
        suite.expect(
            states.filter(\.allowsLiveTranslation) == [.ready]
                && states.filter(\.allowsPreparation) == [.needsDownload, .failed],
            "only installed assets permit translation; only missing/failed assets can be explicitly prepared")

        let session = UUID()
        func request(
            revision: UInt64 = 1, sessionID: UUID = session, text: String = original,
            languages: CaptionTranslationPair? = pair,
            mode: CaptionTranslationMode = .bilingual
        ) -> CaptionTranslationRequest? {
            CaptionTranslationRequest(
                sessionID: sessionID, revision: revision, original: text,
                pair: languages, mode: mode)
        }
        let identicalPair = CaptionTranslationPair(source: "en", targetPreference: "en-US", systemLanguage: nil)
        suite.expect(
            request(text: "") == nil && request(mode: .original) == nil
                && request(languages: identicalPair) == nil,
            "silence, original-only and identical language pairs do not start an action")
        if let first = request() {
            suite.expect(
                first.isCurrent(request(), cancelled: false)
                    && !first.isCurrent(request(), cancelled: true),
                "only a current non-cancelled action may publish")
            suite.expect(
                !first.isCurrent(request(revision: 3), cancelled: false),
                "returning to the same text after another line does not revive the old action")
            suite.expect(
                !first.isCurrent(request(sessionID: UUID()), cancelled: false)
                    && !first.isCurrent(request(text: "A newer caption"), cancelled: false)
                    && !first.isCurrent(request(languages: explicit), cancelled: false)
                    && !first.isCurrent(request(mode: .translated), cancelled: false)
                    && !first.isCurrent(nil, cancelled: false),
                "session, text, pair, display-mode and stop changes invalidate the old action")
        } else {
            suite.expect(false, "valid installed-model candidate produces a display request")
        }

        for language in AppLanguage.allCases {
            let controls = FeatureStrings.captionControls(language)
            suite.expect(
                [controls.deleteSession, controls.deleteHistory].allSatisfy {
                    $0.components(separatedBy: "%d").count == 2
                },
                "recording deletion confirmations include the count once in \(language.rawValue)")
            let labels = Mirror(reflecting: CaptionTranslationStrings.localized(language)).children
                .compactMap { $0.value as? String }
            suite.expect(
                labels.count == 16 && labels.allSatisfy { !$0.isEmpty },
                "translation controls and fallback guidance are present in \(language.rawValue)")
        }
    }
}
