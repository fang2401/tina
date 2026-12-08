// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// Outcome of reading a QR setup code from an image file on disk.
enum TOTPQRImageReadResult: Equatable {
    case account(TOTPImportedAccount)
    case parseError(TOTPError)
    case noCodeFound
    case unreadableImage
}

/// Offline QR code reader for image files selected during authenticator setup.
/// Runs completely locally without requiring Screen Recording or the Screen OCR
/// feature, honors EXIF orientation, and bounds oversized photos before Vision
/// inspects them.
enum TOTPQRImageReader {
    private static let maximumDimension = 4096
    private static let symbologies: [VNBarcodeSymbology] = [
        .qr, .microQR, .aztec, .dataMatrix, .pdf417,
    ]

    static func read(url: URL) -> TOTPQRImageReadResult {
        guard let image = decodeImage(at: url) else { return .unreadableImage }
        return read(image: image)
    }

    static func read(image: CGImage) -> TOTPQRImageReadResult {
        let payloads = decodePayloads(in: image)
        guard !payloads.isEmpty else { return .noCodeFound }
        switch TOTPSupport.importFromQRPayloads(payloads) {
        case .success(let imported):
            return .account(imported)
        case .failure(let error):
            return .parseError(error)
        case nil:
            return .noCodeFound
        }
    }

    static func decodePayloads(in image: CGImage) -> [String] {
        let visionPayloads = decodeWithVision(image)
        if !visionPayloads.isEmpty { return visionPayloads }
        return decodeWithCoreImage(image)
    }

    private static func decodeWithVision(_ image: CGImage) -> [String] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = symbologies
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { observation in
            guard let payload = observation.payloadStringValue, !payload.isEmpty else { return nil }
            return payload
        }
    }

    private static func decodeWithCoreImage(_ image: CGImage) -> [String] {
        guard let detector = CIDetector(ofType: CIDetectorTypeQRCode,
                                        context: nil,
                                        options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        else { return [] }
        let ciImage = CIImage(cgImage: image)
        return detector.features(in: ciImage).compactMap { feature in
            guard let qr = feature as? CIQRCodeFeature,
                  let message = qr.messageString, !message.isEmpty
            else { return nil }
            return message
        }
    }

    static func decodeImage(at url: URL) -> CGImage? {
        if let source = CGImageSourceCreateWithURL(
            url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary
        ) {
            let index = CGImageSourceGetPrimaryImageIndex(source)
            if let image = decodeSource(source, at: index) {
                return image
            }
        }
        guard let nsImage = NSImage(contentsOf: url) else { return nil }
        return nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private static func decodeSource(_ source: CGImageSource, at index: Int) -> CGImage? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as NSDictionary?
        let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let longestSide = max(width, height)

        if longestSide > 0, longestSide <= maximumDimension, orientation == 1,
           let direct = CGImageSourceCreateImageAtIndex(
               source, index, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
           ) {
            return direct
        }

        let targetSide = longestSide > 0 ? min(longestSide, maximumDimension) : maximumDimension
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: targetSide,
        ]
        if let thumb = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) {
            return thumb
        }
        return CGImageSourceCreateImageAtIndex(source, index, nil)
    }
}
