// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// Embeds a media file's content as a ``SimilarityVector``.
public protocol SimilarityProvider: Sendable {
    var id: SimilarityProviderID { get }

    /// The number of values in every vector this provider returns.
    var dimension: Int { get }

    /// The vector of `url`'s content. `track` is opaque to the caller and selects one track of a
    /// file holding several; `range` limits analysis to that span, in seconds, for timed media.
    func analyze(_ url: URL, track: UInt64?, range: ClosedRange<TimeInterval>?) async throws -> SimilarityVector
}
