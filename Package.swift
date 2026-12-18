// swift-tools-version: 6.2
// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi

import PackageDescription

let package = Package(
    name: "spfk-search",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(
            name: "SPFKSearch",
            targets: ["SPFKSearch"]
        ),

        // Similarity search speed -- see Sources/SimilarityBench. An executable because the numbers
        // only mean anything compiled `-O`.
        .executable(name: "spfk-similarity-bench", targets: ["SimilarityBench"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ryanfrancesconi/spfk-base", from: "1.2.2"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-testing", from: "1.1.0"),
        .package(url: "https://github.com/apple/swift-numerics", from: "1.1.1"),
    ],
    targets: [
        .target(
            name: "SPFKSearch",
            dependencies: [
                .product(name: "SPFKBase", package: "spfk-base"),
            ],
            resources: [
                .copy("Resources/ContentKeywords.txt"),
            ]
        ),
        .executableTarget(
            name: "SimilarityBench",
            dependencies: [
                .targetItem(name: "SPFKSearch", condition: nil),
                .product(name: "SPFKBench", package: "spfk-testing"),
            ]
        ),
        .testTarget(
            name: "SPFKSearchTests",
            dependencies: [
                .targetItem(name: "SPFKSearch", condition: nil),
                .product(name: "SPFKTesting", package: "spfk-testing"),
                .product(name: "SPFKBaseTesting", package: "spfk-base"),
                .product(name: "Numerics", package: "swift-numerics"),
            ]
        ),
    ]
)
