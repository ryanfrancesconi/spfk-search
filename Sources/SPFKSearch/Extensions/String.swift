// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

extension String {
    /// Normalizes a string by removing case and diacritics for "loose" matching.
    public var normalized: String {
        folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
    }

    /// ``normalized`` with `-` and `_` read as spaces: the form search text is stored and matched in.
    public var foldedForSearch: String {
        normalized
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
    }
}
