// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// The searchable fields of a type, filename fields first.
public typealias SearchableValue = [String]

/// A type whose instances can be searched by the text of their fields.
public protocol Searchable: Sendable, Hashable {
    /// The strings to match against when searching this instance, with the
    /// ``searchFilenameFieldCount`` filename fields first.
    var searchableValue: SearchableValue { get }

    /// Whether every field of ``searchableValue`` is already `normalized`, with `-` and `_` read as
    /// spaces, so ``hasNearMatch(terms:)`` can skip folding each one again. `false` by default.
    static var searchValueIsNormalized: Bool { get }

    /// How many leading fields of ``searchableValue`` are the filename. A match within them ranks
    /// above one in other metadata. 1 by default.
    static var searchFilenameFieldCount: Int { get }
}

extension Searchable {
    public static var searchValueIsNormalized: Bool { false }

    public static var searchFilenameFieldCount: Int { 1 }

    /// ``searchableValue`` folded as ``SearchTextQuery`` folds its terms.
    public var foldedSearchFields: [String] {
        Self.searchValueIsNormalized ? searchableValue : searchableValue.map(SearchText.folded)
    }

    /// How `query` matches this element's fields, or `nil` when it does not.
    public func literalMatch(for query: SearchTextQuery) -> LiteralMatch? {
        LiteralMatcher.match(query, fields: foldedSearchFields, filenameFieldCount: Self.searchFilenameFieldCount)
    }

    /// Whether some field holds the leading two-thirds (at least three characters) of any term,
    /// with `-` and `_` read as spaces: a cheap gate that tolerates a trailing typo
    /// (`"percusion"` passes `"percussion"`).
    ///
    /// Terms under three characters are not tested; when every term is, the answer is `true`.
    ///
    /// - Parameter terms: Lowercased, diacritic-folded terms, typically ``DelimitedQuery/array``.
    public func hasNearMatch(terms: [String]) -> Bool {
        let prefixes = Self.nearMatchPrefixes(terms)
        guard prefixes.isNotEmpty else { return true }

        return searchableValue.contains { candidate in
            let folded = Self.foldedForNearMatch(candidate)
            return prefixes.contains { folded.contains($0) }
        }
    }

    /// The leading two-thirds of each term of at least three characters, separators flattened.
    private static func nearMatchPrefixes(_ terms: [String]) -> [String] {
        terms.filter { $0.count >= 3 }.map { term in
            let normTerm = term
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
            return String(normTerm.prefix(max(3, normTerm.count * 2 / 3)))
        }
    }

    /// Folded the way query terms are, so a lowercase `"explo"` finds `"EXPLOSIONS"`.
    private static func foldedForNearMatch(_ candidate: String) -> String {
        searchValueIsNormalized ? candidate : SearchText.folded(candidate)
    }
}
