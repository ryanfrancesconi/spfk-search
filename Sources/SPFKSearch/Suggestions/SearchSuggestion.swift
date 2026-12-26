// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// A row offered for the word being typed.
public struct SearchSuggestion: Sendable, Hashable {
    /// What the row shows.
    public let title: String

    /// What replaces the typed word, its trailing space or `:` included.
    public let insertion: String

    /// A library word or phrase. Quoted unless the query reads it as one plain word, since
    /// unquoted words match separately.
    static func word(_ text: String) -> SearchSuggestion {
        SearchSuggestion(title: text, insertion: quotedIfNeeded(text) + " ")
    }

    static func field(title: String, typedName: String) -> SearchSuggestion {
        SearchSuggestion(title: title, insertion: quotedIfNeeded(typedName) + ":")
    }

    private static func quotedIfNeeded(_ text: String) -> String {
        SearchQueryToken.isPlainWord(text) ? text : "\"\(text)\""
    }
}

extension SearchFieldCatalog {
    /// The listed fields with a word of their title or typed name starting with `prefix`: those
    /// starting with it first, then by title. A field typed text cannot name is left out.
    public func suggestions(for prefix: String, limit: Int = 4) -> [SearchSuggestion] {
        guard let prefix = SuggestionName(text: prefix)?.folded else { return [] }

        let found = entries.compactMap { entry -> (place: SuggestionName.Place, entry: Entry, typedName: String)? in
            guard let typedName = entry.typedName else { return nil }

            let places = [entry.title, typedName].compactMap { SuggestionName(text: $0)?.place(of: prefix) }
            return places.min().map { ($0, entry, typedName) }
        }

        return found
            .sorted {
                $0.place != $1.place ? $0.place < $1.place : $0.entry.title.standardCompare(with: $1.entry.title)
            }
            .prefix(limit)
            .map { .field(title: $0.entry.title, typedName: $0.typedName) }
    }
}
