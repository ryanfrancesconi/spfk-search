// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKSearch
import Testing

struct SimilarityIndexTests {
    private func vector(_ values: [Float]) throws -> SimilarityVector {
        try SimilarityVector(values)
    }

    private func index(_ rows: [[Float]]) throws -> SimilarityIndex {
        try SimilarityIndex(dimension: rows.first?.count ?? 1, rows: rows.flatMap(\.self))
    }

    /// Cosine of every row to the query, in `Double`, centering as ``SimilarityIndex`` describes:
    /// the mean of the normalized rows is subtracted from them and from the query.
    private func referenceOrder(_ rows: [[Float]], query: [Float], centered: Bool) -> [(row: Int, score: Double)] {
        func unit(_ values: [Double]) -> [Double] {
            let length = values.reduce(0) { $0 + $1 * $1 }.squareRoot()
            return values.map { $0 / length }
        }

        var normalized = rows.map { unit($0.map(Double.init)) }
        var q = unit(query.map(Double.init))

        if centered {
            let mean = (0 ..< q.count).map { column in normalized.reduce(0) { $0 + $1[column] } / Double(rows.count) }
            normalized = normalized.map { zip($0, mean).map { $0 - $1 } }
            q = zip(q, mean).map { $0 - $1 }
        }

        let scored = normalized.enumerated().map { row, values in
            (row: row, score: zip(unit(values), unit(q)).reduce(0) { $0 + $1.0 * $1.1 })
        }

        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.row < $1.row }
    }

    // MARK: Ranking

    @Test func ranksRowsBestFirst() throws {
        let index = try index([[0, 1, 0], [0.8, 0.6, 0], [1, 0, 0], [-1, 0, 0]])
        let matches = try index.nearest(to: vector([1, 0, 0]), limit: 4)

        #expect(matches.map(\.row) == [2, 1, 0, 3])
        #expect(abs(matches[0].score - 1) < 1e-6)
        #expect(abs(matches[1].score - 0.8) < 1e-6)
        #expect(abs(matches[3].score + 1) < 1e-6)
    }

    @Test func equalScoresListTheEarlierRowFirst() throws {
        let index = try index([[0, 1], [1, 0], [0, 1], [1, 0], [0, 1]])

        #expect(try index.nearest(to: vector([1, 0]), limit: 5).map(\.row) == [1, 3, 0, 2, 4])
        #expect(try index.nearest(to: vector([1, 0]), limit: 3).map(\.row) == [1, 3, 0])
    }

    @Test func aLimitAboveTheCountReturnsEveryRow() throws {
        let index = try index([[1, 0], [0, 1], [1, 1]])

        #expect(try index.nearest(to: vector([1, 0]), limit: 200).map(\.row) == [0, 2, 1])
    }

    @Test func aLimitOfZeroOrAnEmptyIndexReturnsNothing() throws {
        let index = try index([[1, 0], [0, 1]])
        let empty = try SimilarityIndex(dimension: 2, rows: [])

        #expect(try index.nearest(to: vector([1, 0]), limit: 0).isEmpty)
        #expect(try empty.nearest(to: vector([1, 0]), limit: 10).isEmpty)
        #expect(empty.count == 0)
    }

    @Test func severalVectorsQueryByTheirMean() throws {
        let index = try index([[1, 0], [0, 1], [1, 1], [-1, -1]])
        let matches = try index.nearest(to: [vector([1, 0]), vector([0, 1])], limit: 4)

        #expect(matches.map(\.row) == [2, 0, 1, 3])
        #expect(abs(matches[0].score - 1) < 1e-6)
    }

    /// Spans several chunks, with the best rows scattered through them, so the top-K selection is
    /// merged across chunks. The angles sit where cosine is steep enough to separate every row.
    @Test func ranksAcrossChunks() throws {
        let count = 10000
        let place = (0 ..< count).map { ($0 * 7919) % count }
        let rows: [[Float]] = place.map { step in
            let angle = Float.pi / 4 + Float(step) * 1e-4
            return [cos(angle), sin(angle)]
        }
        let index = try index(rows)
        let matches = try index.nearest(to: vector([1, 0]), limit: 200)
        let expected = (0 ..< count).sorted { place[$0] < place[$1] }.prefix(200)

        #expect(matches.map(\.row) == Array(expected))
    }

    // MARK: Centering

    private let centeringRows: [[Float]] = [
        [1, 0.2, 0, 0],
        [1, 0, 0.3, 0],
        [1, 0, 0, 0.25],
        [0.9, 0.3, 0.1, 0],
        [1, 0.1, 0.1, 0.1],
        [0.2, 1, 0, 0],
    ]

    private let centeringQuery: [Float] = [1, 0.05, 0.05, 0.05]

    @Test(arguments: [false, true])
    func scoresAreTheCosineOfTheRowsAsSearched(centered: Bool) throws {
        let index = try index(centeringRows)
        let matches = try index.nearest(to: vector(centeringQuery), limit: 6, centered: centered)
        let expected = referenceOrder(centeringRows, query: centeringQuery, centered: centered)

        #expect(matches.map(\.row) == expected.map(\.row))

        for (match, reference) in zip(matches, expected) {
            #expect(abs(Double(match.score) - reference.score) < 1e-4, "row \(match.row)")
        }
    }

    @Test func centeringReordersRowsSharingAComponent() throws {
        let index = try index(centeringRows)
        let plain = try index.nearest(to: vector(centeringQuery), limit: 6).map(\.row)
        let centered = try index.nearest(to: vector(centeringQuery), limit: 6, centered: true).map(\.row)

        #expect(plain != centered)
    }

    // MARK: Rejection

    @Test func rejectsAQueryOfAnotherDimension() throws {
        let index = try index([[1, 0, 0], [0, 1, 0]])

        #expect(throws: SimilarityError.dimensionMismatch(expected: 3, actual: 2)) {
            try index.nearest(to: vector([1, 0]), limit: 2)
        }
    }

    @Test func rejectsAnEmptyQuery() throws {
        let index = try index([[1, 0], [0, 1]])

        #expect(throws: SimilarityError.empty) { try index.nearest(to: [SimilarityVector](), limit: 2) }
    }

    @Test func rejectsRowsThatDoNotFillTheDimension() {
        #expect(throws: SimilarityError.dimensionMismatch(expected: 3, actual: 1)) {
            try SimilarityIndex(dimension: 3, rows: [1, 0, 0, 1])
        }
    }

    @Test(arguments: [[Float](arrayLiteral: 1, 0, 0, 0), [1, 0, .nan, 1], [1, 0, .infinity, 0]])
    func rejectsARowThatCannotBeNormalized(rows: [Float]) {
        #expect(throws: SimilarityError.invalidRow(1)) { try SimilarityIndex(dimension: 2, rows: rows) }
    }

    // MARK: 16-bit rows

    @Test func buildsFromHalfPrecisionRows() throws {
        // IEEE 754 binary16: 0x3C00 is 1, 0x4000 is 2, 0xBC00 is -1.
        let index = try SimilarityIndex(dimension: 2, float16Bits: [0x3C00, 0, 0, 0x4000, 0xBC00, 0])
        let matches = try index.nearest(to: vector([1, 0]), limit: 3)

        #expect(index.count == 3)
        #expect(matches.map(\.row) == [0, 1, 2])
        #expect(abs(matches[0].score - 1) < 1e-6)
        #expect(abs(matches[1].score) < 1e-6)
    }

    @Test func rejectsAHalfPrecisionNaN() {
        #expect(throws: SimilarityError.invalidRow(0)) {
            try SimilarityIndex(dimension: 2, float16Bits: [0x7E00, 0x3C00])
        }
    }

    // MARK: Cancellation

    @Test func aCancelledSearchThrows() async throws {
        let index = try index((0 ..< 10000).map { [Float($0 % 7) + 1, 1] })
        let query = try vector([1, 0])

        let outcome = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return Result { try index.nearest(to: query, limit: 10) }
        }.value

        #expect(throws: CancellationError.self) { try outcome.get() }
    }
}
