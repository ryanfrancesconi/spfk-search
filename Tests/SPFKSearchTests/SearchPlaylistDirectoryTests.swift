// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.advancedSearch))
struct SearchPlaylistDirectoryTests {
    @Test func theDirectoryOrdersIdsAsItListsThem() {
        let first = UUID()
        let second = UUID()
        let unlisted = UUID()
        let group = UUID()
        let directory = SearchPlaylistDirectory(groups: [
            .init(id: group, title: "A", entries: [.init(id: first, title: "One"), .init(id: second, title: "Two")]),
        ])

        #expect(directory.ordered([unlisted, second, first, group]) == [group, first, second, unlisted])
    }
}
