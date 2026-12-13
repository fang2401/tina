// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct CaptionModelSettings: View {
    @ObservedObject var service: CaptionService
    @ObservedObject private var l10n = L10n.shared
    @AppStorage("captionsUseWhisper") private var whisper = false
    @AppStorage("captionsDistinguishSpeakers") private var distinguish = false
    @State private var download: Task<Void, Never>?
    @State private var installed = CaptionRecognizer.modelReady
    @State private var confirmDownload = false
    @State private var message = ""
    @State private var phraseText = ""
    @State private var muted = Set<String>()
    @State private var enabled = false
    @State private var saved = false

    private var language: String { service.localeIdentifier }
    private var busy: Bool { service.isListening || service.phase == .stopping || service.session != nil }
    private var controls: CaptionControlStrings {
        FeatureStrings.captionControls(l10n.language)
    }

    var body: some View {
        DisclosureGroup(controls.recognition) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(controls.distinguishExperimental, isOn: $distinguish)
                Text(controls.speakerHint)
                Toggle(controls.useWhisper, isOn: Binding(
                    get: { whisper }, set: { selected in
                        whisper = selected
                        if selected {
                            service.setLocale(CaptionRecognizer.mixedLocale)
                        } else if let first = CaptionService.availableLocales.first {
                            service.setLocale(first)
                        }
                    }))
                    .disabled(busy || download != nil || (!installed && !whisper))
                Text(controls.whisperDetails)
                Text("ggerganov/whisper.cpp • SHA-256 60ed5bc3…5fba2efe • MIT")
                if !FileManager.default.isExecutableFile(atPath: CaptionWhisper.executable.path) {
                    Text(controls.whisperInstall)
                    Text(verbatim: "brew install whisper-cpp").textSelection(.enabled)
                } else {
                    modelControls
                }
                if busy { Text(controls.stopToChange) }
                if !message.isEmpty { Text(verbatim: message) }
            }
            .font(.caption)
        }
        DisclosureGroup(controls.enhancedPhrases + " · " + language) {
            if whisper {
                Text(controls.phraseCost)
            }
            phraseControls
        }
        .onChange(of: language, initial: true) { _, code in
            let defaults = UserDefaults.standard
            phraseText = defaults.string(forKey: CaptionPhrases.key(code)) ?? ""
            muted = Set(defaults.stringArray(forKey: CaptionPhrases.key(code) + ".muted") ?? [])
            enabled = defaults.bool(forKey: CaptionPhrases.enabled(code))
            saved = false
        }
    }

    private var phraseControls: some View {
        let phrases = CaptionPhrases.parse(phraseText)
        return VStack(alignment: .leading) {
            Toggle(controls.usePhrases, isOn: $enabled)
            Text(controls.phraseHint).font(.caption)
            TextEditor(text: $phraseText).frame(height: 90)
            ForEach(phrases.prefix(50), id: \.self) { phrase in
                Toggle(phrase, isOn: Binding(get: { !muted.contains(phrase) }, set: { use in
                    if use { muted.remove(phrase) } else { muted.insert(phrase) }
                }))
            }
            if !CaptionPhrases.valid(phrases) {
                Text(controls.invalidPhrases).foregroundStyle(.orange)
            }
            Button(controls.save) {
                let defaults = UserDefaults.standard
                phraseText = phrases.joined(separator: "\n")
                defaults.set(phraseText, forKey: CaptionPhrases.key(language))
                defaults.set(Array(muted.intersection(phrases)), forKey: CaptionPhrases.key(language) + ".muted")
                defaults.set(enabled, forKey: CaptionPhrases.enabled(language))
                saved = true
            }.disabled(!CaptionPhrases.valid(phrases))
            if saved { Text(controls.saved) }
        }
        .onChange(of: phraseText) { _, _ in saved = false }
        .onChange(of: muted) { _, _ in saved = false }
        .onChange(of: enabled) { _, _ in saved = false }
    }

    private var modelControls: some View {
        HStack {
            if let download {
                ProgressView().controlSize(.small)
                Button(controls.cancel) { download.cancel() }
            } else {
                Button(installed ? controls.verify : controls.download) {
                    confirmDownload = true
                }.disabled(busy)
                if FileManager.default.fileExists(atPath: CaptionWhisper.model.path) {
                    Button(controls.removeModel, role: .destructive) {
                        do {
                            try FileManager.default.removeItem(at: CaptionWhisper.model)
                            installed = false
                            message = ""
                        } catch { message = error.localizedDescription }
                    }.disabled(busy || whisper)
                }
            }
        }
        .confirmationDialog(controls.confirmDownload,
                            isPresented: $confirmDownload) {
            Button(controls.download) { install() }
        }
    }

    private func install() {
        guard !busy, download == nil else { return }
        message = controls.downloading
        download = Task { @MainActor in
            defer { download = nil }
            do {
                let target = CaptionWhisper.model
                let directory = target.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let space = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                if let free = space.volumeAvailableCapacityForImportantUsage, free < 2 * CaptionWhisper.bytes {
                    throw CocoaError(.fileWriteOutOfSpace)
                }
                let url = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin")!
                let (file, response) = try await URLSession.shared.download(from: url)
                defer { try? FileManager.default.removeItem(at: file) }
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                message = controls.verifying
                try await Task.detached(priority: .utility) {
                    try CaptionWhisper.verify(file)
                    _ = try CaptionWhisper.run(Array(repeating: 0, count: 16000), language: "en", file: file)
                }.value
                try Task.checkCancellation()
                guard !busy else { throw CancellationError() }
                try Data(contentsOf: file, options: .mappedIfSafe).write(to: target, options: .atomic)
                installed = true
                message = controls.ready
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
