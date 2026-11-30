// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// A file a search is compared against, whole or in part.
///
/// Persisted as `{"url": "file:///…", "track": 3, "range": [1.5, 4]}`, with `track` and `range`
/// absent when nil.
public struct FileReference: Sendable, Hashable {
    public var url: URL

    /// Opaque, as ``SimilarityProvider``'s: `nil` is the file's default track.
    public var track: UInt64?

    /// The part of the file to compare, in seconds; `nil` is the whole file.
    public var range: ClosedRange<TimeInterval>?

    public init(url: URL, track: UInt64? = nil, range: ClosedRange<TimeInterval>? = nil) {
        self.url = url
        self.track = track
        self.range = range
    }
}

extension FileReference: Codable {
    private enum CodingKeys: String, CodingKey {
        case url
        case track
        case range
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        url = try container.decode(URL.self, forKey: .url)
        track = try container.decodeIfPresent(UInt64.self, forKey: .track)

        guard let bounds = try container.decodeIfPresent([TimeInterval].self, forKey: .range) else {
            range = nil
            return
        }

        guard bounds.count == 2, bounds.allSatisfy(\.isFinite), bounds[0] <= bounds[1] else {
            throw DecodingError.dataCorruptedError(forKey: .range, in: container, debugDescription: "A range is two ascending times")
        }

        range = bounds[0] ... bounds[1]
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(url, forKey: .url)
        try container.encodeIfPresent(track, forKey: .track)
        try container.encodeIfPresent(range.map { [$0.lowerBound, $0.upperBound] }, forKey: .range)
    }
}

/// What a search's results are compared against, stated by the request rather than typed.
///
/// Persisted as an object with one key naming the kind: `{"files": […]}` or `{"place": …}`.
public enum SearchReference: Sendable, Hashable {
    /// Files whose content the results resemble; several are compared as their mean.
    case files([FileReference])

    /// A place the results lie within, nearest first.
    case place(SearchPlace)

    /// The files compared against; none for any other kind.
    public var files: [FileReference] {
        switch self {
        case let .files(files): files
        case .place: []
        }
    }

    public var isEmpty: Bool {
        switch self {
        case let .files(files): files.isEmpty
        case let .place(place): place.centers.isEmpty
        }
    }
}

extension SearchReference: Codable {
    enum CodingKeys: String, CodingKey {
        case files
        case place
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let place = try container.decodeIfPresent(SearchPlace.self, forKey: .place) {
            self = .place(place)
        } else {
            self = .files(try container.decode([FileReference].self, forKey: .files))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case let .files(files): try container.encode(files, forKey: .files)
        case let .place(place): try container.encode(place, forKey: .place)
        }
    }
}

extension SearchReference {
    /// The reference without the files at `urls`. Any other kind is returned unchanged.
    public func excluding(files urls: Set<URL>) -> SearchReference {
        switch self {
        case let .files(files): .files(files.filter { !urls.contains($0.url) })
        case .place: self
        }
    }
}
