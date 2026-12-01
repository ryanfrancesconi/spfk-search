// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation

/// Brute-force cosine search over a contiguous row-major matrix of vectors, one row per file.
///
/// Searching is O(rows × dimension) and checks for cancellation once per chunk of ``chunkRows``
/// rows. Rows built from half-precision values stay in half precision, converted a chunk at a time
/// while searching, so the index holds half the memory and never a full 32-bit copy.
public struct SimilarityIndex: Sendable {
    /// A row and its cosine to the query, in [-1, 1].
    public struct Match: Sendable, Hashable {
        public let row: Int
        public let score: Float
    }

    enum Storage: Sendable {
        /// Every row unit length.
        case float32([Float])
        /// Half-precision bit patterns, as given; ``SimilarityIndex/rowScales`` normalizes them.
        case float16([UInt16])
    }

    public let dimension: Int
    public let count: Int

    /// Row-major, `count × dimension`.
    let storage: Storage

    /// The reciprocal of each half-precision row's length; empty for 32-bit rows, which are stored
    /// normalized.
    let rowScales: [Float]

    static let chunkRows = 4096

    /// - Parameter rows: `count × dimension` values, row-major.
    /// - Throws: ``SimilarityError/dimensionMismatch(expected:actual:)`` when the last row is short,
    ///   ``SimilarityError/invalidRow(_:)`` for a zero or non-finite row.
    public init(dimension: Int, rows: consuming [Float]) throws {
        count = try Self.rowCount(values: rows.count, dimension: dimension)

        var matrix = consume rows
        try Self.normalizeRows(&matrix, dimension: dimension)

        self.dimension = dimension
        storage = .float32(matrix)
        rowScales = []
    }

    /// Rows stored as IEEE 754 half-precision bit patterns, kept in that form. Converted with vImage,
    /// which works on every architecture where Swift's `Float16` does not.
    public init(dimension: Int, float16Bits: [UInt16]) throws {
        count = try Self.rowCount(values: float16Bits.count, dimension: dimension)
        self.dimension = dimension
        storage = .float16(float16Bits)
        rowScales = try Self.reciprocalLengths(float16Bits, dimension: dimension)
    }

    private static func rowCount(values: Int, dimension: Int) throws -> Int {
        guard dimension > 0 else { throw SimilarityError.empty }

        let remainder = values % dimension
        guard remainder == 0 else { throw SimilarityError.dimensionMismatch(expected: dimension, actual: remainder) }

        return values / dimension
    }

    /// The `limit` rows nearest `query`, best first; equal scores list the earlier row first.
    ///
    /// - Parameters:
    ///   - centered: Subtract the mean of the rows searched from them and the query before
    ///     comparing, which discounts what every row has in common.
    ///   - center: Subtract this instead, whatever `centered` says: ``mean()`` gives a row the
    ///     same score whichever rows are searched with it.
    ///   - rows: Search only these rows; `nil` searches all. Rows outside the index are ignored.
    /// - Throws: ``SimilarityError`` for a query or center of another dimension, `CancellationError`.
    public func nearest(
        to query: SimilarityVector,
        limit: Int,
        centered: Bool = false,
        center: [Float]? = nil,
        rows: [Int]? = nil
    ) throws -> [Match] {
        try nearest(to: [query], limit: limit, centered: centered, center: center, rows: rows)
    }

    /// The `limit` rows nearest the mean of `queries`.
    public func nearest(
        to queries: [SimilarityVector],
        limit: Int,
        centered: Bool = false,
        center: [Float]? = nil,
        rows: [Int]? = nil
    ) throws -> [Match] {
        guard queries.isEmpty == false else { throw SimilarityError.empty }

        let query = queries.count == 1 ? queries[0] : try SimilarityVector(averaging: queries)

        guard query.dimension == dimension else {
            throw SimilarityError.dimensionMismatch(expected: dimension, actual: query.dimension)
        }
        if let center, center.count != dimension {
            throw SimilarityError.dimensionMismatch(expected: dimension, actual: center.count)
        }
        guard limit > 0, count > 0 else { return [] }

        let candidates = rows.map(candidates)
        if let candidates, candidates.isEmpty { return [] }

        let scores = centered || center != nil
            ? try centeredScores(query.values, mean: center ?? meanRow(candidates: candidates))
            : try scores(query.values)

        return Self.best(scores, limit: limit, candidates: candidates)
    }
}
