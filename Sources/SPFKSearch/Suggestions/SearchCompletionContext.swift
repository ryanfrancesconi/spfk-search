// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The word being typed at the caret of a search field, to be completed.
public struct SearchCompletionContext: Sendable, Hashable {
    /// What a suggestion's insertion replaces. Ends at the caret.
    public let range: Range<String.Index>

    /// The text in `range`.
    public let prefix: String

    /// Whether a field name can go here. Not inside a comma list without spaces: `rain,Artist:`
    /// names no field.
    public let offersFields: Bool

    /// `nil` when nothing should be offered: text is selected, the caret is after a space, inside a
    /// word or in a quoted run, or the word is a number, a capitalized `AND`, `OR` or `NOT`, or a
    /// field's value.
    ///
    /// A comma ends a word as a space does, and a leading `-` is not part of it.
    public init?(text: String, selection: Range<String.Index>) {
        guard selection.isEmpty else { return nil }

        let caret = selection.lowerBound
        let tokens = SearchQueryToken.tokenize(text)

        guard let position = tokens.firstIndex(where: { $0.range.lowerBound < caret && caret <= $0.range.upperBound }),
              tokens[position].kind == .word
        else { return nil }

        let token = tokens[position]
        let endsToken = caret == token.range.upperBound

        if !endsToken, text[caret] != "," { return nil }

        if position > 0, tokens[position - 1].kind == .symbol { return nil }

        // Typed against a quote or a symbol, the word runs on past the caret.
        if position + 1 < tokens.count, tokens[position + 1].range.lowerBound == caret,
           [.quoted, .symbol].contains(tokens[position + 1].kind) {
            return nil
        }

        var start = token.range.lowerBound
        let lastComma = text[start ..< caret].lastIndex(of: ",")

        if let lastComma {
            start = text.index(after: lastComma)
        } else if token.isNegated {
            start = text.index(after: start)
        }

        let prefix = String(text[start ..< caret])
        let word = SearchQueryToken(kind: .word, text: prefix, range: start ..< caret)

        guard !word.isKeyword, !word.isNumber, SearchTextQuery.Term(text: prefix) != nil else { return nil }

        range = start ..< caret
        self.prefix = prefix
        offersFields = lastComma == nil && endsToken
    }
}
