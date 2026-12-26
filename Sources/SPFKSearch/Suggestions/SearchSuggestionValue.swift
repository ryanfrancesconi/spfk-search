// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// One stored value a ``SearchSuggestionIndex`` reads its words from.
public struct SearchSuggestionValue: Sendable, Hashable {
    /// How the value holds its items.
    public enum Form: Sendable, Hashable {
        /// The value is one item.
        case whole

        /// Items separated by commas only, as in a place name.
        case commaSeparated

        /// Items separated by `,`, `;`, `/` or a line break.
        case list
    }

    public let text: String

    /// How many times the value is stored.
    public let uses: Int
    public let form: Form

    public init(text: String, uses: Int, form: Form) {
        self.text = text
        self.uses = uses
        self.form = form
    }

    var items: [Substring] {
        switch form {
        case .whole: [text[...]]
        case .commaSeparated: text.split(separator: ",")
        case .list: text.split { ",;/".contains($0) || $0.isNewline }
        }
    }
}
