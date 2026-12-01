// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation

extension SimilarityIndex {
    /// `rows` inside the index, each once, ascending.
    func candidates(_ rows: [Int]) -> [Int] {
        var member = [Bool](repeating: false, count: count)
        for row in rows where row >= 0 && row < count {
            member[row] = true
        }
        return member.indices.filter { member[$0] }
    }

    func scores(_ query: [Float]) throws -> [Float] {
        var scores = [Float](repeating: 0, count: count)

        try scores.withUnsafeMutableBufferPointer { scores in
            guard let scores = scores.baseAddress else { return }

            try forEachChunk { start, rows, chunk, scale in
                let out = scores + start
                // `chunk × dimension` · `dimension × 1`
                vDSP_mmul(chunk, 1, query, 1, out, 1, vDSP_Length(rows), 1, vDSP_Length(dimension))
                if let scale { vDSP_vmul(out, 1, scale, 1, out, 1, vDSP_Length(rows)) }
            }
        }

        return scores
    }

    /// The cosine of `r - m` and `q - m` for mean row `m`, from one pass computing `r·(q - m)` and
    /// `r·m`: `|r - m|² = 1 - 2 r·m + |m|²` because every row is unit length once scaled.
    ///
    func centeredScores(_ query: [Float], mean: [Float]) throws -> [Float] {
        let shifted = zip(query, mean).map { $0 - $1 }
        let shiftedLength = vDSP.sumOfSquares(shifted).squareRoot()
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

        try forEachChunk { start, rows, chunk, scale in
            vDSP_mmul(chunk, 1, columns, 1, &products, 1, vDSP_Length(rows), 2, vDSP_Length(dimension))

            for row in 0 ..< rows {
                let rowScale = scale?[row] ?? 1
                let rowDotShifted = products[row * 2] * rowScale
                let rowDotMean = products[row * 2 + 1] * rowScale
                let centeredLength = max(1 - 2 * rowDotMean + meanSquared, 0).squareRoot()

                scores[start + row] = centeredLength > 0
                    ? (rowDotShifted - meanDotShifted) / (centeredLength * shiftedLength)
                    : 0
            }
        }

        return scores
    }

    /// The mean of every row at unit length, a `center` for ``nearest(to:limit:centered:center:rows:)``.
    /// O(rows × dimension).
    ///
    /// - Throws: ``SimilarityError/empty`` for an index with no rows, `CancellationError`.
    public func mean() throws -> [Float] {
        guard count > 0 else { throw SimilarityError.empty }
        return try meanRow(candidates: nil)
    }

    /// The mean of the unit rows among `candidates`, every row for `nil`, as a weighted sum: each
    /// row's weight is its scale, or zero outside `candidates`.
    func meanRow(candidates: [Int]?) throws -> [Float] {
        var weights: [Float]
        if let candidates {
            weights = [Float](repeating: 0, count: count)
            for row in candidates {
                weights[row] = rowScales.isEmpty ? 1 : rowScales[row]
            }
        } else {
            weights = rowScales.isEmpty ? [Float](repeating: 1, count: count) : rowScales
        }

        var sum = [Float](repeating: 0, count: dimension)
        var partial = [Float](repeating: 0, count: dimension)

        try weights.withUnsafeBufferPointer { weights in
            guard let weights = weights.baseAddress else { return }

            try forEachChunk { start, rows, chunk, _ in
                // `1 × chunk` · `chunk × dimension`
                vDSP_mmul(weights + start, 1, chunk, 1, &partial, 1, 1, vDSP_Length(dimension), vDSP_Length(rows))
                vDSP.add(sum, partial, result: &sum)
            }
        }

        return vDSP.divide(sum, Float(candidates?.count ?? count))
    }

    /// Calls `body` with each chunk's first row, its row count, its first value as 32-bit floats,
    /// and the scale making each of its rows unit length, `nil` when they already are.
    func forEachChunk(
        _ body: (_ start: Int, _ rows: Int, _ chunk: UnsafePointer<Float>, _ scale: UnsafePointer<Float>?) -> Void
    ) throws {
        switch storage {
        case let .float32(matrix):
            try matrix.withUnsafeBufferPointer { matrix in
                guard let base = matrix.baseAddress else { return }

                for start in stride(from: 0, to: count, by: Self.chunkRows) {
                    try Task.checkCancellation()
                    body(start, min(Self.chunkRows, count - start), base + start * dimension, nil)
                }
            }

        case let .float16(bits):
            var chunk = [Float](repeating: 0, count: min(count, Self.chunkRows) * dimension)

            try bits.withUnsafeBufferPointer { bits in
                try rowScales.withUnsafeBufferPointer { scales in
                    guard let base = bits.baseAddress, let scales = scales.baseAddress else { return }

                    for start in stride(from: 0, to: count, by: Self.chunkRows) {
                        try Task.checkCancellation()
                        let rows = min(Self.chunkRows, count - start)
                        try Self.convert(base + start * dimension, values: rows * dimension, into: &chunk)

                        chunk.withUnsafeBufferPointer { chunk in
                            guard let values = chunk.baseAddress else { return }
                            body(start, rows, values, scales + start)
                        }
                    }
                }
            }
        }
    }
}
