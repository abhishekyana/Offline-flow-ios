import XCTest
@testable import OfflineFlowCore

final class WordErrorRateTests: XCTestCase {
    func testPerfectMatch() {
        XCTAssertEqual(
            WordErrorRate.compute(reference: "Hello, world!", hypothesis: "hello world"),
            0, accuracy: 0.0001
        )
    }

    func testOneSubstitutionInFourWords() {
        XCTAssertEqual(
            WordErrorRate.compute(
                reference: "the meeting is tomorrow",
                hypothesis: "the meeting is today"
            ),
            0.25, accuracy: 0.0001
        )
    }

    func testDeletionAndInsertion() {
        XCTAssertEqual(
            WordErrorRate.compute(reference: "send the report now", hypothesis: "send report"),
            0.5, accuracy: 0.0001
        )
        XCTAssertEqual(
            WordErrorRate.compute(reference: "send report", hypothesis: "send the report now please"),
            1.5, accuracy: 0.0001
        )
    }

    func testEmpty() {
        XCTAssertEqual(WordErrorRate.compute(reference: "", hypothesis: ""), 0, accuracy: 0.0001)
        XCTAssertEqual(WordErrorRate.compute(reference: "hello", hypothesis: ""), 1, accuracy: 0.0001)
    }
}
