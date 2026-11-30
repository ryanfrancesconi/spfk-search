// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// Embeds a described phrase in the vector space of a ``SimilarityProvider``.
public protocol SimilarityTextEncoder: Sendable {
    /// Equal to the ID of the provider whose vectors this encoder's are compared against.
    var id: SimilarityProviderID { get }

    func encode(_ text: String) async throws -> SimilarityVector
}
