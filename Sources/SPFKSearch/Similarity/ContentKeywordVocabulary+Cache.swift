// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

// MARK: - Cache file

// Layout: `magic`, a little-endian UInt32 header length, the JSON `CacheHeader`, then the rows as
// 32-bit floats in native (little-endian) order.

extension ContentKeywordVocabulary {
    static let magic = Data("SPFKCKV1".utf8)

    enum CacheError: Error, Equatable {
        case truncated
        case wrongMagic
        case wrongLength(expected: Int, actual: Int)
        case invalidRow(Int)
    }

    struct CacheHeader: Codable, Equatable {
        let id: SimilarityProviderID
        let words: [String]
        let dimension: Int
    }

    /// One file per model identifier, so a new model version replaces its predecessor's.
    static func cacheURL(for id: SimilarityProviderID, in folder: URL) -> URL {
        folder.appendingPathComponent("content-keywords-\(id.identifier).vectors", isDirectory: false)
    }

    func cacheData() throws -> Data {
        let header = try JSONEncoder().encode(CacheHeader(id: id, words: words, dimension: dimension))

        var data = Self.magic
        withUnsafeBytes(of: UInt32(header.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(header)
        rows.withUnsafeBufferPointer { data.append($0) }
        return data
    }

    /// The vocabulary in `data`, whatever list and ID it holds.
    static func decodeCache(_ data: Data) throws -> Self {
        guard data.count >= magic.count + 4 else { throw CacheError.truncated }
        guard data.prefix(magic.count) == magic else { throw CacheError.wrongMagic }

        let headerLength = data.withUnsafeBytes {
            Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: magic.count, as: UInt32.self)))
        }
        let headerStart = data.startIndex + magic.count + 4
        guard data.endIndex - headerStart >= headerLength else { throw CacheError.truncated }

        let header = try JSONDecoder().decode(CacheHeader.self, from: data[headerStart ..< headerStart + headerLength])
        let body = data[(headerStart + headerLength)...]
        let count = header.words.count * header.dimension

        guard header.dimension > 0, body.count == count * MemoryLayout<Float>.size else {
            throw CacheError.wrongLength(expected: count * MemoryLayout<Float>.size, actual: body.count)
        }

        let rows = [Float](unsafeUninitializedCapacity: count) { buffer, initialized in
            initialized = body.copyBytes(to: buffer) / MemoryLayout<Float>.size
        }

        for row in 0 ..< header.words.count {
            let start = row * header.dimension
            let sumOfSquares = rows[start ..< start + header.dimension].reduce(Float(0)) { $0 + $1 * $1 }
            guard sumOfSquares.isFinite, abs(sumOfSquares - 1) < 1e-3 else { throw CacheError.invalidRow(row) }
        }

        return Self(id: header.id, words: header.words, dimension: header.dimension, rows: rows)
    }

    /// The cached vocabulary at `url` when it holds `words` under `id`; nil when there is none, it
    /// holds something else, or it cannot be read, which is logged.
    static func cached(at url: URL, id: SimilarityProviderID, words: [String]) -> Self? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        let vocabulary: Self
        do {
            vocabulary = try decodeCache(Data(contentsOf: url))
        } catch {
            Log.error("Rebuilding the content keyword vectors, as \(url.path) is unreadable:", error)
            return nil
        }

        guard vocabulary.id == id, vocabulary.words == words else { return nil }
        return vocabulary
    }
}
