# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Vorssaint

"""Run with python3 Tests/ScreenshotPinPerformance.py on a logged-in Mac.

Compile a disposable AppKit host from selected production methods. Keep this out
of Tests/*.swift. No app entry point, preference store, input events or capture.
Timings end at synchronous display and transaction flush, before compositor scanout.
"""

from pathlib import Path
import hashlib
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1] / "Sources/Tina"
TOOLS = ROOT / "Services/QuickTools"


def fragment(name, start, end):
    source = (TOOLS / f"ScreenshotPin{name}.swift").read_text()
    first = source.index(start)
    return source[first:source.index(end, first)]


def host():
    # Keep window construction, drawing, scheduling, accounting and visibility
    # intact. Exclude unrelated editor, import, shortcut and menu entry points.
    canvas = fragment("Canvas", "final class PinCanvas", "    override func draggingEntered")
    window = fragment("Window", "final class ScreenshotPinWindow", "    func transform(")
    geometry = fragment("Window", "    func place(", "    func resetSize(")
    controller = fragment("Controller", "final class ScreenshotPinController", "    var protectedWindowIDs")
    controller += fragment("Controller", "    @discardableResult func add(", "    private func escape(")
    controller += fragment("Controller", "    func toggleVisibility()", "    func showManager()")
    # Exercise monitor bookkeeping without installing any real event taps.
    controller = controller.replace("NSEvent.", "ProbeMonitor.")
    return "\n".join([BOUNDARIES, canvas, "}", window, geometry, "}", controller,
                      "    let throughKey = ProbeShortcut()",
                      "    func escape(_ event: NSEvent) { fatalError() }",
                      "    var idle: Bool { globalMonitor == nil && localMonitor == nil && alphaTimer == nil }",
                      "}", PROBE])


BOUNDARIES = r"""
import AppKit
import QuartzCore
import ImageIO

struct ProbeShortcut { func unregister() {} }
struct ScreenshotRefreshOrigin {}
struct PinDocument { let pixels: [CGImage] }
class ScreenshotEditorController {
    func discardAndClose() { fatalError() }
    func releaseRefresh() { fatalError() }
}
struct ScreenshotRecognition {
    static let shared = ScreenshotRecognition()
    func cancel(owner: UUID) {}
}
enum ProbeMonitor {
    static var tokens = Set<UUID>()
    static func register() -> UUID {
        let id = UUID()
        tokens.insert(id)
        return id
    }
    static func addGlobalMonitorForEvents(matching: NSEvent.EventTypeMask, handler: (NSEvent) -> Void) -> Any {
        register()
    }
    static func addLocalMonitorForEvents(matching: NSEvent.EventTypeMask, handler: (NSEvent) -> NSEvent?) -> Any {
        register()
    }
    static func removeMonitor(_ token: Any) { precondition(tokens.remove(token as! UUID) != nil) }
}
enum AppFeature { case screenshot; var isAvailable: Bool { true } }
enum PinLabel { case pins, failed, memory, destroy, frame }
func pinText(_ key: PinLabel) -> String { String(describing: key) }
func pinWarning(_ message: String) { fatalError(message) }
func pinPrompt(_ message: String, accept: String) -> String? { accept }
struct L10n {
    static let shared = L10n()
    var s: Self { self }
    let menuClose = "Close"
}
"""

PROBE = r"""
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let owner = ScreenshotPinController.shared
let screen = NSScreen.screens.first!
let area = screen.visibleFrame
print("display points", screen.frame.size, "scale", screen.backingScaleFactor)
let rect = CGRect(x: area.minX + 8, y: area.minY + 8, width: 96, height: 54)
precondition(area.contains(rect))
let layout = ScreenshotPinLayout(floating: false, allSpaces: false, rect: rect, scale: 20)

func fixture(_ animated: Bool) -> Data {
    let w = animated ? 96 : 1920, h = animated ? 54 : 1080
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(
        data, (animated ? "com.compuserve.gif" : "public.png") as CFString, animated ? 4 : 1, nil)!
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for index in 0..<(animated ? 4 : 1) {
        for y in 0..<h {
            ctx.setFillColor(red: CGFloat(index) / 8, green: CGFloat(y % 127) / 255, blue: 0.35, alpha: 1)
            ctx.fill(CGRect(x: 0, y: y, width: w, height: 1))
        }
        CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
    }
    precondition(CGImageDestinationFinalize(destination))
    return data as Data
}

let png = fixture(false)
let gif = fixture(true)
func add(_ data: Data, hidden: Bool = false) -> ScreenshotPinWindow {
    let source = CGImageSourceCreateWithData(data as CFData, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let input = ScreenshotPinInput(image: image, scale: 20, animation: image.width == 96 ? data : nil)
    var placement = layout
    placement.hidden = hidden
    return owner.add(input, owner.prepare(input)!, placement)
}

func measure(_ action: () -> Void) -> Double {
    let start = CACurrentMediaTime()
    action()
    for pin in owner.pins where pin.isVisible { pin.displayIfNeeded() }
    CATransaction.flush()
    return (CACurrentMediaTime() - start) * 1000
}

func report(_ name: String, _ samples: [Double], _ limit: Double) -> Bool {
    let p95 = samples.sorted()[Int(ceil(Double(samples.count) * 0.95)) - 1]
    print(name, "n", samples.count, "p95 ms", String(format: "%.2f", p95))
    return p95 <= limit
}

func checkIdle() {
    precondition(owner.idle && ProbeMonitor.tokens.isEmpty)
    precondition(!app.windows.contains { $0 is ScreenshotPinWindow && $0.isVisible })
    precondition(owner.pins.allSatisfy { $0.timer == nil })
}

func lifecycle() {
    let a = add(png), b = add(png, hidden: true)
    owner.refresh()
    a.shrink(CGRect(x: 0, y: 0, width: 48, height: 27))
    precondition(a.portion != nil && a.image.width == 1920)
    a.expand()
    precondition(a.frame == rect && a.portion == nil)
    a.layout.rect.origin.x = NSScreen.screens.map { $0.frame.maxX }.max()! + 100
    owner.refresh()
    checkIdle()
    a.layout.rect = rect
    a.layout.through = true
    owner.refresh()
    precondition(a.ignoresMouseEvents && ProbeMonitor.tokens.count == 2)
    owner.toggleVisibility()
    checkIdle()
    let c = add(gif)
    owner.refresh()
    precondition(c.isVisible && !a.isVisible && !b.isVisible && c.timer?.isValid == true)
    c.timer!.fire()
    precondition(c.movie?.index == 1)
    owner.toggleVisibility()
    precondition(a.isVisible && c.isVisible && !b.isVisible && a.ignoresMouseEvents)
    owner.solo = [c.id]
    owner.refresh()
    precondition(!a.isVisible && c.isVisible && ProbeMonitor.tokens.isEmpty)
    let pending = c.timer!
    owner.locked = true
    owner.refresh()
    checkIdle()
    precondition(!pending.isValid)
    owner.locked = false
    owner.solo = nil
    owner.refresh()
    owner.remove([a, c])
    checkIdle()
    owner.undoClose()
    precondition(a.isVisible && c.isVisible && !b.isVisible)
    owner.remove([c], destroy: true)
    owner.undoClose()
    precondition(!c.isVisible && c.timer == nil && !owner.pins.contains(c))
    owner.closeAll()
    checkIdle()
    precondition(owner.pins.isEmpty && !owner.canUndo)
}

for _ in 0..<5 { autoreleasepool { lifecycle() } }
var first = [Double](), hide = [Double](), restore = [Double]()
for i in 0..<33 {
    autoreleasepool {
        let elapsed = measure { _ = add(png); owner.refresh() }
        precondition(owner.pins.first?.isVisible == true)
        if i >= 3 { first.append(elapsed) }
        owner.closeAll()
        checkIdle()
    }
}
for _ in 0..<10 { _ = add(png) }
owner.refresh()
let ids = Set(owner.pins.map(\.id))
let bytes = ScreenshotPinPixels.bytes(owner.pins.flatMap(\.pixels))
print("PNG bytes", png.count, "10 unique rasters bytes", bytes)
precondition(bytes == 10 * 1920 * 1080 * 4 && ids.count == 10)
for i in 0..<103 {
    autoreleasepool {
        let down = measure { owner.toggleVisibility() }
        checkIdle()
        let up = measure { owner.toggleVisibility() }
        let shown = app.windows.compactMap { $0 as? ScreenshotPinWindow }.filter(\.isVisible)
        precondition(shown.count == 10 && Set(shown.map(\.id)) == ids && app.keyWindow == nil)
        if i >= 3 { hide.append(down); restore.append(up) }
    }
}
owner.pins[0].layout.through = true
owner.refresh()
for _ in 0..<100 {
    autoreleasepool {
        owner.toggleVisibility()
        checkIdle()
        owner.toggleVisibility()
        owner.refresh()
        precondition(ProbeMonitor.tokens.count == 2 && owner.pins[0].ignoresMouseEvents)
    }
}
owner.pins[0].layout.through = false
owner.refresh()
precondition(owner.idle && ProbeMonitor.tokens.isEmpty)
let remaining = ScreenshotPinPixels.limit - bytes
precondition(owner.fits([], replacing: nil, extra: remaining))
precondition(!owner.fits([], replacing: nil, extra: remaining + 1))
owner.remove([owner.pins[0]])
precondition(owner.canUndo && owner.fits([], replacing: nil, extra: remaining + 1))
precondition(!owner.canUndo && owner.visible.count == 9)
owner.closeAll()
checkIdle()
let session = ScreenshotPinSession(groups: [0: ""], order: [0])
precondition(session.days == 7 && ScreenshotPinSession.limit == 512 * 1024 * 1024)
precondition(session.permitsRestore(at: session.saved, files: 1, approved: true))
precondition(!session.permitsRestore(at: session.saved, files: 1, approved: false))
precondition(!session.permitsRestore(at: session.saved.addingTimeInterval(604800), files: 1, approved: true))
let results = [report("PNG to flush", first, 500), report("hide", hide, 200), report("restore", restore, 200)]
print("lifecycle passed")
exit(results.contains(false) ? 1 : 0)
"""


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        main = Path(directory) / "main.swift"
        main.write_text(host())
        sources = [main, ROOT / "UI/OverlayPanel.swift", TOOLS / "ScreenshotPinWorkspace.swift",
                   TOOLS / "ScreenshotPinInput.swift"]
        print("probe build", hashlib.sha256(b"".join(p.read_bytes() for p in sources)).hexdigest()[:16], flush=True)
        subprocess.run(["swiftc", "-O", *sources, "-o", "probe"], cwd=directory, check=True)
        subprocess.run(["./probe"], cwd=directory, check=True, timeout=60)
