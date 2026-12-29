// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKTesting
import Testing

@testable import SPFKSearch

final class SearchTextTests: TestCaseModel {
    @Test func lowercasesFolding() {
        #expect(SearchText.withoutCaseOrDiacritics("HELLO") == "hello")
    }

    @Test func removesDiacritics() {
        #expect(SearchText.withoutCaseOrDiacritics("Café") == "cafe")
        #expect(SearchText.withoutCaseOrDiacritics("naïve") == "naive")
        #expect(SearchText.withoutCaseOrDiacritics("über") == "uber")
    }

    @Test func combinedCaseAndDiacritics() {
        #expect(SearchText.withoutCaseOrDiacritics("RÉSUMÉ") == "resume")
    }

    @Test func alreadyNormalized() {
        #expect(SearchText.withoutCaseOrDiacritics("hello") == "hello")
    }

    @Test func emptyString() {
        #expect(SearchText.withoutCaseOrDiacritics("") == "")
    }

    // MARK: - Whitespace

    @Test(arguments: [
        ("a b", "a b"),
        ("a  b", "a b"),
        (" a", "a"),
        ("a ", "a"),
        ("a\tb", "a b"),
        ("a\u{00A0}b", "a b"),
        ("a\u{2003}\u{2003}b", "a b"),
        ("a\nb", "a\nb"),
        ("a\n\nb", "a\nb"),
        ("a \n b", "a\nb"),
        ("a\r\nb", "a\nb"),
        ("\na", "a"),
        ("a\n", "a"),
        ("", ""),
        (" ", ""),
        ("caf\u{00E9}  au lait", "caf\u{00E9} au lait"),
        ("\u{00A9} a b", "\u{00A9} a b"),
        ("\u{00A9} a b ", "\u{00A9} a b"),
    ])
    func collapsesWhitespace(text: String, expected: String) {
        #expect(SearchText.collapsingWhitespace(text) == expected)
    }

    /// Text arriving from Foundation is not always native UTF-8 storage.
    @Test(arguments: [("a  b", "a b"), ("a b", "a b"), ("caf\u{00E9}  a", "caf\u{00E9} a"), ("caf\u{00E9} a", "caf\u{00E9} a")])
    func collapsesWhitespaceInBridgedText(text: String, expected: String) {
        let bridged = NSString(string: text) as String
        #expect(SearchText.collapsingWhitespace(bridged) == expected)
    }

    @Test func foldedReadsSeparatorsAsSingleSpaces() {
        #expect(SearchText.folded("Sci-Fi_Film") == "sci fi film")
        #expect(SearchText.folded("a - b") == "a b")
        #expect(SearchText.folded("-a_") == "a")
    }
}
