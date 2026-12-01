// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKBase

/// The words a picture's content is described by: common, concrete names, lowercase, one per line in
/// the bundled `ContentKeywords.txt`. Drawn from the Open Images class names (CC BY 4.0, see NOTICE).
public enum ContentKeywordList {
    /// The bundled words, in file order. Empty, and logged, when the resource cannot be read.
    public static let words: [String] = {
        do {
            guard let url = Bundle.module.url(forResource: "ContentKeywords", withExtension: "txt") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try words(in: String(contentsOf: url, encoding: .utf8))
        } catch {
            Log.error("Couldn't read the content keyword list:", error)
            return []
        }
    }()

    /// One word per nonblank line, trimmed.
    static func words(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.isEmpty == false }
    }
}
