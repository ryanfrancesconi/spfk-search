// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Accelerate
import Foundation

/// The words of a vocabulary a ``ContentKeywordRule`` keeps for a file's vector.
public struct ContentKeywordScorer: Sendable {
    public let vocabulary: ContentKeywordVocabulary
    public let rule: ContentKeywordRule

    public init(vocabulary: ContentKeywordVocabulary, rule: ContentKeywordRule) {
        self.vocabulary = vocabulary
        self.rule = rule
    }

    /// The words at or above the rule's floor, best first, at most its limit. Equal scores keep
    /// the vocabulary's order.
    ///
    /// - Throws: ``SimilarityError/dimensionMismatch(expected:actual:)`` when `vector` is not in
    ///   the vocabulary's dimension.
    public func keywords(for vector: SimilarityVector) throws -> [String] {
        try scored(vector).map(\.word)
    }

    func scored(_ vector: SimilarityVector) throws -> [(word: String, logit: Float)] {
        let count = vocabulary.words.count
        let dimension = vocabulary.dimension

        guard vector.dimension == dimension else {
            throw SimilarityError.dimensionMismatch(expected: dimension, actual: vector.dimension)
        }
        guard rule.limit > 0, count > 0 else { return [] }

        var cosines = [Float](repeating: 0, count: count)
        // `count × dimension` · `dimension × 1`
        vDSP_mmul(vocabulary.rows, 1, vector.values, 1, &cosines, 1, vDSP_Length(count), 1, vDSP_Length(dimension))

        var kept: [(index: Int, logit: Float)] = []
        for (index, cosine) in cosines.enumerated() {
            let logit = rule.logit(cosine: cosine)
            if logit >= rule.floor { kept.append((index, logit)) }
        }

        kept.sort { $0.logit != $1.logit ? $0.logit > $1.logit : $0.index < $1.index }

        return kept.prefix(rule.limit).map { (vocabulary.words[$0.index], $0.logit) }
    }
}
