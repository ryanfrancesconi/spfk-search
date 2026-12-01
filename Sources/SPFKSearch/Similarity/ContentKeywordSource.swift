// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// Describes a file's content in words, best first.
public protocol ContentKeywordSource: Sendable {
    func keywords(for url: URL) async throws -> [String]
}
