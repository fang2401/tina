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
import CryptoKit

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
    struct CopyRequest { let entryID: UUID }
    var pendingCopy: CopyRequest?
    let manager = FileManager.default
    let queue = DispatchQueue(label: "test.history")
    let generationLock = NSLock()
    let thumbnailCache = NSCache<NSString, NSData>()
    var screenshotGeneration = 0
    var sources: [UUID: Int] = [:]
    let root: URL? = temporary
    lazy var store = RecentCaptureStore(directoryURL: root)
    var entries: [RecentCaptureEntry] = []
    func refreshPanelLayout() {}
    static func thumbnail(from image: Data) -> Data? { image }
""" + "".join(declaration(service, prefix) for prefix in [
    "    func invalidatePendingScreenshots(", "    private func currentScreenshotGeneration(",
    "    func removeScreenshots(", "    func recordScreenshot(", "    private func prepend(", "    private func cappedIDs(",
    "    private func publish(", "    private static func isSafeName(",
]) + """
}
let temporary = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let service = Service()
let recordingID = UUID()
let recordingThumbnail = recordingID.uuidString + "-thumbnail.png"
let movie = temporary.deletingLastPathComponent().appendingPathComponent("fixture.mov")
let recording = RecentCaptureEntry(id: recordingID, kind: .recording, createdAt: Date(),
    screenshotName: nil, recordingPath: movie.path, thumbnailName: recordingThumbnail,
    scale: nil, anchorX: nil, anchorY: nil, anchorWidth: nil, anchorHeight: nil)
precondition(service.store.loadIfNeeded())
try! Data([4]).write(to: movie)
try! Data([5]).write(to: temporary.appendingPathComponent(recordingThumbnail))
service.store.entries = [recording]
precondition(service.store.persist())
service.entries = [recording]
var checks = 0
service.pendingCopy = .init(entryID: UUID())
service.recordScreenshot(.init(), isCurrent: {
    checks += 1
    if checks == 2 { service.invalidatePendingScreenshots() }
    return true
}) { saved in
    let disk = RecentCaptureStore(directoryURL: temporary)
    let files = try! FileManager.default.contentsOfDirectory(atPath: temporary.path)
    guard checks == 2, !saved, service.pendingCopy == nil, service.entries == [recording],
          disk.loadIfNeeded(), disk.entries == [recording], Set(files) == Set(["history.json", recordingThumbnail])
    else { print("Invalidated screenshot committed, published or left files"); exit(1) }
    service.recordScreenshot(.init(), isCurrent: { true }) { saved in
        let disk = RecentCaptureStore(directoryURL: temporary)
        precondition(saved && disk.loadIfNeeded() && disk.entries == service.entries)
        precondition(disk.entries.map(\\.kind) == [.screenshot, .recording])
        let files = try! FileManager.default.contentsOfDirectory(atPath: temporary.path)
        precondition(files.count == 4)
        let index = temporary.appendingPathComponent("history.json")
        let original = try! Data(contentsOf: index)
        let targets = service.entries.filter { $0.kind == .screenshot }
        precondition(targets[0].screenshotDigest == Data(SHA256.hash(data: Data([1, 2]))))
        let manager = FileManager.default
        try! manager.setAttributes([.immutable: true], ofItemAtPath: index.path)
        service.removeScreenshots(targets) { removed in
            try! manager.setAttributes([.immutable: false], ofItemAtPath: index.path)
            precondition(!removed && service.entries == disk.entries && service.store.entries == disk.entries)
            precondition((try! Data(contentsOf: index)) == original)
            precondition(Set(try! manager.contentsOfDirectory(atPath: temporary.path)) == Set(files))
            precondition(service.sources[targets[0].id] == 7)
            let thumbnail = temporary.appendingPathComponent(targets[0].thumbnailName!)
            try! manager.setAttributes([.immutable: true], ofItemAtPath: thumbnail.path)
            let blocked = service.queue.sync { service.store.removeScreenshots(targets) }
            try! manager.setAttributes([.immutable: false], ofItemAtPath: thumbnail.path)
            precondition(!blocked && service.store.entries == disk.entries)
            precondition((try! Data(contentsOf: index)) == original)
            precondition(Set(try! manager.contentsOfDirectory(atPath: temporary.path)) == Set(files))
            service.removeScreenshots(targets) { removed in
                let reopened = RecentCaptureStore(directoryURL: temporary)
                precondition(removed && reopened.loadIfNeeded() && reopened.entries == [recording])
                precondition(service.entries == [recording] && service.sources.isEmpty)
                precondition(Set(try! manager.contentsOfDirectory(atPath: temporary.path)) == Set(["history.json", recordingThumbnail]))
                precondition((try! Data(contentsOf: movie)) == Data([4]))
                precondition((try! Data(contentsOf: temporary.appendingPathComponent(recordingThumbnail))) == Data([5]))
                print("Screenshot invalidation, failed index commit, retry and recording retention passed")
                exit(0)
            }
        }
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
