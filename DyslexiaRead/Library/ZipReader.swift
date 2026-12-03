import Foundation
import DRCore
#if canImport(Compression)
import Compression
#endif

/// Why a .zip or .epub could not be read. `message` is plain, friendly and localised.
enum ZipReadError: Error, Equatable, LocalizedError {
    case notAZip
    case truncated
    case zip64
    case multiDisk
    case encrypted
    case unsupportedMethod
    case tooManyEntries
    case entryTooLarge
    case entryMissing
    case corrupt

    var message: String {
        switch self {
        case .notAZip, .truncated, .corrupt, .entryMissing:
            return String(localized: "That book file looks damaged, so it could not be opened.")
        case .zip64, .multiDisk, .tooManyEntries, .entryTooLarge:
            return String(localized: "That book is too large or too complex to open here.")
        case .encrypted, .unsupportedMethod:
            return String(localized: "That book is protected or uses a format we cannot read.")
        }
    }

    var errorDescription: String? { message }
}

/// Raw DEFLATE decoding, swappable so the zip parsing can be tested on Linux where Apple's Compression
/// framework does not exist.
protocol RawInflating {
    /// Decode a raw DEFLATE stream (no zlib header). Must return exactly `expectedSize` bytes or throw.
    func inflate(_ input: [UInt8], expectedSize: Int) throws -> [UInt8]
}

/// Uses Apple's Compression framework. `COMPRESSION_ZLIB` there decodes a raw deflate stream.
struct SystemInflater: RawInflating {
    func inflate(_ input: [UInt8], expectedSize: Int) throws -> [UInt8] {
        if expectedSize == 0 { return [] }
        #if canImport(Compression)
        guard !input.isEmpty, expectedSize > 0 else { throw ZipReadError.corrupt }
        // One spare byte, so output that is longer than the header promised is noticed instead of cut.
        let capacity = expectedSize + 1
        var output = [UInt8](repeating: 0, count: capacity)
        let written: Int = input.withUnsafeBufferPointer { src in
            output.withUnsafeMutableBufferPointer { dst in
                guard let srcBase = src.baseAddress, let dstBase = dst.baseAddress else { return 0 }
                return compression_decode_buffer(dstBase, capacity, srcBase, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expectedSize else { throw ZipReadError.corrupt }
        output.removeLast(capacity - written)
        return output
        #else
        throw ZipReadError.unsupportedMethod
        #endif
    }
}

/// Reads entries from a .zip or .epub held in memory. Treats every byte as untrusted: each offset and
/// length is range-checked before use, entry sizes and the entry count are capped, and zip64, split and
/// encrypted archives are refused with a friendly error instead of being half read.
struct ZipReader: ZipEntryReader {
    struct Limits {
        var maxEntries: Int
        var maxEntryBytes: Int
        static let standard = Limits(maxEntries: 10_000, maxEntryBytes: 50 * 1024 * 1024)
    }

    private struct Entry {
        let name: String
        let flags: Int
        let method: Int
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let bytes: [UInt8]
    private let entries: [Entry]
    private let index: [String: Int]
    private let inflater: RawInflating
    private let limits: Limits

    init(data: Data, inflater: RawInflating = SystemInflater(), limits: Limits = .standard) throws {
        let bytes = [UInt8](data)
        self.bytes = bytes
        self.inflater = inflater
        self.limits = limits

        guard bytes.count >= 22 else { throw ZipReadError.notAZip }

        // End of central directory record: last 22 bytes, or up to 65535 bytes earlier (zip comment).
        var eocd = -1
        var i = bytes.count - 22
        let lowest = max(0, bytes.count - 22 - 65_535)
        while i >= lowest {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 {
                eocd = i
                break
            }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipReadError.notAZip }

        // A zip64 locator sits right before the end record.
        if eocd >= 20,
           bytes[eocd - 20] == 0x50, bytes[eocd - 19] == 0x4B, bytes[eocd - 18] == 0x06, bytes[eocd - 17] == 0x07 {
            throw ZipReadError.zip64
        }

        let diskNumber = try Self.u16(bytes, eocd + 4)
        let centralDisk = try Self.u16(bytes, eocd + 6)
        let entriesOnDisk = try Self.u16(bytes, eocd + 8)
        let total = try Self.u16(bytes, eocd + 10)
        let centralSize = try Self.u32(bytes, eocd + 12)
        let centralOffset = try Self.u32(bytes, eocd + 16)

        if total == 0xFFFF || centralSize == 0xFFFF_FFFF || centralOffset == 0xFFFF_FFFF { throw ZipReadError.zip64 }
        if diskNumber != 0 || centralDisk != 0 || entriesOnDisk != total { throw ZipReadError.multiDisk }
        if total > limits.maxEntries { throw ZipReadError.tooManyEntries }
        let centralEnd = centralOffset + centralSize
        guard centralOffset <= bytes.count, centralEnd <= bytes.count else { throw ZipReadError.truncated }

        var parsed: [Entry] = []
        parsed.reserveCapacity(total)
        var lookup: [String: Int] = [:]
        lookup.reserveCapacity(total)
        var pos = centralOffset
        for _ in 0..<total {
            guard pos + 46 <= centralEnd else { throw ZipReadError.truncated }
            guard try Self.u32(bytes, pos) == 0x0201_4B50 else { throw ZipReadError.corrupt }
            let flags = try Self.u16(bytes, pos + 8)
            let method = try Self.u16(bytes, pos + 10)
            let compressed = try Self.u32(bytes, pos + 20)
            let uncompressed = try Self.u32(bytes, pos + 24)
            let nameLength = try Self.u16(bytes, pos + 28)
            let extraLength = try Self.u16(bytes, pos + 30)
            let commentLength = try Self.u16(bytes, pos + 32)
            let localOffset = try Self.u32(bytes, pos + 42)
            if compressed == 0xFFFF_FFFF || uncompressed == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
                throw ZipReadError.zip64
            }
            let nameStart = pos + 46
            let next = nameStart + nameLength + extraLength + commentLength
            guard next <= centralEnd else { throw ZipReadError.truncated }
            let name = Self.decodeName(bytes[nameStart..<(nameStart + nameLength)], utf8Flag: flags & 0x0800 != 0)
            if lookup[name] == nil { lookup[name] = parsed.count }
            parsed.append(Entry(
                name: name, flags: flags, method: method,
                compressedSize: compressed, uncompressedSize: uncompressed, localHeaderOffset: localOffset
            ))
            pos = next
        }
        self.entries = parsed
        self.index = lookup
    }

    // MARK: ZipEntryReader

    func entryNames() throws -> [String] {
        entries.map { $0.name }
    }

    func data(for name: String) throws -> Data {
        guard let slot = index[name] else { throw ZipReadError.entryMissing }
        let entry = entries[slot]
        if entry.flags & 0x1 != 0 { throw ZipReadError.encrypted }
        if entry.uncompressedSize > limits.maxEntryBytes { throw ZipReadError.entryTooLarge }

        let header = entry.localHeaderOffset
        guard header + 30 <= bytes.count else { throw ZipReadError.truncated }
        guard try Self.u32(bytes, header) == 0x0403_4B50 else { throw ZipReadError.corrupt }
        let nameLength = try Self.u16(bytes, header + 26)
        let extraLength = try Self.u16(bytes, header + 28)
        let start = header + 30 + nameLength + extraLength
        let end = start + entry.compressedSize
        guard start <= bytes.count, end <= bytes.count else { throw ZipReadError.truncated }

        switch entry.method {
        case 0:
            guard entry.compressedSize == entry.uncompressedSize else { throw ZipReadError.corrupt }
            return Data(bytes[start..<end])
        case 8:
            let output = try inflater.inflate(Array(bytes[start..<end]), expectedSize: entry.uncompressedSize)
            guard output.count == entry.uncompressedSize else { throw ZipReadError.corrupt }
            return Data(output)
        default:
            throw ZipReadError.unsupportedMethod
        }
    }

    // MARK: Parsing helpers (little endian, bounds-checked)

    private static func u16(_ b: [UInt8], _ offset: Int) throws -> Int {
        guard offset >= 0, offset + 2 <= b.count else { throw ZipReadError.truncated }
        return Int(b[offset]) | (Int(b[offset + 1]) << 8)
    }

    private static func u32(_ b: [UInt8], _ offset: Int) throws -> Int {
        guard offset >= 0, offset + 4 <= b.count else { throw ZipReadError.truncated }
        return Int(b[offset]) | (Int(b[offset + 1]) << 8) | (Int(b[offset + 2]) << 16) | (Int(b[offset + 3]) << 24)
    }

    /// UTF-8 when the flag says so or the bytes are valid UTF-8 anyway; otherwise Latin-1, which accepts any byte.
    private static func decodeName(_ raw: ArraySlice<UInt8>, utf8Flag: Bool) -> String {
        let data = Data(raw)
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }
}
