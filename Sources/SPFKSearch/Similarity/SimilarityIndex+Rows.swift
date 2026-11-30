// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

extension SimilarityIndex {
    /// The vector held at `row`, or `nil` for a row outside the index.
    public func vector(at row: Int) throws -> SimilarityVector? {
        guard row >= 0, row < count else { return nil }

        let start = row * dimension

        switch storage {
        case let .float32(values):
            return try SimilarityVector(Array(values[start ..< start + dimension]))

        case let .float16(bits):
            var values = [Float](repeating: 0, count: dimension)

            try bits.withUnsafeBufferPointer { bits in
                guard let base = bits.baseAddress else { return }
                try Self.convert(base + start, values: dimension, into: &values)
            }

            return try SimilarityVector(values)
        }
    }
}
