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
}
