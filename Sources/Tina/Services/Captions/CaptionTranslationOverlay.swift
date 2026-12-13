// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

#if canImport(Translation)
    import SwiftUI
    import Translation

    @available(macOS 15.0, *)
    extension CaptionTranslationPair {
        var configuration: TranslationSession.Configuration {
            .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
        }

        func models() async -> CaptionTranslationModels {
            guard source != target else { return .unavailable }
            let status = await LanguageAvailability().status(
                from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
            switch status {
            case .installed: return .ready
            case .supported: return .needsDownload
            case .unsupported: return .unavailable
            @unknown default: return .unavailable
            }
        }
    }

    @available(macOS 15.0, *)
    struct CaptionTranslatedLine: View {
        let request: CaptionTranslationRequest
        let fontSize: Double
        let maxLines: Int
        @ObservedObject var presentation: CaptionPresentation
        let finalSegments: [CaptionSegment]
        let currentRequest: @MainActor () -> CaptionTranslationRequest?

        @State private var configuration: TranslationSession.Configuration?
        @State private var translation: String?
        @State private var present = true
        @State private var generation = UUID()

        var body: some View {
            CaptionDisplayLines(
                lines: request.mode.rows(original: request.original, translation: translation),
                fontSize: fontSize, maxLines: maxLines, translationOnly: request.mode == .translated && translation != nil
            )
            .onAppear {
                present = true
                presentation.translationNotice = ""
                presentation.translated = ""
            }
            .onDisappear {
                presentation.translated = ""
                presentation.translationNotice = ""
                present = false
                generation = UUID()
                configuration = nil
                translation = nil
            }
            .task {
                let expected = generation
                // The original remains visible while the latest partial settles.
                do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                let status = await request.pair.models()
                guard isCurrent(expected) else { return }
                guard status.allowsLiveTranslation else {
                    let strings = CaptionTranslationStrings.localized(L10n.shared.language)
                    presentation.translationNotice = status == .needsDownload ? strings.needsDownload : strings.unavailable
                    return
                }
                configuration = request.pair.configuration
            }
            .translationTask(configuration) { @MainActor [generation] session in
                // SwiftUI sessions can prompt if assets are missing. Never
                // intentionally call translate on a pair without installed assets.
                guard isCurrent(generation), configuration != nil,
                    await request.pair.models().allowsLiveTranslation,
                    isCurrent(generation), configuration != nil
                else { return }
                do {
                    var lines: [String] = []
                    if finalSegments.isEmpty {
                        let result = try await session.translate(request.original)
                        lines.append(result.targetText)
                    } else {
                        for segment in finalSegments {
                            guard isCurrent(generation) else { return }
                            let result = try await session.translate(segment.text)
                            guard isCurrent(generation) else { return }
                            CaptionService.shared.cacheFinalTranslation(result.targetText, segment: segment, request: request)
                            lines.append(result.targetText)
                        }
                    }
                    guard isCurrent(generation) else { return }
                    let text = lines.joined(separator: " ")
                    translation = text
                    presentation.translated = text
                } catch {
                    guard isCurrent(generation) else { return }
                    presentation.translationNotice = error.localizedDescription
                }
            }
        }

        private func isCurrent(_ expected: UUID) -> Bool {
            present && generation == expected && request.isCurrent(currentRequest(), cancelled: Task.isCancelled)
        }
    }
#endif
