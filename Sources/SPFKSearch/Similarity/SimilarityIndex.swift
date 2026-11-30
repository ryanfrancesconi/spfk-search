// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation

/// Brute-force cosine search over a contiguous row-major matrix of vectors, one row per file.
///
/// Rows are normalized at construction, so an uncentered score is a dot product. Searching is
/// O(rows × dimension) and checks for cancellation once per chunk of ``chunkRows`` rows.
public struct SimilarityIndex: Sendable {
    /// A row and its cosine to the query, in [-1, 1].
    public struct Match: Sendable, Hashable {
        public let row: Int
        public let score: Float
    }

    public let dimension: Int
    public let count: Int

    /// Row-major, `count × dimension`, every row unit length.
    let matrix: [Float]

    static let chunkRows = 4096

    /// - Parameter rows: `count × dimension` values, row-major.
    /// - Throws: ``SimilarityError/dimensionMismatch(expected:actual:)`` when the last row is short,
    ///   ``SimilarityError/invalidRow(_:)`` for a zero or non-finite row.
    public init(dimension: Int, rows: consuming [Float]) throws {
        guard dimension > 0 else { throw SimilarityError.empty }

        let remainder = rows.count % dimension
        guard remainder == 0 else { throw SimilarityError.dimensionMismatch(expected: dimension, actual: remainder) }

        count = rows.count / dimension

        var matrix = consume rows
        try Self.normalizeRows(&matrix, dimension: dimension)

        self.dimension = dimension
        self.matrix = matrix
    }

    /// Rows stored as IEEE 754 half-precision bit patterns, converted with vImage, which works on
    /// every architecture where Swift's `Float16` does not.
    public init(dimension: Int, float16Bits: [UInt16]) throws {
        try self.init(dimension: dimension, rows: Self.floats(fromFloat16Bits: float16Bits))
    }

    /// The `limit` rows nearest `query`, best first; equal scores list the earlier row first.
    ///
    /// - Parameter centered: Subtract the mean of the rows from the rows and the query before
    ///   comparing, which discounts what every row has in common.
    /// - Throws: ``SimilarityError`` for a query of another dimension, `CancellationError`.
    public func nearest(to query: SimilarityVector, limit: Int, centered: Bool = false) throws -> [Match] {
        try nearest(to: [query], limit: limit, centered: centered)
    }

    /// The `limit` rows nearest the mean of `queries`.
    public func nearest(to queries: [SimilarityVector], limit: Int, centered: Bool = false) throws -> [Match] {
        guard queries.isEmpty == false else { throw SimilarityError.empty }

        let query = queries.count == 1 ? queries[0] : try SimilarityVector(averaging: queries)

        guard query.dimension == dimension else {
            throw SimilarityError.dimensionMismatch(expected: dimension, actual: query.dimension)
        }
        guard limit > 0, count > 0 else { return [] }

        let scores = centered ? try centeredScores(query.values) : try scores(query.values)
        return Self.best(scores, limit: limit)
    }

    // MARK: - Scoring

    private func scores(_ query: [Float]) throws -> [Float] {
        var scores = [Float](repeating: 0, count: count)

        try forEachChunk { start, rows, chunk in
            scores.withUnsafeMutableBufferPointer { scores in
                guard let scores = scores.baseAddress else { return }
                // `chunk × dimension` · `dimension × 1`
                vDSP_mmul(chunk, 1, query, 1, scores + start, 1, vDSP_Length(rows), 1, vDSP_Length(dimension))
            }
        }

        return scores
    }

    /// The cosine of `r - m` and `q - m` for mean row `m`, from one pass computing `r·(q - m)` and
    /// `r·m`: `|r - m|² = 1 - 2 r·m + |m|²` because every row is unit length.
    private func centeredScores(_ query: [Float]) throws -> [Float] {
        let mean = try meanRow()
        let shifted = zip(query, mean).map { $0 - $1 }
        let shiftedLength = vectorLength(shifted)
        let meanDotShifted = vDSP.dot(mean, shifted)
        let meanSquared = vDSP.dot(mean, mean)

        guard shiftedLength > 0 else { return [Float](repeating: 0, count: count) }

        // `dimension × 2`, row-major: column 0 is `q - m`, column 1 is `m`.
        var columns = [Float](repeating: 0, count: dimension * 2)
        for i in 0 ..< dimension {
            columns[i * 2] = shifted[i]
            columns[i * 2 + 1] = mean[i]
        }

        var scores = [Float](repeating: 0, count: count)
        var products = [Float](repeating: 0, count: Self.chunkRows * 2)

        try forEachChunk { start, rows, chunk in
            vDSP_mmul(chunk, 1, columns, 1, &products, 1, vDSP_Length(rows), 2, vDSP_Length(dimension))

            for row in 0 ..< rows {
                let rowDotShifted = products[row * 2]
                let rowDotMean = products[row * 2 + 1]
                let centeredLength = max(1 - 2 * rowDotMean + meanSquared, 0).squareRoot()

                scores[start + row] = centeredLength > 0
                    ? (rowDotShifted - meanDotShifted) / (centeredLength * shiftedLength)
                    : 0
            }
        }

        return scores
    }

    private func meanRow() throws -> [Float] {
        var sum = [Float](repeating: 0, count: dimension)
        var partial = [Float](repeating: 0, count: dimension)
        let ones = [Float](repeating: 1, count: Self.chunkRows)

        try forEachChunk { _, rows, chunk in
            // `1 × chunk` · `chunk × dimension`
            vDSP_mmul(ones, 1, chunk, 1, &partial, 1, 1, vDSP_Length(dimension), vDSP_Length(rows))
            vDSP.add(sum, partial, result: &sum)
        }

        return vDSP.divide(sum, Float(count))
    }

    /// Calls `body` with each chunk's first row, its row count and its first value.
    private func forEachChunk(_ body: (_ start: Int, _ rows: Int, _ chunk: UnsafePointer<Float>) -> Void) throws {
        try matrix.withUnsafeBufferPointer { matrix in
            guard let base = matrix.baseAddress else { return }

            for start in stride(from: 0, to: count, by: Self.chunkRows) {
                try Task.checkCancellation()
                body(start, min(Self.chunkRows, count - start), base + start * dimension)
            }
        }
    }

    private func vectorLength(_ values: [Float]) -> Float {
        vDSP.sumOfSquares(values).squareRoot()
    }
}
