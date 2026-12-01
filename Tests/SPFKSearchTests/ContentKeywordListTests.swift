// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.keywordTools))
final class ContentKeywordListTests {
    @Test func bundledWordsAreUniqueTrimmedLowercase() {
        let words = ContentKeywordList.words

        #expect(words.isEmpty == false)
        #expect(Set(words).count == words.count)
        #expect(words.allSatisfy { $0 == $0.lowercased() && $0 == $0.trimmingCharacters(in: .whitespaces) })
    }

    @Test func linesAreTrimmedAndBlankLinesSkipped() {
        #expect(ContentKeywordList.words(in: "tree\r\n\n boat \nsea turtle\n") == ["tree", "boat", "sea turtle"])
    }
}
