// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

/// The word at the caret, and what a query means once a suggestion has replaced it.
@Suite(.tags(.advancedSearch))
struct SearchCompletionContextTests {
    /// The context with the caret at `|`.
    private func context(_ marked: String) throws -> (text: String, context: SearchCompletionContext?) {
        let bar = try #require(marked.firstIndex(of: "|"))
        let head = String(marked[..<bar])
        let text = head + marked[marked.index(after: bar)...]
        let caret = text.index(text.startIndex, offsetBy: head.count)

        return (text, SearchCompletionContext(text: text, selection: caret ..< caret))
    }

    /// `marked` with `suggestion` accepted at its caret.
    private func accepting(_ suggestion: SearchSuggestion, at marked: String) throws -> String {
        let (text, context) = try context(marked)
        return try text.replacingCharacters(in: #require(context).range, with: suggestion.insertion)
    }

    @Test(arguments: [
        ("win|", "win", true),
        ("rain win|", "win", true),
        ("win| rain", "win", true),
        ("rain, win|", "win", true),
        ("rain,win|", "win", false),
        ("a,rain,win|", "win", false),
        ("win|, rain", "win", false),
        ("-win|", "win", true),
        ("(win|)", "win", true),
        ("NOT win|", "win", true),
        ("or|", "or", true),
        ("genre:x win|", "win", true),
        ("sci-f|", "sci-f", true),
        ("5th|", "5th", true),
    ])
    func theWordAtTheCaret(marked: String, prefix: String, offersFields: Bool) throws {
        let found = try #require(try context(marked).context)

        #expect(found.prefix == prefix)
        #expect(found.offersFields == offersFields)
    }

    @Test(arguments: [
        "|", "win |", "|win", "wi|nd", "rain,|", "-|",
        "120|", "-14|", "rain,120|",
        "AND|", "a OR|", "NOT|",
        "\"Sound Ef|", "\"Sound| Effects\"", "\"Sound Effects\"|",
        "genre:am|", "genre: am|", "genre:|", "bpm>f|",
        "win|:x", "win|\"x\"",
    ])
    func nothingIsOffered(marked: String) throws {
        #expect(try context(marked).context == nil)
    }

    @Test func nothingIsOfferedOverASelection() {
        let text = "win"
        #expect(SearchCompletionContext(text: text, selection: text.startIndex ..< text.endIndex) == nil)
    }

    // MARK: - Read back

    private struct Resolver: SearchFieldResolving {
        static let names = ["artist": "artist", "album artist": "albumArtist", "state/province": "state", "a:b": "odd"]

        func resolveField(named name: String) -> SearchFieldResolution? {
            Self.names[name.lowercased()].map { SearchFieldResolution(fieldID: $0, kind: .text) }
        }

        func resolveUnitWord(_: String) -> String? { nil }
    }

    /// The typed text's top-level free text as the matcher receives it, joined by spaces.
    private func textQuery(_ typed: String) -> SearchTextQuery {
        let texts: [String] = switch SearchQueryParser.parse(typed, resolver: Resolver()).criteria {
        case let .text(text): [text]
        case let .group(.all, items): items.compactMap { if case let .text(text) = $0 { text } else { nil } }
        default: []
        }

        return SearchTextQuery(string: texts.joined(separator: " "))
    }

    @Test(arguments: [
        "wind", "café", "Sci-Fi", "R&B", "80s",
        "Sound Effects", "Earth, Wind & Fire", "rock,pop", "OR", "-ish", "1e5", "10:30pm", "x=y", "(live)", "a:b",
    ])
    func anAcceptedWordReadsBackAsThatOneTerm(word: String) throws {
        let folded = try #require(SearchTextQuery.Term(text: word)).text

        let alone = try textQuery(accepting(.word(word), at: "s|"))
        #expect(alone.groups.map { $0.map(\.text) } == [[folded]])

        let second = try textQuery(accepting(.word(word), at: "rain s|"))
        #expect(second.groups.map { $0.map(\.text) } == [["rain"], [folded]])

        // After a comma it stays one of a list of alternatives, spaced or not.
        for list in ["rain,s|", "rain, s|"] {
            let alternatives = try textQuery(accepting(.word(word), at: list))
            #expect(alternatives.groups.map { $0.map(\.text) } == [["rain", folded]])
        }
    }

    @Test func anAcceptedWordAfterADashIsStillExcluded() throws {
        for (word, text) in [("wind", "wind"), ("Sound Effects", "\"Sound Effects\"")] {
            let typed = try accepting(.word(word), at: "-s|")
            #expect(SearchQueryParser.parse(typed, resolver: Resolver()).criteria == .group(.none, [.text(text)]))
        }
    }

    @Test(arguments: ["Artist", "Album Artist", "State/Province", "A:B"])
    func anAcceptedFieldTakesTheValueTypedAfterIt(name: String) throws {
        let fieldID = try #require(Resolver().resolveField(named: name)).fieldID
        let rule = SearchCriteria.rule(SearchRule(fieldID: fieldID, op: .contains, operand: .text("x")))
        let field = SearchSuggestion.field(title: name, typedName: name)

        #expect(try SearchQueryParser.parse(accepting(field, at: "a|") + "x", resolver: Resolver()).criteria == rule)
        #expect(try SearchQueryParser.parse(accepting(field, at: "-a|") + "x", resolver: Resolver()).criteria == .group(.none, [rule]))
    }
}
