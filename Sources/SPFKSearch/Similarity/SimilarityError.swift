// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

public enum SimilarityError: Error, Equatable, Sendable, LocalizedError {
    /// No values, or no vectors to query by.
    case empty
    /// Every value is zero, so there is no direction.
    case zeroLength
    /// A value is NaN or infinite.
    case nonFinite
    /// A vector or row of `actual` values where `expected` were required.
    case dimensionMismatch(expected: Int, actual: Int)
    /// A row of an index that is zero or holds a non-finite value.
    case invalidRow(Int)
    /// `actual` vectors for `expected` words.
    case countMismatch(expected: Int, actual: Int)

    public var errorDescription: String? {
        switch self {
        case .empty:
            "The vector is empty."
        case .zeroLength:
            "The vector has zero length."
        case .nonFinite:
            "The vector holds a value that is not finite."
        case let .dimensionMismatch(expected, actual):
            "The vector has \(actual) values where \(expected) were expected."
        case let .invalidRow(row):
            "Row \(row) of the index is zero or not finite."
        case let .countMismatch(expected, actual):
            "There are \(actual) vectors where \(expected) were expected."
        }
    }
}
