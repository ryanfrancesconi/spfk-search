// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation

extension SimilarityIndex {
    /// Scales every row of `matrix` to unit length.
    ///
    /// - Throws: ``SimilarityError/invalidRow(_:)`` for a row whose sum of squares is zero or not
    ///   finite, which is any row holding a NaN or an infinity.
    static func normalizeRows(_ matrix: inout [Float], dimension: Int) throws {
        let count = matrix.count / dimension

        try matrix.withUnsafeMutableBufferPointer { matrix in
            guard let base = matrix.baseAddress else { return }

            for row in 0 ..< count {
                let values = base + row * dimension
                var sumOfSquares: Float = 0
                vDSP_svesq(values, 1, &sumOfSquares, vDSP_Length(dimension))

                guard sumOfSquares.isFinite, sumOfSquares > 0 else { throw SimilarityError.invalidRow(row) }

                var scale = 1 / sumOfSquares.squareRoot()
                vDSP_vsmul(values, 1, &scale, values, 1, vDSP_Length(dimension))
            }
        }
    }

    /// `1 / |row|` for each half-precision row, a chunk at a time.
    ///
    /// - Throws: ``SimilarityError/invalidRow(_:)`` as ``normalizeRows(_:dimension:)`` does.
    static func reciprocalLengths(_ bits: [UInt16], dimension: Int) throws -> [Float] {
        let count = bits.count / dimension
        var scales = [Float](repeating: 0, count: count)
        var chunk = [Float](repeating: 0, count: min(count, chunkRows) * dimension)

        try bits.withUnsafeBufferPointer { bits in
            guard let base = bits.baseAddress else { return }

            for start in stride(from: 0, to: count, by: chunkRows) {
                let rows = min(chunkRows, count - start)
                try convert(base + start * dimension, values: rows * dimension, into: &chunk)

                try chunk.withUnsafeBufferPointer { chunk in
                    guard let values = chunk.baseAddress else { return }

                    for row in 0 ..< rows {
                        var sumOfSquares: Float = 0
                        vDSP_svesq(values + row * dimension, 1, &sumOfSquares, vDSP_Length(dimension))

                        guard sumOfSquares.isFinite, sumOfSquares > 0 else { throw SimilarityError.invalidRow(start + row) }
                        scales[start + row] = 1 / sumOfSquares.squareRoot()
                    }
                }
            }
        }

        return scales
    }

    /// Converts `values` half-precision values at `source` into the front of `destination`.
    static func convert(_ source: UnsafePointer<UInt16>, values: Int, into destination: inout [Float]) throws {
        let error = destination.withUnsafeMutableBufferPointer { destination in
            // vImage reads the source through a mutable pointer but does not write it.
            var source = vImage_Buffer(
                data: UnsafeMutableRawPointer(mutating: source), height: 1, width: vImagePixelCount(values),
                rowBytes: values * MemoryLayout<UInt16>.stride
            )
            var destination = vImage_Buffer(
                data: destination.baseAddress, height: 1, width: vImagePixelCount(values),
                rowBytes: values * MemoryLayout<Float>.stride
            )
            return vImageConvert_Planar16FtoPlanarF(&source, &destination, vImage_Flags(kvImageNoFlags))
        }

        guard error == kvImageNoError else { throw SimilarityError.nonFinite }
    }
}

// MARK: - Selection

extension SimilarityIndex {
    /// The `limit` best of `scores` as matches, best first, ties to the earlier row. A bounded heap,
    /// so O(rows × log limit).
    ///
    /// - Parameter candidates: The rows to choose from, each once; `nil` for every row.
    static func best(_ scores: [Float], limit: Int, candidates: [Int]? = nil) -> [Match] {
        if let candidates {
            return best(scores, limit: limit, rows: candidates)
        }
        return best(scores, limit: limit, rows: scores.indices)
    }

    private static func best(_ scores: [Float], limit: Int, rows: some Collection<Int>) -> [Match] {
        func isBetter(_ a: Int, _ b: Int) -> Bool {
            scores[a] != scores[b] ? scores[a] > scores[b] : a < b
        }

        guard limit < rows.count else {
            return rows.sorted(by: isBetter).map { Match(row: $0, score: scores[$0]) }
        }

        // A heap of the best seen so far, whose root is the worst of them.
        var heap = [Int]()
        heap.reserveCapacity(limit)

        func siftUp(_ child: Int) {
            var child = child
            while child > 0 {
                let parent = (child - 1) / 2
                guard isBetter(heap[parent], heap[child]) else { return }
                heap.swapAt(parent, child)
                child = parent
            }
        }

        func siftDown() {
            var parent = 0
            while true {
                var worst = parent
                for child in (2 * parent + 1) ... (2 * parent + 2) where child < heap.count && isBetter(heap[worst], heap[child]) {
                    worst = child
                }
                guard worst != parent else { return }
                heap.swapAt(parent, worst)
                parent = worst
            }
        }

        for row in rows {
            if heap.count < limit {
                heap.append(row)
                siftUp(heap.count - 1)
            } else if isBetter(row, heap[0]) {
                heap[0] = row
                siftDown()
            }
        }

        return heap.sorted(by: isBetter).map { Match(row: $0, score: scores[$0]) }
    }
}
