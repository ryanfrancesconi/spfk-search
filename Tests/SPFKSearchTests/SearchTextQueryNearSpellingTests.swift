// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKSearch
import Testing

@Suite
struct SearchTextQueryNearSpellingTests {
    private let vocabulary = SearchVocabularyIndex(texts: [
        "brick wall impact", "brick bride", "bicycle bell", "bridge over water", "wall well",
    ])

    private func terms(_ query: SearchTextQuery) -> [[String]] {
        query.groups.map { group in group.map { "\($0.text):\($0.tier)" } }
    }

    private func corrected(_ string: String, limit: Int = 3) -> SearchTextQuery.NearSpellingCorrection? {
        SearchTextQuery(string: string).correctedForNearSpellings(in: vocabulary, limit: limit)
    }

    @Test func aMisspelledWordIsReplacedByItsNearSpellings() throws {
        let correction = try #require(corrected("brice"))

        #expect(terms(correction.query) == [["brick:nearSpelling", "bride:nearSpelling"]])
        #expect(correction.shownInstead == ["brick", "bride"])
        #expect(correction.query.originalString == "brice")
        #expect(correction.query.typedPhrase == nil)
    }

    @Test func aWordTheVocabularyHoldsStaysAsTypedBesideAMisspelledOne() throws {
        let correction = try #require(corrected("brid bicylce"))

        #expect(terms(correction.query) == [["brid:literal"], ["bicycle:nearSpelling"]])
        #expect(correction.shownInstead == ["bicycle"])
    }

    @Test func aQueryWithNothingToCorrectHasNoCorrection() {
        #expect(corrected("brick wall") == nil)
        #expect(corrected("zzzzzz") == nil)
        #expect(corrected("bri") == nil)
        #expect(corrected("") == nil)
    }

    @Test func aQuotedTermIsNeverCorrected() throws {
        #expect(corrected("\"brice\"") == nil)

        let correction = try #require(corrected("\"brice\" bicylce"))
        #expect(terms(correction.query) == [["brice:literal"], ["bicycle:nearSpelling"]])
    }

    @Test func aPhraseOrATermWithADigitIsNeverCorrected() {
        #expect(corrected("brice-wall") == nil)
        #expect(corrected("brice, bicylce 2") != nil)
        #expect(corrected("brice1") == nil)
    }

    @Test func eachPartOfACommaListIsCorrectedInItsOwnPlace() throws {
        let correction = try #require(corrected("brice, bell, bicylce", limit: 1))

        #expect(terms(correction.query) == [["brick:nearSpelling", "bell:literal", "bicycle:nearSpelling"]])
        #expect(correction.shownInstead == ["brick", "bicycle"])
    }

    @Test func shownWordsListEachTermsNearestBeforeAnySecond() throws {
        let correction = try #require(corrected("brice wsll"))

        #expect(terms(correction.query) == [["brick:nearSpelling", "bride:nearSpelling"], ["wall:nearSpelling", "well:nearSpelling"]])
        #expect(correction.shownInstead == ["brick", "wall", "bride", "well"])
    }

    @Test func onlyATypedUnquotedWordOfFourLettersIsCorrectable() {
        #expect(SearchTextQuery(string: "brice").hasCorrectableTerm)
        #expect(SearchTextQuery(string: "on \"brice\" bri b-52 brice1").hasCorrectableTerm == false)
        #expect(SearchTextQuery(string: "").hasCorrectableTerm == false)
    }

    /// A corrected query matches as ``SearchMatchTier/nearSpelling``, below every other tier.
    @Test func aCorrectedQueryMatchesAsANearSpelling() throws {
        let correction = try #require(corrected("brice"))
        let match = try #require(LiteralMatcher.match(correction.query, fields: ["brick wall"], filenameFieldCount: 1))

        #expect(match.tier == .nearSpelling)
        #expect(LiteralMatcher.match(correction.query, fields: ["price"], filenameFieldCount: 1) == nil)
    }
}
