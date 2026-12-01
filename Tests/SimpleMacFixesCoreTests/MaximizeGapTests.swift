import XCTest
@testable import SimpleMacFixesCore

final class MaximizeGapTests: XCTestCase {
    func testChoicesAreOffAndThreeSizesInPoints() {
        XCTAssertEqual(MaximizeGap.allCases.map(\.rawValue), [0, 8, 16, 32])
        XCTAssertEqual(MaximizeGap.allCases.map(\.title), ["Off", "Small", "Medium", "Large"])
    }

    func testANewInstallAndAnUnknownValueAreSmall() {
        XCTAssertEqual(MaximizeGap.resolve(saved: nil), .small)
        XCTAssertEqual(MaximizeGap.resolve(saved: 12), .small)
        XCTAssertEqual(MaximizeGap.resolve(saved: 0), .off)
        XCTAssertEqual(MaximizeGap.resolve(saved: 16), .medium)
    }
}
