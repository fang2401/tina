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
        let currentRequest: @MainActor () -> CaptionTranslationRequest?

        @State private var configuration: TranslationSession.Configuration?
        @State private var translation: String?
        @State private var present = true
        @State private var presentation = UUID()

        var body: some View {
            CaptionDisplayLines(
                lines: request.mode.rows(original: request.original, translation: translation),
                fontSize: fontSize, maxLines: maxLines
            )
            .onAppear { present = true }
            .onDisappear {
                present = false
                presentation = UUID()
                configuration = nil
                translation = nil
            }
            .task {
                let expected = presentation
                // The original remains visible while the latest partial settles.
                do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                guard isCurrent(expected), await request.pair.models().allowsLiveTranslation,
                    isCurrent(expected)
                else { return }
                configuration = request.pair.configuration
            }
            .translationTask(configuration) { @MainActor [presentation] session in
                // SwiftUI sessions can prompt if assets are missing. Never
                // intentionally call translate on a pair without installed assets.
                guard isCurrent(presentation), configuration != nil,
                    await request.pair.models().allowsLiveTranslation,
                    isCurrent(presentation), configuration != nil
                else { return }
                do {
                    let result = try await session.translate(request.original)
                    guard isCurrent(presentation) else { return }
                    translation = result.targetText
                } catch {
                    // A failed, cancelled or empty translation leaves the original.
                }
            }
        }

        private func isCurrent(_ expected: UUID) -> Bool {
            present && presentation == expected && request.isCurrent(currentRequest(), cancelled: Task.isCancelled)
        }
    }
#endif
