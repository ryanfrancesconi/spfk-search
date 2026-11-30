// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// Which model, at which version, produced a vector. Vectors are comparable only under one ID, so a
/// store holding vectors under another one discards them.
public struct SimilarityProviderID: Sendable, Hashable, Codable, CustomStringConvertible {
    public let identifier: String
    public let version: String

    public init(identifier: String, version: String) {
        self.identifier = identifier
        self.version = version
    }

    /// `identifier-version`, as a store records it.
    public var stamp: String { "\(identifier)-\(version)" }

    public var description: String { stamp }
}
