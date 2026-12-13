// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct CaptionTransport: View {
    @ObservedObject var service: CaptionService

    var body: some View {
        let paused = service.isPaused
        let recording = service.isRecordingAudio
        let resume = recording ? captionControls.resumeBoth :
            captionControls.resume
        let pauseTitle = paused ? resume : captionControls.pause
        Button(action: { service.togglePause() }) {
            Label(pauseTitle, systemImage: paused ? "play.fill" : "pause.fill")
                .labelStyle(.iconOnly)
        }.help(pauseTitle)
        let title = recording ? captionControls.stopRecording : captionControls.record
        Button(action: { service.toggleAudioRecording() }) {
            HStack(spacing: 4) {
                Image(systemName: recording ? "stop.circle.fill" : "record.circle")
                    .foregroundStyle(.red)
                if recording {
                    Text(CaptionSupport.clock(service.recordingDuration)).monospacedDigit()
                }
            }
        }
        .disabled(paused && !recording)
        .accessibilityLabel(title)
        .help(title)
    }
}

struct CaptionToolbar: View {
    @ObservedObject var service: CaptionService
    @ObservedObject var presentation: CaptionPresentation
    @ObservedObject private var l10n = L10n.shared
    @AppStorage("captionsDistinguishSpeakers") private var speakers = false
    @AppStorage(DefaultsKey.captionsTranslationMode) private var mode = "original"
    @AppStorage(DefaultsKey.captionsTranslationTarget) private var target = ""
    @State private var targets: [String] = []

    var body: some View {
        GeometryReader { proxy in
            let narrow = proxy.size.width < 620
            HStack(spacing: 10) {
                Button(action: { service.stop() }) {
                    Image(systemName: "xmark.circle")
                }.help(FeatureStrings.captions(l10n.language).stop)
                CaptionTransport(service: service).disabled(service.isTransitioning)
                if presentation.snapshot != nil {
                    Button(captionControls.live + " +\(max(0, (service.session?.segments.count ?? 0) - presentation.initialCount))") {
                        presentation.resume()
                    }
                } else {
                    CaptionAudioSourceMenu(service: service)
                        .frame(maxWidth: 168)
                    if !narrow { languages }
                }
                Spacer(minLength: 12)
                if !presentation.translationNotice.isEmpty {
                    Button(action: openSettings) {
                        Image(systemName: "exclamationmark.bubble")
                    }.help(presentation.translationNotice)
                }
                Button(action: { CaptionPrivacy.shared.toggle() }) {
                    Image(systemName: "eye.slash")
                }.help(CaptionPrivacy.shared.title)
                Menu {
                    if narrow { languages }
                    Button(captionControls.selectText) {
                        presentation.initialCount = service.session?.segments.count ?? 0
                        presentation.snapshot = [service.liveText, presentation.translated]
                            .filter { !$0.isEmpty }.joined(separator: "\n")
                        presentation.panel?.makeKey()
                    }.disabled(service.liveText.isEmpty)
                    Button(captionControls.copyLast) {
                        copy(service.session?.segments.last?.text ?? "")
                    }.disabled(service.session?.segments.isEmpty != false)
                    Button(captionControls.copyTranslation) {
                        copy(presentation.translated)
                    }.disabled(presentation.translated.isEmpty)
                    Button(captionControls.openReview) {
                        if let session = service.session { CaptionReview.open(session: session, service: service) }
                    }.disabled(service.session?.segments.isEmpty != false)
                    Toggle(captionControls.distinguish, isOn: $speakers)
                    Button(captionControls.appearanceSettings, action: openSettings)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }.menuIndicator(.hidden).fixedSize()
                if !narrow {
                    Button(action: openSettings) { Image(systemName: "gearshape") }
                        .help(l10n.s.menuSettings)
                }
            }
            .lineLimit(1)
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .frame(maxHeight: .infinity)
        }
        .task {
            #if canImport(Translation)
            if #available(macOS 15.0, *) {
                let available = await LanguageAvailability().supportedLanguages
                targets = Set(available.map(\.minimalIdentifier)).sorted()
            }
            #endif
        }
    }

    @ViewBuilder private var languages: some View {
        let strings = CaptionTranslationStrings.localized(l10n.language)
        Menu(service.localeName(Locale(identifier: service.localeIdentifier))) {
            ForEach(CaptionService.availableLocales, id: \.identifier) { locale in
                Button(service.localeName(locale)) { service.setLocale(locale) }
            }
        }.frame(maxWidth: 130)
        if #available(macOS 15.0, *) {
            Menu(strings.title) {
                Picker(strings.mode, selection: $mode) {
                    Text(strings.original).tag("original")
                    Text(strings.translated).tag("translated")
                    Text(strings.bilingual).tag("bilingual")
                }
                Picker(strings.target, selection: $target) {
                    Text(strings.system).tag("")
                    ForEach(targets, id: \.self) { id in
                        Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                    }
                }
            }.frame(maxWidth: 100)
        }
    }

    private func copy(_ text: String) {
        guard !text.isEmpty, !CaptionPrivacy.shared.hidden else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func openSettings() {
        SettingsRouter.shared.request(AppFeature.captions.settingsDestination)
        appDelegate()?.openSettingsWindow()
    }
}
