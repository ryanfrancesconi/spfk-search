// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// The free text of a search, parsed into what a file must contain.
///
/// Words separated by spaces are all required. A comma outside quotes makes the query a list of
/// alternatives instead, each part one term. A `"..."` run is one term matched as written.
public struct SearchTextQuery: Sendable, Hashable {
    public struct Term: Sendable, Hashable {
        /// Folded as `String.foldedForSearch`, whitespace collapsed to single spaces.
        public let text: String
        /// Typed inside quotes: never widened.
        public let isQuoted: Bool
        /// How the term got into the query.
        public let tier: SearchMatchTier

        /// `nil` when `text` folds to nothing.
        public init?(text: String, isQuoted: Bool = false, tier: SearchMatchTier = .literal) {
            var folded = text.foldedForSearch
                .split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")

            guard folded.isNotEmpty else { return nil }

            // Native UTF-8 storage, which `LiteralMatcher` reads without copying.
            folded.makeContiguousUTF8()

            self.text = folded
            self.isQuoted = isQuoted
            self.tier = tier
        }
    }

    /// Every group must match, through any one of its terms.
    public let groups: [[Term]]

    /// The typed terms joined by single spaces, for a space-delimited query of more than one term.
    /// Used by ranking only.
    public let typedPhrase: String?

    public let originalString: String

    public var isEmpty: Bool { groups.isEmpty }

    public init(string: String) {
        originalString = string

        let pieces = Self.pieces(of: string)

        if pieces.contains(.comma) {
            let alternatives = pieces
                .split(separator: .comma, omittingEmptySubsequences: true)
                .compactMap { Self.term(ofListPart: Array($0)) }

            groups = alternatives.isEmpty ? [] : [alternatives]
            typedPhrase = nil
        } else {
            let terms = pieces.flatMap(Self.terms(ofRun:))

            groups = terms.map { [$0] }
            typedPhrase = terms.count > 1 ? Self.contiguous(terms.map(\.text).joined(separator: " ")) : nil
        }
    }

    private init(groups: [[Term]], typedPhrase: String?, originalString: String) {
        self.groups = groups
        self.typedPhrase = typedPhrase
        self.originalString = originalString
    }

    /// The query with `alternatives` of each unquoted term appended to that term's group. A term a
    /// group already holds is not added twice.
    public func adding(_ alternatives: (Term) -> [Term]) -> SearchTextQuery {
        let widened = groups.map { group in
            var out = group

            for term in group where !term.isQuoted {
                for alternative in alternatives(term) where !out.contains(where: { $0.text == alternative.text }) {
                    out.append(alternative)
                }
            }

            return out
        }

        return SearchTextQuery(groups: widened, typedPhrase: typedPhrase, originalString: originalString)
    }
}

// MARK: - Parsing

extension SearchTextQuery {
    private enum Piece: Equatable {
        case comma
        case quoted(String)
        case text(String)
    }

    /// `string` cut at quotes and at commas outside them. An unclosed quote runs to the end.
    private static func pieces(of string: String) -> [Piece] {
        var out: [Piece] = []
        var index = string.startIndex
        var runStart = index

        func closeRun(at end: String.Index) {
            if runStart < end { out.append(.text(String(string[runStart ..< end]))) }
        }

        while index < string.endIndex {
            let character = string[index]

            if character == "\"" {
                closeRun(at: index)

                let contentStart = string.index(after: index)
                let close = string[contentStart...].firstIndex(of: "\"")

                out.append(.quoted(String(string[contentStart ..< (close ?? string.endIndex)])))
                index = close.map { string.index(after: $0) } ?? string.endIndex
                runStart = index

            } else if character == "," {
                closeRun(at: index)
                out.append(.comma)
                index = string.index(after: index)
                runStart = index

            } else {
                index = string.index(after: index)
            }
        }

        closeRun(at: string.endIndex)

        return out
    }

    /// One term per word of an unquoted run, and one for a quoted run.
    private static func terms(ofRun piece: Piece) -> [Term] {
        switch piece {
        case .comma:
            []
        case let .quoted(content):
            [Term(text: content, isQuoted: true)].compactMap(\.self)
        case let .text(run):
            run.split(whereSeparator: \.isWhitespace).compactMap { Term(text: String($0)) }
        }
    }

    /// The one term of a comma-list part: quoted when the part is a single quoted run, otherwise
    /// its text as a phrase with any quote marks dropped.
    private static func term(ofListPart part: [Piece]) -> Term? {
        var texts: [String] = []
        var quotedCount = 0

        for piece in part {
            switch piece {
            case .comma:
                continue
            case let .quoted(content):
                texts.append(content)
                quotedCount += 1
            case let .text(run):
                guard run.contains(where: { !$0.isWhitespace }) else { continue }
                texts.append(run)
            }
        }

        return Term(text: texts.joined(separator: " "), isQuoted: quotedCount == 1 && texts.count == 1)
    }

    private static func contiguous(_ string: String) -> String {
        var out = string
        out.makeContiguousUTF8()
        return out
    }
}
