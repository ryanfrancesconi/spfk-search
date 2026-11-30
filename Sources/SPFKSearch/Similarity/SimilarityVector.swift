// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// A unit-length embedding of a file or a phrase, compared by cosine.
public struct SimilarityVector: Sendable, Hashable {
    public let values: [Float]

    public var dimension: Int { values.count }

    /// `values` scaled to unit length.
    ///
    /// - Throws: ``SimilarityError`` when `values` is empty, all zero or holds a non-finite value.
    public init(_ values: [Float]) throws {
        guard values.isEmpty == false else { throw SimilarityError.empty }
        guard values.allSatisfy(\.isFinite) else { throw SimilarityError.nonFinite }

        // Scaled by the largest magnitude first, so squaring cannot overflow.
        let largest = values.reduce(Float(0)) { max($0, abs($1)) }
        guard largest > 0 else { throw SimilarityError.zeroLength }

        let length = values.reduce(Double(0)) { sum, value in
            let scaled = Double(value / largest)
            return sum + scaled * scaled
        }.squareRoot()

        self.values = values.map { Float(Double($0 / largest) / length) }
    }

    /// The normalized mean of `vectors`, the query for a search by several at once.
    ///
    /// - Throws: ``SimilarityError`` when `vectors` is empty, of mixed dimension, or cancels to zero.
    public init(averaging vectors: [SimilarityVector]) throws {
        guard let first = vectors.first else { throw SimilarityError.empty }

        var sum = [Float](repeating: 0, count: first.dimension)

        for vector in vectors {
            guard vector.dimension == first.dimension else {
                throw SimilarityError.dimensionMismatch(expected: first.dimension, actual: vector.dimension)
            }
            for i in sum.indices { sum[i] += vector.values[i] }
        }

        let length = sum.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
        guard length > 1e-6 else { throw SimilarityError.zeroLength }

        try self.init(sum)
    }
}
