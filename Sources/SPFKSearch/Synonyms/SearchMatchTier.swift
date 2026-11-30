// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// How a search result was reached, best first. Each tier scores within its own band and the
/// bands never overlap, so sorting by score sorts by tier.
///
/// The gap [0.6, 0.65) is reserved for translated terms. A new tier takes a gap rather than moving
/// an existing band.
/// ``inflection`` holds the upper half of what was the translated-term gap, since it has to sit
/// between typed and curated.
public enum SearchMatchTier: Int, Sendable, Comparable, CaseIterable {
    /// What the user typed.
    case literal
    /// Another form of a typed word: the singular of a plural.
    case inflection
    /// A ``CuratedSynonyms`` member of a query term.
    case curatedSynonym
    /// A vocabulary term near a query term in the word embedding.
    case embeddedSynonym
    /// A file whose content is near a typed phrase in a ``SimilarityTextEncoder``'s vector space.
    case content
    /// A file ranked against a request's reference: its content near a reference file's, by
    /// ``SimilarityProvider``, or its location near a ``SearchPlace``'s centers.
    case similarity
    /// A word of the library spelled close to a typed one, searched when nothing matched as typed.
    case nearSpelling

    /// Higher ranks better: `.literal > .curatedSynonym`.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue > rhs.rawValue
    }

    /// Whether the tier is a related word or content, not a form or spelling of what was typed. A
    /// similarity match is not related: it answers a reference, not typed text.
    public var isRelated: Bool {
        self == .curatedSynonym || self == .embeddedSynonym || self == .content
    }

    /// The scores this tier can produce.
    public var band: ClosedRange<UnitInterval> {
        switch self {
        case .literal: 0.7 ... 1
        case .inflection: 0.65 ... UnitInterval(0.7).nextDown
        case .curatedSynonym: 0.5 ... UnitInterval(0.6).nextDown
        case .embeddedSynonym: 0.4 ... UnitInterval(0.5).nextDown
        case .content: 0.3 ... UnitInterval(0.4).nextDown
        case .similarity: 0.2 ... UnitInterval(0.3).nextDown
        case .nearSpelling: 0.1 ... UnitInterval(0.2).nextDown
        }
    }

    /// The score of a ``LiteralMatch`` of this tier: `level` decides first, and a filename match
    /// ranks above a metadata match of the same level.
    public func score(level: MatchLevel, inFilename: Bool) -> UnitInterval {
        let steps = UnitInterval(MatchLevel.wholeField.rawValue - MatchLevel.insideWord.rawValue)
        let levelQuality = UnitInterval(level.rawValue - MatchLevel.insideWord.rawValue) / steps * 0.85

        return placed(quality: levelQuality + (inFilename ? 0.15 : 0))
    }

    /// The score of the match at `rank` of `count` ranked matches, rank 0 best, spread over the band.
    public func score(rank: Int, of count: Int) -> UnitInterval {
        guard count > 1 else { return placed(quality: 1) }

        return placed(quality: 1 - UnitInterval(rank) / UnitInterval(count - 1))
    }

    private func placed(quality: UnitInterval) -> UnitInterval {
        let band = band
        let width = band.upperBound.nextUp - band.lowerBound
        let q = min(max(quality, 0), 1)

        return min(band.lowerBound + q * width, band.upperBound)
    }
}
