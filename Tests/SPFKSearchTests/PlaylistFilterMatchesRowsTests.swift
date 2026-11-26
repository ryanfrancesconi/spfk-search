// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

/// ``PlaylistFilterMatches/rows(url:indexesByURL:)``: a result scored before the elements moved
/// still names the files it matched, at wherever they are now.
@Suite(.tags(.tableFilter))
struct PlaylistFilterMatchesRowsTests {
    private static func url(_ name: String) -> URL { URL(fileURLWithPath: "/probe/rows/\(name).wav") }

    /// Lookups over `files` that count how often the whole-list map is built.
    private final class Lookup {
        let files: [URL]
        var mapsBuilt = 0

        init(_ names: [String]) { files = names.map(PlaylistFilterMatchesRowsTests.url) }

        func url(_ index: Int) -> URL? { files.indices.contains(index) ? files[index] : nil }

        func indexesByURL(_ urls: [URL]) -> [URL: Int] {
            mapsBuilt += 1
            var first: [URL: Int] = [:]
            for (index, file) in files.enumerated() where first[file] == nil { first[file] = index }
            return first.filter { urls.contains($0.key) }
        }

        func rows(_ matches: PlaylistFilterMatches) -> (indexes: [Int], relatedCount: Int) {
            matches.rows(url: url, indexesByURL: indexesByURL)
        }
    }

    /// Scored over `a b c d e`: `d` best, then `b`, then `e` reached through a related word.
    private let matches = PlaylistFilterMatches(
        urls: [url("d"), url("b"), url("e")], indexes: [3, 1, 4], related: [2]
    )

    @Test func unmovedElementsUseTheScoredPositionsWithoutAMap() {
        let lookup = Lookup(["a", "b", "c", "d", "e"])

        let rows = lookup.rows(matches)

        #expect(rows.indexes == [3, 1, 4])
        #expect(rows.relatedCount == 1)
        #expect(lookup.mapsBuilt == 0)
    }

    @Test func aRemovalBeforeAMatchMovesItsRowAndDropsTheRemovedFile() {
        let lookup = Lookup(["a", "c", "d", "e"])

        let rows = lookup.rows(matches)

        // `b` is gone; `d` and `e` each moved up one. Positionally, [3, 1, 4] would name e, c and
        // nothing.
        #expect(rows.indexes == [2, 3])
        #expect(rows.relatedCount == 1)
        #expect(lookup.mapsBuilt == 1)
    }

    @Test func aReorderKeepsTheRankingOverTheNewPositions() {
        let lookup = Lookup(["e", "d", "c", "b", "a"])

        #expect(lookup.rows(matches).indexes == [1, 3, 0])
    }

    @Test func aRemovedRelatedFileLeavesTheRelatedCount() {
        let lookup = Lookup(["a", "b", "c", "d"])

        let rows = lookup.rows(matches)

        #expect(rows.indexes == [3, 1])
        #expect(rows.relatedCount == 0)
    }

    @Test func aFileHeldTwiceAfterAMoveIsShownOnce() {
        let lookup = Lookup(["b", "x", "b", "d"])

        #expect(lookup.rows(matches).indexes == [3, 0])
    }
}
