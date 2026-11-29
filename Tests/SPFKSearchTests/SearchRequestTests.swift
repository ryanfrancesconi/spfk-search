// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

private struct GenreResolver: SearchFieldResolving {
    func resolveField(named name: String) -> SearchFieldResolution? {
        name.lowercased() == "genre" ? SearchFieldResolution(fieldID: "tag.genre", kind: .text) : nil
    }

    func resolveUnitWord(_ word: String) -> String? { nil }
}

@Suite(.tags(.advancedSearch))
struct SearchRequestTests {
    private let token = SearchCriteria.rule(SearchRule(fieldID: "tag.bpm", op: .greaterThan, operand: .number(120)))
    private let genre = SearchCriteria.rule(SearchRule(fieldID: "tag.genre", op: .contains, operand: .text("ambient")))

    @Test func emptyRequest() {
        #expect(SearchRequest().isEmpty)
        #expect(SearchRequest(criteria: .empty, text: "  ").isEmpty)
        #expect(!SearchRequest(criteria: token).isEmpty)
        #expect(SearchRequest().combined(resolver: GenreResolver()) == .empty)
    }

    @Test func tokenOnly() {
        #expect(SearchRequest(criteria: token).combined(resolver: GenreResolver()) == token)
    }

    @Test func textOnly() {
        #expect(SearchRequest(text: "genre:ambient").combined(resolver: GenreResolver()) == genre)
    }

    @Test func tokenAndTextAreBothRequired() {
        let request = SearchRequest(criteria: token, text: "genre:ambient")
        #expect(request.combined(resolver: GenreResolver()) == .group(.all, [token, genre]))
    }

    @Test func nestedAllGroupsFlatten() {
        let request = SearchRequest(criteria: .group(.all, [token, .text("rain")]), text: "genre:ambient")
        #expect(request.combined(resolver: GenreResolver()) == .group(.all, [token, .text("rain"), genre]))
    }

    @Test func anyGroupStaysNested() {
        let any = SearchCriteria.group(.any, [token, .text("rain")])
        let request = SearchRequest(criteria: any, text: "genre:ambient")
        #expect(request.combined(resolver: GenreResolver()) == .group(.all, [any, genre]))
    }

    @Test func jsonRoundTripKeepsUnknownNodes() throws {
        let unknown = SearchCriteria.unknown(.object(["type": .string("future"), "value": .number(3)]))
        let request = SearchRequest(criteria: .group(.any, [token, unknown]), text: "rain")

        let data = try JSONEncoder().encode(request)
        #expect(try JSONDecoder().decode(SearchRequest.self, from: data) == request)
    }

    @Test func jsonOmitsMissingCriteria() throws {
        let data = try JSONEncoder().encode(SearchRequest(text: "rain"))
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(object?["criteria"] == nil)
        #expect(object?["text"] as? String == "rain")
        #expect(try JSONDecoder().decode(SearchRequest.self, from: data) == SearchRequest(text: "rain"))
    }

    // MARK: - Exact only

    @Test func exactOnlyRoundTripsAsExact() throws {
        let request = SearchRequest(criteria: token, text: "rain", scope: .displayed, exactOnly: true)
        let data = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(object?["exact"] as? Bool == true)
        #expect(try JSONDecoder().decode(SearchRequest.self, from: data) == request)
    }

    @Test func exactIsOmittedWhenOff() throws {
        let request = SearchRequest(text: "rain")
        let data = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(object?["exact"] == nil)
        #expect(try JSONDecoder().decode(SearchRequest.self, from: data).exactOnly == false)
    }

    @Test func aKeyThisBuildDoesNotKnowIsIgnored() throws {
        let data = Data(#"{"text": "rain", "exact": true, "reference": {"file": "12345.jpg"}, "radius": 2}"#.utf8)
        let request = try JSONDecoder().decode(SearchRequest.self, from: data)

        #expect(request == SearchRequest(text: "rain", exactOnly: true))
    }

    // MARK: - Scope

    private let ambience = UUID(uuidString: "00000000-0000-0000-0000-00000000000A") ?? UUID()
    private let foley = UUID(uuidString: "00000000-0000-0000-0000-00000000000B") ?? UUID()

    @Test(arguments: [
        SearchPlaylistScope.library,
        .displayed,
        SearchPlaylistScope(includesDisplayed: false, playlists: [UUID(), UUID()]),
        SearchPlaylistScope(includesDisplayed: true, playlists: [UUID()]),
    ])
    func scopeRoundTrips(scope: SearchPlaylistScope) throws {
        let request = SearchRequest(criteria: token, text: "rain", scope: scope)
        let data = try JSONEncoder().encode(request)
        #expect(try JSONDecoder().decode(SearchRequest.self, from: data) == request)
    }

    @Test func requestWithoutScopeKeyDecodesToNil() throws {
        let data = Data(#"{"text": "rain"}"#.utf8)
        let request = try JSONDecoder().decode(SearchRequest.self, from: data)
        #expect(request.scope == nil)
        #expect(request.text == "rain")
    }

    @Test func unknownScopeDecodesToNil() throws {
        let data = Data(#"{"text": "rain", "scope": {"type": "future", "value": 3}}"#.utf8)
        let request = try JSONDecoder().decode(SearchRequest.self, from: data)
        #expect(request.scope == nil)
        #expect(request.text == "rain")
    }

    @Test func nilScopeIsOmitted() throws {
        let data = try JSONEncoder().encode(SearchRequest(text: "rain"))
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(object?["scope"] == nil)
    }

    @Test func chosenNothingIsLibrary() {
        #expect(SearchPlaylistScope(includesDisplayed: false, playlists: []) == .library)
    }

    @Test func chosenOrderAndDuplicatesDoNotMatter() {
        let one = SearchPlaylistScope(includesDisplayed: false, playlists: [foley, ambience, foley])
        let two = SearchPlaylistScope(includesDisplayed: false, playlists: [ambience, foley])
        #expect(one == two)
        #expect(one.playlists == [ambience, foley])
    }

    @Test func displayedAloneFiltersInPlace() {
        #expect(SearchPlaylistScope.displayed.filtersInPlace(displayedPlaylist: nil))
        #expect(SearchPlaylistScope.displayed.filtersInPlace(displayedPlaylist: ambience))
        #expect(!SearchPlaylistScope.library.filtersInPlace(displayedPlaylist: ambience))
    }

    @Test(arguments: [false, true])
    func exactlyTheDisplayedPlaylistFiltersInPlace(includesDisplayed: Bool) {
        let scope = SearchPlaylistScope(includesDisplayed: includesDisplayed, playlists: [ambience])
        #expect(scope.filtersInPlace(displayedPlaylist: ambience))
        #expect(!scope.filtersInPlace(displayedPlaylist: foley))
        #expect(!scope.filtersInPlace(displayedPlaylist: nil))
    }

    @Test func theDisplayedPlaylistAndAnotherBuildResults() {
        let scope = SearchPlaylistScope(includesDisplayed: true, playlists: [ambience, foley])
        #expect(!scope.filtersInPlace(displayedPlaylist: ambience))
    }
}
