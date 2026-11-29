// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import Testing

@testable import SPFKSearch

@Suite
struct SearchVocabularyIndexTests {
    private func index(_ texts: String...) -> SearchVocabularyIndex {
        SearchVocabularyIndex(texts: texts)
    }

    // MARK: Words

    @Test func wordsAreRunsOfLettersOfFourOrMore() {
        var words: [String] = []
        SearchVocabularyIndex.forEachWord(in: "rain on the roof\ncafes, kick01 6465 sci fi über-wall") { words.append($0) }

        #expect(words == ["rain", "roof", "cafes", "über", "wall"])
    }

    @Test func aWordIsCountedOnceHoweverOftenItOccurs() {
        #expect(index("brick wall", "brick", "wall of brick").wordCount == 2)
        #expect(SearchVocabularyIndex().wordCount == 0)
    }

    // MARK: Bounds

    @Test func aWordUnderFourLettersHasNoNearSpelling() {
        #expect(index("rain ran rainy rail").nearSpellings(of: "rai").isEmpty)
    }

    @Test func oneEditIsFoundAndTheFirstLetterMustMatch() {
        let index = index("brick price brine bride")

        #expect(index.nearSpellings(of: "brice") == ["brick", "bride", "brine"])
    }

    @Test func aWordUnderEightLettersNeverTakesTwoEdits() {
        #expect(index("metal").nearSpellings(of: "metro").isEmpty)
        #expect(index("bicycle").nearSpellings(of: "bycicle").isEmpty)
    }

    @Test func aWordOfEightLettersTakesTwoEdits() {
        #expect(index("percussion").nearSpellings(of: "percuson") == ["percussion"])
        #expect(index("percussion").nearSpellings(of: "perxuson").isEmpty)
    }

    @Test func aSwapOfNeighborsIsOneEdit() {
        #expect(index("bicycle").nearSpellings(of: "bicylce") == ["bicycle"])
        #expect(index("mountain").nearSpellings(of: "mountian") == ["mountain"])
    }

    @Test(arguments: [("wall", "wal l"), ("wall", "wall"), ("kick", "kick1"), ("kick", "kic1")])
    func theWordItselfAndAnythingButLettersHaveNone(word: String, typed: String) {
        #expect(index(word, "walls kicks").nearSpellings(of: typed).filter { $0 == word }.isEmpty)
    }

    // MARK: Order

    @Test func fewerEditsComeFirstThenTheMoreFrequent() {
        let index = index("explosions explosions explosions", "explosion", "explosive explosive")

        #expect(index.nearSpellings(of: "explosiom") == ["explosion", "explosions", "explosive"])
        #expect(index.nearSpellings(of: "explosiom", limit: 1) == ["explosion"])
        #expect(index.nearSpellings(of: "explosionz") == ["explosions", "explosion"])
    }

    // MARK: Holding

    @Test func aFragmentIsHeldWhenSomeWordContainsIt() {
        let index = index("bridge over water")

        #expect(index.holds("brid"))
        #expect(index.holds("ridge"))
        #expect(index.holds("water"))
        #expect(!index.holds("bird"))
        #expect(!index.holds("wat"))
    }

    // MARK: Distance

    @Test(arguments: [
        ("brice", "brick", 1), ("brice", "brice", 0), ("bicylce", "bicycle", 1), ("bycicle", "bicycle", 2), ("metro", "metal", 2),
        ("rain", "rainy", 1), ("rainy", "rain", 1), ("abcd", "badc", 2), ("ca", "abc", 3),
    ])
    func distanceCountsInsertionsDeletionsSubstitutionsAndSwaps(a: String, b: String, expected: Int) {
        let distance = SearchVocabularyIndex.distance(
            a.unicodeScalars.map(\.value), ArraySlice(b.unicodeScalars.map(\.value)), limit: 3
        )

        #expect(distance == expected)
    }

    @Test func distanceStopsAtItsLimit() {
        let distance = SearchVocabularyIndex.distance(
            "thunder".unicodeScalars.map(\.value), ArraySlice("tornado".unicodeScalars.map(\.value)), limit: 1
        )

        #expect(distance == 2)
    }

    // MARK: Recall

    /// Every one-edit typo of a sample of dictionary words, past the first letter and four or
    /// more letters long, finds its word.
    @Test func everySingleEditTypoPastTheFirstLetterFindsItsWord() throws {
        let words = try String(contentsOfFile: "/usr/share/dict/words", encoding: .utf8)
            .split(separator: "\n").map { String($0) }
            .filter { $0.count >= 4 && $0.count <= 10 && $0.allSatisfy { $0.isASCII && $0.isLowercase } }

        let sample = stride(from: 0, to: words.count, by: 400).map { words[$0] }

        var found = 0
        var total = 0

        for word in sample {
            let index = SearchVocabularyIndex(texts: ["zzzz", word])
            let chars = Array(word)
            var typos: [String] = []

            for i in 1 ..< chars.count {
                var deleted = chars; deleted.remove(at: i); typos.append(String(deleted))
                var substituted = chars; substituted[i] = chars[i] == "x" ? "q" : "x"; typos.append(String(substituted))
                var inserted = chars; inserted.insert("x", at: i); typos.append(String(inserted))

                if i + 1 < chars.count, chars[i] != chars[i + 1] {
                    var swapped = chars; swapped.swapAt(i, i + 1); typos.append(String(swapped))
                }
            }

            for typo in typos where typo != word && typo.count >= 4 {
                total += 1
                if index.nearSpellings(of: typo).contains(word) { found += 1 }
            }
        }

        print("typo recall: \(found) of \(total) over \(sample.count) words")

        #expect(total > 1000)
        #expect(found == total)
    }
}
