// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Compression
import Foundation

/// Minimal RFC 1952 gzip encoder and decoder built on Apple's native
/// Compression framework (raw DEFLATE via `COMPRESSION_ZLIB`).
///
/// Produces standard `.gz` files readable by `gunzip`, `gzcat`, Console and
/// Finder with zero third-party dependencies and zero extra linker flags.
enum LogGzip {
    private static let gzipMagic0: UInt8 = 0x1f
    private static let gzipMagic1: UInt8 = 0x8b
    private static let deflateMethod: UInt8 = 0x08

    /// Precomputed IEEE 802.3 CRC-32 table (polynomial 0xEDB88320).
    private static let crcTable: [UInt32] = {
        (0..<256).map { index -> UInt32 in
            var value = UInt32(index)
            for _ in 0..<8 {
                if value & 1 == 1 {
                    value = 0xedb8_8320 ^ (value >> 1)
                } else {
                    value >>= 1
                }
            }
            return value
        }
    }()

    static func crc32(_ data: Data) -> UInt32 {
        data.withUnsafeBytes { rawBuffer in
            var crc: UInt32 = 0xffff_ffff
            for byte in rawBuffer {
                let tableIndex = Int((crc ^ UInt32(byte)) & 0xff)
                crc = crcTable[tableIndex] ^ (crc >> 8)
            }
            return crc ^ 0xffff_ffff
        }
    }

    /// Compresses `data` into a valid RFC 1952 gzip container.
    static func compress(_ data: Data) -> Data? {
        let deflated: Data
        if data.isEmpty {
            // Empty raw-DEFLATE final stored block (BFINAL=1, BTYPE=00, LEN=0, NLEN=0xFFFF).
            deflated = Data([0x03, 0x00])
        } else {
            guard let encoded = runStream(operation: COMPRESSION_STREAM_ENCODE, input: data) else {
                return nil
            }
            deflated = encoded
        }

        var output = Data(capacity: 10 + deflated.count + 8)
        // RFC 1952 10-byte header: ID1, ID2, CM=deflate, FLG=0, MTIME=0, XFL=0, OS=Unix(3).
        output.append(contentsOf: [
            gzipMagic0, gzipMagic1, deflateMethod, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x03,
        ])
        output.append(deflated)

        var crc = crc32(data).littleEndian
        var isize = UInt32(truncatingIfNeeded: data.count).littleEndian
        withUnsafeBytes(of: &crc) { output.append(contentsOf: $0) }
        withUnsafeBytes(of: &isize) { output.append(contentsOf: $0) }
        return output
    }

    /// Decompresses an RFC 1952 gzip container and verifies CRC-32 and ISIZE.
    static func decompress(_ data: Data) -> Data? {
        guard data.count >= 18,
              data[data.startIndex] == gzipMagic0,
              data[data.startIndex + 1] == gzipMagic1,
              data[data.startIndex + 2] == deflateMethod else {
            return nil
        }

        let flags = data[data.startIndex + 3]
        var offset = 10
        let end = data.count - 8
        guard offset <= end else { return nil }

        // FEXTRA
        if (flags & 0x04) != 0 {
            guard offset + 2 <= end else { return nil }
            let extraLen = Int(data[data.startIndex + offset])
                | (Int(data[data.startIndex + offset + 1]) << 8)
            offset += 2 + extraLen
            guard offset <= end else { return nil }
        }
        // FNAME
        if (flags & 0x08) != 0 {
            while offset < end && data[data.startIndex + offset] != 0 { offset += 1 }
            guard offset < end else { return nil }
            offset += 1
        }
        // FCOMMENT
        if (flags & 0x10) != 0 {
            while offset < end && data[data.startIndex + offset] != 0 { offset += 1 }
            guard offset < end else { return nil }
            offset += 1
        }
        // FHCRC
        if (flags & 0x02) != 0 {
            offset += 2
            guard offset <= end else { return nil }
        }

        let payload = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + end))
        guard let decoded = runStream(operation: COMPRESSION_STREAM_DECODE, input: payload) else {
            return nil
        }

        let trailerStart = data.startIndex + end
        let expectedCRC = readUInt32LE(data, at: trailerStart)
        let expectedSize = readUInt32LE(data, at: trailerStart + 4)
        guard crc32(decoded) == expectedCRC,
              UInt32(truncatingIfNeeded: decoded.count) == expectedSize else {
            return nil
        }
        return decoded
    }

    private static func readUInt32LE(_ data: Data, at index: Data.Index) -> UInt32 {
        UInt32(data[index])
            | (UInt32(data[index + 1]) << 8)
            | (UInt32(data[index + 2]) << 16)
            | (UInt32(data[index + 3]) << 24)
    }

    private static func runStream(operation: compression_stream_operation, input: Data) -> Data? {
        let streamPtr = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPtr.deallocate() }
        var status = compression_stream_init(streamPtr, operation, COMPRESSION_ZLIB)
        guard status != COMPRESSION_STATUS_ERROR else { return nil }
        defer { compression_stream_destroy(streamPtr) }

        let chunkSize = 32 * 1024
        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { dstBuffer.deallocate() }

        var output = Data()
        let flags = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)

        let succeeded: Bool = input.withUnsafeBytes { rawBuffer in
            let srcBase = rawBuffer.bindMemory(to: UInt8.self).baseAddress
            streamPtr.pointee.src_ptr = srcBase ?? UnsafePointer(dstBuffer)
            streamPtr.pointee.src_size = rawBuffer.count

            while true {
                streamPtr.pointee.dst_ptr = dstBuffer
                streamPtr.pointee.dst_size = chunkSize
                status = compression_stream_process(streamPtr, flags)
                let produced = chunkSize - streamPtr.pointee.dst_size
                if produced > 0 {
                    output.append(dstBuffer, count: produced)
                }
                switch status {
                case COMPRESSION_STATUS_OK:
                    continue
                case COMPRESSION_STATUS_END:
                    return true
                default:
                    return false
                }
            }
        }
        return succeeded ? output : nil
    }
}
