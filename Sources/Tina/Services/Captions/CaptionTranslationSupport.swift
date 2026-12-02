// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

enum CaptionTranslationMode: String, CaseIterable, Hashable, Sendable {
    case original
    case translated
    case bilingual

    init(preference: String) {
        self = Self(rawValue: preference) ?? .original
    }

    func panelLineCount(_ originalLimit: Int) -> Int {
        self == .bilingual ? max(2, originalLimit) : originalLimit
    }

    func rows(original: String, translation: String?) -> [String] {
        guard self != .original, let translation else { return [original] }
        let normalized = CaptionSupport.normalizedText(translation)
        guard !normalized.isEmpty else { return [original] }
        return self == .bilingual ? [original, normalized] : [normalized]
    }
}

struct CaptionTranslationPair: Hashable, Sendable {
    let source: String
    let target: String

    init?(source: String, targetPreference: String, systemLanguage: String?) {
        let selected = targetPreference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let source = Self.languageIdentifier(source),
            let target = Self.languageIdentifier(selected.isEmpty ? systemLanguage ?? "" : selected)
        else { return nil }
        self.source = source
        self.target = target
    }

    static func languageIdentifier(_ value: String) -> String? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.count <= 64,
            value.utf8.allSatisfy({
                (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
            })
        else { return nil }
        let language = Locale.Language(identifier: value)
        guard let code = language.languageCode?.identifier, code != "und",
            (2...3).contains(code.utf8.count),
            code.utf8.allSatisfy({ (97...122).contains($0) })
        else { return nil }
        return language.minimalIdentifier
    }
}

enum CaptionTranslationModels: Equatable {
    case checking
    case needsDownload
    case preparing
    case ready
    case unavailable
    case failed

    var allowsLiveTranslation: Bool { self == .ready }
    var allowsPreparation: Bool { self == .needsDownload || self == .failed }
}

struct CaptionTranslationRequest: Hashable, Sendable {
    let sessionID: UUID
    let revision: UInt64
    let original: String
    let pair: CaptionTranslationPair
    let mode: CaptionTranslationMode

    init?(
        sessionID: UUID, revision: UInt64, original: String,
        pair: CaptionTranslationPair?, mode: CaptionTranslationMode
    ) {
        guard let pair, pair.source != pair.target, mode != .original,
            !original.isEmpty
        else { return nil }
        self.sessionID = sessionID
        self.revision = revision
        self.original = original
        self.pair = pair
        self.mode = mode
    }

    func isCurrent(_ request: Self?, cancelled: Bool) -> Bool {
        !cancelled && self == request
    }
}
