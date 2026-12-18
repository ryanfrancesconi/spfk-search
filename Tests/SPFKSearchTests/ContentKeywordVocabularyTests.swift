// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKTesting
import Testing

@testable import SPFKSearch

@Suite(.tags(.keywordTools, .file))
final class ContentKeywordVocabularyTests: BinTestCase {
    /// A vector per word derived from its characters, and a count of the words it was asked for.
    actor CountingEncoder: SimilarityTextEncoder {
        nonisolated let id: SimilarityProviderID
        private(set) var calls = 0

        init(version: String = "1") {
            id = SimilarityProviderID(identifier: "counting", version: version)
        }

        func encode(_ text: String) async throws -> SimilarityVector {
            calls += 1
            let seed = text.unicodeScalars.reduce(0) { $0 &* 31 &+ Int($1.value) }
            return try SimilarityVector((0 ..< 8).map { Float((seed.magnitude / UInt($0 + 1)) % 17 + 1) })
        }
    }

    let words = ["tree", "boat", "sparrow"]

    var folder: URL { bin.appendingPathComponent("cache", isDirectory: true) }

    func load(_ words: [String], _ encoder: CountingEncoder) async throws -> ContentKeywordVocabulary {
        try await ContentKeywordVocabulary.load(words, encoder: encoder, cacheFolder: folder)
    }

    @Test func cacheIsReadBackIdentical() async throws {
        let first = CountingEncoder()
        let encoded = try await load(words, first)
        #expect(await first.calls == words.count)

        let second = CountingEncoder()
        let cached = try await load(words, second)
        #expect(await second.calls == 0)
        #expect(cached == encoded)
        #expect(cached.words == words)
    }

    @Test func rebuiltWhenTheListChanges() async throws {
        _ = try await load(words, CountingEncoder())

        let changed = words + ["clouds"]
        let encoder = CountingEncoder()
        let vocabulary = try await load(changed, encoder)
        #expect(await encoder.calls == changed.count)
        #expect(vocabulary.words == changed)

        let again = CountingEncoder()
        _ = try await load(changed, again)
        #expect(await again.calls == 0)
    }

    @Test func rebuiltWhenTheProviderVersionChanges() async throws {
        _ = try await load(words, CountingEncoder(version: "1"))

        let encoder = CountingEncoder(version: "2")
        let vocabulary = try await load(words, encoder)
        #expect(await encoder.calls == words.count)
        #expect(vocabulary.id == encoder.id)
    }

    enum Corruption: String, CaseIterable, Sendable {
        case garbage, truncated, badHeader, zeroRow, empty
    }

    @Test(arguments: Corruption.allCases)
    func corruptCacheIsRebuilt(_ corruption: Corruption) async throws {
        let original = try await load(words, CountingEncoder())
        let url = ContentKeywordVocabulary.cacheURL(for: CountingEncoder().id, in: folder)
        let valid = try Data(contentsOf: url)

        let corrupt: Data
        switch corruption {
        case .garbage:
            corrupt = Data((0 ..< 512).map { UInt8($0 % 251) })
        case .truncated:
            corrupt = valid.prefix(valid.count / 2)
        case .badHeader:
            var data = valid
            let start = ContentKeywordVocabulary.magic.count + 4
            data.replaceSubrange(start ..< start + 4, with: Data("!!!!".utf8))
            corrupt = data
        case .zeroRow:
            corrupt = valid.prefix(valid.count - 8 * 4) + Data(count: 8 * 4)
        case .empty:
            corrupt = Data()
        }
        try corrupt.write(to: url)

        let encoder = CountingEncoder()
        let rebuilt = try await load(words, encoder)
        #expect(await encoder.calls == words.count)
        #expect(rebuilt == original)

        let again = CountingEncoder()
        _ = try await load(words, again)
        #expect(await again.calls == 0)
    }

    @Test func unwritableCacheStillReturnsTheVocabulary() async throws {
        try Data().write(to: bin.appendingPathComponent("file"))
        let encoder = CountingEncoder()

        let vocabulary = try await ContentKeywordVocabulary.load(
            words, encoder: encoder, cacheFolder: bin.appendingPathComponent("file/cache", isDirectory: true)
        )
        #expect(vocabulary.words == words)
    }
}
