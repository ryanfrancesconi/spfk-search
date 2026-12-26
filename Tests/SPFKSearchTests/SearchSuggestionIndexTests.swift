// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.advancedSearch))
struct SearchSuggestionIndexTests {
    private func index(_ values: [(String, Int)], form: SearchSuggestionValue.Form = .whole) -> SearchSuggestionIndex {
        SearchSuggestionIndex(values: values.map { SearchSuggestionValue(text: $0.0, uses: $0.1, form: form) })
    }

    private func titles(_ index: SearchSuggestionIndex, _ prefix: String) -> [String] {
        index.suggestions(for: prefix).map(\.title)
    }

    @Test func aMatchAtTheStartIsAboveAMoreUsedOneAtALaterWord() {
        let index = index([("Bright Sound", 90), ("Sound Effects", 5), ("soundscape", 20), ("Ultrasound", 99), ("Sound Design", 5)])

        #expect(titles(index, "sou") == ["soundscape", "Sound Design", "Sound Effects", "Bright Sound"])
    }

    /// Later-word matches seen first must not use up the rows.
    @Test func theLimitIsFilledFromTheStartMatches() {
        let later = (1 ... 9).map { ("x\($0) rain", 100) }
        let index = index(later + [("Rainfall", 1)])

        #expect(titles(index, "rain").count == 8)
        #expect(titles(index, "rain").first == "Rainfall")
        #expect(titles(index, "") == [])
    }

    @Test func anInflectionIsHiddenOnlyBehindAWordThatMatches() {
        let index = index([("rattles", 9), ("rattle", 1), ("rattled", 3), ("Sun", 5), ("Sunglasses", 4), ("Sunset", 3)])

        #expect(titles(index, "rat") == ["rattle"])
        #expect(titles(index, "rattles") == ["rattles"])
        #expect(titles(index, "sun") == ["Sun", "Sunglasses", "Sunset"])
    }

    @Test func spellingsThatFoldAlikeAreOneEntrySpelledAsMostFilesDo() {
        let index = index([("cafe", 2), ("Café", 1), ("café", 4), ("Sci-Fi", 3), ("sci fi", 2), ("card", 6)])

        #expect(index.count == 3)
        // 7 uses together, above the 6 of `card`.
        #expect(titles(index, "ca") == ["café", "card"])
        #expect(index.suggestions(for: "CAFE").map(\.insertion) == ["café "])
        #expect(titles(index, "sci-f") == ["Sci-Fi"])
        #expect(titles(index, "fi") == ["Sci-Fi"])
    }

    @Test func itemsAreCutAsTheirFormSaysAndTrimmed() {
        #expect(titles(index([("Ambience/Element; City\nExterior , Rain  Drops", 1)], form: .list), "e") == ["Element", "Exterior"])
        #expect(titles(index([("Ambience/Rain,  Rain  Drops", 1)], form: .list), "r") == ["Rain", "Rain Drops"])
        #expect(titles(index([("Portland, Oregon/Coast", 1)], form: .commaSeparated), "o") == ["Oregon/Coast"])
        #expect(titles(index([("Earth, Wind & Fire", 1)]), "w") == ["Earth, Wind & Fire"])
    }

    @Test func whatCannotBeSuggestedIsLeftOut() {
        let long = String(repeating: "a", count: 49)
        let index = index([("a", 1), ("1999", 1), ("say \"ah\"", 1), (long, 1), (String(long.dropLast()), 1), ("80s", 1)])

        #expect(index.count == 2)
    }

    // MARK: - Fields

    private static func entry(_ id: String, _ title: String, _ typedName: String?) -> SearchFieldCatalog.Entry {
        SearchFieldCatalog.Entry(id: id, title: title, groupID: "g", groupTitle: "G", kind: .text, typedName: typedName)
    }

    /// Titled in German, typed in English.
    @Test func aFieldIsFoundByEitherNameAndInsertsTheOneThatParses() {
        let catalog = SearchFieldCatalog(entries: [
            Self.entry("albumArtist", "Albumkünstler", "Album Artist"),
            Self.entry("artist", "Künstler", "Artist"),
            Self.entry("playlist", "Artikel", nil),
        ])

        #expect(catalog.suggestions(for: "kun") == [SearchSuggestion(title: "Künstler", insertion: "Artist:")])
        #expect(catalog.suggestions(for: "art").map(\.insertion) == ["Artist:", "\"Album Artist\":"])
    }
}
