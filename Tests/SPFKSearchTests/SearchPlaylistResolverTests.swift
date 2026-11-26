// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import os
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.advancedSearch))
@MainActor
struct SearchPlaylistResolverTests {
    private let foley = UUID()
    private let reads = OSAllocatedUnfairLock(initialState: [Set<UUID>]())

    private func makeResolver() -> SearchPlaylistResolver {
        let reads = reads
        return SearchPlaylistResolver { ids in
            reads.withLock { $0.append(ids) }
            return SearchPlaylistMembership(playlistIDs: ids, urlsByPlaylist: [:])
        }
    }

    private func request(_ text: String, playlists: [UUID]) -> SearchRequest {
        let rule = SearchCriteria.rule(SearchRule(fieldID: "playlist", op: .isIn, operand: .playlists(playlists)))
        return SearchRequest(criteria: playlists.isEmpty ? nil : rule, text: text)
    }

    private func resolve(_ resolver: SearchPlaylistResolver, _ request: SearchRequest) async -> SearchPlaylistMembership? {
        var applied: SearchPlaylistMembership?
        resolver.resolve(request) { applied = $0 } failure: { Issue.record($0) }
        await resolver.settle()
        return applied
    }

    @Test func typingMoreTextReadsNothingMore() async {
        let resolver = makeResolver()

        for text in ["r", "ra", "rain"] {
            #expect(await resolve(resolver, request(text, playlists: [foley]))?.playlistIDs == [foley])
        }

        #expect(reads.withLock { $0 } == [[foley]])
    }

    @Test func aRequestNamingNoPlaylistReadsNothing() async {
        let resolver = makeResolver()

        #expect(await resolve(resolver, request("rain", playlists: [])) == .empty)
        #expect(reads.withLock { $0 }.isEmpty)
    }

    @Test func aMembershipChangeDropsWhatWasRead() async {
        let resolver = makeResolver()

        _ = await resolve(resolver, request("rain", playlists: [foley]))
        resolver.invalidate()
        _ = await resolve(resolver, request("rain", playlists: [foley]))

        #expect(reads.withLock { $0 }.count == 2)
    }

    @Test func aMembershipChangeDuringARead() async {
        let reads = reads
        let (gate, open) = AsyncStream<Void>.makeStream()
        let resolver = SearchPlaylistResolver { ids in
            let isFirst = reads.withLock { $0.append(ids); return $0.count == 1 }
            if isFirst { for await _ in gate {} }
            return SearchPlaylistMembership(playlistIDs: ids, urlsByPlaylist: [:])
        }

        var applied: SearchPlaylistMembership?
        resolver.resolve(request("rain", playlists: [foley])) { applied = $0 } failure: { Issue.record($0) }
        resolver.invalidate()
        open.finish()
        await resolver.settle()

        // The read still answers the search it was started for, but is not kept.
        #expect(applied?.playlistIDs == [foley])
        _ = await resolve(resolver, request("rain", playlists: [foley]))
        #expect(reads.withLock { $0 }.count == 2)
    }

    @Test func aFailedReadReportsOnceAndKeepsNothing() async {
        struct ReadFailed: Error {}
        let reads = reads
        let resolver = SearchPlaylistResolver { ids in
            let count = reads.withLock { $0.append(ids); return $0.count }
            if count == 1 { throw ReadFailed() }
            return SearchPlaylistMembership(playlistIDs: ids, urlsByPlaylist: [:])
        }

        var applied = 0
        var failures = 0
        resolver.resolve(request("rain", playlists: [foley])) { _ in applied += 1 } failure: { _ in failures += 1 }
        await resolver.settle()
        #expect(applied == 0)
        #expect(failures == 1)

        #expect(await resolve(resolver, request("rain", playlists: [foley]))?.playlistIDs == [foley])
        #expect(reads.withLock { $0 }.count == 2)
    }

    @Test func aSupersededReadAppliesNothing() async {
        let resolver = makeResolver()
        var applied: [SearchPlaylistMembership] = []

        resolver.resolve(request("rain", playlists: [foley])) { applied.append($0) } failure: { Issue.record($0) }
        resolver.resolve(request("rain", playlists: [])) { applied.append($0) } failure: { Issue.record($0) }
        await resolver.settle()

        #expect(applied == [.empty])
    }
}
