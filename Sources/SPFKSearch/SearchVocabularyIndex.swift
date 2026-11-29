// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The distinct words of a set of texts, for finding the ones spelled close to a typed word.
///
/// A word is a run of letters, 4 to 32 of them, cut at anything that is not a letter or a digit.
/// A run holding a digit is not a word: file numbers and identifiers are never corrected to.
/// The texts are expected folded as `String.foldedForSearch` folds them.
public struct SearchVocabularyIndex: Sendable {
    /// The words of one length sharing a first letter, as scalars laid end to end.
    struct Bucket: Sendable {
        var scalars: [UInt32] = []
        /// How many times each word occurs in the texts.
        var counts: [Int32] = []
    }

    public static let minimumWordLength = 4
    static let maximumWordLength = 32

    private(set) var buckets: [UInt64: Bucket] = [:]

    public private(set) var wordCount = 0

    public init() {}

    /// O(total text length).
    public init(texts: some Sequence<String>) {
        var counts: [String: Int32] = [:]

        for text in texts {
            Self.forEachWord(in: text) { counts[$0, default: 0] &+= 1 }
        }

        for (word, count) in counts {
            let scalars = word.unicodeScalars.map(\.value)
            guard let first = scalars.first else { continue }

            buckets[Self.key(first: first, length: scalars.count), default: Bucket()].append(scalars, count: count)
        }

        wordCount = counts.count
    }

    /// The storage the words occupy, in bytes.
    public var memorySize: Int {
        buckets.values.reduce(0) { total, bucket in
            total + bucket.scalars.capacity * MemoryLayout<UInt32>.stride + bucket.counts.capacity * MemoryLayout<Int32>.stride
        } + buckets.capacity * (MemoryLayout<UInt64>.stride + MemoryLayout<Bucket>.stride)
    }

    // MARK: - Lookup

    /// How many edits a typed word of `length` letters may be from a near spelling of it.
    public static func editLimit(forLength length: Int) -> Int {
        switch length {
        case ..<minimumWordLength: 0
        case ..<8: 1
        default: 2
        }
    }

    /// The words nearest `word`, fewer edits first, then the more frequent, then by spelling;
    /// never `word` itself.
    ///
    /// A word under 4 letters has none, one of 4 to 7 allows one edit and a longer one two. The
    /// first letter must match. An edit is an insertion, a deletion, a substitution or a swap of
    /// two neighbors. Visits only the words sharing the first letter and within the edit limit in
    /// length.
    public func nearSpellings(of word: String, limit: Int = 3) -> [String] {
        let typed = word.unicodeScalars.map(\.value)
        let edits = Self.editLimit(forLength: typed.count)

        guard edits > 0, limit > 0, let first = typed.first, Self.isWord(typed) else { return [] }

        var found: [(distance: Int, count: Int32, scalars: ArraySlice<UInt32>)] = []

        for length in max(Self.minimumWordLength, typed.count - edits) ... min(Self.maximumWordLength, typed.count + edits) {
            guard let bucket = buckets[Self.key(first: first, length: length)] else { continue }

            for index in bucket.counts.indices {
                let candidate = bucket.scalars[index * length ..< (index + 1) * length]
                let distance = Self.distance(typed, candidate, limit: edits)

                if distance > 0, distance <= edits {
                    found.append((distance, bucket.counts[index], candidate))
                }
            }
        }

        found.sort {
            if $0.distance != $1.distance { return $0.distance < $1.distance }
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.scalars.lexicographicallyPrecedes($1.scalars)
        }

        return found.prefix(limit).map { Self.string($0.scalars) }
    }

    /// Whether some word contains `fragment`, a single run of letters of 4 or more. O(total word
    /// length).
    public func holds(_ fragment: String) -> Bool {
        let needle = fragment.unicodeScalars.map(\.value)

        guard needle.count >= Self.minimumWordLength, let first = needle.first else { return false }

        for (key, bucket) in buckets {
            let length = Int(key & 0xFF)
            guard length >= needle.count else { continue }

            if length == needle.count {
                guard key == Self.key(first: first, length: length) else { continue }
            }

            for start in stride(from: 0, to: bucket.scalars.count, by: length) where
                Self.contains(bucket.scalars[start ..< start + length], needle) {
                return true
            }
        }

        return false
    }

    // MARK: - Words

    /// Calls `body` with each word of `text`, in order.
    static func forEachWord(in text: String, _ body: (String) -> Void) {
        var text = text

        text.withUTF8 { bytes in
            var start = 0
            var length = 0
            var hasDigit = false
            var index = 0

            func close(at end: Int) {
                if !hasDigit, length >= minimumWordLength, length <= maximumWordLength {
                    body(String(decoding: UnsafeBufferPointer(rebasing: bytes[start ..< end]), as: UTF8.self))
                }

                length = 0
                hasDigit = false
            }

            while index < bytes.count {
                let byte = bytes[index]
                var width = 1
                var value = UInt32(byte)

                if byte >= 0x80 {
                    width = byte >= 0xF0 ? 4 : (byte >= 0xE0 ? 3 : 2)
                    value = UInt32(byte) & (0xFF >> (width + 1))

                    for offset in 1 ..< width where index + offset < bytes.count {
                        value = value << 6 | UInt32(bytes[index + offset] & 0x3F)
                    }
                }

                if isLetter(value) {
                    if length == 0 { start = index }
                    length += 1
                } else if isDigit(value) {
                    if length == 0 { start = index }
                    hasDigit = true
                    length += 1
                } else if length > 0 {
                    close(at: index)
                }

                index += width
            }

            if length > 0 { close(at: bytes.count) }
        }
    }

    private static func isLetter(_ value: UInt32) -> Bool {
        if value < 0x80 { return (value | 0x20) >= 0x61 && (value | 0x20) <= 0x7A }
        return Unicode.Scalar(value)?.properties.isAlphabetic ?? false
    }

    private static func isDigit(_ value: UInt32) -> Bool {
        if value < 0x80 { return value >= 0x30 && value <= 0x39 }
        return Unicode.Scalar(value)?.properties.numericType != nil
    }

    private static func isWord(_ scalars: [UInt32]) -> Bool {
        scalars.count <= maximumWordLength && scalars.allSatisfy(isLetter)
    }

    /// Whether `text` is one run of letters, as the words held here are.
    static func isWord(_ text: String) -> Bool {
        isWord(text.unicodeScalars.map(\.value))
    }

    private static func key(first: UInt32, length: Int) -> UInt64 {
        UInt64(first) << 8 | UInt64(length)
    }

    private static func string(_ scalars: ArraySlice<UInt32>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars.compactMap(Unicode.Scalar.init))
        return String(view)
    }

    private static func contains(_ word: ArraySlice<UInt32>, _ needle: [UInt32]) -> Bool {
        guard word.count >= needle.count else { return false }

        for start in word.startIndex ... word.endIndex - needle.count where
            word[start ..< start + needle.count].elementsEqual(needle) {
            return true
        }

        return false
    }

    // MARK: - Distance

    /// The optimal string alignment distance between `a` and `b`, or `limit + 1` once it is known
    /// to exceed `limit`.
    static func distance(_ a: [UInt32], _ b: ArraySlice<UInt32>, limit: Int) -> Int {
        guard abs(a.count - b.count) <= limit else { return limit + 1 }
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }

        let base = b.startIndex - 1

        var beforePrevious = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0 ... b.count)
        var current = [Int](repeating: 0, count: b.count + 1)

        for i in 1 ... a.count {
            current[0] = i
            var rowMinimum = i

            for j in 1 ... b.count {
                let cost = a[i - 1] == b[base + j] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)

                if i > 1, j > 1, a[i - 1] == b[base + j - 1], a[i - 2] == b[base + j] {
                    value = min(value, beforePrevious[j - 2] + 1)
                }

                current[j] = value
                rowMinimum = min(rowMinimum, value)
            }

            if rowMinimum > limit { return limit + 1 }

            (beforePrevious, previous, current) = (previous, current, beforePrevious)
        }

        return min(previous[b.count], limit + 1)
    }
}

extension SearchVocabularyIndex.Bucket {
    fileprivate mutating func append(_ word: [UInt32], count: Int32) {
        scalars.append(contentsOf: word)
        counts.append(count)
    }
}
