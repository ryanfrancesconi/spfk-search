// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

/// The forms text is compared in when matching loosely.
public enum SearchText {
    /// `text` without case or diacritics: `Café` is `cafe`. `-` and `_` are kept.
    public static func withoutCaseOrDiacritics(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
    }

    /// ``withoutCaseOrDiacritics(_:)`` with `-` and `_` read as spaces and each run of whitespace
    /// one space, line breaks kept: the form search text is stored and matched in. A change to it
    /// invalidates every stored index.
    public static func folded(_ text: String) -> String {
        collapsingWhitespace(
            withoutCaseOrDiacritics(text)
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
        )
    }

    /// `text` with each line trimmed, each run of whitespace in it one space, and empty lines dropped.
    public static func collapsingWhitespace(_ text: String) -> String {
        var text = text
        guard text.withUTF8(needsCollapsing) else { return text }

        return text.split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Most text needs nothing, and every field of a library passes here.
    private static func needsCollapsing(_ utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        var isAfterSpace = true

        for byte in utf8 {
            if byte == 0x20 || byte == 0x0A {
                if isAfterSpace { return true }
                isAfterSpace = true
            } else {
                // Tab through carriage return are the rest of ASCII's whitespace.
                if byte >= 0x09, byte <= 0x0D { return true }
                if byte >= 0x80 { return needsCollapsing(String(decoding: utf8, as: UTF8.self).unicodeScalars) }
                isAfterSpace = false
            }
        }

        return isAfterSpace && !utf8.isEmpty
    }

    private static func needsCollapsing(_ scalars: String.UnicodeScalarView) -> Bool {
        var isAfterSpace = true

        for scalar in scalars {
            if scalar == " " || scalar == "\n" {
                if isAfterSpace { return true }
                isAfterSpace = true
            } else {
                if scalar.properties.isWhitespace { return true }
                isAfterSpace = false
            }
        }

        return isAfterSpace && !scalars.isEmpty
    }
}
