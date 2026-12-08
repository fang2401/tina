// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import SwiftUI

/// Reads the frontmost app's focused text caret bounds via Accessibility.
/// Runs off the main thread with a tight per-element timeout and never queries
/// `kAXRoleAttribute`, so Chromium renderers are not pushed into full
/// accessibility mode.
enum AutoInputSourceCaretLocator {
    private static let queue = DispatchQueue(label: "com.tina.auto-input-source.caret",
                                             qos: .userInteractive)
    private static let timeout: Float = 0.15

    static func locate(processID: pid_t,
                       primaryScreenHeight: CGFloat,
                       completion: @escaping (CGRect?) -> Void) {
        guard AXIsProcessTrusted(), processID > 0 else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        queue.async {
            let rect = readCaretRect(processID: processID,
                                     primaryScreenHeight: primaryScreenHeight)
            DispatchQueue.main.async { completion(rect) }
        }
    }

    private static func readCaretRect(processID: pid_t,
                                      primaryScreenHeight: CGFloat) -> CGRect? {
        let app = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(app, timeout)
        guard let focused = copyElement(app, kAXFocusedUIElementAttribute),
              !CFEqual(focused, app) else { return nil }
        AXUIElementSetMessagingTimeout(focused, timeout)

        if let axRect = boundsFromSelectedTextRange(focused)
            ?? boundsFromTextMarkerRange(focused),
           isUsable(axRect) {
            return AutoInputSourceSupport.appKitRect(
                fromAXRect: axRect, primaryScreenHeight: primaryScreenHeight)
        }
        return nil
    }

    private static func boundsFromSelectedTextRange(_ element: AXUIElement) -> CGRect? {
        var rawRange: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString,
                                            &rawRange) == .success,
              let rangeValue = rawRange,
              CFGetTypeID(rangeValue) == AXValueGetTypeID()
        else { return nil }

        var rawBounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeValue,
            &rawBounds
        ) == .success,
              let boundsValue = rawBounds,
              CFGetTypeID(boundsValue) == AXValueGetTypeID()
        else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }

    private static func boundsFromTextMarkerRange(_ element: AXUIElement) -> CGRect? {
        var rawRange: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString,
                                            &rawRange) == .success,
              let rangeValue = rawRange
        else { return nil }

        var rawBounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            "AXBoundsForTextMarkerRange" as CFString,
            rangeValue,
            &rawBounds
        ) == .success,
              let boundsValue = rawBounds,
              CFGetTypeID(boundsValue) == AXValueGetTypeID()
        else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }

    private static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    private static func isUsable(_ rect: CGRect) -> Bool {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.size.width.isFinite, rect.size.height.isFinite,
              rect.size.height > 1, rect.size.height < 240,
              rect.size.width >= 0, rect.size.width < 2000
        else { return false }
        return !(rect.origin.x == 0 && rect.origin.y == 0 && rect.size.width == 0)
    }
}

/// Non-activating floating indicator shown briefly when the active keyboard
/// input source changes or an app comes to the front.
enum AutoInputSourceIndicatorHUD {
    private static var panel: NSPanel?
    private static var dismissWork: DispatchWorkItem?
    private static var generation = 0
    private static var iconCache: [URL: NSImage] = [:]

    static func show(reading: InputSourceSelection.Reading,
                     iconURL: URL?,
                     settings: AutoInputSourceIndicatorSettings,
                     caretRect: CGRect?) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async {
                show(reading: reading, iconURL: iconURL, settings: settings, caretRect: caretRect)
            }
            return
        }

        let icon = iconURL.flatMap(cachedIcon(for:))
        let content = IndicatorContentView(reading: reading, icon: icon, settings: settings)
        let host = NSHostingController(rootView: content)
        host.view.layoutSubtreeIfNeeded()
        let size = host.view.fittingSize
        guard size.width > 0, size.height > 0 else { return }

        let mouse = NSEvent.mouseLocation
        let screen = targetScreen(caretRect: caretRect, mouseLocation: mouse, settings: settings)
        let visibleFrame = screen?.visibleFrame ?? NSScreen.pointerVisibleFrame

        guard let frame = AutoInputSourceSupport.indicatorFrame(
            panelSize: size,
            settings: settings,
            caretRect: caretRect,
            mouseLocation: mouse,
            visibleFrame: visibleFrame
        ) else { return }

        let panel = ensurePanel()
        panel.contentViewController = host
        panel.setFrame(frame, display: true)

        generation += 1
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }

        dismissWork?.cancel()
        let work = DispatchWorkItem { fadeOut() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.duration.seconds, execute: work)
    }

    static func dismissImmediately() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { dismissImmediately() }
            return
        }
        dismissWork?.cancel()
        dismissWork = nil
        generation += 1
        panel?.orderOut(nil)
        panel?.contentViewController = nil
    }

    private static func fadeOut() {
        guard let panel else { return }
        let dismissed = generation
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            guard generation == dismissed else { return }
            panel.orderOut(nil)
            panel.contentViewController = nil
            dismissWork = nil
        })
    }

    private static func targetScreen(caretRect: CGRect?,
                                     mouseLocation: CGPoint,
                                     settings: AutoInputSourceIndicatorSettings) -> NSScreen? {
        if (settings.preferCaret || settings.caretOnly), let caretRect {
            let center = CGPoint(x: caretRect.midX, y: caretRect.midY)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return screen
            }
        }
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private static func cachedIcon(for url: URL) -> NSImage? {
        if let cached = iconCache[url] { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        iconCache[url] = image
        return image
    }

    private static func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = OverlayPanel(contentRect: .zero,
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered,
                                 defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        self.panel = panel
        return panel
    }
}

private struct IndicatorContentView: View {
    let reading: InputSourceSelection.Reading
    let icon: NSImage?
    let settings: AutoInputSourceIndicatorSettings

    private var metrics: (icon: CGFloat, font: CGFloat, badgeFont: CGFloat,
                          hPad: CGFloat, vPad: CGFloat, radius: CGFloat, spacing: CGFloat) {
        switch settings.size {
        case .normal: return (16, 13, 10, 12, 7, 9, 7)
        case .medium: return (22, 16, 12.5, 16, 10, 11, 9)
        case .large:  return (30, 22, 16, 22, 14, 14, 11)
        }
    }

    private var displayName: String {
        if !reading.name.isEmpty { return reading.name }
        if !reading.code.isEmpty { return reading.code }
        return reading.id
    }

    private var badgeCode: String {
        if !reading.code.isEmpty { return reading.code }
        return String(displayName.prefix(3)).uppercased()
    }

    var body: some View {
        HStack(spacing: metrics.spacing) {
            if settings.style != .textOnly {
                iconView
            }
            if settings.style != .iconOnly {
                Text(displayName)
                    .font(.system(size: metrics.font, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, settings.style == .iconOnly ? metrics.vPad + 3 : metrics.hPad)
        .padding(.vertical, metrics.vPad)
        .background(.regularMaterial,
                    in: RoundedRectangle(cornerRadius: metrics.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private var iconView: some View {
        if let icon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: metrics.icon, height: metrics.icon)
        } else {
            Text(badgeCode)
                .font(.system(size: metrics.badgeFont, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .padding(.horizontal, max(4, metrics.icon * 0.25))
                .frame(minWidth: metrics.icon + 6, minHeight: metrics.icon)
                .background(Color.primary.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: max(4, metrics.radius * 0.45),
                                                 style: .continuous))
        }
    }
}
