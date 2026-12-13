#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Vorssaint

"""Exercise the real history writer with synthetic image bytes and a temporary cache."""
from pathlib import Path
import subprocess
import tempfile

from generate_sources import ROOT, declaration

folder = "Sources/Tina/Services/QuickTools/"
service = folder + "RecentCaptureService.swift"
support = folder + "ScreenshotSupport.swift"
source = """
import Foundation
import CoreGraphics

enum ScreenshotSupport {
    static let recentCaptureLimit = 12
    static let recentCaptureMaximumBytes: Int64 = 1024
""" + declaration(support, "    static func isRecentCaptureCacheFileName(") + declaration(
    support, "    static func cappedRecentCaptureIDs(") + """
}
enum AppFeature {
    case screenshot
    var isAvailable: Bool { true }
}
enum ScreenshotSelectionController {
    struct Capture {
        let image = Data([1, 2])
        let scale: CGFloat = 1
        let anchorRect = CGRect.zero
        let pinDocument: UUID? = nil
        let refreshOrigin: Int? = 7
    }
}
enum ScreenshotRenderer {
    static func pngData(from image: Data, scale: CGFloat) -> Data? { image }
}
final class Service {
    let manager = FileManager.default
    let queue = DispatchQueue(label: "test.history")
    let generationLock = NSLock()
    var screenshotGeneration = 0
    var sources: [UUID: Int] = [:]
    let root: URL? = temporary
    lazy var store = RecentCaptureStore(directoryURL: root)
    var entries: [RecentCaptureEntry] = []
    func refreshPanelLayout() {}
    static func thumbnail(from image: Data) -> Data? { image }
""" + "".join(declaration(service, prefix) for prefix in [
    "    func invalidatePendingScreenshots(", "    private func currentScreenshotGeneration(",
    "    func recordScreenshot(", "    private func prepend(", "    private func cappedIDs(",
    "    private func publish(", "    private static func isSafeName(",
]) + """
}
let temporary = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let service = Service()
let recording = RecentCaptureEntry(id: UUID(), kind: .recording, createdAt: Date(),
    screenshotName: nil, recordingPath: "/fixture.mov", thumbnailName: nil,
    scale: nil, anchorX: nil, anchorY: nil, anchorWidth: nil, anchorHeight: nil)
precondition(service.store.loadIfNeeded())
service.store.entries = [recording]
precondition(service.store.persist())
service.entries = [recording]
var checks = 0
service.recordScreenshot(.init(), isCurrent: {
    checks += 1
    if checks == 2 { service.invalidatePendingScreenshots() }
    return true
}) { saved in
    let disk = RecentCaptureStore(directoryURL: temporary)
    let files = try! FileManager.default.contentsOfDirectory(atPath: temporary.path)
    guard checks == 2, !saved, service.entries == [recording],
          disk.loadIfNeeded(), disk.entries == [recording], files == ["history.json"]
    else { print("Invalidated screenshot committed, published or left files"); exit(1) }
    service.recordScreenshot(.init(), isCurrent: { true }) { saved in
        let disk = RecentCaptureStore(directoryURL: temporary)
        precondition(saved && disk.loadIfNeeded() && disk.entries == service.entries)
        precondition(disk.entries.map(\\.kind) == [.screenshot, .recording])
        let files = try! FileManager.default.contentsOfDirectory(atPath: temporary.path)
        precondition(files.count == 3)
        print("Screenshot invalidation, successful retry and recording retention passed")
        exit(0)
    }
}
dispatchMain()
"""
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    main = base / "main.swift"
    main.write_text(source)
    subprocess.run(["swiftc", main, ROOT / folder / "RecentCaptureStore.swift",
                    "-o", base / "test"], check=True)
    subprocess.run([base / "test", base / "cache"], timeout=10, check=True)
