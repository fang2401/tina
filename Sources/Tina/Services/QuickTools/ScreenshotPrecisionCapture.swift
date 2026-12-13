// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

extension ScreenshotRegionDisplay {
    static var connected: [Self] {
        NSScreen.screens.map { Self(id: $0.displayID, frame: $0.frame, scale: $0.backingScaleFactor) }
    }
}

/// A window selection is bound to its owner before any delay or activation.
struct ScreenshotWorkspaceTarget {
    let id: CGWindowID
    let owner: pid_t

    static func front() -> Self? {
        guard AppFeature.screenshot.isAvailable, CGPreflightScreenCaptureAccess(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid(),
              NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular,
              let window = ScreenshotCaptureEngine.pickableWindows(hideTinaWindows: true, protectedWindowIDs: [])
                .first(where: { ScreenshotPrecisionCapture.owner($0.id) == pid }) else { return nil }
        return .init(id: window.id, owner: pid)
    }

    @MainActor
    func capture(action: ScreenshotDefaultAction? = nil, preset: ScreenshotPreset? = nil) async -> ScreenshotSelectionController.Capture? {
        guard !Task.isCancelled, CGPreflightScreenCaptureAccess(), AppFeature.screenshot.isAvailable,
              ScreenshotPrecisionCapture.owner(id) == owner,
              let target = ScreenshotCaptureEngine.pickableWindows(hideTinaWindows: true, protectedWindowIDs: [])
                .first(where: { $0.id == id }) else { return nil }
        let anchor = CGRect(x: target.bounds.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - target.bounds.maxY,
                            width: target.bounds.width, height: target.bounds.height)
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) else { return nil }
        let result: (image: CGImage, scale: CGFloat)?
        if let preset, preset.includeShadow != nil || preset.includePointer == true {
            let scale = screen.backingScaleFactor
            result = await ScreenshotCaptureEngine.captureIndependentWindow(id, scale: scale,
                includeShadow: preset.includeShadow, includePointer: preset.includePointer ?? false).map { ($0, scale) }
        } else {
            result = await ScreenshotCaptureEngine.captureWindow(id, scale: screen.backingScaleFactor)
        }
        guard let result,
              let origin = ScreenshotRefreshOrigin.verifiedWindow(id, before: owner,
                after: ScreenshotPrecisionCapture.owner(id), scale: result.scale),
              !Task.isCancelled, CGPreflightScreenCaptureAccess(), AppFeature.screenshot.isAvailable else { return nil }
        return .init(image: result.image, scale: result.scale, anchorRect: anchor,
                     outputOverride: action, refreshOrigin: origin)
    }
}

@MainActor
enum ScreenshotPrecisionCapture {
    private static var pending: Task<Void, Never>?

    static func cancel() {
        pending?.cancel()
        pending = nil
        ScreenshotSelectionController.clearPrecisionHistory()
    }

    private static var allowed: Bool {
        AppFeature.screenshot.isAvailable && !ScreenshotSelectionController.isSessionOnScreen
            && Permissions.shared.screenRecording && CGPreflightScreenCaptureAccess()
    }

    private static func failed() {
        QuickToolHUD.show(icon: "camera.viewfinder", message: FeatureStrings.screenshot(L10n.shared.language).captureFailed)
    }

    private static func run(delay: Int?, completion: ((String) -> Void)? = nil,
                            operation: @escaping @MainActor () async -> [ScreenshotSelectionController.Capture]) {
        guard AppFeature.screenshot.isAvailable else { completion?("denied"); return }
        guard pending == nil, !ScreenshotSelectionController.isSessionOnScreen else { completion?("failed"); return }
        guard allowed else { Permissions.shared.requestScreenRecording(); completion?("denied"); return }
        let seconds = ScreenshotSupport.sanitizedDelay(delay ?? UserDefaults.standard.integer(forKey: DefaultsKey.screenshotDelay))
        let layout = ScreenshotRegionDisplay.connected
        pending = Task {
            var result = "failed"
            var callback = completion
            defer {
                if !Task.isCancelled {
                    pending = nil
                    if completion != nil { ScreenshotWorkspaceAction.cancelWindow = nil }
                }
                callback?(Task.isCancelled ? "cancelled" : result)
            }
            if seconds > 0 { try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000) }
            guard !Task.isCancelled, allowed else { result = "denied"; return }
            guard layout == ScreenshotRegionDisplay.connected else { failed(); return }
            let captures = await operation()
            guard !Task.isCancelled, allowed else { result = "denied"; return }
            guard !captures.isEmpty, layout == ScreenshotRegionDisplay.connected else { failed(); return }
            // Run Preset needs the workspace job released before it can claim the capture.
            if captures.count == 1, (captures[0].outputOverride ?? ScreenshotDefaultAction.current) == .preset {
                callback?("success")
                callback = nil
                guard !Task.isCancelled, allowed else { return }
            }
            if captures.count > 1 {
                ScreenshotService.shared.receiveDisplayCaptures(captures)
            } else {
                ScreenshotService.shared.receiveUnifiedCapture(captures[0])
            }
            result = "success"
        }
    }

    nonisolated static func owner(_ id: CGWindowID) -> pid_t? {
        let entries = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
        return entries?.first?[kCGWindowOwnerPID as String] as? pid_t
    }

    private static var windows: [(id: CGWindowID, bounds: CGRect)] {
        ScreenshotCaptureEngine.pickableWindows(hideTinaWindows: true, protectedWindowIDs: [])
    }

    static func captureFrontWindow(completion: ((String) -> Void)? = nil) {
        guard AppFeature.screenshot.isAvailable else { completion?("denied"); return }
        guard !ScreenshotSelectionController.isSessionOnScreen else { completion?("failed"); return }
        guard allowed else {
            if !Permissions.shared.screenRecording { Permissions.shared.requestScreenRecording() }
            completion?("denied")
            return
        }
        guard let target = ScreenshotWorkspaceTarget.front() else { failed(); completion?("failed"); return }
        guard pending == nil else { completion?("failed"); return }
        run(delay: nil, completion: completion) {
            guard let output = await target.capture() else { return [] }
            return [output]
        }
        // Cancelling a preset must not clear the user's precision selection history.
        if completion != nil, let task = pending {
            ScreenshotWorkspaceAction.cancelWindow = {
                guard pending == task else { return }
                task.cancel()
                pending = nil
                ScreenshotWorkspaceAction.cancelWindow = nil
            }
        }
    }

    static func captureWindow(_ id: CGWindowID, action: ScreenshotDefaultAction? = nil) {
        guard let pid = owner(id) else { failed(); return }
        capture(ScreenshotWorkspaceTarget(id: id, owner: pid), action: action)
    }

    private static func capture(_ target: ScreenshotWorkspaceTarget, action: ScreenshotDefaultAction? = nil) {
        run(delay: nil) {
            guard let output = await target.capture(action: action) else { return [] }
            return [output]
        }
    }

    static func captureFixed(_ rect: CGRect, displayID: CGDirectDisplayID, action: ScreenshotDefaultAction? = nil,
                             radius: CGFloat = 0, includePointer: Bool? = nil, delay: Int? = nil) {
        let layout = ScreenshotRegionDisplay.connected
        guard let display = layout.first(where: { $0.id == displayID }),
              let region = ScreenshotRegion(rect, on: display, layout: layout) else { failed(); return }
        capture([region], action: action, radius: radius, includePointer: includePointer, delay: delay)
    }

    static func captureDisplays(_ ids: [CGDirectDisplayID], action: ScreenshotDefaultAction? = nil) {
        let layout = ScreenshotRegionDisplay.connected
        let regions = layout.filter { ids.contains($0.id) }.compactMap { ScreenshotRegion($0.frame, on: $0, layout: layout) }
        guard !ids.isEmpty, regions.count == ids.count else { failed(); return }
        capture(regions, action: action, radius: 0, includePointer: nil, delay: nil)
    }

    private static func capture(_ regions: [ScreenshotRegion], action: ScreenshotDefaultAction?,
                                radius: CGFloat, includePointer: Bool?, delay: Int?) {
        run(delay: delay) {
            let defaults = UserDefaults.standard
            let ids = regions.flatMap { region in
                region.layout.filter { $0.frame.intersects(region.rect) }.map(\.id)
            }
            let images = await ScreenshotCaptureEngine.captureAllDisplays(
                includePointer: includePointer ?? defaults.bool(forKey: DefaultsKey.screenshotIncludePointer),
                hideTinaWindows: defaults.bool(forKey: DefaultsKey.screenshotHideTinaWindows),
                protectedWindowIDs: ScreenshotService.shared.protectedWindowIDsForCapture(honoursVisibilityPreference: true),
                displayIDs: Set(ids), displayP3: defaults.bool(forKey: DefaultsKey.precisionP3))
            guard !Task.isCancelled, allowed, regions.first?.layout == ScreenshotRegionDisplay.connected else { return [] }
            var captures: [ScreenshotSelectionController.Capture] = []
            for region in regions {
                guard let image = region.render(images, radius: radius, p3: defaults.bool(forKey: DefaultsKey.precisionP3)) else { return [] }
                captures.append(.init(image: image, scale: region.display.scale, anchorRect: region.rect,
                                      outputOverride: action, refreshOrigin: .precision(region, radius: radius,
                                          p3: defaults.bool(forKey: DefaultsKey.precisionP3))))
            }
            return captures
        }
    }
}

/// Target the application under the transparent overlay. Read only bounds
/// and parent references, with a per-message timeout off the main thread.
enum ScreenshotPrecisionAX {
    static let queue = DispatchQueue(label: "Tina.ScreenshotPrecisionAX", qos: .userInitiated)

    static func bounds(at point: CGPoint, window: CGWindowID, within frame: CGRect) -> [CGRect] {
        guard AXIsProcessTrusted(),
              let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, window) as? [[String: Any]],
              let pid = list.first?[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
              let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier else { return [] }
        let excluded = UserDefaults.standard.string(forKey: "screenshotPrecisionExcluded") ?? ""
        guard !excluded.split(whereSeparator: { $0.isWhitespace || $0 == "," }).contains(Substring(bundle)) else { return [] }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success else { return [] }
        var result: [CGRect] = []
        let deadline = ProcessInfo.processInfo.systemUptime + 0.18
        while let item = hit, result.count < 12, ProcessInfo.processInfo.systemUptime < deadline {
            AXUIElementSetMessagingTimeout(item, 0.06)
            func read(_ name: String) -> CFTypeRef? {
                var value: CFTypeRef?
                return AXUIElementCopyAttributeValue(item, name as CFString, &value) == .success ? value : nil
            }
            var origin = CGPoint.zero, size = CGSize.zero
            if let p = read(kAXPositionAttribute), let s = read(kAXSizeAttribute),
               CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
               AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size) {
                let rect = CGRect(origin: origin, size: size)
                if rect.contains(point), frame.contains(rect), rect != result.last,
                   result.last.map({ rect.contains($0) }) ?? true { result.append(rect) }
            }
            guard let parent = read(kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            hit = (parent as! AXUIElement)
        }
        return result
    }
}

extension ScreenshotRefreshOrigin {
    @MainActor
    private var available: Bool {
        guard AppFeature.screenshot.isAvailable, CGPreflightScreenCaptureAccess() else { return false }
        switch self {
        case let .region(id, rect, scale):
            guard let screen = NSScreen.screens.first(where: { $0.displayID == id }),
                  scale > 0, !rect.isEmpty else { return false }
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            return bounds.contains(rect.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)))
        case let .precision(region, _, _):
            return region.layout == ScreenshotRegionDisplay.connected
        case let .window(id, owner, _, _):
            guard owner != getpid(),
                  let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
                  let window = info.first else { return false }
            return window[kCGWindowOwnerPID as String] as? pid_t == owner
                && window[kCGWindowNumber as String] as? CGWindowID == id
                && window[kCGWindowIsOnscreen as String] as? Bool == true
        }
    }

    @MainActor
    func frame(excluding ids: Set<CGWindowID>) async -> CGImage? {
        guard !Task.isCancelled, available, !ids.isEmpty else { return nil }
        let excluded = ids.union(ScreenshotService.shared.protectedWindowIDsForCapture(honoursVisibilityPreference: true))
        let hide = UserDefaults.standard.bool(forKey: DefaultsKey.screenshotHideTinaWindows)
        let image: CGImage?
        switch self {
        case let .region(id, rect, scale):
            guard let screen = NSScreen.screens.first(where: { $0.displayID == id }) else { return nil }
            let ratio = screen.backingScaleFactor / scale
            image = await ScreenshotCaptureEngine.captureDisplayRegion(displayID: id,
                pixelRect: rect.applying(CGAffineTransform(scaleX: ratio, y: ratio)),
                includePointer: false, hideTinaWindows: hide, protectedWindowIDs: excluded)
        case let .precision(region, radius, p3):
            let displays = region.layout.filter { !$0.frame.intersection(region.rect).isEmpty }
            let frames = await ScreenshotCaptureEngine.captureAllDisplays(includePointer: false,
                hideTinaWindows: hide, protectedWindowIDs: excluded, displayIDs: Set(displays.map(\.id)), displayP3: p3)
            guard !Task.isCancelled, available else { return nil }
            image = region.render(frames, radius: radius, p3: p3)
        case let .window(id, _, scale, composited):
            guard !excluded.contains(id) else { return nil }
            image = await ScreenshotCaptureEngine.captureWindow(id, scale: scale, preferComposited: composited)?.image
        }
        guard available, !Task.isCancelled else { return nil }
        return image
    }
}
