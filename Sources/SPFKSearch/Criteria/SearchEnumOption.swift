// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// One choice of an enumeration field.
public struct SearchEnumOption: Sendable, Hashable {
    /// Persisted in a rule's operand.
    public let value: String
    public let title: String

    /// Other spellings a rule may hold for this choice.
    public let aliases: [String]

    /// A color drawn beside the title where the choice is a color.
    public let swatch: HexColor?

    public init(value: String, title: String, aliases: [String] = [], swatch: HexColor? = nil) {
        self.value = value
        self.title = title
        self.aliases = aliases
        self.swatch = swatch
    }

    /// Whether `text` is this choice's value or one of its ``aliases``, ignoring case.
    public func matches(_ text: String) -> Bool {
        ([value] + aliases).contains { $0.caseInsensitiveCompare(text) == .orderedSame }
    }
}
