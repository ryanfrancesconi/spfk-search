// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// Which words of a ``ContentKeywordVocabulary`` describe a vector: those whose calibrated logit,
/// `scale × cosine + bias`, is at or above `floor`, at most `limit` of them.
///
/// `scale` and `bias` are the model's own calibration, so `floor` is comparable across models.
public struct ContentKeywordRule: Sendable, Hashable, Codable {
    public static let defaultFloor: Float = -5
    public static let defaultLimit = 5

    public var scale: Float
    public var bias: Float
    public var floor: Float
    public var limit: Int

    public init(scale: Float, bias: Float, floor: Float = Self.defaultFloor, limit: Int = Self.defaultLimit) {
        self.scale = scale
        self.bias = bias
        self.floor = floor
        self.limit = limit
    }

    public func logit(cosine: Float) -> Float {
        scale * cosine + bias
    }
}
