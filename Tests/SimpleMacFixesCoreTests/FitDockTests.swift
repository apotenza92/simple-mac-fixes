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
        // A minimum raises a smaller size and leaves a larger one.
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 956, minimum: 48), 48)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 2160, minimum: 48), 64)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 956, minimum: 16), 32)
        // A laptop's own screen takes the minimum itself.
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 956, isLaptop: true, minimum: 16), 16)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 1117, isLaptop: true, minimum: 48), 48)
        XCTAssertEqual(FitDockFeature.tileSize(forScreenHeight: 956, isLaptop: true, minimum: 64), 64)
        for height in stride(from: 600.0, through: 3000.0, by: 37.0) {
            XCTAssertTrue(FitDockFeature.tileSizes.contains(FitDockFeature.tileSize(forScreenHeight: CGFloat(height))))
        }
    }

    func testSizesAreTheOptionDragSnaps() {
        XCTAssertEqual(FitDockFeature.tileSizes, [16, 32, 48, 64, 80, 96, 112, 128])
    }

    func testMagnificationChoicesGoUpToTheLargestMagnifiedSize() {
        for (tile, largest) in [(32.0, 4.0), (48.0, 2.6), (64.0, 2.0), (128.0, 1.1)] {
            let choices = FitDockFeature.magnificationChoices(tileSize: CGFloat(tile))
            XCTAssertEqual(choices.first, 1)
            XCTAssertEqual(choices[1], 1.1)
            XCTAssertEqual(choices.last, largest)
        }
    }

    func testMagnifiedSizeIsAMultipleOfTheDockSize() {
        XCTAssertNil(FitDockFeature.magnifiedSize(tileSize: 48, factor: 1))
        XCTAssertEqual(FitDockFeature.magnifiedSize(tileSize: 48, factor: 1.5), 72)
        XCTAssertEqual(FitDockFeature.magnifiedSize(tileSize: 32, factor: 1.1), 35)
        XCTAssertEqual(FitDockFeature.magnifiedSize(tileSize: 64, factor: 3), 128)
    }

    func testMagnificationIsTwiceTheDockSizeByDefault() {
        XCTAssertEqual(FitDockFeature.standardMagnification, 2)
        XCTAssertEqual(FitDockFeature.magnifiedSize(tileSize: 32, factor: FitDockFeature.standardMagnification), 64)
    }

    func testOnByDefault() {
        XCTAssertTrue(Feature.fitDock.enabledByDefault)
    }
}
