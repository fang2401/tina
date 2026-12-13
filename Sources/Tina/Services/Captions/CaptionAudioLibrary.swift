// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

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
    // An unreadable directory prevents enumeration. Individual damaged entries
    // remain on disk for recovery without blocking unrelated session deletes.
    private(set) var directoryError: String?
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
        directoryError = nil
        do {
            let urls = try FileManager.default.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil)
            var loaded: [Clip] = []
            var audio = Set(urls.filter { $0.pathExtension == "caf" }.map(\.lastPathComponent))
            for url in urls where url.pathExtension == "json" {
                do {
                    guard try Self.isRegularFile(url) else { throw CocoaError(.fileReadCorruptFile) }
                    let clip = try JSONDecoder().decode(Clip.self, from: Data(contentsOf: url))
                    guard clip.metadata.lastPathComponent == url.lastPathComponent,
                          clip.offset.isFinite, clip.offset >= 0, clip.offset < Double(Int.max),
                          audio.remove(clip.url.lastPathComponent) != nil,
                          try Self.isRegularFile(clip.url)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    if clip.id != openID { loaded.append(clip) }
                } catch { loadError = error.localizedDescription }
            }
            if !audio.isEmpty { loadError = captionControls.noMetadata }
            clips = loaded.sorted { $0.date > $1.date }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            clips = []
        } catch {
            clips = []
            directoryError = error.localizedDescription
            loadError = directoryError
        }
    }

    private static func isRegularFile(_ url: URL) throws -> Bool {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        return values.isRegularFile == true && values.isSymbolicLink != true
    }

    func revealFolder() { NSWorkspace.shared.open(Self.directory) }

    func delete(sessionID: UUID) throws {
        refresh()
        guard directoryError == nil else { throw CocoaError(.fileReadUnknown) }
        for clip in clips where clip.sessionID == sessionID { try delete(clip) }
    }

    func delete(_ clip: Clip) throws {
        guard openID != clip.id else { throw CocoaError(.fileWriteNoPermission) }
        defer { refresh() }
        guard try Self.isRegularFile(clip.metadata), try Self.isRegularFile(clip.url) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let current = try JSONDecoder().decode(Clip.self, from: Data(contentsOf: clip.metadata))
        guard current.id == clip.id, current.sessionID == clip.sessionID else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for url in [clip.url, clip.metadata] {
            guard unlink(url.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
    }
}

struct CaptionAudioLibraryView: View {
    @ObservedObject private var library = CaptionAudioLibrary.shared
    @State private var failure: String?
    @State private var deleting: CaptionAudioLibrary.Clip?
    var body: some View {
        DisclosureGroup(captionControls.recordings) {
            if let message = library.loadError {
                Text(message).foregroundStyle(.red)
                Button(captionControls.openRecordings) { library.revealFolder() }
                Button(captionControls.retry) { library.refresh() }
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
                    Button(captionControls.reveal) {
                        NSWorkspace.shared.activateFileViewerSelecting([clip.url])
                    }
                    Button(captionControls.export) {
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
        .alert(captionControls.deleteRecording,
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { clip in
            Button(captionControls.delete, role: .destructive) {
                do { try library.delete(clip) } catch { failure = error.localizedDescription }
            }
            Button(captionControls.cancel, role: .cancel) {}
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
            Label(service.waitingForSystemSound ? captionControls.waiting : service.audioSourceLabel,
                  systemImage: "waveform").lineLimit(1)
        }
        .disabled(service.isTransitioning && !service.waitingForSystemSound)
        .popover(isPresented: $showing) {
            VStack(alignment: .leading) {
                if service.waitingForSystemSound {
                    Text(captionControls.sourcePrompt)
                    Button(captionControls.audioSettings) {
                        Permissions.shared.openAudioCaptureSettings()
                    }
                    Button(captionControls.cancelSwitch) { service.cancelSourceCheck() }
                    Button(captionControls.pauseListening) { service.togglePause() }
                } else {
                    sourceControls
                }
            }.padding().frame(width: 280)
        }
    }

    private var sourceControls: some View {
        VStack(alignment: .leading) {
                Toggle(captionControls.computerAudio, isOn: flag(\.computer))
                    .disabled(!source.microphone)
                if source.computer {
                    ProgressView(value: min(1, service.systemLevel))
                    Button(captionControls.allApps) {
                        var next = source
                        next.app = nil
                        service.selectAudio(next)
                    }
                    TextField(captionControls.searchApps, text: $query)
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
                                                .accessibilityLabel(captionControls.playing)
                                        }
                                        if source.app == app { Image(systemName: "checkmark") }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height: 125)
                }
                Toggle(captionControls.microphone, isOn: flag(\.microphone))
                    .disabled(!source.computer)
                if source.microphone {
                    ProgressView(value: min(1, service.microphoneLevel))
                    Menu(source.device?.localizedName ?? captionControls.systemDefault) {
                        Button(captionControls.systemDefault) {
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
