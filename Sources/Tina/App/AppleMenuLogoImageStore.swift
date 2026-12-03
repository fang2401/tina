// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Keeps a normalized local copy so the original can be moved or deleted.
enum AppleMenuLogoImageStore {
    static let didChangeNotification = Notification.Name("tina.appleMenuLogoImageDidChange")

    enum ImportError: Error, Equatable {
        case invalidImage, tooLarge, storageUnavailable
    }

    private static let filename = "AppleMenuLogo.png"
    private static let maxBytes = 25 * 1024 * 1024
    private static let maxDimension = 12_000
    private static let maxPixels = 48_000_000
    private static let thumbnailSize = 128

    static func preview(in directory: URL? = PrivateFileStore.containerURL) -> NSImage? {
        guard let directory else { return nil }
        return NSImage(contentsOf: directory.appendingPathComponent(filename))
    }

    static func importImage(at url: URL, in directory: URL? = PrivateFileStore.containerURL) throws {
        guard let directory else { throw ImportError.storageUnavailable }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let input = url.resolvingSymlinksInPath()
        guard let resources = try? input.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              resources.isRegularFile == true, let bytes = resources.fileSize, bytes > 0
        else { throw ImportError.invalidImage }
        guard bytes <= maxBytes else { throw ImportError.tooLarge }

        let metadataOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        // Read bounded data from the selected file before handing it to a decoder.
        guard let handle = try? FileHandle(forReadingFrom: input) else { throw ImportError.invalidImage }
        defer { try? handle.close() }
        guard let sourceData = try? handle.read(upToCount: maxBytes + 1) else { throw ImportError.invalidImage }
        guard sourceData.count <= maxBytes else { throw ImportError.tooLarge }
        guard let source = CGImageSourceCreateWithData(sourceData as CFData, metadataOptions),
              let type = CGImageSourceGetType(source),
              let imageType = UTType(type as String), imageType.conforms(to: .image),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, metadataOptions) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { throw ImportError.invalidImage }
        guard width <= maxDimension, height <= maxDimension, width <= maxPixels / height
        else { throw ImportError.tooLarge }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
        ] as CFDictionary
        guard CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions)
        else { throw ImportError.invalidImage }

        let encoded = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(encoded, UTType.png.identifier as CFString, 1, nil)
        else { throw ImportError.storageUnavailable }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination),
              PrivateFileStore.createDirectory(at: directory, container: directory),
              PrivateFileStore.write(encoded as Data, to: directory.appendingPathComponent(filename))
        else { throw ImportError.storageUnavailable }
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    static func remove(in directory: URL? = PrivateFileStore.containerURL) throws {
        guard let directory else { throw ImportError.storageUnavailable }
        do {
            try FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }
}
