// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKTesting
import Testing

@testable import SPFKSearch

/// Related-word search over the classifier labels plus ``ContentKeywordList``.
@Suite(.tags(.synonyms, .keywordTools))
struct ContentKeywordSynonymTests {
    private func forms(_ vocabulary: SynonymVocabulary) -> [String] {
        vocabulary.terms.map { $0.matchForm.lowercased() }
    }

    /// "couch" is a list word and not a classifier label, so only the widened vocabulary reaches it.
    @Test func aTypedWordReachesAListWordTheMasterLacks() {
        #expect(!forms(.master).contains("couch"))
        #expect(!SynonymExpander.master.expansions(for: ["sofa"]).contains("couch"))

        #expect(SynonymExpander.masterWithContentKeywords.expansions(for: ["sofa"]).contains("couch"))
    }

    @Test func aWordAlreadyInTheMasterKeepsOneEntry() {
        let master = Set(forms(.master))
        let widened = forms(.masterWithContentKeywords)
        let listOnly = Set(ContentKeywordList.words.map { $0.lowercased() }).subtracting(master)

        #expect(master.contains("bicycle"))
        #expect(ContentKeywordList.words.contains("bicycle"))
        #expect(widened.filter { $0 == "bicycle" }.count == 1)
        #expect(widened.count == Set(widened).count)
        #expect(widened.count == master.count + listOnly.count)
    }

    @Test func masterHoldsClouds() {
        #expect(forms(.master).contains("clouds"))
    }

    /// A Bool argument, since a `SynonymExpander` argument prints its whole vocabulary in the log.
    @Test(arguments: [false, true])
    func cloudyAndCloudsReachEachOther(withContentKeywords: Bool) {
        let expander: SynonymExpander = withContentKeywords ? .masterWithContentKeywords : .master

        #expect(expander.expansions(for: ["cloudy"]).contains("clouds"))
        #expect(expander.expansions(for: ["clouds"]).contains("cloudy"))
    }
}
