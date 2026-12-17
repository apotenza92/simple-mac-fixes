import XCTest
@testable import ArrangeWindowsFeature

final class DockSpaceTests: XCTestCase {
    func testOnlyAPermanentDockTakesRoomFromArrangedWindows() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let dock = CGRect(x: 200, y: 830, width: 1040, height: 70)
        let preview = DockSpace.usableArea(of: screen, menuBarHeight: 30, autoHides: true) { dock }
        let permanent = DockSpace.usableArea(of: screen, menuBarHeight: 30, autoHides: false) { dock }
        XCTAssertEqual(preview, CGRect(x: 0, y: 30, width: 1440, height: 870))
        XCTAssertEqual(permanent, CGRect(x: 0, y: 30, width: 1440, height: 800))
    }
}
