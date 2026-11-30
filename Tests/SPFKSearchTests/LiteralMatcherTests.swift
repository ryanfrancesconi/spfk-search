// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKSearch
import Testing

@Suite
final class LiteralMatcherTests {
    /// `fields` folded as an element stores them, the first `filenameFieldCount` being the filename.
    private func match(_ string: String, _ fields: [String], filenameFieldCount: Int = 0) -> LiteralMatch? {
        LiteralMatcher.match(
            SearchTextQuery(string: string),
            fields: fields.map(\.foldedForSearch),
            filenameFieldCount: filenameFieldCount
        )
    }

    private func term(_ text: String, _ tier: SearchMatchTier) throws -> SearchTextQuery.Term {
        try #require(SearchTextQuery.Term(text: text, tier: tier))
    }

    // MARK: What does not match

    @Test(arguments: [
        ("brice", "brick"), ("brice", "bride"), ("brice", "brine"), ("brice", "bricks"),
        ("brice", "brick wall impact 01"), ("brice", "fabric"),
        ("wind", "wine"), ("wind", "wing"),
        ("metro", "metal"),
        ("pe", "piano echo recording"),
        ("bass", "basement"), ("bass", "database"),
    ])
    func aNearWordDoesNotMatch(query: String, field: String) {
        #expect(match(query, [field]) == nil)
    }

    @Test func anEmptyQueryMatchesNothing() {
        #expect(match("", ["rain"]) == nil)
        #expect(match("\"\"", [""]) == nil)
    }

    @Test func aTermLongerThanEveryFieldDoesNotMatch() {
        #expect(match("raining", ["rain", ""]) == nil)
    }

    // MARK: Levels

    @Test(arguments: [
        ("brice", "brice creek", MatchLevel.wordStart),
        ("rain", "train", .insideWord),
        ("rain", "rain on roof", .wordStart),
        ("rain", "heavy rain", .wordStart),
        ("rain", "heavy_rain-01", .wordStart),
        ("rain", "train rain", .wordStart),
        ("rain", "rain", .wholeField),
        ("brice creek", "brice creek", .wholeField),
        ("brice creek", "upper brice creek falls", .phrase),
        ("brice creek", "creek near brice", .wordStart),
        ("brice creek", "upperbrice creeks", .phrase),
        ("rain roof", "train on roof", .insideWord),
        ("\"brice creek\"", "brice creek", .wholeField),
        ("\"brice creek\"", "upper brice creek falls", .wordStart),
        ("\"rice creek\"", "upper brice creek falls", .insideWord),
        ("rain, wind", "wind", .wholeField),
        ("rain, wind", "strong wind", .wordStart),
        ("rain, wind", "rewind", .insideWord),
        ("CAFÉ", "Café Noir", .wordStart),
        ("noir", "café noir", .wordStart),
        ("noir", "cafénoir", .insideWord),
        ("sci-fi", "Sci Fi door", .wordStart),
    ])
    func theLevelSaysWhereTheQuerySits(query: String, field: String, level: MatchLevel) {
        #expect(match(query, ["unrelated", field])?.level == level)
    }

    @Test func aOneTermQueryNeverTakesThePhraseLevel() {
        for field in ["rain", "rain on roof", "train", "heavy rain"] {
            #expect(match("rain", [field])?.level != .phrase)
        }
    }

    @Test func theWordsOfAQueryMayMatchInDifferentFields() {
        #expect(match("brice creek", ["brice", "creek"])?.level == .wordStart)
    }

    // MARK: What is required

    @Test func everyWordIsRequired() {
        #expect(match("rain roof", ["rain on roof"]) != nil)
        #expect(match("rain roof", ["rain", "roof"]) != nil)
        #expect(match("rain roof", ["rain on window"]) == nil)
    }

    @Test func aCommaListNeedsAnyOnePart() {
        #expect(match("rain, wind", ["wind in trees"]) != nil)
        #expect(match("rain, wind", ["rain on roof"]) != nil)
        #expect(match("rain, wind", ["door slam"]) == nil)
        #expect(match("heavy rain, wind", ["rain heavy"]) == nil)
    }

    @Test func aQuotedPhraseNeedsAdjacencyInOrder() {
        #expect(match("\"brice creek\"", ["upper brice creek falls"]) != nil)
        #expect(match("\"brice creek\"", ["creek near brice"]) == nil)
        #expect(match("\"brice creek\"", ["brice upper creek"]) == nil)
        #expect(match("\"brice creek\"", ["brice", "creek"]) == nil)
    }

    // MARK: Filename

    @Test func aMatchIsInTheFilenameOnlyWhenEveryWordIs() {
        let fields = ["brice creek", "brice creek.wav", "oregon waterfall"]

        #expect(match("brice", fields, filenameFieldCount: 2)?.inFilename == true)
        #expect(match("oregon", fields, filenameFieldCount: 2)?.inFilename == false)
        #expect(match("brice oregon", fields, filenameFieldCount: 2)?.inFilename == false)
        #expect(match("wav", fields, filenameFieldCount: 2)?.inFilename == true)
        #expect(match("wav", fields, filenameFieldCount: 1)?.inFilename == false)
    }

    @Test func aWordInBothFilenameAndMetadataCountsAsFilename() {
        let found = match("rain", ["train", "train.wav", "rain"], filenameFieldCount: 2)

        #expect(found == LiteralMatch(tier: .literal, level: .wholeField, inFilename: true))
    }

    // MARK: Tiers

    @Test func aGroupTakesTheBestTierThatMatches() throws {
        let bird = try term("bird", .inflection)
        let query = SearchTextQuery(string: "birds").adding { _ in [bird] }

        #expect(LiteralMatcher.match(query, fields: ["birds at dawn"], filenameFieldCount: 0)?.tier == .literal)
        #expect(LiteralMatcher.match(query, fields: ["bird at dawn"], filenameFieldCount: 0)?.tier == .inflection)
        #expect(LiteralMatcher.match(query, fields: ["dawn"], filenameFieldCount: 0) == nil)
    }

    @Test func aMatchTakesTheWorstTierAmongItsGroups() throws {
        let bicycle = try term("bicycle", .curatedSynonym)
        let bird = try term("bird", .inflection)
        let query = SearchTextQuery(string: "birds bike").adding {
            $0.text == "bike" ? [bicycle] : [bird]
        }

        #expect(LiteralMatcher.match(query, fields: ["birds", "bike"], filenameFieldCount: 0)?.tier == .literal)
        #expect(LiteralMatcher.match(query, fields: ["bird", "bike"], filenameFieldCount: 0)?.tier == .inflection)
        #expect(LiteralMatcher.match(query, fields: ["bird", "bicycle"], filenameFieldCount: 0)?.tier == .curatedSynonym)
        #expect(LiteralMatcher.match(query, fields: ["birds", "bicycle"], filenameFieldCount: 0)?.tier == .curatedSynonym)
    }

    /// A typed word found inside another word does not hide where its better-placed alternative
    /// sits, and the alternative does not raise the level of a typed match.
    @Test func theLevelIsReadFromTheTermsOfTheGroupsTier() throws {
        let bird = try term("bird", .inflection)
        let query = SearchTextQuery(string: "birds").adding { _ in [bird] }

        let typed = LiteralMatcher.match(query, fields: ["songbirds", "bird"], filenameFieldCount: 0)
        #expect(typed == LiteralMatch(tier: .literal, level: .insideWord, inFilename: false))

        let inflected = LiteralMatcher.match(query, fields: ["bird"], filenameFieldCount: 0)
        #expect(inflected == LiteralMatch(tier: .inflection, level: .wholeField, inFilename: false))
    }

    // MARK: Order

    /// One query against files that each match one way, listed best first.
    @Test func resultsSortIntoTheListedOrder() throws {
        let bird = try term("bird", .inflection)
        let avian = try term("avian", .curatedSynonym)
        let wildlife = try term("wildlife", .embeddedSynonym)
        let beach = try term("beach", .nearSpelling)

        let query = SearchTextQuery(string: "beech birds").adding { term in
            term.text == "birds" ? [bird, avian, wildlife] : [beach]
        }

        // (filename, metadata)
        let listed: [(String, String)] = [
            ("beech birds", ""),
            ("x", "beech birds"),
            ("two beech birds calling", ""),
            ("x", "two beech birds calling"),
            ("birds in a beech", ""),
            ("x", "birds in a beech"),
            ("songbirds in a beech", ""),
            ("x", "songbirds in a beech"),
            ("beech bird", ""),
            ("x", "bird in a beech"),
            ("x", "songbird in a beech"),
            ("avian beech", ""),
            ("x", "avian in a beech"),
            ("wildlife beech", ""),
            ("x", "beechwood wildlife"),
            ("beach birds", ""),
            ("x", "birds on a beach"),
        ]

        let matches = try listed.map { filename, metadata in
            try #require(
                LiteralMatcher.match(query, fields: [filename, metadata], filenameFieldCount: 1),
                "\(filename) | \(metadata)"
            )
        }

        let scores = matches.map(\.score)

        for (index, pair) in zip(scores, scores.dropFirst()).enumerated() {
            #expect(pair.0 > pair.1, "\(listed[index]) does not outrank \(listed[index + 1])")
        }

        #expect(matches.map(\.tier) == matches.map(\.tier).sorted(by: >))
        #expect(Set(matches.map(\.tier)) == Set(SearchMatchTier.allCases).subtracting([.content, .similarity]))
    }

    // MARK: Storage

    /// Strings bridged from Foundation may not expose contiguous UTF-8.
    @Test func aBridgedFieldMatchesLikeANativeOne() {
        let folded = NSString(string: "Ünïcödé träin 日本語")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)

        #expect(match("rain", [folded])?.level == .insideWord)
        #expect(match("train", [folded])?.level == .wordStart)
        #expect(match("本語", [folded])?.level == .insideWord)
        #expect(match("日本", [folded])?.level == .wordStart)
    }
}
