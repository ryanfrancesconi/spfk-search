// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.keywordTools))
final class ContentKeywordScorerTests {
    // Against `query` (axis 0), at scale 10 and bias -5: a and e 5, b 2.07, c and d -5.
    let vocabulary: ContentKeywordVocabulary
    let query: SimilarityVector

    init() throws {
        vocabulary = try ContentKeywordVocabulary(
            id: SimilarityProviderID(identifier: "test", version: "1"),
            words: ["a", "b", "c", "d", "e"],
            vectors: [
                SimilarityVector([1, 0, 0, 0]),
                SimilarityVector([1, 1, 0, 0]),
                SimilarityVector([0, 1, 0, 0]),
                SimilarityVector([0, 0, 1, 0]),
                SimilarityVector([1, 0, 0, 0]),
            ]
        )
        query = try SimilarityVector([1, 0, 0, 0])
    }

    func keywords(floor: Float, limit: Int = 10) throws -> [String] {
        try ContentKeywordScorer(vocabulary: vocabulary, rule: ContentKeywordRule(scale: 10, bias: -5, floor: floor, limit: limit))
            .keywords(for: query)
    }

    @Test func bestFirstWithTiesInListOrder() throws {
        #expect(try keywords(floor: -10) == ["a", "e", "b", "c", "d"])
    }

    @Test func floorIsInclusive() throws {
        #expect(try keywords(floor: -5) == ["a", "e", "b", "c", "d"])
        #expect(try keywords(floor: -4.9) == ["a", "e", "b"])
        #expect(try keywords(floor: 3) == ["a", "e"])
    }

    @Test func limitKeepsTheBest() throws {
        #expect(try keywords(floor: -10, limit: 3) == ["a", "e", "b"])
        #expect(try keywords(floor: -10, limit: 0).isEmpty)
    }

    @Test func emptyWhenEveryWordIsUnderTheFloor() throws {
        #expect(try keywords(floor: 5.1).isEmpty)
    }

    @Test func wrongDimensionThrows() throws {
        let scorer = ContentKeywordScorer(vocabulary: vocabulary, rule: ContentKeywordRule(scale: 10, bias: -5))
        let vector = try SimilarityVector([1, 0, 0])

        #expect(throws: SimilarityError.dimensionMismatch(expected: 4, actual: 3)) {
            try scorer.keywords(for: vector)
        }
    }

    @Test func vocabularyRejectsAVectorCountUnlikeItsWords() throws {
        #expect(throws: SimilarityError.countMismatch(expected: 2, actual: 1)) {
            try ContentKeywordVocabulary(id: self.vocabulary.id, words: ["a", "b"], vectors: [self.query])
        }
    }
}
