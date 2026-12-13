// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

func captionAudioText(_ zh: String, _ en: String) -> String {
    L10n.shared.language.rawValue.hasPrefix("zh") ? zh : en
}

final class CaptionAudioLibrary: ObservableObject {
    static let shared = CaptionAudioLibrary()
    struct Clip: Identifiable, Codable {
        let id: UUID
        let sessionID: UUID
        let date: Date
        let offset: TimeInterval
        let source: String
        var url: URL { CaptionAudioLibrary.directory.appendingPathComponent(id.uuidString + ".caf") }
        var metadata: URL { url.deletingPathExtension().appendingPathExtension("json") }
    }

    private static let directory = CaptionSessionStore.defaultDirectory.appendingPathComponent("Audio", isDirectory: true)
    @Published private(set) var clips: [Clip] = []
    @Published private(set) var loadError: String?
    private var openID: UUID?

    func create(session: CaptionSession, offset: TimeInterval, source: String) throws -> AVAudioFile {
        let clip = Clip(id: UUID(), sessionID: session.id, date: Date(), offset: offset, source: source)
        try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(clip).write(to: clip.metadata, options: .withoutOverwriting)
        let file: AVAudioFile
        do { file = try AVAudioFile(forWriting: clip.url, settings: CaptionAudioInput.format.settings) }
        catch {
            try? FileManager.default.removeItem(at: clip.metadata)
            throw error
        }
        openID = clip.id
        return file
    }

    func finished() {
        openID = nil
        refresh()
    }

    func refresh() {
        loadError = nil
        do {
            let urls = try FileManager.default.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil)
            var loaded: [Clip] = []
            var audio = Set(urls.filter { $0.pathExtension == "caf" }.map(\.lastPathComponent))
            for url in urls where url.pathExtension == "json" {
                do {
                    let clip = try JSONDecoder().decode(Clip.self, from: Data(contentsOf: url))
                    guard clip.metadata.lastPathComponent == url.lastPathComponent,
                          clip.offset.isFinite, clip.offset >= 0, clip.offset < Double(Int.max),
                          audio.remove(clip.url.lastPathComponent) != nil,
                          try clip.url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
                    else { throw CocoaError(.fileReadCorruptFile) }
                    if clip.id != openID { loaded.append(clip) }
                } catch { loadError = error.localizedDescription }
            }
            if !audio.isEmpty { loadError = captionAudioText("有录音缺少会话信息。", "Some recordings have no metadata.") }
            clips = loaded.sorted { $0.date > $1.date }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            clips = []
        } catch { loadError = error.localizedDescription }
    }

    func revealFolder() { NSWorkspace.shared.open(Self.directory) }

    func delete(sessionID: UUID) throws {
        refresh()
        guard loadError == nil else { throw CocoaError(.fileReadCorruptFile) }
        for clip in clips where clip.sessionID == sessionID { try delete(clip) }
    }

    func delete(_ clip: Clip) throws {
        guard openID != clip.id else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.removeItem(at: clip.url)
        try FileManager.default.removeItem(at: clip.metadata)
        refresh()
    }
}

struct CaptionAudioLibraryView: View {
    @ObservedObject private var library = CaptionAudioLibrary.shared
    @State private var failure: String?
    @State private var deleting: CaptionAudioLibrary.Clip?
    var body: some View {
        DisclosureGroup(captionAudioText("字幕录音", "Caption recordings")) {
            if let message = library.loadError {
                Text(message).foregroundStyle(.red)
                Button(captionAudioText("打开录音文件夹", "Open recordings folder")) { library.revealFolder() }
                Button(captionAudioText("重试", "Retry")) { library.refresh() }
            }
            ForEach(library.clips) { clip in
                HStack {
                    let file = try? AVAudioFile(forReading: clip.url)
                    let duration = file.map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
                    VStack(alignment: .leading) {
                        Text(clip.date.formatted())
                        Text("\(clip.source) · +\(Int(clip.offset))s · \(Int(duration))s").font(.caption)
                    }
                    Spacer()
                    Button(captionAudioText("定位", "Reveal")) {
                        NSWorkspace.shared.activateFileViewerSelecting([clip.url])
                    }
                    Button(captionAudioText("导出", "Export")) {
                        let save = NSSavePanel()
                        save.nameFieldStringValue = clip.url.lastPathComponent
                        if save.runModal() == .OK, let url = save.url {
                            do { try FileManager.default.copyItem(at: clip.url, to: url) }
                            catch { failure = error.localizedDescription }
                        }
                    }
                    Button(role: .destructive) { deleting = clip } label: { Image(systemName: "trash") }
                }
            }
            if let failure { Text(failure).foregroundStyle(.red) }
        }
        .onAppear { library.refresh() }
        .alert(captionAudioText("删除此录音？", "Delete recording?"),
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { clip in
            Button(captionAudioText("删除", "Delete"), role: .destructive) {
                do { try library.delete(clip) } catch { failure = error.localizedDescription }
            }
            Button(captionAudioText("取消", "Cancel"), role: .cancel) {}
        }
    }
}

struct CaptionAudioSourceMenu: View {
    @ObservedObject var service: CaptionService
    @State private var query = ""
    @State private var showing = false
    @State private var playing: Set<pid_t> = []
    private var source: CaptionAudioSource { service.source }

    var body: some View {
        Button { showing.toggle() } label: {
            Label(service.waitingForSystemSound ? captionAudioText("等待声音…", "Waiting for sound…") : service.audioSourceLabel,
                  systemImage: "waveform").lineLimit(1)
        }
        .disabled(service.isTransitioning && !service.waitingForSystemSound)
        .popover(isPresented: $showing) {
            VStack(alignment: .leading) {
                if service.waitingForSystemSound {
                    Text(captionAudioText("请在新音源播放声音。等待期间继续使用原音源，15 秒后自动取消。",
                                          "Play sound from the new source. The current source stays active. Cancels in 15 seconds."))
                    Button(captionAudioText("系统音频设置", "System Audio Settings")) {
                        Permissions.shared.openAudioCaptureSettings()
                    }
                    Button(captionAudioText("取消切换", "Cancel switch")) { service.cancelSourceCheck() }
                    Button(captionAudioText("暂停收听", "Pause listening")) { service.togglePause() }
                } else {
                    sourceControls
                }
            }.padding().frame(width: 280)
        }
    }

    private var sourceControls: some View {
        VStack(alignment: .leading) {
                Toggle(captionAudioText("电脑声音", "Computer audio"), isOn: flag(\.computer))
                    .disabled(!source.microphone)
                if source.computer {
                    ProgressView(value: min(1, service.systemLevel))
                    Button(captionAudioText("全部应用", "All applications")) {
                        var next = source
                        next.app = nil
                        service.selectAudio(next)
                    }
                    TextField(captionAudioText("搜索应用", "Search applications"), text: $query)
                    ScrollView {
                        VStack(alignment: .leading) {
                            ForEach(NSWorkspace.shared.runningApplications.filter {
                                $0.activationPolicy == .regular && $0 != NSRunningApplication.current &&
                                (query.isEmpty || $0.localizedName?.localizedCaseInsensitiveContains(query) == true)
                            }, id: \.processIdentifier) { app in
                                Button {
                                    var next = source
                                    next.app = app
                                    service.selectAudio(next)
                                } label: {
                                    HStack {
                                        if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                                        Text(app.localizedName ?? String(app.processIdentifier))
                                        if playing.contains(app.processIdentifier) {
                                            Image(systemName: "speaker.wave.2.fill")
                                                .accessibilityLabel(captionAudioText("正在播放", "Playing"))
                                        }
                                        if source.app == app { Image(systemName: "checkmark") }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height: 125)
                }
                Toggle(captionAudioText("麦克风", "Microphone"), isOn: flag(\.microphone))
                    .disabled(!source.computer)
                if source.microphone {
                    ProgressView(value: min(1, service.microphoneLevel))
                    Menu(source.device?.localizedName ?? captionAudioText("跟随系统默认", "System default")) {
                        Button(captionAudioText("跟随系统默认", "System default")) {
                            var next = source
                            next.device = nil
                            service.selectAudio(next)
                        }
                        ForEach(AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external],
                            mediaType: .audio, position: .unspecified).devices, id: \.uniqueID) { device in
                            Button(device.localizedName) {
                                var next = source
                                next.device = device
                                service.selectAudio(next)
                            }
                        }
                    }
                }
            }
            .task {
                guard #available(macOS 14.4, *) else { return }
                while !Task.isCancelled {
                    playing = await Task.detached { RecorderSystemAudioTap.playingApplicationPIDs() }.value
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
    }

    private func flag(_ key: WritableKeyPath<CaptionAudioSource, Bool>) -> Binding<Bool> {
        Binding(get: { source[keyPath: key] }, set: { value in
            var next = source
            next[keyPath: key] = value
            if !next.computer { next.app = nil }
            if !next.microphone { next.device = nil }
            service.selectAudio(next)
        })
    }
}
