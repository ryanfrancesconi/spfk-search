// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// Where in a field a query was found, best last.
public enum MatchLevel: Int, Sendable, Comparable {
    /// A term found only inside another word.
    case insideWord = 1
    /// Every term at the start of a word.
    case wordStart
    /// The typed words together, in order.
    case phrase
    /// A field that is exactly the query.
    case wholeField

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// How a ``SearchTextQuery`` matched one element's fields.
public struct LiteralMatch: Sendable, Equatable {
    /// The worst tier among the terms that satisfied the groups.
    public let tier: SearchMatchTier
    public let level: MatchLevel
    /// Whether every group matched within the filename fields.
    public let inFilename: Bool

    public init(tier: SearchMatchTier, level: MatchLevel, inFilename: Bool) {
        self.tier = tier
        self.level = level
        self.inFilename = inFilename
    }

    /// The match's place within its tier's band.
    public var score: UnitInterval {
        tier.score(level: level, inFilename: inFilename)
    }
}

/// The one rule of text search: a field contains the term.
public enum LiteralMatcher {
    /// How `query` matches `fields`, or `nil` when some group of it has no term in any field. An
    /// empty query matches nothing.
    ///
    /// Each group takes the best tier among its terms that match, and reads its word start and
    /// filename from the terms of that tier. Comparison is by UTF-8 bytes, so both sides must be
    /// folded alike.
    ///
    /// - Parameter fields: folded as `SearchTextQuery` folds, filename fields first.
    /// - Parameter filenameFieldCount: how many leading fields are the filename.
    public static func match(_ query: SearchTextQuery, fields: [String], filenameFieldCount: Int) -> LiteralMatch? {
        guard query.groups.isNotEmpty else { return nil }

        var tier = SearchMatchTier.literal
        var everyGroupStartsAWord = true
        var everyGroupInFilename = true
        var equalsAField = false

        for group in query.groups {
            var found: GroupMatch?

            for term in group {
                if let found, term.tier < found.tier || found.isComplete { continue }

                guard let match = groupMatch(of: term, in: fields, filenameFieldCount: filenameFieldCount) else { continue }

                if let current = found, current.tier == match.tier {
                    found = current.merged(with: match)
                } else {
                    found = match
                }
            }

            guard let found else { return nil }

            tier = min(tier, found.tier)
            everyGroupStartsAWord = everyGroupStartsAWord && found.startsAWord
            everyGroupInFilename = everyGroupInFilename && found.inFilename
            equalsAField = found.equalsAField
        }

        let level: MatchLevel

        if let phrase = query.typedPhrase {
            switch tier == .literal ? bestOccurrence(of: phrase, in: fields) : .none {
            case .wholeField: level = .wholeField
            case .wordStart, .insideWord: level = .phrase
            case .none: level = everyGroupStartsAWord ? .wordStart : .insideWord
            }
        } else if query.groups.count == 1, equalsAField {
            level = .wholeField
        } else {
            level = everyGroupStartsAWord ? .wordStart : .insideWord
        }

        return LiteralMatch(tier: tier, level: level, inFilename: everyGroupInFilename)
    }
}

// MARK: - Scanning

extension LiteralMatcher {
    private struct GroupMatch {
        var tier: SearchMatchTier
        var startsAWord: Bool
        var inFilename: Bool
        var equalsAField: Bool

        /// Nothing a further term or field could improve.
        var isComplete: Bool { startsAWord && inFilename && equalsAField }

        func merged(with other: GroupMatch) -> GroupMatch {
            GroupMatch(
                tier: tier,
                startsAWord: startsAWord || other.startsAWord,
                inFilename: inFilename || other.inFilename,
                equalsAField: equalsAField || other.equalsAField
            )
        }
    }

    private enum Occurrence: Int, Comparable {
        case none, insideWord, wordStart, wholeField

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private static func groupMatch(of term: SearchTextQuery.Term, in fields: [String], filenameFieldCount: Int) -> GroupMatch? {
        var match: GroupMatch?

        for (index, field) in fields.enumerated() {
            let occurrence = occurrence(of: term.text, in: field)
            guard occurrence != .none else { continue }

            let here = GroupMatch(
                tier: term.tier,
                startsAWord: occurrence >= .wordStart,
                inFilename: index < filenameFieldCount,
                equalsAField: occurrence == .wholeField
            )

            let merged = match?.merged(with: here) ?? here
            match = merged

            if merged.isComplete { break }
        }

        return match
    }

    private static func bestOccurrence(of needle: String, in fields: [String]) -> Occurrence {
        var best = Occurrence.none

        for field in fields {
            best = max(best, occurrence(of: needle, in: field))
            if best == .wholeField { break }
        }

        return best
    }

    /// The best place `needle` is found in `field`.
    private static func occurrence(of needle: String, in field: String) -> Occurrence {
        let found = needle.utf8.withContiguousStorageIfAvailable { needleBytes in
            field.utf8.withContiguousStorageIfAvailable { fieldBytes in
                occurrence(of: needleBytes, in: fieldBytes)
            }
        }

        if case let .some(.some(occurrence)) = found { return occurrence }

        // A bridged string without contiguous UTF-8 storage.
        return ContiguousArray(needle.utf8).withUnsafeBufferPointer { needleBytes in
            ContiguousArray(field.utf8).withUnsafeBufferPointer { fieldBytes in
                occurrence(of: needleBytes, in: fieldBytes)
            }
        }
    }

    private static func occurrence(of needle: UnsafeBufferPointer<UInt8>, in field: UnsafeBufferPointer<UInt8>) -> Occurrence {
        let count = needle.count
        guard count > 0, count <= field.count else { return .none }

        let first = needle[0]
        var best = Occurrence.none
        var start = 0
        let lastStart = field.count - count

        while start <= lastStart {
            guard field[start] == first, matches(needle, in: field, at: start) else {
                start += 1
                continue
            }

            if count == field.count { return .wholeField }
            if start == 0 || !endsInAlphanumeric(field, before: start) { return .wordStart }

            best = .insideWord
            start += 1
        }

        return best
    }

    private static func matches(_ needle: UnsafeBufferPointer<UInt8>, in field: UnsafeBufferPointer<UInt8>, at start: Int) -> Bool {
        var offset = 1

        while offset < needle.count {
            guard field[start + offset] == needle[offset] else { return false }
            offset += 1
        }

        return true
    }

    /// Whether the scalar ending just before `index` is a letter or a number.
    private static func endsInAlphanumeric(_ bytes: UnsafeBufferPointer<UInt8>, before index: Int) -> Bool {
        let last = bytes[index - 1]

        if last < 0x80 {
            return (last >= 0x30 && last <= 0x39) || (last >= 0x41 && last <= 0x5A) || (last >= 0x61 && last <= 0x7A)
        }

        var start = index - 1
        while start > 0, bytes[start] & 0xC0 == 0x80 { start -= 1 }

        var iterator = UnsafeBufferPointer(rebasing: bytes[start ..< index]).makeIterator()
        var decoder = UTF8()

        guard case let .scalarValue(scalar) = decoder.decode(&iterator) else { return false }

        return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
    }
}
