// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The forms text is compared in when matching loosely.
public enum SearchText {
    /// `text` without case or diacritics: `Café` is `cafe`. `-` and `_` are kept.
    public static func withoutCaseOrDiacritics(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
    }

    /// ``withoutCaseOrDiacritics(_:)`` with `-` and `_` read as spaces and each run of whitespace
    /// one space, line breaks kept: the form search text is stored and matched in. A change to it
    /// invalidates every stored index.
    public static func folded(_ text: String) -> String {
        collapsingWhitespace(
            withoutCaseOrDiacritics(text)
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
        )
    }

    /// `text` with each line trimmed, each run of whitespace in it one space, and empty lines dropped.
    public static func collapsingWhitespace(_ text: String) -> String {
        guard needsCollapsing(text) else { return text }

        return text.split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Most text needs nothing, and every field of a library passes here.
    private static func needsCollapsing(_ text: String) -> Bool {
        var isAfterSpace = true

        for scalar in text.unicodeScalars {
            if scalar == " " || scalar == "\n" {
                if isAfterSpace { return true }
                isAfterSpace = true
            } else {
                if scalar.properties.isWhitespace { return true }
                isAfterSpace = false
            }
        }

        return isAfterSpace && !text.isEmpty
    }
}
