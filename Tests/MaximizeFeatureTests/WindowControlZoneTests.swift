import XCTest
@testable import MaximizeFeature

final class WindowControlZoneTests: XCTestCase {
    private let window = WindowControlZone.Window(bounds: CGRect(x: 100, y: 200, width: 800, height: 600), layer: 0, alpha: 1)

    func testOnlyClicksNearAWindowsTopNeedAccessibility() {
        XCTAssertTrue(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 120, y: 212), windows: [window]))
        XCTAssertTrue(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 500, y: 310), windows: [window]))
        XCTAssertFalse(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 500, y: 500), windows: [window]))
        XCTAssertFalse(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 50, y: 50), windows: [window]))
    }

    func testTheFrontWindowUnderThePointerDecides() {
        let front = WindowControlZone.Window(bounds: CGRect(x: 100, y: 150, width: 300, height: 300), layer: 0, alpha: 1)
        // The click is near the back window's top but in the middle of the window in front.
        XCTAssertFalse(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 150, y: 290), windows: [front, window]))
    }

    func testMenusPopoversAndInvisibleWindowsAreSkipped() {
        let tileMenu = WindowControlZone.Window(bounds: CGRect(x: 110, y: 220, width: 240, height: 160), layer: 101, alpha: 1)
        XCTAssertFalse(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 150, y: 240), windows: [tileMenu, window]))
        let invisible = WindowControlZone.Window(bounds: CGRect(x: 0, y: 0, width: 2000, height: 2000), layer: 0, alpha: 0)
        XCTAssertTrue(WindowControlZone.mayContainWindowControls(at: CGPoint(x: 120, y: 212), windows: [invisible, window]))
    }

    func testTheTopLeftCornerIsTheButtonsAndTheRestOfTheTopIsTheTitleBar() {
        XCTAssertEqual(WindowControlZone.region(at: CGPoint(x: 160, y: 214), windows: [window], displays: []), .windowButtons)
        XCTAssertEqual(WindowControlZone.region(at: CGPoint(x: 500, y: 214), windows: [window], displays: []), .titleBar)
        XCTAssertEqual(WindowControlZone.region(at: CGPoint(x: 150, y: 300), windows: [window], displays: []), .titleBar)
        XCTAssertNil(WindowControlZone.region(at: CGPoint(x: 150, y: 500), windows: [window], displays: []))
    }

    func testScreenCoveringOverlaysInFrontAreLookedPast() {
        let display = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        // The Dock's full-screen window, and an overlay bigger than the screen.
        let dock = WindowControlZone.Window(bounds: display, layer: 20, alpha: 1)
        let overlay = WindowControlZone.Window(bounds: CGRect(x: 0, y: 0, width: 3440, height: 1440), layer: 0, alpha: 1)
        XCTAssertEqual(WindowControlZone.region(at: CGPoint(x: 160, y: 214), windows: [dock, overlay, window], displays: [display]),
                       .windowButtons)
    }
}

final class BoundedContextResolverTests: XCTestCase {
    private final class SlowResolver: GreenButtonContextResolving, TitleBarContextResolving, @unchecked Sendable {
        let started = DispatchSemaphore(value: 0)
        let delay: TimeInterval
        init(delay: TimeInterval) { self.delay = delay }
        func resolveGreenButtonClick(at location: CGPoint) -> ClickedWindowContext? {
            Thread.sleep(forTimeInterval: delay)
            return nil
        }
        func resolveTitleBarInteraction(at location: CGPoint, isDoubleClick: Bool) -> TitleBarInteractionContext? {
            started.signal()
            Thread.sleep(forTimeInterval: delay)
            return nil
        }
    }

    func testASlowAppNeverHoldsAClickPastTheDeadline() {
        let resolver = BoundedContextResolver(base: SlowResolver(delay: 2), deadline: 0.1)
        let start = Date()
        XCTAssertNil(resolver.resolveGreenButtonClick(at: .zero))
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
        // Still busy with the first question: the next click doesn't wait at all.
        let next = Date()
        XCTAssertNil(resolver.resolveTitleBarInteraction(at: .zero, isDoubleClick: true))
        XCTAssertLessThan(Date().timeIntervalSince(next), 0.05)
    }
}

extension BoundedContextResolverTests {
    func testAResolverAcceptsAnotherLookupAfterATimeout() {
        let app = SlowResolver(delay: 0.02)
        let resolver = BoundedContextResolver(base: app, deadline: 0)
        _ = resolver.resolveTitleBarInteraction(at: .zero, isDoubleClick: false)
        XCTAssertEqual(app.started.wait(timeout: .now() + 2), .success)

        // A busy resolver drops the request. Retry until the app sees a second one.
        let deadline = DispatchTime.now() + 2
        repeat {
            _ = resolver.resolveTitleBarInteraction(at: .zero, isDoubleClick: false)
            if app.started.wait(timeout: .now() + 0.01) == .success { return }
        } while DispatchTime.now() < deadline
        XCTFail("The resolver stayed busy after the first lookup finished")
    }

    func testAPressOnAMaximizedWindowWaitsLongerForASlowApp() {
        // Mail answered in 141 to 155 ms: past the usual limit, inside the longer one. A short
        // usual limit here, so a slow test machine still ends well before the app's answer (the
        // Intel release runner took 0.24 s against 0.22 with the usual 0.15 s limit).
        let resolver = BoundedContextResolver(base: SlowResolver(delay: 0.25), deadline: 0.05)
        var start = Date()
        _ = resolver.resolveTitleBarInteraction(at: .zero, isDoubleClick: false)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.2)
        // Use an independent resolver. A busy one intentionally skips the next lookup.
        let maximized = BoundedContextResolver(base: SlowResolver(delay: 0.25), deadline: 0.05)
        start = Date()
        _ = maximized.resolveTitleBarInteraction(at: .zero, isDoubleClick: false, waitsLonger: true)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.24)
    }

    func testAGreenButtonClickWaitsLongerForASlowApp() {
        let resolver = BoundedContextResolver(base: SlowResolver(delay: 0.25))
        let start = Date()
        _ = resolver.resolveGreenButtonClick(at: .zero)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.24)
    }
}

final class WindowFrameStoreSavingTests: XCTestCase {
    func testFindsAMaximizedWindowFromTheWindowServersListAlone() {
        let store = WindowFrameStore()
        let maximized = CGRect(x: 0, y: 33, width: 1512, height: 949)
        store.storeTransition(originalFrame: CGRect(x: 22, y: 75, width: 1136, height: 746),
                              maximizedFrame: maximized, for: "pid:17177-cgwindow:17369")
        store.store(frame: CGRect(x: 0, y: 33, width: 1512, height: 949), for: "pid:300-cgwindow:1")
        XCTAssertTrue(store.hasMaximizedWindow(pid: 17177, at: maximized.offsetBy(dx: 1, dy: 0)))
        // Moved away, another app, or only a size kept with no maximize.
        XCTAssertFalse(store.hasMaximizedWindow(pid: 17177, at: maximized.offsetBy(dx: 40, dy: 80)))
        XCTAssertFalse(store.hasMaximizedWindow(pid: 9533, at: maximized))
        XCTAssertFalse(store.hasMaximizedWindow(pid: 300, at: maximized))
    }

    func testMaximizedWindowsAreRememberedAcrossRestarts() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WindowFrameStoreTests"))
        defaults.removePersistentDomain(forName: "WindowFrameStoreTests")
        let mine = "pid:\(getpid())-cgwindow:42"
        let gone = "pid:999999-cgwindow:7"
        let first = WindowFrameStore(defaults: defaults)
        first.storeTransition(originalFrame: CGRect(x: 10, y: 20, width: 300, height: 200),
                              maximizedFrame: CGRect(x: 0, y: 30, width: 1440, height: 800), for: mine)
        first.storeTransition(originalFrame: .zero, maximizedFrame: .zero, for: gone)

        let again = WindowFrameStore(defaults: defaults)
        XCTAssertEqual(again.storedState(for: mine)?.restoreFrame, CGRect(x: 10, y: 20, width: 300, height: 200))
        XCTAssertEqual(again.storedState(for: mine)?.lastManagedMaximizeFrame, CGRect(x: 0, y: 30, width: 1440, height: 800))
        // Its app has quit.
        XCTAssertNil(again.storedState(for: gone))
        defaults.removePersistentDomain(forName: "WindowFrameStoreTests")
    }
}
