import CoreGraphics
import Foundation
import XCTest
@testable import ArrangeWindowsFeature

/// The plan entries for a scenario, from the facts the arranger reads for each window. As in an
/// arrange, each window asks for its own size, at most X Large (`AppProfiles.ownSize`).
func planEntries(for scenario: Scenario, setup: ArrangeSetup = .standard) -> [PlanEntry] {
    let zones = AppZones(setup: setup)
    return scenario.windows.map { window in
        PlanEntry(id: window.id, frame: window.frame, depth: window.depth, keptSize: window.kept,
                  app: PlanApp(info: window.app, zones: zones, screen: scenario.area.size)
                      .sized(AppProfiles.ownSize(window.frame.size, screen: scenario.area.size)))
    }
}

final class ArrangePlannerTests: XCTestCase {
    private func assertEqual(_ a: CGRect, _ b: CGRect, _ message: @autoclosure () -> String,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.minX, b.minX, accuracy: 0.01, message(), file: file, line: line)
        XCTAssertEqual(a.minY, b.minY, accuracy: 0.01, message(), file: file, line: line)
        XCTAssertEqual(a.width, b.width, accuracy: 0.01, message(), file: file, line: line)
        XCTAssertEqual(a.height, b.height, accuracy: 0.01, message(), file: file, line: line)
    }

    private func check(_ plan: ArrangePlanner.Plan, against golden: Golden, _ name: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(plan.targets.count, golden.targets.count, "\(name): targets", file: file, line: line)
        for (index, (target, expected)) in zip(plan.targets, golden.targets).enumerated() {
            let label = "\(name) target \(index) (window \(expected.id))"
            XCTAssertEqual(target.id, expected.id, label, file: file, line: line)
            // The standard zones keep the old regions' raw values as their ids.
            XCTAssertEqual(target.zone, expected.region.rawValue, label, file: file, line: line)
            assertEqual(target.frame, expected.frame, "\(label) frame", file: file, line: line)
            XCTAssertEqual(target.freeCorner, expected.corner, label, file: file, line: line)
        }
        XCTAssertEqual(plan.raiseGroups.map(\.zone), golden.raise.map(\.region.rawValue), "\(name): raise zones",
                       file: file, line: line)
        XCTAssertEqual(plan.raiseGroups.map(\.ids), golden.raise.map(\.ids), "\(name): raise order",
                       file: file, line: line)
    }

    /// The plans that the layout gave before it moved into the planner, now from the standard
    /// zones.
    func testGoldenPlans() {
        let scenarios = Sample.all
        for scenario in scenarios {
            guard let golden = PlannerGolden.plans[scenario.name] else {
                XCTFail("no golden plan for \(scenario.name)")
                continue
            }
            let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: scenario.setup), area: scenario.area,
                                           gap: scenario.gap, setup: scenario.setup)
            check(plan, against: golden, scenario.name)
        }
        XCTAssertEqual(Set(scenarios.map(\.name)), Set(PlannerGolden.plans.keys), "a golden plan has no scenario")
    }

    /// Every window of the input has one target, and its facts decide the zone.
    func testEveryWindowHasOneTarget() {
        for scenario in Sample.all {
            let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: scenario.setup), area: scenario.area,
                                           gap: scenario.gap, setup: scenario.setup)
            XCTAssertEqual(plan.targets.map(\.id).sorted(), scenario.windows.map(\.id), scenario.name)
        }
    }

    /// The same input gives the same plan every time (no use of a dictionary's order).
    func testThePlanDoesNotChangeBetweenRuns() {
        for scenario in Sample.all {
            let entries = planEntries(for: scenario, setup: scenario.setup)
            let first = ArrangePlanner.plan(entries: entries, area: scenario.area, gap: scenario.gap, setup: scenario.setup)
            for _ in 0..<5 {
                XCTAssertEqual(ArrangePlanner.plan(entries: entries, area: scenario.area, gap: scenario.gap,
                                                   setup: scenario.setup), first,
                               scenario.name)
            }
        }
    }

    // MARK: Own sizes

    /// A window keeps the size that it has (the owner's request of 9 December 2026: "smarter and
    /// much more automated"), unless the person chose a size for its app. Before, every app got Small.
    func testAWindowKeepsItsOwnSize() {
        let area = Sample.large
        let frame = CGRect(x: 300, y: 200, width: 937, height: 611)
        let scenario = Scenario(name: "own", area: area, gap: 8,
                                windows: [SampleWindow(id: 0, app: Sample.unknown, frame: frame, depth: 0),
                                          SampleWindow(id: 1, app: Sample.mail, frame: frame.offsetBy(dx: 900, dy: 300),
                                                       depth: 1)])
        let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: .plain), area: area, gap: 8, setup: .plain)
        for target in plan.targets {
            XCTAssertEqual(target.frame.size, frame.size, "window \(target.id)")
        }
        XCTAssertNotEqual(frame.size, ZoneWindowSize.small.rule.size(on: area.size))
    }

    /// A huge window (here a maximized one) is asked for X Large on its screen, so it does not
    /// hide every window round it. Each side is capped by itself.
    func testAChosenSizeWinsOverTheWindowsOwnSize() {
        let area = Sample.large
        var setup = ArrangeSetup.plain
        let index = setup.zones.firstIndex { $0.id == "bottomLeft" }!
        setup.zones[index].apps[0].size = .large
        let flippedIndex = setup.zones[index].apps.firstIndex { $0.bundleIdentifier == "com.apple.Notes" }!
        setup.zones[index].apps[flippedIndex].flipped = true
        let zones = AppZones(setup: setup)
        let own = CGSize(width: 937, height: 611)
        let mail = PlanApp(info: Sample.mail, zones: zones, screen: area.size)
        XCTAssertTrue(mail.hasChosenSize)
        XCTAssertEqual(mail.sized(own).size, ZoneWindowSize.large.rule.size(on: area.size))
        let notes = PlanApp(info: AppInfo(bundleIdentifier: "com.apple.Notes", category: nil, isBrowser: false),
                            zones: zones, screen: area.size)
        XCTAssertTrue(notes.hasChosenSize, "an orientation is a choice too")
        XCTAssertEqual(notes.sized(own).size, AppProfiles.flippedSize(.small, screen: area.size))
        let calendar = PlanApp(info: AppInfo(bundleIdentifier: "com.apple.iCal", category: nil, isBrowser: false),
                               zones: zones, screen: area.size)
        XCTAssertFalse(calendar.hasChosenSize, "listed with no size")
        XCTAssertEqual(calendar.sized(own).size, own)
    }

    /// One window on a display goes to the middle, at its size (the owner's request of
    /// 9 December 2026: a lone browser on another display). Two windows stay in their zones.
    func testALoneWindowGoesToTheMiddle() {
        for screen in Sample.screens.map(\.area) + [Sample.ultrawide] {
            let frame = CGRect(x: screen.minX + 40, y: screen.minY + 30, width: 900, height: 600)
            let one = Scenario(name: "lone", area: screen, gap: 8,
                               windows: [SampleWindow(id: 0, app: Sample.unknown, frame: frame, depth: 0)])
            let plan = ArrangePlanner.centringALoneWindow(
                ArrangePlanner.plan(entries: planEntries(for: one), area: screen, gap: 8), area: screen, gap: 8)
            let target = plan.targets[0].frame
            XCTAssertEqual(target.midX, screen.midX, accuracy: 1, "\(screen)")
            XCTAssertEqual(target.midY, screen.midY, accuracy: 1, "\(screen)")
            XCTAssertEqual(target.size, AppProfiles.ownSize(frame.size, screen: screen.size), "\(screen)")

            let two = Scenario(name: "two", area: screen, gap: 8,
                               windows: [SampleWindow(id: 0, app: Sample.unknown, frame: frame, depth: 0),
                                         SampleWindow(id: 1, app: Sample.mail, frame: frame, depth: 1)])
            let zonePlan = ArrangePlanner.plan(entries: planEntries(for: two), area: screen, gap: 8)
            XCTAssertEqual(ArrangePlanner.centringALoneWindow(zonePlan, area: screen, gap: 8), zonePlan)
        }
    }

    func testAHugeWindowIsCappedAtXLarge() {
        for screen in Sample.screens.map(\.area) + [Sample.ultrawide] {
            let extraLarge = WindowSizes.standard.rule(for: .extraLarge).size(on: screen.size)
            XCTAssertEqual(AppProfiles.largestOwnSize(screen: screen.size), extraLarge)
            XCTAssertEqual(AppProfiles.ownSize(screen.insetBy(dx: 8, dy: 8).size, screen: screen.size), extraLarge,
                           "\(screen)")
            // Only the side that is too large changes.
            let wide = CGSize(width: screen.width, height: 400)
            XCTAssertEqual(AppProfiles.ownSize(wide, screen: screen.size), CGSize(width: extraLarge.width, height: 400))
            let scenario = Scenario(name: "huge", area: screen, gap: 8,
                                    windows: [SampleWindow(id: 0, app: Sample.unknown, frame: screen, depth: 0),
                                              SampleWindow(id: 1, app: Sample.unknown,
                                                           frame: CGRect(x: screen.minX, y: screen.minY, width: 700, height: 500),
                                                           depth: 1)])
            let plan = ArrangePlanner.plan(entries: planEntries(for: scenario), area: screen, gap: 8)
            let huge = plan.targets.first { $0.id == 0 }!.frame
            XCTAssertLessThanOrEqual(huge.width, extraLarge.width, "\(screen)")
            XCTAssertLessThanOrEqual(huge.height, extraLarge.height, "\(screen)")
        }
        // On the owner's 2560 screen X Large is 1741 × 1089.
        XCTAssertEqual(AppProfiles.largestOwnSize(screen: AppProfiles.referenceArea), CGSize(width: 1741, height: 1089))
    }

    /// Arranging again moves nothing: a second plan from the first plan's frames, with the sizes
    /// that the first arrange asked (as the arranger keeps them, `WindowArranger`), gives the same
    /// frames, in every golden scenario.
    func testArrangingAgainMovesNothing() {
        for scenario in Sample.all {
            let entries = planEntries(for: scenario, setup: scenario.setup)
            let first = ArrangePlanner.plan(entries: entries, area: scenario.area, gap: scenario.gap,
                                            setup: scenario.setup)
            let firstFrames = Dictionary(uniqueKeysWithValues: first.targets.map { ($0.id, $0.frame) })
            let again = entries.map { entry -> PlanEntry in
                var entry = entry
                entry.frame = firstFrames[entry.id]!
                return entry
            }
            let second = ArrangePlanner.plan(entries: again, area: scenario.area, gap: scenario.gap, setup: scenario.setup)
            let secondFrames = Dictionary(uniqueKeysWithValues: second.targets.map { ($0.id, $0.frame) })
            let moved = firstFrames.keys.sorted().filter { secondFrames[$0] != firstFrames[$0] }
            XCTAssertEqual(moved, [], "\(scenario.name): " + moved.map { id in
                "\(id) \(firstFrames[id]!) to \(secondFrames[id]!)"
            }.joined(separator: ", "))
        }
    }

    func testAnEmptyScreenHasAnEmptyPlan() {
        let plan = ArrangePlanner.plan(entries: [], area: Sample.large, gap: 8)
        XCTAssertTrue(plan.targets.isEmpty)
        XCTAssertTrue(plan.raiseGroups.isEmpty)
    }

    /// A plan for 40 windows on 3 screens takes under 5 ms (the median of 15 runs; the margin is
    /// for slow machines: it takes about a tenth of that on a Mac).
    func testAPlanForFortyWindowsOnThreeScreensIsFast() {
        let apps = (0..<40).map { Sample.everyRegion[$0 % Sample.everyRegion.count] }
        let screens = [Sample.large, Sample.laptop, Sample.ultrawide]
        let inputs: [(area: CGRect, entries: [PlanEntry])] = screens.enumerated().map { index, area in
            let share = Array(apps.dropFirst(index * 13).prefix(index == 2 ? 14 : 13))
            return (area, planEntries(for: Scenario(name: "speed", area: area, gap: 8,
                                                    windows: Sample.windows(share, in: area))))
        }
        XCTAssertEqual(inputs.reduce(0) { $0 + $1.entries.count }, apps.count)
        var times: [Double] = []
        for _ in 0..<15 {
            let start = DispatchTime.now().uptimeNanoseconds
            for input in inputs { _ = ArrangePlanner.plan(entries: input.entries, area: input.area, gap: 8) }
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        }
        let median = times.sorted()[times.count / 2]
        print("planner: 40 windows on 3 screens, median \(median) ms, runs \(times.sorted().map { String(format: "%.2f", $0) })")
        XCTAssertLessThan(median, 5, "a plan took \(median) ms")
    }
}
