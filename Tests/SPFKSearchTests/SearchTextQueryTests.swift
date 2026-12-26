// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKSearch
import Testing

@Suite
final class SearchTextQueryTests {
    private func texts(_ string: String) -> [[String]] {
        SearchTextQuery(string: string).groups.map { $0.map(\.text) }
    }

    private func quoted(_ string: String) -> [[Bool]] {
        SearchTextQuery(string: string).groups.map { $0.map(\.isQuoted) }
    }

    // MARK: Parsing

    @Test func eachWordIsItsOwnRequiredGroup() {
        #expect(texts("rain on  roof") == [["rain"], ["on"], ["roof"]])
        #expect(SearchTextQuery(string: "rain on roof").typedPhrase == "rain on roof")
    }

    @Test func aSingleWordHasNoTypedPhrase() {
        #expect(SearchTextQuery(string: "rain").typedPhrase == nil)
        #expect(SearchTextQuery(string: "\"brice creek\"").typedPhrase == nil)
    }

    @Test func aCommaMakesTheQueryOneGroupOfAlternatives() {
        let query = SearchTextQuery(string: "rain, heavy wind ,, door")

        #expect(query.groups.map { $0.map(\.text) } == [["rain", "heavy wind", "door"]])
        #expect(query.typedPhrase == nil)
    }

    @Test func aQuotedRunIsOneTermWithItsWhitespaceCollapsed() {
        #expect(texts("upper \"Brice   Creek\" falls") == [["upper"], ["brice creek"], ["falls"]])
        #expect(quoted("upper \"Brice   Creek\" falls") == [[false], [true], [false]])
        #expect(SearchTextQuery(string: "upper \"brice creek\"").typedPhrase == "upper brice creek")
    }

    @Test func anUnclosedQuoteRunsToTheEnd() {
        #expect(texts("upper \"brice creek falls") == [["upper"], ["brice creek falls"]])
        #expect(quoted("upper \"brice creek falls") == [[false], [true]])
    }

    @Test func aCommaInsideQuotesDoesNotSplit() {
        #expect(texts("\"rain, heavy\" roof") == [["rain, heavy"], ["roof"]])
    }

    @Test func aQuoteInsideACommaListIsOneQuotedAlternative() {
        #expect(texts("rain, \"brice creek\", wind") == [["rain", "brice creek", "wind"]])
        #expect(quoted("rain, \"brice creek\", wind") == [[false, true, false]])
    }

    @Test func aListPartMixingQuotedAndPlainTextIsAnUnquotedPhrase() {
        #expect(texts("upper \"brice creek\", wind") == [["upper brice creek", "wind"]])
        #expect(quoted("upper \"brice creek\", wind") == [[false, false]])
    }

    @Test(arguments: ["", "   ", "\"\"", ",", " , ,", "- _", "\"  \""])
    func nothingTypedIsAnEmptyQuery(string: String) {
        #expect(SearchTextQuery(string: string).isEmpty)
    }

    @Test func theOriginalStringIsKept() {
        #expect(SearchTextQuery(string: " Rain, Wind ").originalString == " Rain, Wind ")
    }

    // MARK: Folding

    @Test func termsAreFoldedLikeStoredSearchText() {
        #expect(texts("CAFÉ") == [["cafe"]])
        #expect(texts("Sci-Fi") == [["sci fi"]])
        #expect(texts("door_slam") == [["door slam"]])
        #expect(texts("\"Sci-Fi_Door\"") == [["sci fi door"]])
        #expect(texts("Über, Señor") == [["uber", "senor"]])
    }

    @Test(arguments: ["Sci-Fi", "door_slam  01", "CAFÉ noir", "plain"])
    func aTermAgreesWithTheSharedFold(string: String) throws {
        let term = try #require(SearchTextQuery.Term(text: string))
        let folded = SearchText.folded(string).split(whereSeparator: \.isWhitespace).joined(separator: " ")

        #expect(term.text == folded)
    }

    @Test func theFoldReadsHyphenAndUnderscoreAsSpaces() {
        #expect(SearchText.folded("Sci-Fi_Door Café") == "sci fi door cafe")
    }

    /// Stored text and a typed phrase both pass here, and the phrase is found only if they agree.
    @Test(arguments: ["Foley - Footsteps", " foley\t footsteps ", "Foley\u{A0}Footsteps"])
    func theFoldLeavesSingleSpaces(string: String) {
        #expect(SearchText.folded(string) == "foley footsteps")
    }

    /// Stored fields are separated by a line break, so one inside a field reads the same way.
    @Test func theFoldKeepsLineBreaksAndATermDoesNot() throws {
        #expect(SearchText.folded("Foley - \r\n\n footsteps") == "foley\nfootsteps")
        #expect(try #require(SearchTextQuery.Term(text: "foley\nfootsteps")).text == "foley footsteps")
    }

    // MARK: Widening

    @Test func alternativesJoinTheGroupOfTheirTerm() throws {
        let bicycle = try #require(SearchTextQuery.Term(text: "bicycle", tier: .curatedSynonym))
        let query = SearchTextQuery(string: "red bike").adding { $0.text == "bike" ? [bicycle] : [] }

        #expect(query.groups.map { $0.map(\.text) } == [["red"], ["bike", "bicycle"]])
        #expect(query.groups[1].map(\.tier) == [.literal, .curatedSynonym])
        #expect(query.typedPhrase == "red bike")
        #expect(query.originalString == "red bike")
    }

    @Test(arguments: [("\"red bike\" birds", "birds"), ("rain, \"wind\"", "rain")])
    func aQuotedTermIsNeverOfferedForWidening(string: String, unquoted: String) {
        var offered: [String] = []
        let query = SearchTextQuery(string: string).adding {
            offered.append($0.text)
            return []
        }

        #expect(offered == [unquoted])
        #expect(query == SearchTextQuery(string: string))
    }

    @Test func anAlternativeAlreadyInTheGroupIsNotAddedTwice() throws {
        let bird = try #require(SearchTextQuery.Term(text: "bird", tier: .curatedSynonym))
        let query = SearchTextQuery(string: "birds, bird").adding { _ in [bird] }

        #expect(query.groups.map { $0.map(\.text) } == [["birds", "bird"]])
        #expect(query.groups[0].map(\.tier) == [.literal, .literal])
    }
}
