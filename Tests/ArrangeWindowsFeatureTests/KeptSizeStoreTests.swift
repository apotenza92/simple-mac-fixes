import CoreGraphics
import Foundation
import XCTest
@testable import ArrangeWindowsFeature

final class KeptSizeStoreTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "KeptSizeStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private let whatsApp = "net.whatsapp.WhatsApp"
    private let asked = CGSize(width: 800, height: 533)
    private let kept = CGSize(width: 800, height: 600)

    private func key(_ app: String? = nil, _ size: CGSize? = nil) -> String {
        KeptSizeStore.key(app: app ?? whatsApp, asked: size ?? asked)!
    }

    func testLearntSizeIsKnown() {
        let store = KeptSizeStore(defaults: defaults)
        XCTAssertTrue(store.sizes().isEmpty)
        store.remember(kept, app: whatsApp, asked: asked)
        XCTAssertEqual(store.sizes()[key()], kept)
    }

    func testLearntSizeSurvivesARestart() {
        KeptSizeStore(defaults: defaults).remember(kept, app: whatsApp, asked: asked)
        // A new instance on the same defaults is a new launch of the app.
        let restarted = KeptSizeStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(restarted.sizes()[key()], kept)
    }

    func testDifferentAskedSizeOrAppDoesNotMatch() {
        let store = KeptSizeStore(defaults: defaults)
        store.remember(kept, app: whatsApp, asked: asked)
        let sizes = store.sizes()
        XCTAssertNil(sizes[key(nil, CGSize(width: 800, height: 450))])
        XCTAssertNil(sizes[key(nil, CGSize(width: 900, height: 533))])
        XCTAssertNil(sizes[key("org.whispersystems.signal-desktop")])
        XCTAssertEqual(sizes.count, 1)
    }

    func testAppWithNoNameIsNotSaved() {
        let store = KeptSizeStore(defaults: defaults)
        XCTAssertNil(KeptSizeStore.key(app: nil, asked: asked))
        XCTAssertNil(KeptSizeStore.key(app: "", asked: asked))
        store.remember(kept, app: nil, asked: asked)
        store.remember(kept, app: "", asked: asked)
        XCTAssertTrue(store.sizes().isEmpty)
        XCTAssertNil(defaults.object(forKey: KeptSizeStore.defaultsKey))
    }

    func testLearningAgainReplacesTheSize() {
        let store = KeptSizeStore(defaults: defaults)
        store.remember(kept, app: whatsApp, asked: asked)
        store.remember(CGSize(width: 800, height: 620), app: whatsApp, asked: asked)
        XCTAssertEqual(store.sizes()[key()], CGSize(width: 800, height: 620))
        XCTAssertEqual(store.sizes().count, 1)
    }

    func testClearRemovesEverything() {
        let store = KeptSizeStore(defaults: defaults)
        store.remember(kept, app: whatsApp, asked: asked)
        store.clear()
        XCTAssertTrue(store.sizes().isEmpty)
        XCTAssertNil(defaults.object(forKey: KeptSizeStore.defaultsKey))
    }

    func testResetSettingsClearsTheStore() {
        let store = KeptSizeStore(defaults: defaults)
        store.remember(kept, app: whatsApp, asked: asked)
        KeptSizeStore.clear(in: defaults)
        XCTAssertTrue(KeptSizeStore(defaults: defaults).sizes().isEmpty)
        XCTAssertTrue(store.sizes().isEmpty)
    }

    func testTheOldestEntriesGoPastTheLimit() {
        var now = Date(timeIntervalSinceReferenceDate: 1000)
        let clock = ClockBox(now)
        let store = KeptSizeStore(defaults: defaults, limit: 5, clock: { clock.now })
        for index in 0..<8 {
            now = now.addingTimeInterval(1)
            clock.now = now
            store.remember(kept, app: "app.\(index)", asked: asked)
        }
        let sizes = store.sizes()
        XCTAssertEqual(sizes.count, 5)
        // The first three were learnt first and are gone; the last five stay.
        for index in 0..<3 { XCTAssertNil(sizes[key("app.\(index)")], "app.\(index)") }
        for index in 3..<8 { XCTAssertEqual(sizes[key("app.\(index)")], kept, "app.\(index)") }
        // An entry that is learnt again is newer, so it stays when the next one comes.
        clock.now = now.addingTimeInterval(1)
        store.remember(CGSize(width: 810, height: 610), app: "app.3", asked: asked)
        clock.now = now.addingTimeInterval(2)
        store.remember(kept, app: "app.8", asked: asked)
        let later = store.sizes()
        XCTAssertEqual(later.count, 5)
        XCTAssertNil(later[key("app.4")])
        XCTAssertEqual(later[key("app.3")], CGSize(width: 810, height: 610))
        XCTAssertEqual(later[key("app.8")], kept)
    }

    func testTheLimitHoldsForTheStandardLimit() {
        let store = KeptSizeStore(defaults: defaults)
        for index in 0..<(KeptSizeStore.defaultLimit + 30) {
            store.remember(kept, app: "app.\(index)", asked: asked)
        }
        XCTAssertEqual(store.sizes().count, KeptSizeStore.defaultLimit)
    }

    func testAValueThatDoesNotReadGivesNoSizes() {
        defaults.set("not a dictionary", forKey: KeptSizeStore.defaultsKey)
        let store = KeptSizeStore(defaults: defaults)
        XCTAssertTrue(store.sizes().isEmpty)
        defaults.set([key(): ["w": 800.0], "other|1x1": "text"], forKey: KeptSizeStore.defaultsKey)
        XCTAssertTrue(store.sizes().isEmpty)
        store.remember(kept, app: whatsApp, asked: asked)
        XCTAssertEqual(store.sizes()[key()], kept)
    }

    // MARK: The planner

    /// An app that keeps a size taller than asked (WhatsApp on the owner's laptop kept 800 × 600
    /// for 800 × 533, when Extra small was that short). After a learnt size, the planner places
    /// it at the size it keeps, with no window number or session needed.
    func testPlannerUsesTheSavedSizeAfterARestart() {
        let area = CGRect(x: 0, y: 33, width: 1512, height: 897)
        let zones = AppZones(setup: .plain)
        let app = PlanApp(info: AppInfo(bundleIdentifier: whatsApp, category: "public.app-category.social-networking",
                                        isBrowser: false),
                          zones: zones, screen: area.size)
        let frame = CGRect(x: 608, y: 321, width: 800, height: 600)
        // Small on this laptop is 756 wide. WhatsApp has no least width of its own now: it keeps
        // 800 × 600, and the planner learns that (`KeptSizeStore`).
        XCTAssertEqual(app.size.width, 756, accuracy: 1)
        let kept = CGSize(width: 800, height: app.size.height + 40)

        func targetHeight(_ store: KeptSizeStore) -> CGFloat? {
            let known = store.sizes()
            let entry = PlanEntry(id: 0, frame: frame, depth: 0,
                                  keptSize: KeptSizeStore.key(app: whatsApp, asked: app.size).flatMap { known[$0] },
                                  app: app)
            return ArrangePlanner.plan(entries: [entry], area: area, gap: 0).targets.first?.frame.height
        }

        let before = targetHeight(KeptSizeStore(defaults: defaults))
        XCTAssertEqual(before, app.size.height)
        KeptSizeStore(defaults: defaults).remember(kept, app: whatsApp, asked: app.size)
        let after = targetHeight(KeptSizeStore(defaults: UserDefaults(suiteName: suite)!))
        XCTAssertNotNil(after)
        XCTAssertGreaterThanOrEqual(after ?? 0, kept.height - 0.01)
    }

    func testAMuchSmallerSideIsFixedForEveryAskedSize() {
        // System Settings keeps a width of 740 at every size: one entry much narrower than asked
        // makes that width count for every size asked, and its height stays free.
        let store = KeptSizeStore(defaults: defaults)
        let settings = "com.apple.systempreferences"
        store.remember(CGSize(width: 740, height: 761), app: settings, asked: CGSize(width: 1046, height: 761))
        // A larger side (a smallest size) and a side a little smaller (rounding) are not fixed.
        store.remember(kept, app: whatsApp, asked: asked)
        store.remember(CGSize(width: 900, height: 591), app: "com.apple.finder", asked: CGSize(width: 900, height: 624))
        let fixed = store.fixedSides()
        XCTAssertEqual(fixed, [settings: CGSize(width: 740, height: 0)])
        XCTAssertEqual(KeptSizeStore.kept(asked: CGSize(width: 589, height: 810), learnt: nil, fixed: fixed[settings]),
                       CGSize(width: 740, height: 810))
        XCTAssertNil(KeptSizeStore.kept(asked: asked, learnt: nil, fixed: nil))
        XCTAssertEqual(KeptSizeStore.kept(asked: asked, learnt: kept, fixed: nil), kept)
    }

    func testASideKeptAtOneLengthForTwoAsksIsTheLeastForEveryAsk() {
        // The owner's learnt sizes of 9 December 2026. OpenClaw keeps 922 × 628 for two asks, so
        // flipped to 589 × 810 it is asked 922 × 810 at once and does not stick out of the screen.
        let store = KeptSizeStore(defaults: defaults)
        let openClaw = "ai.openclaw.mac"
        store.remember(CGSize(width: 922, height: 628), app: openClaw, asked: CGSize(width: 810, height: 589))
        store.remember(CGSize(width: 922, height: 628), app: openClaw, asked: CGSize(width: 907, height: 618))
        // Grown by different lengths at each ask: rows (Terminal) and content (Reeder), not a least.
        store.remember(CGSize(width: 1046, height: 768), app: "com.apple.Terminal", asked: CGSize(width: 1046, height: 761))
        store.remember(CGSize(width: 1279, height: 876), app: "com.apple.Terminal", asked: CGSize(width: 1276, height: 869))
        store.remember(CGSize(width: 960, height: 756), app: "app.reeder", asked: CGSize(width: 960, height: 654))
        store.remember(CGSize(width: 1276, height: 921), app: "app.reeder", asked: CGSize(width: 1276, height: 869))
        // One entry alone is not enough.
        store.remember(CGSize(width: 1000, height: 589), app: "com.apple.AppStore", asked: CGSize(width: 810, height: 589))
        let least = store.leastSides()
        XCTAssertEqual(least, [openClaw: CGSize(width: 922, height: 628)])
        XCTAssertEqual(KeptSizeStore.kept(asked: CGSize(width: 589, height: 810), learnt: nil, fixed: nil, least: least[openClaw]),
                       CGSize(width: 922, height: 810))
        XCTAssertEqual(KeptSizeStore.kept(asked: CGSize(width: 1280, height: 872), learnt: nil, fixed: nil, least: least[openClaw]),
                       CGSize(width: 1280, height: 872))
    }
}

private final class ClockBox: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

final class KeptSizeAgeTests: XCTestCase {
    func testASizeOlderThanThirtyDaysIsNotUsed() {
        let defaults = UserDefaults(suiteName: "KeptSizeAgeTests")!
        defaults.removePersistentDomain(forName: "KeptSizeAgeTests")
        let start = Date()
        KeptSizeStore(defaults: defaults, clock: { start })
            .remember(CGSize(width: 800, height: 600), app: "net.whatsapp.WhatsApp", asked: CGSize(width: 800, height: 533))
        let key = KeptSizeStore.key(app: "net.whatsapp.WhatsApp", asked: CGSize(width: 800, height: 533))!
        XCTAssertNotNil(KeptSizeStore(defaults: defaults, clock: { start.addingTimeInterval(29 * 86_400) }).sizes()[key])
        XCTAssertNil(KeptSizeStore(defaults: defaults, clock: { start.addingTimeInterval(31 * 86_400) }).sizes()[key])
        defaults.removePersistentDomain(forName: "KeptSizeAgeTests")
    }
}
