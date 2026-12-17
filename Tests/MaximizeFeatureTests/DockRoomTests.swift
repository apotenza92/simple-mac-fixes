import XCTest
@testable import MaximizeFeature

final class DockRoomTests: XCTestCase {
    private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)

    func testPreviewDoesNotReserveTheBottomOrSideOfTheScreen() {
        let expected = CGRect(x: 0, y: 0, width: 1512, height: 949)
        for visible in [expected.insetBy(dx: 50, dy: 0), CGRect(x: 0, y: 72, width: 1512, height: 877)] {
            XCTAssertEqual(DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible,
                                                dock: nil, held: true), expected)
        }
    }

    /// Measured on the user's laptop: macOS kept 52 points for a Dock that took 75, and keeps
    /// the Dock's row less 4 points when it is right.
    func testABottomDockTallerThanMacOSKeepsTakesItsOwnRoom() {
        let visible = CGRect(x: 0, y: 52, width: 1512, height: 897)
        let dock = CGRect(x: 35, y: 10, width: 1442, height: 65)
        XCTAssertEqual(
            DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: dock),
            CGRect(x: 0, y: 71, width: 1512, height: 878)
        )
    }

    /// Measured after a change from 48 to 32: macOS kept 72 for a Dock that needed 52.
    func testADockSmallerThanMacOSKeepsGivesTheRoomBack() {
        let visible = CGRect(x: 0, y: 72, width: 1512, height: 877)
        let dock = CGRect(x: 279, y: 10, width: 954, height: 46)
        XCTAssertEqual(
            DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: dock),
            CGRect(x: 0, y: 52, width: 1512, height: 897)
        )
    }

    func testADockThatMacOSKeepsRightChangesNothing() {
        let visible = CGRect(x: 0, y: 71, width: 1512, height: 878)
        let dock = CGRect(x: 35, y: 10, width: 1442, height: 65)
        XCTAssertEqual(DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: dock), visible)
    }

    func testSideDocks() {
        // macOS kept room for a size the Dock no longer has, at each side.
        let visible = CGRect(x: 60, y: 0, width: 1392, height: 949)
        let left = CGRect(x: 4, y: 100, width: 70, height: 700)
        XCTAssertEqual(
            DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: left),
            CGRect(x: 70, y: 0, width: 1382, height: 949)
        )
        let right = CGRect(x: 1438, y: 100, width: 70, height: 700)
        XCTAssertEqual(
            DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: right),
            CGRect(x: 60, y: 0, width: 1382, height: 949)
        )
    }

    func testADockOnAnotherScreenOrNoDockChangesNothing() {
        let visible = CGRect(x: 0, y: 52, width: 1512, height: 897)
        let elsewhere = CGRect(x: 2000, y: 10, width: 1442, height: 65)
        XCTAssertEqual(DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: elsewhere), visible)
        XCTAssertEqual(DockRoom.usableFrame(screenFrame: laptop, visibleFrame: visible, dock: nil), visible)
    }
}
