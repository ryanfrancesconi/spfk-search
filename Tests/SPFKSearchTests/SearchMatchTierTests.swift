// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKSearch
import SPFKTesting
import Testing

@Suite(.tags(.synonyms))
struct SearchMatchTierTests {
    /// Every tier's floor sits above everything the tier below it can score, so the score alone
    /// says which way an element was reached.
    @Test func bandsNeverOverlap() {
        let tiers = SearchMatchTier.allCases.sorted(by: >)

        for (higher, lower) in zip(tiers, tiers.dropFirst()) {
            #expect(higher.band.lowerBound > lower.band.upperBound, "\(higher) overlaps \(lower)")
        }
    }

    @Test func tiersRankInTheOrderResultsAreListed() {
        let order: [SearchMatchTier] = [
            .literal, .inflection, .curatedSynonym, .embeddedSynonym, .content, .similarity, .nearSpelling,
        ]

        #expect(SearchMatchTier.allCases.sorted(by: >) == order)

        for (higher, lower) in zip(order, order.dropFirst()) {
            #expect(higher.band.lowerBound > lower.band.upperBound, "\(higher) overlaps \(lower)")
        }
    }

    /// A content match counts as related; a match by similarity to a reference does not.
    @Test func theSynonymAndContentTiersAreRelated() {
        #expect(SearchMatchTier.allCases.filter(\.isRelated) == [.curatedSynonym, .embeddedSynonym, .content])
    }

    /// Rank 0 scores best, every rank stays in the band, and no two ranks tie.
    @Test(arguments: [SearchMatchTier.content, .similarity])
    func aRankedMatchScoresByRank(tier: SearchMatchTier) {
        for count in [1, 2, 50, 200] {
            let scores = (0 ..< count).map { tier.score(rank: $0, of: count) }

            #expect(scores == scores.sorted(by: >))
            #expect(Set(scores).count == count)
            #expect(scores.allSatisfy(tier.band.contains))
        }
    }

    /// Level decides first and the filename breaks a tie within a level, in every tier.
    @Test(arguments: SearchMatchTier.allCases)
    func aMatchScoresByLevelThenFilename(tier: SearchMatchTier) {
        let levels: [MatchLevel] = [.insideWord, .wordStart, .phrase, .wholeField]
        let ascending = levels.flatMap { level in
            [false, true].map { tier.score(level: level, inFilename: $0) }
        }

        #expect(ascending == ascending.sorted())
        #expect(Set(ascending).count == ascending.count)
        #expect(ascending.allSatisfy(tier.band.contains))
    }

    /// The worst match of a tier still outranks the best match of the tier below it.
    @Test func aMatchNeverOutranksABetterTier() {
        let tiers = SearchMatchTier.allCases.sorted(by: >)

        for (higher, lower) in zip(tiers, tiers.dropFirst()) {
            let worst = higher.score(level: .insideWord, inFilename: false)
            let best = lower.score(level: .wholeField, inFilename: true)
            #expect(worst > best, "\(higher) overlaps \(lower)")
        }
    }
}
