// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

#if canImport(Translation)
    import SwiftUI
    import Translation

    @available(macOS 15.0, *)
    struct CaptionTranslationSettings: View {
        @ObservedObject var service: CaptionService
        @ObservedObject private var l10n = L10n.shared
        @AppStorage(DefaultsKey.captionsTranslationMode) private var mode = "original"
        @AppStorage(DefaultsKey.captionsTranslationTarget) private var target = ""
        @State private var supportedTargets: [String] = []

        private var strings: CaptionTranslationStrings { .localized(l10n.language) }

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(strings.title).font(.headline)
                Picker(strings.mode, selection: modeSelection) {
                    Text(strings.original).tag(CaptionTranslationMode.original)
                    Text(strings.translated).tag(CaptionTranslationMode.translated)
                    Text(strings.bilingual).tag(CaptionTranslationMode.bilingual)
                }
                Picker(strings.target, selection: $target) {
                    Text(strings.system).tag("")
                    if !target.isEmpty, !supportedTargets.contains(target) {
                        let name = CaptionTranslationPair.languageIdentifier(target).map(languageName)
                        Text(name ?? strings.unavailable).tag(target)
                    }
                    ForEach(sortedTargets, id: \.self) { identifier in
                        Text(languageName(identifier)).tag(identifier)
                    }
                }
                if let pair = pair(target: target) {
                    CaptionTranslationPreparation(pair: pair, strings: strings) {
                        self.pair(
                            target: UserDefaults.standard.string(forKey: DefaultsKey.captionsTranslationTarget) ?? "")
                    }
                    .id(pair)
                } else {
                    Text(strings.unavailable).font(.caption).foregroundStyle(.secondary)
                }
                Text(strings.offline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .task {
                let languages = await LanguageAvailability().supportedLanguages
                guard !Task.isCancelled else { return }
                supportedTargets = Array(
                    Set(
                        languages.compactMap {
                            CaptionTranslationPair.languageIdentifier($0.minimalIdentifier)
                        }))
            }
        }

        private var modeSelection: Binding<CaptionTranslationMode> {
            Binding(get: { CaptionTranslationMode(preference: mode) }, set: { mode = $0.rawValue })
        }

        private var sortedTargets: [String] {
            supportedTargets.sorted { languageName($0).localizedStandardCompare(languageName($1)) == .orderedAscending }
        }

        private func languageName(_ identifier: String) -> String {
            Locale(identifier: l10n.language.rawValue).localizedString(forIdentifier: identifier) ?? identifier
        }

        private func pair(target: String) -> CaptionTranslationPair? {
            CaptionTranslationPair(
                source: service.localeIdentifier, targetPreference: target,
                systemLanguage: Locale.preferredLanguages.first)
        }
    }

    @available(macOS 15.0, *)
    private struct CaptionTranslationPreparation: View {
        let pair: CaptionTranslationPair
        let strings: CaptionTranslationStrings
        let currentPair: @MainActor () -> CaptionTranslationPair?

        @State private var present = true
        @State private var configuration: TranslationSession.Configuration?
        @State private var preparation: UUID?
        @State private var models = CaptionTranslationModels.checking
        @State private var failureReason: String?

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Button(strings.prepare, action: beginPreparation)
                        .disabled(!models.allowsPreparation)
                    if models == .checking || models == .preparing {
                        ProgressView().controlSize(.small)
                    }
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let failureReason {
                    Text(verbatim: failureReason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onAppear { present = true }
            .onDisappear {
                present = false
                preparation = nil
                configuration = nil
                models = .checking
                failureReason = nil
            }
            .task {
                let status = await pair.models()
                if isCurrent, configuration == nil { models = status }
            }
            .translationTask(configuration) { @MainActor [preparation] session in
                guard let preparation, isPreparing(preparation) else { return }
                do {
                    let before = await pair.models()
                    guard isPreparing(preparation) else { return }
                    if before == .needsDownload {
                        try await session.prepareTranslation()
                        guard isPreparing(preparation) else { return }
                        // Apple's preparation can return while assets are still
                        // downloading. Ready requires a fresh installed result.
                        var after = await pair.models()
                        for _ in 0..<5 where after == .needsDownload && isPreparing(preparation) {
                            try await Task.sleep(for: .seconds(1))
                            guard isPreparing(preparation) else { return }
                            after = await pair.models()
                        }
                        guard isPreparing(preparation) else { return }
                        models = after
                    } else {
                        models = before
                    }
                } catch {
                    guard isPreparing(preparation) else { return }
                    models = .failed
                    failureReason = error.localizedDescription
                }
                self.preparation = nil
                configuration = nil
            }
        }

        private var isCurrent: Bool { present && currentPair() == pair && !Task.isCancelled }

        private func isPreparing(_ expected: UUID) -> Bool {
            isCurrent && preparation == expected && configuration != nil && models == .preparing
        }

        private func beginPreparation() {
            guard models.allowsPreparation, isCurrent else { return }
            failureReason = nil
            models = .preparing
            preparation = UUID()
            configuration = pair.configuration
        }

        private var statusText: String {
            switch models {
            case .checking: return strings.checking
            case .needsDownload: return strings.needsDownload
            case .preparing: return strings.preparing
            case .ready: return strings.ready
            case .unavailable: return strings.unavailable
            case .failed: return strings.failed
            }
        }
    }
#endif
