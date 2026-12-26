// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// A text as typed prefixes are looked up in it: folded as search text is, with its word starts.
struct SuggestionName: Sendable {
    /// Where a prefix was found, best first.
    enum Place: Comparable {
        case start
        case laterWord
    }

    let folded: [UInt8]

    /// Offsets into `folded`, the first always 0.
    private let wordStarts: [Int]

    /// - Parameter folded: as `SearchTextQuery.Term` folds it.
    init(folded: String) {
        var starts = [0]
        var offset = 0
        var previousIsWord = true

        for scalar in folded.unicodeScalars {
            let isWord = scalar.properties.isAlphabetic || scalar.properties.numericType != nil
            if isWord, !previousIsWord { starts.append(offset) }

            previousIsWord = isWord
            offset += UTF8.width(scalar)
        }

        self.folded = Array(folded.utf8)
        wordStarts = starts
    }

    /// `nil` when `text` folds to nothing.
    init?(text: String) {
        guard let term = SearchTextQuery.Term(text: text) else { return nil }
        self.init(folded: term.text)
    }

    /// The best word of this text `prefix`, folded alike, starts.
    func place(of prefix: [UInt8]) -> Place? {
        guard let start = wordStarts.first(where: { folded[$0...].starts(with: prefix) }) else { return nil }
        return start == 0 ? .start : .laterWord
    }
}
