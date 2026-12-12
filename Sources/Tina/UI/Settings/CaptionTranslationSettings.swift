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
                CaptionTranslationTest(targets: sortedTargets, strings: strings)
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
    @available(macOS 15.0, *)
    private struct CaptionTranslationTest: View {
        let targets: [String]
        let strings: CaptionTranslationStrings
        @State private var source = "en"
        @State private var target = "zh"
        @State private var sample = "Can we meet on Friday?"
        @State private var result = ""
        @State private var token = UUID()
        @State private var configuration: TranslationSession.Configuration?
        @ObservedObject private var privacy = CaptionPrivacy.shared

        private var pair: CaptionTranslationPair? {
            CaptionTranslationPair(source: source, targetPreference: target, systemLanguage: nil)
        }

        var body: some View {
            DisclosureGroup(captionLabel("Test translation", "测试翻译")) {
                HStack {
                    menu($source)
                    Image(systemName: "arrow.right")
                    menu($target)
                }
                if !privacy.hidden {
                    TextField(captionLabel("Example", "范例文本"), text: $sample)
                    if !result.isEmpty { Text(verbatim: result).textSelection(.enabled) }
                }
                if let pair, pair.source != pair.target {
                    CaptionTranslationPreparation(pair: pair, strings: strings) { self.pair }
                        .id(pair)
                    HStack {
                        Button(captionLabel("Test / Retry", "测试 / 重试")) {
                            cancel()
                            let current = token
                            result = strings.checking
                            Task { @MainActor in
                                let state = await pair.models()
                                guard token == current else { return }
                                if state == .ready {
                                    configuration = pair.configuration
                                } else {
                                    result = state == .needsDownload ? strings.needsDownload : strings.unavailable
                                }
                            }
                        }.disabled(sample.isEmpty || privacy.hidden)
                        Button(captionLabel("System Settings", "打开系统设置")) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                } else {
                    Text(strings.unavailable)
                }
            }
            .onChange(of: pair) { _, _ in cancel() }
            .onChange(of: sample) { _, _ in cancel() }
            .onChange(of: privacy.hidden) { _, _ in cancel() }
            .onDisappear { cancel() }
            .translationTask(configuration) { @MainActor [token] session in
                guard token == self.token, configuration != nil else { return }
                do {
                    let response = try await session.translate(sample)
                    guard token == self.token, !Task.isCancelled else { return }
                    result = response.targetText.isEmpty ? strings.failed : response.targetText
                } catch {
                    if token == self.token { result = error.localizedDescription }
                }
                if token == self.token { configuration = nil }
            }
        }

        private func menu(_ choice: Binding<String>) -> some View {
            Picker("", selection: choice) {
                ForEach(Array(Set(targets + [choice.wrappedValue])).sorted(), id: \.self) { id in
                    Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                }
            }.labelsHidden()
        }

        private func cancel() {
            token = UUID()
            configuration = nil
            result = ""
        }
    }
#endif
