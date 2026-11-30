// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.advancedSearch))
struct SearchReferencePlaceTests {
    private let place = SearchPlace(
        centers: [SearchPlace.Center(latitude: 45.5, longitude: -122.6)],
        radius: 3218.688,
        unit: .miles,
        names: ["Mt Tabor (Portland, OR, United States)"]
    )

    @Test func aPlaceRoundTripsUnderItsOwnKey() throws {
        let request = SearchRequest(text: "dog", reference: .place(place))
        let data = try JSONEncoder().encode(request)

        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let reference = try #require(object["reference"] as? [String: Any])
        #expect(Set(reference.keys) == ["place"])

        #expect(try JSONDecoder().decode(SearchRequest.self, from: data) == request)
    }

    @Test func aPlaceIsReadFromItsDocumentedShape() throws {
        let json = #"{"reference": {"place": {"centers": [{"latitude": 45.5, "longitude": -122.6}], "radius": 3218.688, "unit": "miles", "names": ["Mt Tabor (Portland, OR, United States)"]}}}"#
        let request = try JSONDecoder().decode(SearchRequest.self, from: Data(json.utf8))

        #expect(request.reference == .place(place))
        #expect(!request.isEmpty)
        #expect(request.hasNoCriteriaOrText)
    }

    @Test func aPlaceWithNoCentersIsNoReference() {
        var empty = place
        empty.centers = []

        #expect(SearchReference.place(empty).isEmpty)
        #expect(SearchRequest(reference: .place(empty)).reference == nil)
        #expect(SearchRequest(reference: .place(empty)).isEmpty)
    }

    @Test func aPlaceHasNoFilesAndExcludingFilesLeavesIt() {
        let reference = SearchReference.place(place)

        #expect(reference.files.isEmpty)
        #expect(reference.excluding(files: [URL(fileURLWithPath: "/a.jpg")]) == reference)
    }

    @Test func aPlaceInAnUnknownUnitIsNotRead() throws {
        let json = #"{"text": "dog", "reference": {"place": {"centers": [], "radius": 1, "unit": "furlongs", "names": []}}}"#

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SearchRequest.self, from: Data(json.utf8))
        }
    }

    @Test func unitsConvertBothWays() {
        #expect(abs(DistanceUnit.miles.meters(2) - 3218.688) < 0.001)
        #expect(abs(DistanceUnit.kilometers.value(fromMeters: 2500) - 2.5) < 0.000_001)
    }
}
