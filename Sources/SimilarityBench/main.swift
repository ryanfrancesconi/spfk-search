// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation

// `SimilarityIndex` top-K search and its construction from 16-bit rows, over generated unit vectors
// at library sizes. The vectors are generated in memory from a fixed seed, so no corpus is read.
//
// An executable, not a test suite: the numbers only mean anything compiled `-O`, and it asserts
// nothing.
//
// Run:
//   scripts/xcb.sh -scheme spfk-similarity-bench -configuration Release build
//   P=<derived data>/Build/Products/Release
//   $P/spfk-similarity-bench regress

let selectors = CommandLine.arguments.dropFirst().map { $0.lowercased() }

if selectors.contains("regress") {
    try await RegressionSuite.run().write()
} else {
    print("usage: spfk-similarity-bench regress [--json <path>]")
}
