// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The files in each playlist a search names, read from storage before the search compiles.
public struct SearchPlaylistMembership: Sendable, Hashable {
    /// Every id asked for, resolved or not.
    public let playlistIDs: Set<UUID>

    /// The files of each resolved playlist. A smart, unknown or deleted playlist has no key.
    public let urlsByPlaylist: [UUID: Set<URL>]

    public static let empty = SearchPlaylistMembership(playlistIDs: [], urlsByPlaylist: [:])

    public init(playlistIDs: Set<UUID>, urlsByPlaylist: [UUID: Set<URL>]) {
        self.playlistIDs = playlistIDs
        self.urlsByPlaylist = urlsByPlaylist
    }

    /// The files `scope` reaches, `nil` for the whole library.
    ///
    /// - Parameter displayedURLs: the displayed node's files, which no playlist id can name when it
    ///   is a smart playlist, Search Results or a combined selection. Read only when the scope
    ///   includes it.
    public func urls(in scope: SearchPlaylistScope, displayedURLs: @autoclosure () -> Set<URL>) -> Set<URL>? {
        guard case let .chosen(includesDisplayed, ids) = scope else { return nil }

        var urls = includesDisplayed ? displayedURLs() : []
        for id in ids {
            if let members = urlsByPlaylist[id] { urls.formUnion(members) }
        }
        return urls
    }
}
