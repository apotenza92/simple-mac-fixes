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
            XCTAssertEqual(choices.first, 0)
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

    func testMagnificationIsReadFromTheDocksOwnSettings() {
        func shown(_ isOn: Bool, _ tile: CGFloat, _ large: CGFloat) -> Double {
            let current = FitDockFeature.magnification(isOn: isOn, tileSize: tile, magnifiedSize: large)
            let value = FitDockFeature.shownMagnification(current)
            // What the menu shows is always one of its choices, once.
            let choices = FitDockFeature.magnificationChoices(tileSize: tile, current: current)
            XCTAssertEqual(choices.filter { $0 == value }.count, 1)
            XCTAssertEqual(choices, choices.sorted())
            return value
        }
        XCTAssertEqual(shown(true, 48, 72), 1.5)
        XCTAssertEqual(shown(false, 48, 72), 0)
        // On is never shown as off, also when it grows nothing.
        XCTAssertEqual(shown(true, 48, 48), 1)
        XCTAssertEqual(shown(true, 64, 32), 1)
        XCTAssertEqual(shown(true, 48, 49), 1.02)
        // A value between the steps, set in System Settings, is shown as it is.
        XCTAssertEqual(shown(true, 48, 70.5), 1.47)
        XCTAssertEqual(shown(true, 48, 128), 2.67)
        XCTAssertEqual(FitDockFeature.magnificationTitle(1.47), "1.47×")
        XCTAssertEqual(FitDockFeature.magnificationTitle(2.3), "2.3×")
    }

    func testOnByDefault() {
        XCTAssertTrue(Feature.fitDock.enabledByDefault)
    }
}
