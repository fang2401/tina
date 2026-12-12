// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import NaturalLanguage
import SwiftUI

final class CaptionOverlayController {
    private var shield: AnyCancellable?
    private var resizeObserver: NSObjectProtocol?
    private var panel: CaptionBarPanel?
    private var moveObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var interactionTimer: Timer?
    private var hideWork: DispatchWorkItem?
    private var isPositioning = false
    private var lastFontSize = 0.0
    private var lastMaxLines = 0

    // MARK: - Lifecycle

    func show(service: CaptionService) {
        let panel = self.panel ?? makePanel(service: service)
        self.panel = panel
        let defaults = UserDefaults.standard
        lastFontSize = CaptionSupport.sanitizedFontSize(
            defaults.double(forKey: DefaultsKey.captionsFontSize))
        lastMaxLines = Self.displayLineCount(defaults)
        installObservers()
        place(panel, on: pointerScreen(), restoringSavedPosition: true)
        hideWork?.cancel()
        hideWork = nil
        // Click-through is the default; the grab strip is the one region the
        // pointer poll below hands to the window.
        panel.ignoresMouseEvents = true
        if panel.alphaValue < 1 {
            panel.alphaValue = 0
            panel.animator().alphaValue = 1
        }
        panel.presentation.clear()
        panel.presentation.quiet = false
        shield = CaptionPrivacy.shared.$hidden.sink { [weak panel] hidden in
            guard let panel else { return }
            if hidden {
                panel.presentation.clear()
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
        startInteractionPolling()
    }

    func setActive(_ active: Bool) {
        panel?.presentation.quiet = !active
    }

    func hide() {
        shield = nil
        panel?.presentation.clear()
        guard let panel else { return }
        stopInteractionPolling()
        panel.ignoresMouseEvents = true
        hideWork?.cancel()
        panel.animator().alphaValue = 0
        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel, panel.alphaValue == 0 else { return }
            panel.orderOut(nil)
            self.hideWork = nil
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    func resetPosition() {
        UserDefaults.standard.removeObject(forKey: "captionsOverlayWidth")
        UserDefaults.standard.removeObject(forKey: "captionsOverlayHeight")
        UserDefaults.standard.set(0.5, forKey: DefaultsKey.captionsOverlayX)
        UserDefaults.standard.set(0.08, forKey: DefaultsKey.captionsOverlayY)
        if let panel {
            place(panel, on: panel.screen ?? pointerScreen(), restoringSavedPosition: true)
        }
    }

    // MARK: - Panel

    private func makePanel(service: CaptionService) -> CaptionBarPanel {
        let size = panelSize(on: pointerScreen())
        let panel = CaptionBarPanel(contentRect: NSRect(origin: .zero, size: size),
                                    styleMask: [.borderless, .resizable, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
        panel.minSize = NSSize(width: 390, height: 138)
        panel.presentation.panel = panel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: CaptionBarView(service: service, presentation: panel.presentation))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        return panel
    }

    private func panelSize(on screen: NSScreen) -> NSSize {
        let defaults = UserDefaults.standard
        let visible = screen.visibleFrame
        let customWidth = defaults.double(forKey: "captionsOverlayWidth")
        let customHeight = defaults.double(forKey: "captionsOverlayHeight")
        let width = min(visible.width - 16, max(390, customWidth > 0 ? customWidth : 760))
        let fontSize = CaptionSupport.sanitizedFontSize(
            defaults.double(forKey: DefaultsKey.captionsFontSize))
        let lines = Self.displayLineCount(defaults)
        let textHeight = CGFloat(lines) * CGFloat(fontSize) * 1.32
        let height = 26 + textHeight + 22 + 20
        return NSSize(width: width, height: min(visible.height - 16, max(138, customHeight > 0 ? customHeight : ceil(height + 22))))
    }

    private static func displayLineCount(_ defaults: UserDefaults) -> Int {
        let lines = CaptionSupport.sanitizedMaxLines(
            defaults.integer(forKey: DefaultsKey.captionsMaxLines))
        #if canImport(Translation)
        if #available(macOS 15.0, *) {
            let mode = CaptionTranslationMode(
                preference: defaults.string(forKey: DefaultsKey.captionsTranslationMode) ?? "")
            return mode.panelLineCount(lines)
        }
        #endif
        return lines
    }

    private func place(_ panel: NSPanel, on screen: NSScreen, restoringSavedPosition: Bool) {
        let defaults = UserDefaults.standard
        let visible = screen.visibleFrame
        let size = panelSize(on: screen)
        isPositioning = true
        defer { isPositioning = false }
        var frame = panel.frame
        frame.size = size
        if restoringSavedPosition {
            let savedX = min(1, max(0, defaults.double(forKey: DefaultsKey.captionsOverlayX)))
            let savedY = min(1, max(0, defaults.double(forKey: DefaultsKey.captionsOverlayY)))
            frame.origin.x = visible.minX + CGFloat(savedX) * visible.width - size.width / 2
            frame.origin.y = visible.minY + CGFloat(savedY) * visible.height
        }
        frame.origin.x = min(max(frame.origin.x, visible.minX + 8),
                             max(visible.minX + 8, visible.maxX - size.width - 8))
        frame.origin.y = min(max(frame.origin.y, visible.minY + 8),
                             max(visible.minY + 8, visible.maxY - size.height - 8))
        panel.setFrame(frame, display: false)
    }

    private func pointerScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    // MARK: - Interaction

    private func startInteractionPolling() {
        interactionTimer?.invalidate()
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.updateInteraction()
        }
        RunLoop.main.add(timer, forMode: .common)
        interactionTimer = timer
        updateInteraction()
    }

    private func stopInteractionPolling() {
        interactionTimer?.invalidate()
        interactionTimer = nil
    }

    private func updateInteraction() {
        guard let panel, panel.isVisible else {
            panel?.ignoresMouseEvents = true
            return
        }
        guard panel.alphaValue > 0.05 else {
            panel.ignoresMouseEvents = true
            return
        }
        let mouse = NSEvent.mouseLocation
        guard NSEvent.pressedMouseButtons == 0 else { return }
        let inside = panel.frame.contains(mouse)
        let controls = inside && (mouse.y >= panel.frame.maxY - 50 ||
            !panel.frame.insetBy(dx: 10, dy: 10).contains(mouse))
        if panel.presentation.hovered != inside { panel.presentation.hovered = inside }
        panel.ignoresMouseEvents = !controls && panel.presentation.snapshot == nil
    }

    // MARK: - Observers

    private func installObservers() {
        if resizeObserver == nil {
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didEndLiveResizeNotification, object: panel, queue: .main
            ) { [weak self, weak panel] _ in
                guard let self, let panel, !self.isPositioning else { return }
                UserDefaults.standard.set(panel.frame.width, forKey: "captionsOverlayWidth")
                UserDefaults.standard.set(panel.frame.height, forKey: "captionsOverlayHeight")
                self.place(panel, on: panel.screen ?? self.pointerScreen(), restoringSavedPosition: false)
            }
        }
        if moveObserver == nil {
            moveObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification, object: panel, queue: .main
            ) { [weak self, weak panel] _ in
                guard let self, let panel, !self.isPositioning,
                      let visible = (panel.screen ?? NSScreen.main)?.visibleFrame,
                      visible.width > 0, visible.height > 0 else { return }
                let centerX = (panel.frame.midX - visible.minX) / visible.width
                let bottomY = (panel.frame.minY - visible.minY) / visible.height
                UserDefaults.standard.set(min(1, max(0, centerX)),
                                          forKey: DefaultsKey.captionsOverlayX)
                UserDefaults.standard.set(min(1, max(0, bottomY)),
                                          forKey: DefaultsKey.captionsOverlayY)
            }
        }
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self, weak panel] _ in
                guard let self, let panel, panel.isVisible else { return }
                let screen = panel.screen ?? self.pointerScreen()
                self.place(panel, on: screen, restoringSavedPosition: false)
            }
        }
        if defaultsObserver == nil {
            defaultsObserver = NotificationCenter.default.addObserver(
                forName: UserDefaults.didChangeNotification, object: nil, queue: .main
            ) { [weak self, weak panel] _ in
                guard let self, let panel, panel.isVisible else { return }
                let defaults = UserDefaults.standard
                let size = CaptionSupport.sanitizedFontSize(
                    defaults.double(forKey: DefaultsKey.captionsFontSize))
                let lines = Self.displayLineCount(defaults)
                guard size != self.lastFontSize || lines != self.lastMaxLines else { return }
                self.lastFontSize = size
                self.lastMaxLines = lines
                self.place(panel, on: panel.screen ?? self.pointerScreen(),
                           restoringSavedPosition: false)
            }
        }
    }
}

// The panel only becomes key while selecting an explicitly frozen snapshot.
final class CaptionBarPanel: NSPanel {
    let presentation = CaptionPresentation()
    override var canBecomeKey: Bool { presentation.snapshot != nil }
    override var canBecomeMain: Bool { false }
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .unknown }
    override func cancelOperation(_ sender: Any?) { presentation.resume() }
}

final class CaptionPresentation: ObservableObject {
    @Published var hovered = false
    @Published var quiet = false
    @Published var snapshot: String?
    @Published var translated = ""
    @Published var translationNotice = ""
    var initialCount = 0
    weak var panel: NSPanel?

    func resume() {
        snapshot = nil
        if panel?.isKeyWindow == true { panel?.resignKey() }
    }

    func clear() {
        resume()
        translated = ""
        translationNotice = ""
        hovered = false
    }
}

struct CaptionBarView: View {
    @ObservedObject var service: CaptionService
    @ObservedObject var presentation: CaptionPresentation
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.captionsFontSize) private var fontSize = 20.0
    @AppStorage(DefaultsKey.captionsMaxLines) private var maxLines = 2
    @AppStorage(DefaultsKey.captionsTranslationMode) private var translationMode = "original"
    @AppStorage(DefaultsKey.captionsTranslationTarget) private var translationTarget = ""
    @AppStorage("captionsAppearance") private var appearance = CaptionAppearance.standard

    private var expanded: Bool {
        presentation.hovered || service.isPaused || presentation.snapshot != nil
    }

    var body: some View {
        VStack(spacing: 4) {
            // Keep menu and popover anchors mounted while the pointer is outside the bar.
            CaptionToolbar(service: service, presentation: presentation)
                .frame(height: 38)
                .padding(.horizontal, 10)
                .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
                .opacity(expanded ? 1 : 0)
                .overlay {
                    if !expanded {
                HStack {
                    Capsule().fill(Color.white.opacity(0.5)).frame(width: 48, height: 4)
                    if service.isRecordingAudio {
                        Label(CaptionSupport.clock(service.recordingDuration), systemImage: "record.circle")
                            .foregroundStyle(.red).padding(3).background(.black, in: Capsule())
                    }
                }.frame(height: 38)
                    }
                }
            if let snapshot = presentation.snapshot {
                ScrollView {
                    Text(verbatim: snapshot).textSelection(.enabled).font(.system(size: fontSize))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(.black.opacity(0.8))
                .onExitCommand { presentation.resume() }
            } else if service.isPaused {
                Label(captionLabel("Paused", "已暂停"), systemImage: "pause.circle")
                    .frame(maxHeight: .infinity)
            } else if service.liveText.isEmpty {
                Label(service.audioSourceLabel, systemImage: "waveform").frame(maxHeight: .infinity)
                    .opacity(presentation.quiet && !expanded ? 0 : 1)
            } else {
                HStack(spacing: 6) {
                    if let speaker = service.liveSpeaker {
                        Text(verbatim: speaker).font(.caption.bold()).lineLimit(1)
                            .padding(4).background(.black.opacity(0.7), in: Capsule())
                    }
                    captionLine
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(appearance.backdrop)
            .opacity(presentation.quiet && !expanded ? 0 : 1))
        .overlay(alignment: .bottomTrailing) {
            if expanded { Image(systemName: "arrow.down.right").font(.caption2).padding(4).allowsHitTesting(false) }
        }
    }

    @ViewBuilder
    private var captionLine: some View {
        #if canImport(Translation)
        if #available(macOS 15.0, *),
           let request = request(mode: translationMode, target: translationTarget) {
            CaptionTranslatedLine(request: request, fontSize: fontSize, maxLines: maxLines,
                                  presentation: presentation, finalSegments: service.liveSegments) {
                let defaults = UserDefaults.standard
                return self.request(
                    mode: defaults.string(forKey: DefaultsKey.captionsTranslationMode) ?? "",
                    target: defaults.string(forKey: DefaultsKey.captionsTranslationTarget) ?? "")
            }
            .id(request)
        } else {
            originalLine
        }
        #else
        originalLine
        #endif
    }

    private var originalLine: some View {
        CaptionDisplayLines(lines: [service.liveText], fontSize: fontSize, maxLines: maxLines)
    }

    private func request(mode: String, target: String) -> CaptionTranslationRequest? {
        guard service.phase == .listening, let session = service.session else { return nil }
        let source = session.localeIdentifier == "mul"
            ? (NLLanguageRecognizer.dominantLanguage(for: service.liveText)?.rawValue ?? "en")
            : session.localeIdentifier
        let pair = CaptionTranslationPair(source: source, targetPreference: target,
                                          systemLanguage: Locale.preferredLanguages.first)
        return CaptionTranslationRequest(sessionID: session.id, revision: service.liveTextRevision,
                                         original: service.liveText, pair: pair,
                                         mode: CaptionTranslationMode(preference: mode))
    }
}
