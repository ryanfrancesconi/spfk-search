// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// Reads the files of the playlists a table filter names, once per set of playlists, so typing
/// more text re-filters with no storage read.
///
/// A class because it owns the read in flight, which writes the answer back when it lands.
@MainActor
public final class SearchPlaylistResolver {
    public typealias Read = @Sendable (Set<UUID>) async throws -> SearchPlaylistMembership

    private let read: Read
    private var cached: SearchPlaylistMembership?
    private var task: Task<Void, Never>?

    /// Bumped by ``invalidate()``, so a read that began before a write is not kept.
    private var generation = 0

    public init(read: @escaping Read) {
        self.read = read
    }

    /// Hands `apply` the files of the playlists `request` names: at once when it names none, or the
    /// same ones as last time, otherwise once they are read. A later call, or ``cancel()``,
    /// supersedes a read still in flight.
    public func resolve(
        _ request: SearchRequest,
        apply: @escaping @MainActor (SearchPlaylistMembership) -> Void,
        failure: @escaping @MainActor (any Error) -> Void
    ) {
        cancel()

        let ids = request.criteria?.referencedPlaylistIDs ?? []

        guard ids.isNotEmpty else {
            apply(.empty)
            return
        }

        if let cached, cached.playlistIDs == ids {
            apply(cached)
            return
        }

        let read = read
        let generation = generation

        task = Task { [weak self] in
            do {
                let playlists = try await read(ids)
                try Task.checkCancellation()

                if let self, self.generation == generation { cached = playlists }
                apply(playlists)
            } catch is CancellationError {
                // Superseded.
            } catch {
                failure(error)
            }
        }
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }

    /// Drops what was read, for a write that can change which files a playlist holds.
    public func invalidate() {
        cached = nil
        generation += 1
    }

    /// Waits for the read in flight, if any.
    func settle() async {
        await task?.value
    }
}
