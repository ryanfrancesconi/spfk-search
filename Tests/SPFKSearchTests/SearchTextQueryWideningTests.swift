// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.synonyms))
struct SearchTextQueryWideningTests {
    private let expander = SynonymExpander(vocabulary: SynonymVocabulary(identifiers: ["bicycle", "motorcycle"]))

    private func terms(_ query: SearchTextQuery) -> [[String]] {
        query.groups.map { group in group.map { "\($0.text):\($0.tier)" } }
    }

    // MARK: Inflection

    @Test(arguments: [("birds", "bird"), ("boxes", "box"), ("cities", "city"), ("drums", "drum"), ("keys", "key")])
    func aRegularPluralGainsItsSingular(word: String, singular: String) {
        #expect(terms(SearchTextQuery(string: word).addingInflections()) == [["\(word):literal", "\(singular):inflection"]])
    }

    /// Words ending in `s` that are not plurals: a manufactured stem would find `basement` for `bass`.
    @Test(arguments: ["bass", "glass", "paris", "chorus", "brass"])
    func aWordThatOnlyLooksPluralGainsNothing(word: String) {
        #expect(terms(SearchTextQuery(string: word).addingInflections()) == [["\(word):literal"]])
        #expect(SearchTextQuery.singular(of: word) == nil)
    }

    /// Only the regular plural shape is accepted, whatever the lemma is.
    @Test(arguments: ["children", "biking", "ran", "bird", "gas", "its"])
    func anotherInflectionOrAShortWordGainsNothing(word: String) {
        #expect(SearchTextQuery.singular(of: word) == nil)
    }

    @Test func aQuotedPluralGainsNothing() {
        #expect(terms(SearchTextQuery(string: "\"birds\"").addingInflections()) == [["birds:literal"]])
    }

    @Test func eachWordGainsItsOwnSingular() {
        #expect(terms(SearchTextQuery(string: "birds rain boxes").addingInflections()) == [
            ["birds:literal", "bird:inflection"], ["rain:literal"], ["boxes:literal", "box:inflection"],
        ])
    }

    // MARK: Related words

    @Test func aRelatedWordJoinsTheGroupOfItsWordWithItsTier() {
        let widened = SearchTextQuery(string: "bike rain").widened(relatedWords: expander)

        #expect(terms(widened) == [["bike:literal", "bicycle:curatedSynonym"], ["rain:literal"]])
    }

    @Test func curatedAndEmbeddedWordsKeepTheirOwnTiers() {
        let widened = SearchTextQuery(string: "bike, motorbike").widened(relatedWords: expander)

        #expect(terms(widened) == [[
            "bike:literal", "motorbike:literal", "bicycle:curatedSynonym", "motorcycle:embeddedSynonym",
        ]])
    }

    @Test func aQuotedTermIsNeverWidened() {
        #expect(terms(SearchTextQuery(string: "\"bike\"").widened(relatedWords: expander)) == [["bike:literal"]])
    }

    @Test func noExpanderAddsInflectionsOnly() {
        #expect(terms(SearchTextQuery(string: "bikes").widened()) == [["bikes:literal", "bike:inflection"]])
    }

    /// The typed phrase is what was typed, whatever was added.
    @Test func wideningKeepsTheTypedPhrase() {
        let query = SearchTextQuery(string: "bike birds")

        #expect(query.widened(relatedWords: expander).typedPhrase == query.typedPhrase)
    }
}
