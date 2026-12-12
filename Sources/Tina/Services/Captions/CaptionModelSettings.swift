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
    private func t(_ en: String, _ zh: String) -> String {
        l10n.language.rawValue.hasPrefix("zh") ? zh : en
    }

    var body: some View {
        DisclosureGroup(t("Recognition and speakers", "识别模型与发言人")) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(t("Distinguish speakers (experimental)", "区分发言人（实验性）"), isOn: $distinguish)
                Text(t("Approximate voice labels for this session only.", "仅在本次会话中估计发言人，结果可能有误。"))
                Toggle(t("Use Whisper instead of Apple Speech", "使用 Whisper 离线识别"), isOn: Binding(
                    get: { whisper }, set: { selected in
                        whisper = selected
                        if selected {
                            service.setLocale(CaptionRecognizer.mixedLocale)
                        } else if let first = CaptionService.availableLocales.first {
                            service.setLocale(first)
                        }
                    }))
                    .disabled(busy || download != nil || (!installed && !whisper))
                Text(t("Apple Silicon • Whisper base • English + Chinese • speakers • 148 MB",
                       "Apple Silicon · Whisper base · 中英混合 · 支持发言人区分 · 148 MB"))
                Text("ggerganov/whisper.cpp • SHA-256 60ed5bc3…5fba2efe • MIT")
                if !FileManager.default.isExecutableFile(atPath: CaptionWhisper.executable.path) {
                    Text(t("Requires Homebrew whisper-cli. Install, then reopen settings.", "请先安装 Homebrew 的 whisper-cli，再重新打开设置。"))
                    Text(verbatim: "brew install whisper-cpp").textSelection(.enabled)
                } else {
                    modelControls
                }
                if busy { Text(t("Stop this session to change models.", "停止当前会话后可更换模型。")) }
                if !message.isEmpty { Text(verbatim: message) }
            }
            .font(.caption)
        }
        DisclosureGroup(t("Enhanced phrases", "增强短语") + " · " + language) {
            if whisper {
                Text(t("Phrase ranking runs a second local decode, which may add latency.",
                       "启用短语会在本机进行第二次识别以比较候选结果，可能增加延迟。"))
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
            Toggle(t("Use phrases", "启用短语"), isOn: $enabled)
            Text(t("One per line. Up to 50 entries of 60 characters. Blank lines and duplicates are skipped.",
                   "每行一个，最多 50 项，每项 60 字，自动忽略空行和重复项。")).font(.caption)
            TextEditor(text: $phraseText).frame(height: 90)
            ForEach(phrases.prefix(50), id: \.self) { phrase in
                Toggle(phrase, isOn: Binding(get: { !muted.contains(phrase) }, set: { use in
                    if use { muted.remove(phrase) } else { muted.insert(phrase) }
                }))
            }
            if !CaptionPhrases.valid(phrases) {
                Text(t("Too many or invalid entries", "条目过多或内容无效")).foregroundStyle(.orange)
            }
            Button(t("Save", "保存")) {
                let defaults = UserDefaults.standard
                phraseText = phrases.joined(separator: "\n")
                defaults.set(phraseText, forKey: CaptionPhrases.key(language))
                defaults.set(Array(muted.intersection(phrases)), forKey: CaptionPhrases.key(language) + ".muted")
                defaults.set(enabled, forKey: CaptionPhrases.enabled(language))
                saved = true
            }.disabled(!CaptionPhrases.valid(phrases))
            if saved { Text(t("Saved. Applies to the next recognition request.", "已保存，下次识别请求生效。")) }
        }
        .onChange(of: phraseText) { _, _ in saved = false }
        .onChange(of: muted) { _, _ in saved = false }
        .onChange(of: enabled) { _, _ in saved = false }
    }

    private var modelControls: some View {
        HStack {
            if let download {
                ProgressView().controlSize(.small)
                Button(t("Cancel", "取消")) { download.cancel() }
            } else {
                Button(installed ? t("Update / verify", "更新并验证") : t("Download", "下载")) {
                    confirmDownload = true
                }.disabled(busy)
                if FileManager.default.fileExists(atPath: CaptionWhisper.model.path) {
                    Button(t("Delete (148 MB)", "删除（148 MB）"), role: .destructive) {
                        do {
                            try FileManager.default.removeItem(at: CaptionWhisper.model)
                            installed = false
                            message = ""
                        } catch { message = error.localizedDescription }
                    }.disabled(busy || whisper)
                }
            }
        }
        .confirmationDialog(t("Download 148 MB from Hugging Face?", "从 Hugging Face 下载 148 MB 模型？"),
                            isPresented: $confirmDownload) {
            Button(t("Download", "下载")) { install() }
        }
    }

    private func install() {
        guard !busy, download == nil else { return }
        message = t("Downloading…", "下载中…")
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
                message = t("Verifying…", "校验中…")
                try await Task.detached(priority: .utility) {
                    try CaptionWhisper.verify(file)
                    _ = try CaptionWhisper.run(Array(repeating: 0, count: 16000), language: "en", file: file)
                }.value
                try Task.checkCancellation()
                guard !busy else { throw CancellationError() }
                try Data(contentsOf: file, options: .mappedIfSafe).write(to: target, options: .atomic)
                installed = true
                message = t("Ready", "已就绪")
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
