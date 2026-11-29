// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// What a table's in-place filter matched, by file, best first: a result that names the right rows
/// even after the elements it was scored over have moved.
public struct PlaylistFilterMatches: Sendable, Equatable {
    /// The matching files, best first.
    public let urls: [URL]

    /// Where each of ``urls`` was in the elements scored.
    public let indexes: [Int]

    /// The offsets into ``urls`` reached through related words rather than as typed.
    public let related: IndexSet

    /// The words searched in place of what was typed; empty when the matches answer the text as
    /// typed.
    public let shownInstead: [String]

    public init(urls: [URL], indexes: [Int], related: IndexSet = [], shownInstead: [String] = []) {
        precondition(urls.count == indexes.count)
        self.urls = urls
        self.indexes = indexes
        self.related = related
        self.shownInstead = shownInstead
    }

    /// The files reached through related words.
    public var relatedURLs: Set<URL> { Set(related.map { urls[$0] }) }

    /// The matches as positions in the elements as they are now.
    ///
    /// O(matches) while every scored position still holds its file. After a move or a removal,
    /// one call to `indexesByURL`, which costs a pass over the elements.
    ///
    /// - Parameters:
    ///   - url: the file at a position now, or nil past the end.
    ///   - indexesByURL: the first position holding each file now; files no longer held drop out.
    /// - Returns: the positions best first, a file held twice named once, and how many of them were
    ///   reached through related words.
    public func rows(
        url: (Int) -> URL?,
        indexesByURL: ([URL]) -> [URL: Int]
    ) -> (indexes: [Int], relatedCount: Int) {
        if zip(indexes, urls).allSatisfy({ url($0) == $1 }) {
            return (indexes, related.count)
        }

        let current = indexesByURL(urls)
        var placed = Set<Int>(minimumCapacity: current.count)
        var rows: [Int] = []
        rows.reserveCapacity(current.count)
        var relatedCount = 0

        for (offset, file) in urls.enumerated() {
            guard let index = current[file], placed.insert(index).inserted else { continue }
            rows.append(index)
            if related.contains(offset) { relatedCount += 1 }
        }

        return (rows, relatedCount)
    }
}
