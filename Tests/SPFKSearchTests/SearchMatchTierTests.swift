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
            #expect(higher.band.lowerBound > lower.score(quality: 1), "\(higher) overlaps \(lower)")
        }
    }

    @Test func tiersRankInTheOrderResultsAreListed() {
        let order: [SearchMatchTier] = [.literal, .inflection, .curatedSynonym, .embeddedSynonym, .nearSpelling]

        #expect(SearchMatchTier.allCases.sorted(by: >) == order)

        for (higher, lower) in zip(order, order.dropFirst()) {
            #expect(higher.band.lowerBound > lower.band.upperBound, "\(higher) overlaps \(lower)")
        }
    }

    /// A scorer result is a literal score as it stands, so none may fall below the literal band.
    @Test func theScorersThresholdIsInsideTheLiteralBand() {
        #expect(SearchMatchTier.literal.band.contains(QuerySearch.defaultConfig.minScore))
    }

    @Test func onlyTheSynonymTiersAreRelated() {
        #expect(SearchMatchTier.allCases.filter(\.isRelated) == [.curatedSynonym, .embeddedSynonym])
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

    @Test func literalScorePassesThrough() {
        for value: UnitInterval in [0.7, 0.83, 1] {
            #expect(SearchMatchTier.literal.score(quality: value) == value)
        }
    }

    @Test(arguments: [SearchMatchTier.inflection, .curatedSynonym, .embeddedSynonym, .nearSpelling])
    func inferredScoresStayInsideTheirBand(tier: SearchMatchTier) {
        #expect(tier.score(quality: 0) == tier.band.lowerBound)
        #expect(tier.score(quality: 1) == tier.band.upperBound)

        var previous = tier.score(quality: 0)

        for step in 1 ... 20 {
            let next = tier.score(quality: UnitInterval(step) / 20)
            #expect(next >= previous)
            #expect(tier.band.contains(next))
            previous = next
        }
    }
}
