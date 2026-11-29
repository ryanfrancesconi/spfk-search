// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// How a search result was reached, best first. Each tier scores within its own band and the
/// bands never overlap, so sorting by score sorts by tier.
///
/// The gaps are reserved: [0.6, 0.65) for translated terms, [0.3, 0.4) for detected labels and
/// [0.2, 0.3) for similarity. A new tier takes its gap rather than moving an existing band.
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
    /// A word of the library spelled close to a typed one, searched when nothing matched as typed.
    case nearSpelling

    /// Higher ranks better: `.literal > .curatedSynonym`.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue > rhs.rawValue
    }

    /// Whether the tier is a related word, not a form or spelling of what was typed.
    public var isRelated: Bool {
        self == .curatedSynonym || self == .embeddedSynonym
    }

    /// The scores this tier can produce.
    public var band: ClosedRange<UnitInterval> {
        switch self {
        case .literal: 0.7 ... 1
        case .inflection: 0.65 ... UnitInterval(0.7).nextDown
        case .curatedSynonym: 0.5 ... UnitInterval(0.6).nextDown
        case .embeddedSynonym: 0.4 ... UnitInterval(0.5).nextDown
        case .nearSpelling: 0.1 ... UnitInterval(0.2).nextDown
        }
    }

    /// `quality` placed within ``band``. A literal score is the scorer's own and passes through.
    public func score(quality: UnitInterval) -> UnitInterval {
        guard self != .literal else { return quality }

        return placed(quality: quality)
    }

    /// The score of a ``LiteralMatch`` of this tier: `level` decides first, and a filename match
    /// ranks above a metadata match of the same level.
    public func score(level: MatchLevel, inFilename: Bool) -> UnitInterval {
        let steps = UnitInterval(MatchLevel.wholeField.rawValue - MatchLevel.insideWord.rawValue)
        let levelQuality = UnitInterval(level.rawValue - MatchLevel.insideWord.rawValue) / steps * 0.85

        return placed(quality: levelQuality + (inFilename ? 0.15 : 0))
    }

    private func placed(quality: UnitInterval) -> UnitInterval {
        let band = band
        let width = band.upperBound.nextUp - band.lowerBound
        let q = min(max(quality, 0), 1)

        return min(band.lowerBound + q * width, band.upperBound)
    }

    /// The quality of a scorer result in `0...1`, for ``score(quality:)``.
    public static func quality(ofLiteralScore score: UnitInterval) -> UnitInterval {
        let floor = QuerySearch.defaultConfig.minScore
        return min(max((score - floor) / (1 - floor), 0), 1)
    }
}
