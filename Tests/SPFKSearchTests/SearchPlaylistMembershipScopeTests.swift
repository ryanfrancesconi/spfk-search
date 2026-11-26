// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKSearch

/// ``SearchPlaylistMembership/urls(in:displayedURLs:)``.
@Suite(.tags(.advancedSearch))
struct SearchPlaylistMembershipScopeTests {
    @Test func aScopeNamingOnlyADeletedPlaylistReachesNothing() {
        let deleted = UUID()
        let membership = SearchPlaylistMembership(playlistIDs: [deleted], urlsByPlaylist: [:])
        let scope = SearchPlaylistScope(includesDisplayed: false, playlists: [deleted])

        #expect(membership.urls(in: scope, displayedURLs: []) == [])
        #expect(membership.urls(in: .library, displayedURLs: []) == nil)
    }

    @Test func theDisplayedFilesAreReadOnlyWhenTheScopeIncludesThem() {
        let kicks = UUID()
        let kick = URL(fileURLWithPath: "/probe/kick.wav")
        let shown = URL(fileURLWithPath: "/probe/shown.wav")
        let membership = SearchPlaylistMembership(playlistIDs: [kicks], urlsByPlaylist: [kicks: [kick]])

        var reads = 0
        func displayed() -> Set<URL> {
            reads += 1
            return [shown]
        }

        let without = membership.urls(in: SearchPlaylistScope(includesDisplayed: false, playlists: [kicks]), displayedURLs: displayed())
        #expect(without == [kick])
        #expect(reads == 0)

        let with = membership.urls(in: SearchPlaylistScope(includesDisplayed: true, playlists: [kicks]), displayedURLs: displayed())
        #expect(with == [kick, shown])
        #expect(reads == 1)
    }
}
