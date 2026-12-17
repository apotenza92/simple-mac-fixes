import XCTest
@testable import SimpleMacFixesCore

final class DockAutoHideHoldTests: XCTestCase {
    @MainActor
    func testPreviewKeepsAutoHideForLayoutAndRestoresTheSwitch() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var enabled = true
        var writes: [Bool] = []
        let dock = DockAutoHideHold(get: { enabled }, set: { enabled = $0; writes.append($0) }, defaults: defaults)
        dock.hold()
        dock.hold()
        XCTAssertFalse(enabled)
        XCTAssertTrue(dock.isHeld)
        XCTAssertTrue(dock.autoHides)
        dock.release()
        XCTAssertTrue(enabled)
        XCTAssertFalse(dock.isHeld)
        XCTAssertTrue(dock.autoHides)

        // The person permanently shows the Dock after the preview.
        enabled = false
        dock.hold()
        dock.release()
        XCTAssertFalse(dock.autoHides)
        XCTAssertEqual(writes, [false, true])
    }
}
