// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.advancedSearch))
struct SearchRequestReferenceTests {
    private let photo = URL(fileURLWithPath: "/Volumes/Photos/12345.jpg")
    private let sound = URL(fileURLWithPath: "/Volumes/Sounds/door slam.wav")

    /// The request as a build without references reads it.
    private struct OlderRequest: Decodable {
        var text: String?
        var criteria: SearchCriteria?
    }

    private func json(_ request: SearchRequest) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request))
        return try #require(object as? [String: Any])
    }

    @Test func aRequestWithNoReferenceEncodesNoKeyForIt() throws {
        let keys = try json(SearchRequest(text: "rain")).keys
        #expect(!keys.contains("reference"))
        #expect(try JSONDecoder().decode(SearchRequest.self, from: Data(#"{"text":"rain"}"#.utf8)).reference == nil)
    }

    @Test func aReferenceRoundTripsWithItsTrackAndRange() throws {
        let reference = SearchReference.files([
            FileReference(url: photo),
            FileReference(url: sound, track: 3, range: 1.5 ... 4),
        ])
        let request = SearchRequest(text: "dog", scope: .displayed, exactOnly: true, reference: reference)

        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(SearchRequest.self, from: data)

        #expect(decoded == request)
        #expect(decoded.reference?.files.map(\.url) == [photo, sound])
        #expect(decoded.reference?.files.last?.range == 1.5 ... 4)
    }

    @Test func aWholeFileReferenceEncodesNeitherTrackNorRange() throws {
        let object = try json(SearchRequest(reference: .files([FileReference(url: photo)])))
        let reference = try #require(object["reference"] as? [String: Any])
        let files = try #require(reference["files"] as? [[String: Any]])

        #expect(files.count == 1)
        #expect(Set(files[0].keys) == ["url"])
    }

    @Test func aReferenceAloneIsNotEmpty() {
        let request = SearchRequest(reference: .files([FileReference(url: photo)]))

        #expect(!request.isEmpty)
        #expect(request.hasNoCriteriaOrText)
        #expect(!SearchRequest(text: "dog", reference: request.reference).hasNoCriteriaOrText)
    }

    @Test func aReferenceOfNoFilesIsNoReference() throws {
        #expect(SearchRequest(reference: .files([])).reference == nil)
        #expect(SearchRequest(reference: .files([])).isEmpty)

        var request = SearchRequest(reference: .files([FileReference(url: photo)]))
        request.reference = .files([])
        #expect(request.isEmpty)

        let decoded = try JSONDecoder().decode(SearchRequest.self, from: Data(#"{"text":"","reference":{"files":[]}}"#.utf8))
        #expect(decoded.isEmpty)
    }

    @Test func aKindOfReferenceThisBuildDoesNotKnowIsIgnored() throws {
        let data = Data(#"{"text":"rain","reference":{"future":{"radius":3}}}"#.utf8)
        let decoded = try JSONDecoder().decode(SearchRequest.self, from: data)

        #expect(decoded == SearchRequest(text: "rain"))
    }

    @Test func aNullReferenceIsNoReference() throws {
        let data = Data(#"{"text":"rain","reference":null}"#.utf8)
        let decoded = try JSONDecoder().decode(SearchRequest.self, from: data)

        #expect(decoded == SearchRequest(text: "rain"))
    }

    @Test func aRangeThatIsNotTwoAscendingTimesIsRefused() {
        for range in ["[1]", "[4, 1]", "[1, 2, 3]"] {
            let data = Data(#"{"text":"","reference":{"files":[{"url":"file:///a.wav","range":\#(range)}]}}"#.utf8)
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(SearchRequest.self, from: data) }
        }
    }

    /// A build without references reads a reference-only request as an empty one.
    @Test func anOlderBuildReadsAReferenceOnlyRequestAsEmpty() throws {
        let data = try JSONEncoder().encode(SearchRequest(reference: .files([FileReference(url: photo)])))
        let older = try JSONDecoder().decode(OlderRequest.self, from: data)

        #expect(older.text == "")
        #expect(older.criteria == nil)
    }

    @Test func requestsDifferingOnlyInTheirReferenceAreNotEqual() {
        let first = SearchRequest(text: "dog", reference: .files([FileReference(url: photo)]))
        let second = SearchRequest(text: "dog", reference: .files([FileReference(url: sound)]))

        #expect(first != second)
        #expect(first != SearchRequest(text: "dog"))
    }
}
