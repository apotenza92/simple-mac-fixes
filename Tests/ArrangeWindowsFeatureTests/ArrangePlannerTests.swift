import CoreGraphics
import Foundation
import XCTest
@testable import ArrangeWindowsFeature

/// The plan entries for a scenario, from the facts the arranger reads for each window.
func planEntries(for scenario: Scenario, setup: ArrangeSetup = .standard) -> [PlanEntry] {
    let zones = AppZones(setup: setup)
    return scenario.windows.map { window in
        PlanEntry(id: window.id, frame: window.frame, depth: window.depth, keptSize: window.kept,
                  app: PlanApp(info: window.app, zones: zones, screen: scenario.area.size))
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
            assertEqual(target.trimmed, expected.trimmed, "\(label) trimmed", file: file, line: line)
            XCTAssertEqual(target.freeCorner, expected.corner, label, file: file, line: line)
        }
        XCTAssertEqual(plan.protected.count, golden.protected.count, "\(name): free corners", file: file, line: line)
        for (index, (area, expected)) in zip(plan.protected, golden.protected).enumerated() {
            assertEqual(area, expected, "\(name) free corner \(index)", file: file, line: line)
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

    /// Chat windows are never cut, and the others never cover a chat window's free corner.
    func testOnlyOtherZonesAreCut() {
        var cut = 0
        for scenario in Sample.all {
            let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: scenario.setup), area: scenario.area,
                                           gap: scenario.gap, setup: scenario.setup)
            for target in plan.targets {
                if ArrangeSetup.standard.zone(id: target.zone)?.keepsInReach == true {
                    XCTAssertEqual(target.trimmed, target.frame, scenario.name)
                    continue
                }
                if target.trimmed != target.frame { cut += 1 }
                for corner in plan.protected {
                    XCTAssertFalse(target.trimmed.contains(CGPoint(x: corner.midX, y: corner.midY)),
                                   "\(scenario.name): window \(target.id) covers a chat window's free corner")
                }
            }
        }
        XCTAssertGreaterThan(cut, 0, "no window was cut in any scenario")
    }

    func testAnEmptyScreenHasAnEmptyPlan() {
        let plan = ArrangePlanner.plan(entries: [], area: Sample.large, gap: 8)
        XCTAssertTrue(plan.targets.isEmpty)
        XCTAssertTrue(plan.protected.isEmpty)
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
