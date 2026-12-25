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

    /// ``withoutCaseOrDiacritics(_:)`` with `-` and `_` read as spaces: the form search text is
    /// stored and matched in. A change to it invalidates every stored index.
    public static func folded(_ text: String) -> String {
        withoutCaseOrDiacritics(text)
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
    }
}
