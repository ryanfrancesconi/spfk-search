// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import FuzzyMatch
import SPFKBase

/// An array of strings representing the searchable fields of a type.
///
/// The first element is given a slight scoring boost (1.1x) to prioritize
/// primary fields such as filename over secondary metadata like artist or album.
public typealias SearchableValue = [String]

/// A type whose instances can be searched by fuzzy text matching.
///
/// ```swift
/// struct AudioFile: Searchable {
///     let filename: String
///     let artist: String
///     var searchableValue: SearchableValue { [filename, artist] }
/// }
///
/// let score = audioFile.similarity(to: DelimitedQuery(string: "piano"))
/// ```
public protocol Searchable: Sendable, Hashable {
    /// The strings to match against when searching this instance.
    ///
    /// Place the most important field first - it receives a scoring boost.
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
        Self.searchValueIsNormalized ? searchableValue : searchableValue.map(\.foldedForSearch)
    }

    /// How `query` matches this element's fields, or `nil` when it does not.
    public func literalMatch(for query: SearchTextQuery) -> LiteralMatch? {
        LiteralMatcher.match(query, fields: foldedSearchFields, filenameFieldCount: Self.searchFilenameFieldCount)
    }

    /// Returns `true` when this item has at least one searchable field that could plausibly
    /// match one of the given query terms - a fast O(n·m) gate before the full fuzzy scorer.
    ///
    /// Skips fuzzy scoring for ~85% of elements on a typical query - `FuzzyMatcher`'s bitmask
    /// prefilter passes most long metadata strings regardless - and eliminates false positives like
    /// `"sci fi"` matching `"Boom, Fire, Fire Crackle"` on shared characters alone.
    ///
    /// Deliberately tolerant, to avoid false negatives:
    ///
    /// - **Separator normalization** - hyphens and underscores are mapped to spaces in both
    ///   terms and candidates so `"sci-fi"` matches `"sci fi"` and vice versa.
    ///
    /// - **Two-thirds prefix** - only the leading `max(3, count*2/3)` characters of each
    ///   normalized term are required to appear as a substring, which tolerates trailing
    ///   typos and single-character insertions (e.g. `"percusion"` → checks `"perc"` →
    ///   passes `"percussion"`, `"whistle"` → checks `"whis"` instead of `"whi"`).
    ///
    /// - **Short-term exclusion** - terms shorter than 3 characters are excluded from the
    ///   gate entirely; when *all* terms are short the method returns `true` unconditionally
    ///   so the fuzzy scorer makes the final call.
    ///
    /// - Parameter terms: Normalised (lowercased, diacritic-folded) query terms, typically
    ///   from ``DelimitedQuery/array``.
    /// - Returns: `true` if a potential match exists or all terms are too short to gate;
    ///   `false` when no term has a near-match in any field (safe to skip fuzzy scoring).
    public func hasNearMatch(terms: [String]) -> Bool {
        let prefixes = Self.nearMatchPrefixes(terms)
        guard prefixes.isNotEmpty else { return true }

        return searchableValue.contains { candidate in
            let folded = Self.foldedForNearMatch(candidate)
            return prefixes.contains { folded.contains($0) }
        }
    }

    /// ``hasNearMatch(terms:)`` for each of `query`'s ``DelimitedQuery/termGroups``: `true` when
    /// every group has a near-match in some field, or one of its
    /// ``DelimitedQuery/wholeQueryTerms`` does. A group of short words only is skipped; when every
    /// group is, only the whole-query terms gate.
    public func hasNearMatch(query: DelimitedQuery) -> Bool {
        guard query.termGroups.count > 1 else { return hasNearMatch(terms: query.array) }

        let groups = query.termGroups
            .map(Self.nearMatchPrefixes)
            .filter(\.isNotEmpty)

        let wholeQuery = Self.nearMatchPrefixes(query.wholeQueryTerms)

        guard groups.isNotEmpty || wholeQuery.isNotEmpty else { return true }

        let candidates = searchableValue.map(Self.foldedForNearMatch)

        func anyContains(_ prefixes: [String]) -> Bool {
            candidates.contains { candidate in prefixes.contains { candidate.contains($0) } }
        }

        return (groups.isNotEmpty && groups.allSatisfy(anyContains)) || anyContains(wholeQuery)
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
        searchValueIsNormalized ? candidate : candidate.foldedForSearch
    }

    /// Returns the fuzzy similarity score between this instance and the query,
    /// or `nil` if no term meets the minimum score threshold.
    ///
    /// - Parameters:
    ///   - query: The parsed search query.
    ///   - minimumScore: The minimum similarity score (0-1) required to return a result.
    /// - Returns: The best match score, or `nil` if below the threshold.
    public func similarity(
        to query: DelimitedQuery,
        minimumScore: UnitInterval
    ) -> UnitInterval? {
        let querySearch = QuerySearch(
            searchableValue: searchableValue,
            query: query,
            minimumScore: minimumScore
        )

        return querySearch.similarity
    }

    /// Returns the fuzzy similarity score between this instance and the query,
    /// or `nil` if no term meets the config's minimum score.
    ///
    /// - Parameters:
    ///   - query: The parsed search query.
    ///   - matchConfig: Matching configuration. Defaults to ``QuerySearch/defaultConfig``.
    /// - Returns: The best match score, or `nil` if below the threshold.
    public func similarity(
        to query: DelimitedQuery,
        matchConfig: MatchConfig? = nil

    ) -> UnitInterval? {
        let querySearch = QuerySearch(
            searchableValue: searchableValue,
            query: query,
            matchConfig: matchConfig
        )

        return querySearch.similarity
    }
}
