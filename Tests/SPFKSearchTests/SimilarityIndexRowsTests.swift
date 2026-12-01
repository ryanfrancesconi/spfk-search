// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation
import SPFKSearch
import Testing

/// Ranking from half-precision rows, and ranking restricted to some of the rows.
struct SimilarityIndexRowsTests {
    /// Small integers, which half precision holds exactly, over enough rows for three chunks.
    private func integerRows(count: Int, dimension: Int) -> [Float] {
        (0 ..< count * dimension).map { Float(($0 * 7919 + $0 / dimension * 31) % 13) + 1 }
    }

    private func halfBits(_ floats: [Float]) -> [UInt16] {
        var floats = floats
        var bits = [UInt16](repeating: 0, count: floats.count)
        floats.withUnsafeMutableBufferPointer { source in
            bits.withUnsafeMutableBufferPointer { destination in
                var source = vImage_Buffer(data: source.baseAddress, height: 1, width: vImagePixelCount(source.count), rowBytes: source.count * 4)
                var destination = vImage_Buffer(data: destination.baseAddress, height: 1, width: vImagePixelCount(destination.count), rowBytes: destination.count * 2)
                _ = vImageConvert_PlanarFtoPlanar16F(&source, &destination, vImage_Flags(kvImageNoFlags))
            }
        }
        return bits
    }

    private func scoresByRow(_ index: SimilarityIndex, _ query: SimilarityVector, centered: Bool, rows: [Int]? = nil) throws -> [Int: Float] {
        let matches = try index.nearest(to: query, limit: index.count, centered: centered, rows: rows)
        return Dictionary(uniqueKeysWithValues: matches.map { ($0.row, $0.score) })
    }

    private let query: [Float] = [3, 1, 4, 1, 5, 9, 2, 6]

    @Test(arguments: [false, true])
    func halfPrecisionRowsScoreAsTheirFloatValues(centered: Bool) throws {
        let dimension = 8
        let floats = integerRows(count: 9000, dimension: dimension)
        let full = try SimilarityIndex(dimension: dimension, rows: floats)
        let half = try SimilarityIndex(dimension: dimension, float16Bits: halfBits(floats))
        let query = try SimilarityVector(query)

        let expected = try scoresByRow(full, query, centered: centered)
        let actual = try scoresByRow(half, query, centered: centered)

        #expect(half.count == 9000)
        #expect(actual.count == expected.count)
        for (row, score) in expected {
            #expect(abs((actual[row] ?? .nan) - score) < 1e-5, "row \(row)")
        }
    }

    @Test(arguments: [false, true], [false, true])
    func restrictedRowsRankAsAnIndexOfThoseRowsAlone(centered: Bool, halfPrecision: Bool) throws {
        let dimension = 8
        let floats = integerRows(count: 9000, dimension: dimension)
        let subset = Array(stride(from: 3, to: 9000, by: 2))
        let subsetFloats = subset.flatMap { floats[$0 * dimension ..< ($0 + 1) * dimension] }

        let index = halfPrecision
            ? try SimilarityIndex(dimension: dimension, float16Bits: halfBits(floats))
            : try SimilarityIndex(dimension: dimension, rows: floats)
        let alone = try SimilarityIndex(dimension: dimension, rows: subsetFloats)
        let query = try SimilarityVector(query)

        let restricted = try scoresByRow(index, query, centered: centered, rows: subset)
        let expected = try scoresByRow(alone, query, centered: centered)

        #expect(restricted.count == subset.count)
        for (position, row) in subset.enumerated() {
            #expect(abs((restricted[row] ?? .nan) - (expected[position] ?? .infinity)) < 1e-5, "row \(row)")
        }
    }

    @Test(arguments: [false, true])
    func aGivenCenterScoresARowTheSameWhicheverRowsAreSearched(halfPrecision: Bool) throws {
        let dimension = 8
        let floats = integerRows(count: 9000, dimension: dimension)
        let subset = [3, 4100, 8999]

        let index = halfPrecision
            ? try SimilarityIndex(dimension: dimension, float16Bits: halfBits(floats))
            : try SimilarityIndex(dimension: dimension, rows: floats)
        let query = try SimilarityVector(query)
        let center = try index.mean()

        let everyRow = try index.nearest(to: query, limit: index.count, center: center)
        let all = Dictionary(uniqueKeysWithValues: everyRow.map { ($0.row, $0.score) })
        let centeredOnAll = try scoresByRow(index, query, centered: true)

        for row in subset {
            let alone = try #require(index.nearest(to: query, limit: 1, center: center, rows: [row]).first)
            let expected = try #require(all[row])

            #expect(abs(alone.score - expected) < 1e-5, "row \(row)")
            #expect(abs(expected - (centeredOnAll[row] ?? .nan)) < 1e-5, "the mean of every row is what centering all rows uses")
        }

        #expect(throws: SimilarityError.self) {
            try index.nearest(to: query, limit: 1, center: [0, 1])
        }
    }

    @Test func restrictedRankingIsBestFirstWithTiesToTheEarlierRow() throws {
        let index = try SimilarityIndex(dimension: 2, rows: [1, 0, 0, 1, 1, 0, 1, 1, 1, 0])

        let matches = try index.nearest(to: SimilarityVector([1, 0]), limit: 3, rows: [4, 1, 3, 2])

        #expect(matches.map(\.row) == [2, 4, 3])
    }

    @Test func rowsOutsideTheIndexAreIgnoredAndNoRowsFindNothing() throws {
        let index = try SimilarityIndex(dimension: 2, rows: [1, 0, 0, 1])
        let query = try SimilarityVector([1, 0])

        #expect(try index.nearest(to: query, limit: 5, rows: [1, 7, -1]).map(\.row) == [1])
        #expect(try index.nearest(to: query, limit: 5, rows: []).isEmpty)
    }
}
