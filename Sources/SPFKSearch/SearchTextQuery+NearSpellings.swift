// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

extension SearchTextQuery {
    /// A query searched in place of the typed one.
    public struct NearSpellingCorrection: Sendable, Hashable {
        /// The typed query with each corrected term replaced by its near spellings, as
        /// ``SearchMatchTier/nearSpelling``.
        public let query: SearchTextQuery

        /// The words searched in place of typed ones: each corrected term's nearest first, then
        /// each one's second.
        public let shownInstead: [String]
    }

    /// Whether any term could be corrected: typed, unquoted, and a single word of letters long
    /// enough for ``SearchVocabularyIndex/editLimit(forLength:)`` to allow an edit.
    public var hasCorrectableTerm: Bool {
        groups.contains { $0.contains(where: Self.isCorrectable) }
    }

    /// The typed query corrected to words of `vocabulary`, or `nil` when no term has a correction.
    ///
    /// A term is corrected only when no word of `vocabulary` contains it, so a word the library
    /// holds stays as typed beside a misspelled one. A quoted term and a term with no near word
    /// stay as typed too. Call on the query as typed, not widened.
    ///
    /// - Parameter limit: the most near spellings one term is replaced by.
    public func correctedForNearSpellings(
        in vocabulary: SearchVocabularyIndex,
        limit: Int = 3
    ) -> NearSpellingCorrection? {
        var ranked: [[String]] = []

        let corrected = groups.map { group in
            group.flatMap { term -> [Term] in
                guard Self.isCorrectable(term), !vocabulary.holds(term.text) else { return [term] }

                let near = vocabulary.nearSpellings(of: term.text, limit: limit)
                let terms = near.compactMap { Term(text: $0, tier: .nearSpelling) }

                guard terms.isNotEmpty else { return [term] }

                ranked.append(near)
                return terms
            }
        }

        guard ranked.isNotEmpty else { return nil }

        var shown: [String] = []

        for rank in 0 ..< limit {
            for words in ranked where rank < words.count && !shown.contains(words[rank]) {
                shown.append(words[rank])
            }
        }

        return NearSpellingCorrection(
            query: SearchTextQuery(groups: corrected, typedPhrase: nil, originalString: originalString),
            shownInstead: shown
        )
    }

    private static func isCorrectable(_ term: Term) -> Bool {
        term.tier == .literal && !term.isQuoted
            && SearchVocabularyIndex.editLimit(forLength: term.text.unicodeScalars.count) > 0
            && SearchVocabularyIndex.isWord(term.text)
    }
}
