// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The playlists a search can name, by sidebar group, and their titles by id.
///
/// A search can name a group too, which stands for every ordinary playlist in it when it runs.
public struct SearchPlaylistDirectory: Sendable, Hashable {
    public struct Entry: Sendable, Hashable {
        public let id: UUID
        public let title: String

        public init(id: UUID, title: String) {
            self.id = id
            self.title = title
        }
    }

    public struct Group: Sendable, Hashable {
        /// `nil` for a system group, which is not offered: its playlists are listed without it.
        public let id: UUID?
        public let title: String?
        public let entries: [Entry]

        public init(id: UUID?, title: String?, entries: [Entry]) {
            self.id = id
            self.title = title
            self.entries = entries
        }
    }

    public let groups: [Group]
    private let titles: [UUID: String]

    public static let empty = SearchPlaylistDirectory(groups: [])

    public init(groups: [Group]) {
        self.groups = groups
        let groupTitles = groups.compactMap { group in group.id.map { ($0, group.title ?? "") } }
        titles = Dictionary(groupTitles + groups.flatMap(\.entries).map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    /// A playlist's or group's title, or `nil` for one the directory does not list, such as a deleted
    /// one.
    public func title(for id: UUID) -> String? {
        titles[id]
    }

    /// `ids` in the directory's order, followed by those it does not list.
    public func ordered(_ ids: some Collection<UUID>) -> [UUID] {
        let wanted = Set(ids)
        let listed = groups.flatMap { group in (group.id.map { [$0] } ?? []) + group.entries.map(\.id) }.filter { wanted.contains($0) }
        let listedSet = Set(listed)
        return listed + ids.filter { !listedSet.contains($0) }
    }
}
