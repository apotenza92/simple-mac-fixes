import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// What Settings uses: the saved setup that Reset Settings clears, and the picture of the zones.
final class ZoneSampleTests: XCTestCase {
    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let suite = "ZoneSampleTests.\(name)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    // MARK: Reset Settings

    func testResetGivesStandardAndRemovesBothKeys() throws {
        let defaults = try defaults()
        // A changed setup and a leftover old choice, as an older copy of the app could leave.
        var changed = ArrangeSetup.standard
        changed.zones[0].name = "Browsers"
        changed.save(to: defaults)
        defaults.set(["com.example.app": "topRight"], forKey: LegacyRegion.defaultsKey)
        XCTAssertNotNil(defaults.data(forKey: ArrangeSetup.defaultsKey))
        XCTAssertNotEqual(ArrangeSetup.load(from: defaults), .standard)

        ArrangeSetup.reset(in: defaults)

        XCTAssertNil(defaults.object(forKey: ArrangeSetup.defaultsKey))
        XCTAssertNil(defaults.object(forKey: LegacyRegion.defaultsKey))
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
    }

    func testResetRemovesAnOldChoiceThatWasNotMovedYet() throws {
        let defaults = try defaults()
        defaults.set(["com.example.app": "topRight"], forKey: LegacyRegion.defaultsKey)
        ArrangeSetup.reset(in: defaults)
        // The next load must not bring the old choice back.
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
    }

    func testListedBundleIdentifiersCoverEveryZone() {
        var setup = ArrangeSetup.standard
        setup.zones[0].apps = [ZoneApp(bundleIdentifier: "com.example.browser")]
        let listed = setup.listedBundleIdentifiers
        XCTAssertEqual(listed.first, "com.example.browser")
        for zone in setup.zones {
            for app in zone.apps { XCTAssertTrue(listed.contains(app.bundleIdentifier), app.bundleIdentifier) }
        }
        XCTAssertEqual(listed.count, setup.zones.reduce(0) { $0 + $1.apps.count })
    }

    // MARK: The picture of the zones

    func testStandardSampleHasOneBlockForEachZoneInsideTheScreen() {
        let sample = ZoneSample.make(setup: .standard)
        XCTAssertEqual(sample.blocks.map(\.zone.id), ArrangeSetup.standard.zones.map(\.id))
        let screen = sample.screen.insetBy(dx: -0.5, dy: -0.5)
        for block in sample.blocks {
            XCTAssertFalse(block.windows.isEmpty, block.zone.id)
            for window in block.windows {
                XCTAssertTrue(screen.contains(window), "\(block.zone.id) \(window)")
            }
            XCTAssertTrue(screen.contains(block.bounds), block.zone.id)
        }
    }

    func testSampleBlocksSitInTheirPlaces() {
        let sample = ZoneSample.make(setup: .standard)
        let area = sample.screen
        func bounds(_ id: String) -> CGRect { sample.blocks.first { $0.zone.id == id }!.bounds }
        XCTAssertLessThan(bounds("topLeft").midX, area.midX)
        XCTAssertLessThan(bounds("topLeft").midY, area.midY)
        XCTAssertGreaterThan(bounds("topRight").midX, area.midX)
        XCTAssertLessThan(bounds("topRight").midY, area.midY)
        XCTAssertLessThan(bounds("bottomLeft").midX, area.midX)
        XCTAssertGreaterThan(bounds("bottomLeft").midY, area.midY)
        XCTAssertGreaterThan(bounds("bottomRight").midX, area.midX)
        XCTAssertGreaterThan(bounds("bottomRight").midY, area.midY)
        XCTAssertEqual(bounds("middle").midX, area.midX, accuracy: area.width * 0.1)
    }

    func testSampleMainWindowIsInFrontOfTheOthers() throws {
        let middle = try XCTUnwrap(ZoneSample.make(setup: .standard).blocks.first { $0.zone.id == "middle" })
        XCTAssertEqual(middle.windows.count, 4)
        let main = try XCTUnwrap(middle.windows.last)
        // The main window is as large as any window of the zone, and the others stick out round it.
        for other in middle.windows.dropLast() { XCTAssertGreaterThanOrEqual(main.width, other.width) }
    }

    func testSampleFollowsTheSetup() {
        var setup = ArrangeSetup.standard
        setup.zones.swapAt(0, 1)
        let sample = ZoneSample.make(setup: setup)
        XCTAssertEqual(sample.blocks.map(\.zone.id).prefix(2), ["topRight", "topLeft"])
        XCTAssertEqual(ZoneSample.make(setup: .standard), ZoneSample.make(setup: .standard))
    }

    func testSampleStaysOnTheScreenForEveryPlaceLayoutAndRoom() {
        let screen = ZoneSample.sampleScreen.insetBy(dx: -0.5, dy: -0.5)
        let layouts: [ZoneLayout] = [.cornerSteps, .diamond, .diagonal, .mainAndAround(MainAndAround())]
        for anchor in ZoneAnchor.allCases {
            for room in ZoneRoom.allCases {
                for layout in layouts {
                    let zone = Zone(id: "test", name: "Test", anchor: anchor, room: room, layout: layout,
                                    takes: [.other], otherAppsSize: .medium)
                    let sample = ZoneSample.make(setup: ArrangeSetup(zones: [zone]))
                    // The other places get empty zones of their own (`onePerPlace`).
                    XCTAssertEqual(sample.blocks.count, 9, "\(anchor) \(room) \(layout)")
                    for window in sample.blocks.flatMap(\.windows) {
                        XCTAssertTrue(screen.contains(window), "\(anchor) \(room) \(layout) \(window)")
                    }
                }
            }
        }
    }

    func testSampleIsFast() {
        measure { for _ in 0..<20 { _ = ZoneSample.make(setup: .standard) } }
        let start = ContinuousClock.now
        _ = ZoneSample.make(setup: .standard)
        XCTAssertLessThan(ContinuousClock.now - start, .milliseconds(20))
    }
}
