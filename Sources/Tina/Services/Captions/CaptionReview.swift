// SPDX-License-Identifier: MIT

import AppKit
import Combine
import NaturalLanguage
import SwiftUI
#if canImport(Translation)
import Translation
#endif

@MainActor
enum CaptionReview {
    private static var window: NSWindow?
    private static var privacy: AnyCancellable?
    private static var closing: AnyCancellable?

    static func open(session: CaptionSession, service: CaptionService) {
        guard !CaptionPrivacy.shared.hidden, session.hasContent else { return }
        window?.close()
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 520),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.title = captionLabel("Review & export", "校正与导出")
        panel.contentView = NSHostingView(rootView: CaptionReviewView(service: service, snapshot: session))
        panel.minSize = NSSize(width: 660, height: 420)
        panel.center()
        window = panel
        privacy = CaptionPrivacy.shared.$hidden.sink { [weak panel] hidden in
            if hidden { panel?.close() }
        }
        closing = NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: panel)
            .sink { [weak panel] _ in
            MainActor.assumeIsolated {
                guard window === panel else { return }
                panel?.contentView = nil
                window = nil
                privacy = nil
                closing = nil
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

private struct CaptionReviewView: View {
    @ObservedObject var service: CaptionService
    @State var snapshot: CaptionSession
    @State private var mode = CaptionTranslationMode.original
    @State private var format = CaptionExportFormat.srt
    @State private var target = ""
    @State private var targets = [String]()
    @State private var speakers = true
    @State private var selected: Int?
    @State private var name = ""
    @State private var all = false
    @State private var previous: [String?]?
    @State private var problem = ""
    @State private var allowMissing = false
    @State private var request: UUID?
    @State private var savedVersion: CaptionSession?
    private let t = captionLabel

    private var isLive: Bool { service.session?.id == snapshot.id }
    private var missing: Int {
        snapshot.segments.filter { !$0.isEmpty && ($0.translations?[target] ?? "").isEmpty }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(CaptionSupport.sessionTitle(snapshot)).font(.headline)
            if isLive { Text(t("Frozen snapshot. Edit speakers after stopping.", "当前定稿快照，停止收听后可校正发言人。")) }
            List(snapshot.segments.indices, id: \.self, selection: $selected) { i in
                let segment = snapshot.segments[i]
                HStack(alignment: .top) {
                    Text(CaptionSupport.clock(segment.start)).monospacedDigit()
                    Text(segment.speaker ?? "—").frame(width: 105, alignment: .leading)
                    VStack(alignment: .leading) {
                        Text(verbatim: segment.text)
                        if mode != .original, let line = segment.translations?[target], line != segment.text {
                            Text(verbatim: line).foregroundStyle(.secondary)
                        }
                    }
                }.tag(i)
            }
            .onChange(of: selected) { _, index in
                name = index.flatMap { snapshot.segments[$0].speaker } ?? ""
                all = false
            }
            if !isLive { editor.disabled(request != nil) }
            Divider()
            HStack {
                Picker(t("Format", "格式"), selection: $format) {
                    ForEach(CaptionExportFormat.allCases) { Text($0.fileExtension.uppercased()).tag($0) }
                }.frame(width: 130)
                Toggle(t("Speakers", "发言人"), isOn: $speakers)
                #if canImport(Translation)
                if #available(macOS 15, *) {
                    Picker("", selection: $mode) {
                        Text(t("Original", "原文")).tag(CaptionTranslationMode.original)
                        Text(t("Translation", "译文")).tag(CaptionTranslationMode.translated)
                        Text(t("Bilingual", "双语")).tag(CaptionTranslationMode.bilingual)
                    }.pickerStyle(.segmented).disabled(request != nil)
                }
                #endif
                Button(t("Export", "导出"), action: export)
                    .disabled(request != nil || (mode != .original && (target.isEmpty || (missing > 0 && !allowMissing))))
            }
            #if canImport(Translation)
            if #available(macOS 15, *), mode != .original {
                translationControls
            }
            #endif
            if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
        }
        .padding()
        .onDisappear { request = nil }
        .onChange(of: mode) { _, _ in allowMissing = false }
        .onChange(of: target) { _, _ in allowMissing = false; problem = "" }
    }

    private var affected: [Int] {
        guard let selected else { return [] }
        if all, let old = snapshot.segments[selected].speaker {
            return snapshot.segments.indices.filter { snapshot.segments[$0].speaker == old }
        }
        return [selected]
    }

    private var editor: some View {
        HStack {
            TextField(t("Speaker", "发言人"), text: $name)
            Menu(t("Merge into", "合并到")) {
                ForEach(Set(snapshot.segments.compactMap(\.speaker)).sorted(), id: \.self) { label in
                    Button(label) { name = label; all = true }
                }
            }.fixedSize()
            Toggle(t("All matching", "全部同名"), isOn: $all)
                .disabled(selected.flatMap { snapshot.segments[$0].speaker } == nil)
            Button(t("Save", "保存") + " (\(affected.count))") {
                var next = snapshot
                let old = snapshot.segments.map(\.speaker)
                let label = CaptionSupport.normalizedText(name)
                for index in affected { next.segments[index].speaker = label.isEmpty ? nil : label }
                if persist(next) { previous = old }
            }.disabled(selected == nil)
            Button(t("Undo", "撤销")) {
                guard let previous else { return }
                var next = snapshot
                for i in next.segments.indices { next.segments[i].speaker = previous[i] }
                if persist(next) { self.previous = nil }
            }.disabled(previous == nil)
        }
    }

    private func persist(_ next: CaptionSession) -> Bool {
        do {
            try service.saveReviewedSession(next, replacing: savedVersion ?? snapshot)
            savedVersion = next
            snapshot = next
            problem = ""
            return true
        } catch {
            problem = t("Save failed. Reopen the session or check the folder.", "保存失败，请重新打开会话或检查文件夹。")
            return false
        }
    }

    private func export() {
        guard !CaptionPrivacy.shared.hidden,
              let copy = CaptionSupport.reviewExport(snapshot, mode: mode, target: target,
                                                      speakers: speakers, missingMark: allowMissing
                                                        ? t("Untranslated", "缺译") : nil) else { return }
        CaptionExportPrompt.resolve(service.exportRequest(copy, as: format), language: L10n.shared.language) {
            service.reveal($0)
        }
    }

    #if canImport(Translation)
    @available(macOS 15, *)
    private var translationControls: some View {
        VStack(alignment: .leading) {
            HStack {
                Picker(t("Translate into", "翻译为"), selection: $target) {
                    if target.isEmpty { Text("—").tag("") }
                    ForEach(targets, id: \.self) { id in
                        Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                    }
                }.disabled(request != nil)
                Text("\(snapshot.segments.count - missing) / \(snapshot.segments.count)")
                if let token = request {
                    Button(t("Cancel", "取消")) { request = nil }
                    CaptionBackfill(snapshot: snapshot, target: target,
                                    isActive: { request == token && !CaptionPrivacy.shared.hidden },
                                    update: { index, text in
                        var translations = snapshot.segments[index].translations ?? [:]
                        translations[target] = text
                        snapshot.segments[index].translations = translations
                    }, finish: {
                        request = nil
                        if !isLive, let original = savedVersion, snapshot != original {
                            _ = persist(snapshot)
                        }
                        if missing > 0 {
                            problem += t(" Prepare languages in Settings and retry.", " 请在设置中准备语言后重试。")
                        }
                    }).id(token)
                } else {
                    Button(t("Translate missing / retry", "补译缺失片段 / 重试")) {
                        problem = ""
                        allowMissing = false
                        if savedVersion == nil { savedVersion = snapshot }
                        request = UUID()
                    }.disabled(target.isEmpty || missing == 0)
                }
            }
            if missing > 0 {
                Toggle(t("Keep untranslated lines with a missing label", "保留原文并标注缺译"), isOn: $allowMissing)
            }
        }
        .task {
            let supported = await LanguageAvailability().supportedLanguages
            targets = Set(supported.map(\.minimalIdentifier)).sorted()
            if target.isEmpty {
                let saved = UserDefaults.standard.string(forKey: DefaultsKey.captionsTranslationTarget) ?? ""
                target = targets.contains(saved) ? saved : targets.first ?? ""
            }
        }
    }
    #endif
}

#if canImport(Translation)
@available(macOS 15, *)
private struct CaptionBackfill: View {
    @State var snapshot: CaptionSession
    let target: String
    let isActive: () -> Bool
    let update: (Int, String) -> Void
    let finish: () -> Void
    @State private var groups = [String: [Int]]()
    @State private var source: String?

    var body: some View {
        ProgressView().controlSize(.small)
            .task {
                let recognizer = NLLanguageRecognizer()
                for (i, segment) in snapshot.segments.enumerated()
                    where !segment.isEmpty && (segment.translations?[target] ?? "").isEmpty {
                    guard isActive(), !Task.isCancelled else { return }
                    var locale = snapshot.localeIdentifier
                    if locale == "mul" {
                        recognizer.reset()
                        recognizer.languageConstraints = [.english, .simplifiedChinese, .traditionalChinese]
                        recognizer.processString(segment.text)
                        guard let language = recognizer.dominantLanguage else { continue }
                        locale = language.rawValue
                    }
                    guard let id = CaptionTranslationPair.languageIdentifier(locale) else { continue }
                    if id == target { update(i, segment.text) }
                    else { groups[id, default: []].append(i) }
                }
                await advance()
            }
            .background {
                if let source {
                    Color.clear
                        .translationTask(source: Locale.Language(identifier: source),
                                         target: Locale.Language(identifier: target)) { @MainActor session in
                            for i in groups[source] ?? [] {
                                guard isActive(), !Task.isCancelled else { return }
                                let text = snapshot.segments[i].text
                                if let response = try? await session.translate(text),
                                   isActive(), !Task.isCancelled {
                                    let result = CaptionSupport.normalizedText(response.targetText)
                                    if !result.isEmpty { update(i, result) }
                                }
                            }
                            groups[source] = nil
                            await advance()
                        }.id(source)
                }
            }
    }

    @MainActor private func advance() async {
        while let id = groups.keys.first {
            let pair = CaptionTranslationPair(source: id, targetPreference: target, systemLanguage: nil)
            let ready = await pair?.models()
            guard isActive(), !Task.isCancelled else { return }
            if ready == .ready { source = id; return }
            groups[id] = nil
        }
        if isActive(), !Task.isCancelled { finish() }
    }
}
#endif
