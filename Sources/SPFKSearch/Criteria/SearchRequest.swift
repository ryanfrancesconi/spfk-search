// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// What the search field holds: criteria built elsewhere, plus any text typed after them, and
/// where to look.
///
/// Persisted as `{"criteria": …, "text": "…", "scope": …, "exact": true, "reference": …}`, with
/// `criteria`, `scope` and `reference` absent when nil and `exact` absent when false. A key this
/// build does not know is ignored, as is a kind of reference it does not know.
public struct SearchRequest: Sendable, Hashable {
    public var criteria: SearchCriteria?
    public var text: String

    /// `nil` leaves whatever scope the caller already shows.
    public var scope: SearchPlaylistScope?

    /// Match the typed text only, with no widening of any kind: nothing is searched for that the
    /// request does not itself state.
    public var exactOnly: Bool

    /// What the results are compared against and ordered by. Not widening: the request states it,
    /// so it holds under ``exactOnly``. An empty one is stored as `nil`.
    public var reference: SearchReference? {
        didSet { if reference?.isEmpty == true { reference = nil } }
    }

    public init(
        criteria: SearchCriteria? = nil,
        text: String = "",
        scope: SearchPlaylistScope? = nil,
        exactOnly: Bool = false,
        reference: SearchReference? = nil
    ) {
        self.criteria = criteria
        self.text = text
        self.scope = scope
        self.exactOnly = exactOnly
        self.reference = reference?.isEmpty == true ? nil : reference
    }

    public var isEmpty: Bool {
        reference == nil && hasNoCriteriaOrText
    }

    /// Whether nothing but a reference, if that, is asked for.
    public var hasNoCriteriaOrText: Bool {
        (criteria?.isEmpty ?? true) && text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The criteria and the parsed text, both required to match.
    public func combined(resolver: any SearchFieldResolving) -> SearchCriteria {
        let typed = SearchQueryParser.parse(text, resolver: resolver).criteria
        return SearchQueryParser.all([criteria ?? .empty, typed].filter { !$0.isEmpty })
    }
}

extension SearchRequest: Codable {
    private enum CodingKeys: String, CodingKey {
        case criteria
        case text
        case scope
        case exactOnly = "exact"
        case reference
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        criteria = try container.decodeIfPresent(SearchCriteria.self, forKey: .criteria)
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        scope = try container.decodeIfPresent(SearchJSONValue.self, forKey: .scope).flatMap(SearchPlaylistScope.init(json:))
        exactOnly = try container.decodeIfPresent(Bool.self, forKey: .exactOnly) ?? false

        // A kind this build does not name has no key it can read, and is no reference; nor is null.
        if container.contains(.reference), try !container.decodeNil(forKey: .reference),
           try !container.nestedContainer(keyedBy: SearchReference.CodingKeys.self, forKey: .reference).allKeys.isEmpty {
            let decoded = try container.decode(SearchReference.self, forKey: .reference)
            reference = decoded.isEmpty ? nil : decoded
        } else {
            reference = nil
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(criteria, forKey: .criteria)
        try container.encode(text, forKey: .text)
        try container.encodeIfPresent(scope, forKey: .scope)
        if exactOnly { try container.encode(true, forKey: .exactOnly) }
        try container.encodeIfPresent(reference, forKey: .reference)
    }
}
