// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

extension SearchTextQuery {
    /// The query with other forms of its typed words and words related to them added as
    /// alternatives, each in the group of the word it came from and carrying its own tier. Quoted
    /// terms gain nothing.
    ///
    /// - Parameter relatedWords: the source of related words, or `nil` for inflections alone.
    public func widened(relatedWords: SynonymExpander? = nil) -> SearchTextQuery {
        let inflected = addingInflections()

        guard let relatedWords else { return inflected }

        return inflected.addingRelatedWords(from: relatedWords)
    }

    /// The singular of each typed plural, as ``SearchMatchTier/inflection``.
    public func addingInflections() -> SearchTextQuery {
        adding { term in
            guard term.tier == .literal, let singular = Self.singular(of: term.text) else { return [] }

            return [Term(text: singular, tier: .inflection)].compactMap(\.self)
        }
    }

    /// The related words of each typed term: the curated ones as ``SearchMatchTier/curatedSynonym``,
    /// the rest as ``SearchMatchTier/embeddedSynonym``. An inflection is never expanded.
    public func addingRelatedWords(from expander: SynonymExpander) -> SearchTextQuery {
        var widened = self

        for tier in [SearchMatchTier.curatedSynonym, .embeddedSynonym] {
            widened = widened.adding { term in
                guard term.tier == .literal else { return [] }

                return expander.expansions(for: [term.text], through: tier).compactMap { Term(text: $0, tier: tier) }
            }
        }

        return widened
    }

    /// The dictionary form of `word` when `word` is its regular plural, for a single word of four
    /// or more characters. The word is read as English.
    static func singular(of word: String) -> String? {
        guard word.count >= 4, !word.contains(" "),
              let lemma = Lemmatizer.lemma(for: word, language: .english)
        else { return nil }

        if word == lemma + "s" || word == lemma + "es" { return lemma }
        if lemma.hasSuffix("y"), word == lemma.dropLast() + "ies" { return lemma }

        return nil
    }
}
