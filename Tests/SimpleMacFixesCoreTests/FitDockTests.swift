import CoreGraphics
import XCTest
@testable import SimpleMacFixesCore

final class FitDockTests: XCTestCase {
    func testSizesSnapToTheStandardOnes() {
        // The user's 1440-high screen keeps its 48.
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 1440), 48)
        // Laptops get 32, a 6K screen 64.
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 956), 32)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 1117), 32)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 1692), 64)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 2160), 64)
        for height in stride(from: 600.0, through: 3000.0, by: 37.0) {
            XCTAssertTrue(FitDockFeature.tileSizes.contains(FitDockFeature.tileSize(forScreenHeight: CGFloat(height))))
        }
    }

    func testOffByDefaultForNewInstalls() {
        XCTAssertFalse(Feature.fitDock.enabledByDefault)
    }
}
