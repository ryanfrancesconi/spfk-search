// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The unit a distance is shown in. Distances themselves are always meters.
public enum DistanceUnit: String, Sendable, Hashable, CaseIterable, Codable {
    case miles
    case kilometers

    public var unitLength: UnitLength {
        switch self {
        case .miles: .miles
        case .kilometers: .kilometers
        }
    }

    public func meters(_ value: Double) -> Double {
        Measurement(value: value, unit: unitLength).converted(to: .meters).value
    }

    public func value(fromMeters meters: Double) -> Double {
        Measurement(value: meters, unit: UnitLength.meters).converted(to: unitLength).value
    }
}

/// Where a search's results lie: within one radius of any of its centers, nearest first.
///
/// Persisted as `{"centers": [{"latitude": 45.5, "longitude": -122.6}], "radius": 3218.688,
/// "unit": "miles", "names": ["12345.jpg"]}`.
public struct SearchPlace: Sendable, Hashable, Codable {
    /// A point in degrees.
    public struct Center: Sendable, Hashable, Codable {
        public var latitude: Double
        public var longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    public var centers: [Center]

    /// Meters.
    public var radius: Double

    /// The unit the radius is shown in.
    public var unit: DistanceUnit

    /// What the centers are called: the files searched around, or one place as it was typed and found.
    public var names: [String]

    public init(centers: [Center], radius: Double, unit: DistanceUnit, names: [String]) {
        self.centers = centers
        self.radius = radius
        self.unit = unit
        self.names = names
    }
}
