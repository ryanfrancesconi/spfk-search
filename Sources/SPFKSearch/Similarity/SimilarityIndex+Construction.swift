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

    static func floats(fromFloat16Bits bits: [UInt16]) throws -> [Float] {
        var floats = [Float](repeating: 0, count: bits.count)
        guard bits.isEmpty == false else { return floats }

        var bits = bits
        let error = bits.withUnsafeMutableBufferPointer { source in
            floats.withUnsafeMutableBufferPointer { destination in
                var source = vImage_Buffer(
                    data: source.baseAddress, height: 1, width: vImagePixelCount(source.count),
                    rowBytes: source.count * MemoryLayout<UInt16>.stride
                )
                var destination = vImage_Buffer(
                    data: destination.baseAddress, height: 1, width: vImagePixelCount(destination.count),
                    rowBytes: destination.count * MemoryLayout<Float>.stride
                )
                return vImageConvert_Planar16FtoPlanarF(&source, &destination, vImage_Flags(kvImageNoFlags))
            }
        }

        guard error == kvImageNoError else { throw SimilarityError.nonFinite }
        return floats
    }
}

// MARK: - Selection

extension SimilarityIndex {
    /// The `limit` best of `scores` as matches, best first, ties to the earlier row. A bounded heap,
    /// so O(rows × log limit).
    static func best(_ scores: [Float], limit: Int) -> [Match] {
        func isBetter(_ a: Int, _ b: Int) -> Bool {
            scores[a] != scores[b] ? scores[a] > scores[b] : a < b
        }

        guard limit < scores.count else {
            return scores.indices.sorted(by: isBetter).map { Match(row: $0, score: scores[$0]) }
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

        for row in scores.indices {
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
