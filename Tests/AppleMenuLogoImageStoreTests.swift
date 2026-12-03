// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO
import UniformTypeIdentifiers

enum AppleMenuLogoImageStoreTests {
    static func run(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = root.appendingPathComponent("support", isDirectory: true)
        let invalid = root.appendingPathComponent("invalid.png")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            suite.expect(AppleMenuLogoImageStore.preview(in: storage) == nil, "there is no preview before import")
            try AppleMenuLogoImageStore.remove(in: storage)
            suite.expect(!FileManager.default.fileExists(atPath: storage.path), "remove without a photo is a no-op")

            let source = root.appendingPathComponent("animated.gif")
            try makeGIF(at: source)
            try AppleMenuLogoImageStore.importImage(at: source, in: storage)
            try FileManager.default.removeItem(at: source)
            let files = try FileManager.default.contentsOfDirectory(at: storage, includingPropertiesForKeys: nil)
            suite.expect(files.count == 1, "import writes one app-owned file")
            guard let saved = files.first else { return }
            let contents = try Data(contentsOf: saved)
            let storedSource = CGImageSourceCreateWithData(contents as CFData, nil)
            let frame = storedSource.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            suite.expect(storedSource.map(CGImageSourceGetCount) == 1
                         && storedSource.flatMap(CGImageSourceGetType).map { $0 as String } == UTType.png.identifier,
                         "an animated GIF is normalized to one PNG frame")
            suite.expect(frame?.width == 128 && frame?.height == 64, "the stored preview is bounded and preserves aspect ratio")
            if let frame {
                let pixel = NSBitmapImageRep(cgImage: frame).colorAt(x: 20, y: 20)?.usingColorSpace(.deviceRGB)
                suite.expect((pixel?.redComponent ?? 0) > 0.9 && (pixel?.blueComponent ?? 1) < 0.1,
                             "the first frame determines the still image")
            } else {
                suite.expect(false, "normalized image decodes")
            }
            suite.expect(AppleMenuLogoImageStore.preview(in: storage) != nil, "preview survives deletion of the original")
            let permissions = try FileManager.default.attributesOfItem(atPath: saved.path)[.posixPermissions] as? Int
            suite.expect(permissions == 0o600, "the imported image is readable and writable only by the owner")

            try Data("invalid".utf8).write(to: invalid)
            do {
                try AppleMenuLogoImageStore.importImage(at: invalid, in: storage)
                suite.expect(false, "malformed data must be refused")
            } catch {
                suite.expect(error as? AppleMenuLogoImageStore.ImportError == .invalidImage, "malformed data is classified")
            }
            let remaining = try Data(contentsOf: saved)
            suite.expect(remaining == contents, "an unsuccessful import leaves the existing image intact")
            let large = try FileHandle(forWritingTo: invalid)
            try large.truncate(atOffset: 26 * 1024 * 1024)
            try large.close()
            do {
                try AppleMenuLogoImageStore.importImage(at: invalid, in: storage)
                suite.expect(false, "oversize data must be refused")
            } catch {
                suite.expect(error as? AppleMenuLogoImageStore.ImportError == .tooLarge, "oversize data is refused before decoding")
            }
            let wide = root.appendingPathComponent("wide.gif")
            try makeGIF(at: wide, width: 12_001, height: 1)
            do {
                try AppleMenuLogoImageStore.importImage(at: wide, in: storage)
                suite.expect(false, "a compact file with oversized dimensions must be refused")
            } catch {
                suite.expect(error as? AppleMenuLogoImageStore.ImportError == .tooLarge,
                             "pixel dimensions are checked independently of file size")
            }
            try AppleMenuLogoImageStore.remove(in: storage)
            suite.expect(AppleMenuLogoImageStore.preview(in: storage) == nil, "clearing removes the thumbnail")
            try AppleMenuLogoImageStore.remove(in: storage)
        } catch {
            suite.expect(false, "image-store exercise failed: \(error)")
        }
    }

    private static func makeGIF(at url: URL, width: Int = 256, height: Int = 128) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 2, nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        for color in [CGColor(red: 1, green: 0, blue: 0, alpha: 1), CGColor(red: 0, green: 0, blue: 1, alpha: 1)] {
            context.setFillColor(color)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            guard let frame = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(destination, frame, nil)
        }
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
