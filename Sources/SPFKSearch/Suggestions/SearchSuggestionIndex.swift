// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// The words and phrases a library's chosen fields hold, for completing a typed word.
///
/// Spelled as most files spell them. Spellings that fold alike are one entry.
public struct SearchSuggestionIndex: Sendable {
    private struct Entry: Sendable {
        let text: String
        let name: SuggestionName

        /// The entries this one is an inflection of, by index.
        let stems: [Int]
    }

    private static let admittedLength = 2 ... 48

    /// Most used first, then by spelling.
    private let entries: [Entry]

    public var count: Int { entries.count }

    /// O(total text length) plus the sort. An item is admitted at 2 to 48 characters, holding a
    /// letter and no `"`.
    public init(values: some Sequence<SearchSuggestionValue>) {
        var usesBySpelling: [String: Int] = [:]

        for value in values {
            for item in value.items {
                let text = item.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                usesBySpelling[text, default: 0] += value.uses
            }
        }

        var merged: [String: (text: String, textUses: Int, uses: Int)] = [:]

        for (text, uses) in usesBySpelling where Self.admits(text) {
            guard let folded = SearchTextQuery.Term(text: text)?.text else { continue }

            guard let held = merged[folded] else {
                merged[folded] = (text, uses, uses)
                continue
            }

            // The smaller spelling wins a tie, so the choice does not follow hash order.
            let isBetter = uses != held.textUses ? uses > held.textUses : text < held.text
            merged[folded] = (isBetter ? text : held.text, max(uses, held.textUses), held.uses + uses)
        }

        let ordered = merged.sorted {
            $0.value.uses != $1.value.uses ? $0.value.uses > $1.value.uses : $0.value.text.standardCompare(with: $1.value.text)
        }

        let indexes = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.key, $0) })

        entries = ordered.map { folded, value in
            Entry(
                text: value.text,
                name: SuggestionName(folded: folded),
                stems: Self.stems(of: folded).compactMap { indexes[$0] }
            )
        }
    }

    /// The entries with a word starting with `prefix`: those starting with it first, each part most
    /// used first.
    ///
    /// An entry is left out when it is another match plus `s`, `es`, `d` or `ed`: search matches
    /// inside words, so the shorter one finds its files. O(entries).
    public func suggestions(for prefix: String, limit: Int = 8) -> [SearchSuggestion] {
        guard limit > 0, let prefix = SuggestionName(text: prefix)?.folded else { return [] }

        var leading: [String] = []
        var later: [String] = []

        for entry in entries {
            guard let place = entry.name.place(of: prefix),
                  !entry.stems.contains(where: { entries[$0].name.place(of: prefix) != nil })
            else { continue }

            switch place {
            case .start:
                leading.append(entry.text)
                if leading.count == limit { return leading.map(SearchSuggestion.word) }
            case .laterWord:
                if later.count < limit { later.append(entry.text) }
            }
        }

        return (leading + later).prefix(limit).map(SearchSuggestion.word)
    }

    private static func admits(_ text: String) -> Bool {
        admittedLength.contains(text.count) && text.contains(where: \.isLetter) && !text.contains("\"")
    }

    private static func stems(of folded: String) -> [String] {
        ["s", "es", "d", "ed"].filter(folded.hasSuffix).map { String(folded.dropLast($0.count)) }
    }
}
