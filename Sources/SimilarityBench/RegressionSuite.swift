// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation
import SPFKBench
import SPFKSearch

// A fixed set of searches, written as JSON for comparison against a stored baseline. A case id is
// never renamed and a case is never reshaped without starting a new baseline. A search case's
// count is the matches returned; a construction case's is the rows built.

enum RegressionSuite {
    private static let dimension = 768
    private static let rowCounts = [10000, 50000, 100_000]
    private static let limit = 200

    static func run() async -> RegressionRun {
        var run = RegressionRun(bench: "similarity")

        await run.calibrate(.start)

        for rows in rowCounts {
            await measure(rows: rows, into: &run)
        }

        await run.calibrate(.end)
        return run
    }

    private static func measure(rows: Int, into run: inout RegressionRun) async {
        let size = "\(rows / 1000)k-\(dimension)"
        let searchIDs = ["top\(limit).\(size)", "top\(limit).\(size)-centered"]
        let constructID = "construct.\(size)-float16"

        let bits: [UInt16]
        let query: SimilarityVector

        do {
            bits = try float16Bits(of: unitRows(rows, seed: 1))
            query = try SimilarityVector(unitRows(1, seed: 2))
        } catch {
            for id in searchIDs + [constructID] { run.fail(id, note: "setup failed: \(error)") }
            return
        }

        var index: SimilarityIndex?

        await run.measure(constructID, iterations: 5) {
            let built = try SimilarityIndex(dimension: dimension, float16Bits: bits)
            index = built
            return built.count
        }

        guard let index else {
            for id in searchIDs { run.fail(id, note: "construction failed") }
            return
        }

        for (id, centered) in zip(searchIDs, [false, true]) {
            await run.measure(id) {
                try index.nearest(to: query, limit: limit, centered: centered).count
            }
        }
    }

    // MARK: - Data

    /// `count × dimension` unit rows from a fixed-seed generator, uniform in [-1, 1] before
    /// normalizing.
    private static func unitRows(_ count: Int, seed: UInt64) -> [Float] {
        var state = seed &* 0x9E37_79B9_7F4A_7C15
        var values = [Float](repeating: 0, count: count * dimension)

        for i in values.indices {
            // xorshift64*
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            let next = state &* 0x2545_F491_4F6C_DD1D
            values[i] = Float(next >> 40) / Float(1 << 24) * 2 - 1
        }

        for row in 0 ..< count {
            let range = row * dimension ..< (row + 1) * dimension
            let length = vDSP.sumOfSquares(values[range]).squareRoot()
            for i in range { values[i] /= length }
        }

        return values
    }

    private static func float16Bits(of floats: [Float]) throws -> [UInt16] {
        var floats = floats
        var bits = [UInt16](repeating: 0, count: floats.count)

        let error = floats.withUnsafeMutableBufferPointer { source in
            bits.withUnsafeMutableBufferPointer { destination in
                var source = vImage_Buffer(
                    data: source.baseAddress, height: 1, width: vImagePixelCount(source.count),
                    rowBytes: source.count * MemoryLayout<Float>.stride
                )
                var destination = vImage_Buffer(
                    data: destination.baseAddress, height: 1, width: vImagePixelCount(destination.count),
                    rowBytes: destination.count * MemoryLayout<UInt16>.stride
                )
                return vImageConvert_PlanarFtoPlanar16F(&source, &destination, vImage_Flags(kvImageNoFlags))
            }
        }

        guard error == kvImageNoError else { throw BenchSetupError.conversion(error) }
        return bits
    }

    private enum BenchSetupError: Error {
        case conversion(vImage_Error)
    }
}
