// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// Words and their unit text vectors in one model's space, the rows a ``ContentKeywordScorer``
/// scores a file's vector against.
public struct ContentKeywordVocabulary: Sendable, Equatable {
    /// The model whose text half encoded ``words``.
    public let id: SimilarityProviderID
    public let words: [String]
    public let dimension: Int

    /// `words.count × dimension`, row-major, each row unit length.
    let rows: [Float]

    /// - Throws: ``SimilarityError`` when `vectors` is empty, its count differs from `words`'s, or
    ///   its dimensions differ.
    public init(id: SimilarityProviderID, words: [String], vectors: [SimilarityVector]) throws {
        guard let first = vectors.first else { throw SimilarityError.empty }
        guard vectors.count == words.count else {
            throw SimilarityError.countMismatch(expected: words.count, actual: vectors.count)
        }

        var rows: [Float] = []
        rows.reserveCapacity(vectors.count * first.dimension)

        for vector in vectors {
            guard vector.dimension == first.dimension else {
                throw SimilarityError.dimensionMismatch(expected: first.dimension, actual: vector.dimension)
            }
            rows += vector.values
        }

        self.init(id: id, words: words, dimension: first.dimension, rows: rows)
    }

    init(id: SimilarityProviderID, words: [String], dimension: Int, rows: [Float]) {
        self.id = id
        self.words = words
        self.dimension = dimension
        self.rows = rows
    }

    /// Encodes each of `words`, as written, one after another.
    public static func encode(_ words: [String], with encoder: some SimilarityTextEncoder) async throws -> Self {
        var vectors: [SimilarityVector] = []
        vectors.reserveCapacity(words.count)

        for word in words {
            try Task.checkCancellation()
            try await vectors.append(encoder.encode(word))
        }

        return try Self(id: encoder.id, words: words, vectors: vectors)
    }

    /// `words` encoded by `encoder`, read from the cache in `cacheFolder` when it holds this list
    /// under the encoder's ID, else encoded and written there.
    ///
    /// A cache that is unreadable, or holds another list or model version, is replaced. A cache
    /// that cannot be written is logged; the encoded vocabulary is returned either way.
    ///
    /// - Throws: what the encoder throws.
    public static func load(
        _ words: [String] = ContentKeywordList.words,
        encoder: some SimilarityTextEncoder,
        cacheFolder: URL
    ) async throws -> Self {
        let url = cacheURL(for: encoder.id, in: cacheFolder)

        if let cached = cached(at: url, id: encoder.id, words: words) { return cached }

        let vocabulary = try await encode(words, with: encoder)

        do {
            try FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
            try vocabulary.cacheData().write(to: url, options: .atomic)
        } catch {
            Log.error("Couldn't cache the content keyword vectors at \(url.path):", error)
        }

        return vocabulary
    }
}
