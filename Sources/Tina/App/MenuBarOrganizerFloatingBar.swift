// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Presents a snapshot of the hidden section. The organizer owns the native
/// section state and resolves the live item before sending any action.
@MainActor
final class MenuBarOrganizerFloatingBar {
    struct Item: Identifiable {
        let id: CGWindowID
        let image: NSImage
        let label: String

        var width: CGFloat { min(144, max(30, image.size.width)) }
    }

    private var panel: NSPanel?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var onDismiss: (() -> Void)?

    @discardableResult
    func show(items: [Item], screen: NSScreen, anchor: CGRect, avoiding: CGRect?,
              title: String, nativeExpand: String, onSelect: @escaping (CGWindowID) -> Void,
              onNativeExpand: @escaping () -> Void, onDismiss: @escaping () -> Void) -> Bool {
        close()
        let rowWidth = items.reduce(CGFloat(0)) { $0 + $1.width + 5 }
        let size = CGSize(width: max(96, rowWidth + 54), height: 46)
        guard !items.isEmpty,
              let frame = Self.placement(size: size, within: screen.visibleFrame,
                                         anchor: anchor, avoiding: avoiding) else { return false }

        let window = FloatingPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .statusBar
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.sharingType = .none
        window.title = title
        window.contentView = NSHostingView(rootView: Row(items: items, title: title, nativeExpand: nativeExpand,
            select: { [weak self] id in
                self?.close()
                onSelect(id)
            }, expand: { [weak self] in
                self?.close()
                onNativeExpand()
            }))
        window.setFrame(frame, display: false)
        panel = window
        self.onDismiss = onDismiss
        window.orderFrontRegardless()
        window.makeKey()
        installMonitors(anchor: anchor)
        return true
    }

    func close() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        onDismiss = nil
        let window = panel
        panel = nil
        window?.orderOut(nil)
        window?.contentView = nil
    }

    private func dismiss() {
        let callback = onDismiss
        close()
        callback?()
    }

    private func installMonitors(anchor: CGRect) {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            if event.type == .keyDown {
                if panel.isKeyWindow, event.keyCode == 53 {
                    self.dismiss()
                    return nil
                }
            } else if event.window !== panel {
                self.dismissIfOutside(NSEvent.mouseLocation, anchor: anchor)
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.dismissIfOutside(NSEvent.mouseLocation, anchor: anchor)
        }
    }

    private func dismissIfOutside(_ point: CGPoint, anchor: CGRect) {
        guard let panel, !panel.frame.contains(point), !anchor.contains(point) else { return }
        dismiss()
    }

    /// Keep the row below the anchor and inside the display's available area.
    /// If the island overlaps it, try the adjacent space before moving down.
    nonisolated static func placement(size: CGSize, within visibleFrame: CGRect,
                                      anchor: CGRect, avoiding island: CGRect?) -> CGRect? {
        let gap: CGFloat = 6
        let available = visibleFrame.insetBy(dx: gap, dy: gap)
        guard available.width >= 96, available.height >= size.height else { return nil }
        let width = min(size.width, available.width)
        let normalX = min(max(anchor.maxX - width, available.minX), available.maxX - width)
        let top = min(anchor.minY - gap, available.maxY)
        var frame = CGRect(x: normalX, y: top - size.height, width: width, height: size.height)
        guard available.contains(frame) else { return nil }
        guard let island, !island.isEmpty else { return frame }
        let blocked = island.insetBy(dx: -gap, dy: -gap)
        guard frame.intersects(blocked) else { return frame }
        let xCandidates = [blocked.minX - width, blocked.maxX].sorted {
            abs($0 - normalX) < abs($1 - normalX)
        }
        for x in xCandidates {
            frame.origin.x = x
            if available.contains(frame), !frame.intersects(island) { return frame }
        }
        frame.origin = CGPoint(x: normalX, y: blocked.minY - size.height)
        return available.contains(frame) && !frame.intersects(island) ? frame : nil
    }

    private final class FloatingPanel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    private struct Row: View {
        let items: [Item]
        let title: String
        let nativeExpand: String
        let select: (CGWindowID) -> Void
        let expand: () -> Void

        var body: some View {
            HStack(spacing: 6) {
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(items) { item in
                            Button { select(item.id) } label: {
                                Image(nsImage: item.image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: item.width, maxHeight: 24)
                                    .frame(width: item.width, height: 28)
                            }
                            .help(item.label)
                            .accessibilityLabel(item.label)
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.automatic)
                Button(action: expand) {
                    Image(systemName: "menubar.rectangle")
                        .frame(width: 24, height: 28)
                }
                .help(nativeExpand)
                .accessibilityLabel(nativeExpand)
            }
            .buttonStyle(.borderless)
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.primary.opacity(0.2))
                    .allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        }
    }
}
