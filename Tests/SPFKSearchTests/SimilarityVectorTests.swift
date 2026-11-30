// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-search

import Foundation
import SPFKSearch
import Testing

struct SimilarityVectorTests {
    @Test func isUnitLengthAfterConstruction() throws {
        let vector = try SimilarityVector([3, 4])

        #expect(abs(vector.values[0] - 0.6) < 1e-6)
        #expect(abs(vector.values[1] - 0.8) < 1e-6)
        #expect(vector.dimension == 2)
    }

    @Test(arguments: [
        [Float](),
        [0, 0, 0],
        [1, .nan, 0],
        [1, .infinity, 0],
        [-Float.infinity, 0, 0],
    ])
    func rejectsWhatCannotBeNormalized(values: [Float]) {
        #expect(throws: SimilarityError.self) { try SimilarityVector(values) }
    }

    /// Components too large to square in `Float` are still a direction.
    @Test func normalizesLargeFiniteComponents() throws {
        let vector = try SimilarityVector([3e30, 4e30])

        #expect(abs(vector.values[0] - 0.6) < 1e-6)
        #expect(abs(vector.values[1] - 0.8) < 1e-6)
    }

    @Test func theMeanOfSeveralIsNormalized() throws {
        let mean = try SimilarityVector(averaging: [SimilarityVector([1, 0]), SimilarityVector([0, 1])])
        let half = Float(0.5).squareRoot()

        #expect(abs(mean.values[0] - half) < 1e-6)
        #expect(abs(mean.values[1] - half) < 1e-6)
    }

    @Test func theMeanOfOppositesIsRejected() throws {
        let vectors = try [SimilarityVector([1, 0]), SimilarityVector([-1, 0])]

        #expect(throws: SimilarityError.zeroLength) { try SimilarityVector(averaging: vectors) }
    }

    @Test func theMeanOfMixedDimensionsIsRejected() throws {
        let vectors = try [SimilarityVector([1, 0]), SimilarityVector([1, 0, 0])]

        #expect(throws: SimilarityError.dimensionMismatch(expected: 2, actual: 3)) {
            try SimilarityVector(averaging: vectors)
        }
    }

    @Test func theMeanOfNothingIsRejected() {
        #expect(throws: SimilarityError.empty) { try SimilarityVector(averaging: []) }
    }
}
