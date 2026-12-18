// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKTesting
import Testing

@testable import SPFKSearch

final class StringNormalizedTests: TestCaseModel {
    @Test func lowercasesFolding() {
        #expect("HELLO".normalized == "hello")
    }

    @Test func removesDiacritics() {
        #expect("Café".normalized == "cafe")
        #expect("naïve".normalized == "naive")
        #expect("über".normalized == "uber")
    }

    @Test func combinedCaseAndDiacritics() {
        #expect("RÉSUMÉ".normalized == "resume")
    }

    @Test func alreadyNormalized() {
        #expect("hello".normalized == "hello")
    }

    @Test func emptyString() {
        #expect("".normalized == "")
    }
}
