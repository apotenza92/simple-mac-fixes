import CoreGraphics
import Foundation
import XCTest
@testable import ArrangeWindowsFeature

/// Main slots: the number of middles of a Main and around zone, the same on every screen and in
/// every room.
final class MainSlotsTests: XCTestCase {
    private typealias S = Sample

    private func plan(_ apps: [AppInfo], area: CGRect, setup: ArrangeSetup) -> ArrangePlanner.Plan {
        let scenario = Scenario(name: "slots", area: area, gap: 8, windows: S.windows(apps, in: area))
        let setup = S.withBoats(setup)
        return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: 8, setup: setup)
    }

    private let twoHulls = [S.t3, S.word, S.finder, S.claude, S.unknown, S.other]

    private func mains(_ plan: ArrangePlanner.Plan) -> [ArrangePlanner.Plan.Target] {
        plan.targets.filter { $0.role == .main }.sorted { $0.order < $1.order }
    }

    func testTheDefaultIsOneMainSlotAlsoOnAnUltrawide() {
        XCTAssertEqual(MainAndAround().mainSlots, 1)
        let result = plan(twoHulls, area: S.ultrawide, setup: .plain)
        let stack = mains(result)
        XCTAssertEqual(stack.count, 2)
        // One stack in the middle: one boat step apart, down and to the right.
        let largest = CGSize(width: max(stack[0].frame.width, stack[1].frame.width),
                             height: max(stack[0].frame.height, stack[1].frame.height))
        let step = WindowLayout.boatStep(for: largest, overlap: CGFloat(ArrangeSetup.plain.overlapsInUse.boats))
        XCTAssertEqual(abs(stack[0].frame.minY - stack[1].frame.minY), step.height)
        XCTAssertEqual(stack[0].frame.union(stack[1].frame).midX, S.ultrawide.midX, accuracy: 2)
    }

    func testTwoMainSlotsGiveTwoMiddlesOnAnOrdinaryScreen() {
        let result = plan(twoHulls, area: S.large, setup: S.mainSlots(2, in: .plain))
        let stack = mains(result)
        XCTAssertEqual(stack.count, 2)
        // Main 1 (T3 Code) in the right middle, Main 2 in the left one.
        XCTAssertEqual(stack[0].id, 0)
        XCTAssertGreaterThan(stack[0].frame.midX, S.large.midX)
        XCTAssertLessThan(stack[1].frame.midX, S.large.midX)
        let inner = S.large.insetBy(dx: 7.5, dy: 7.5)
        for target in result.targets { XCTAssertTrue(inner.contains(target.frame), "\(target.id) \(target.frame)") }
        // The around windows share the middles in turn: Around 1 with Main 1 (right), Around 2 left.
        let around = result.targets.filter { $0.role == .around }.sorted { $0.order < $1.order }
        XCTAssertEqual(around.map(\.order), Array(0..<4))
        XCTAssertGreaterThan(around[0].frame.midX, S.large.midX)
        XCTAssertLessThan(around[1].frame.midX, S.large.midX)
    }

    func testThreeMainSlotsPutMain1InTheCentreThenRightThenLeft() {
        let apps = [S.t3, S.word, S.excel, S.finder, S.claude, S.unknown, S.other, S.unknown, S.other]
        for area in [S.large, S.ultrawide] {
            let result = plan(apps, area: area, setup: S.mainSlots(3, in: .plain))
            let stack = mains(result)
            XCTAssertEqual(stack.count, 3)
            let third = area.width / 3
            XCTAssertTrue(abs(stack[0].frame.midX - area.midX) < third / 2, "Main 1 in the centre: \(stack[0].frame)")
            XCTAssertGreaterThan(stack[1].frame.midX, area.minX + 2 * third, "Main 2 on the right")
            XCTAssertLessThan(stack[2].frame.midX, area.minX + third, "Main 3 on the left")
            let inner = area.insetBy(dx: 7.5, dy: 7.5)
            for target in result.targets { XCTAssertTrue(inner.contains(target.frame), "\(target.id) \(target.frame)") }
            // Around 1, 2 and 3 go with Main 1, 2 and 3 in turn.
            let around = result.targets.filter { $0.role == .around }.sorted { $0.order < $1.order }
            XCTAssertEqual(around.map(\.order), Array(0..<6))
            for (turn, main) in stack.enumerated() {
                let nearest = stack.min { abs($0.frame.midX - around[turn].frame.midX) < abs($1.frame.midX - around[turn].frame.midX) }
                XCTAssertEqual(nearest?.id, main.id, "Around \(turn + 1)")
            }
            // Hulls side by side line up at the top.
            XCTAssertEqual(stack[0].frame.minY, stack[1].frame.minY, accuracy: 1)
            XCTAssertEqual(stack[0].frame.minY, stack[2].frame.minY, accuracy: 1)
        }
    }

    func testMoreHullsThanSlotsStackInTheLastMiddle() {
        let apps = [S.t3, S.word, S.excel, S.butter, S.finder]
        let stack = mains(plan(apps, area: S.large, setup: S.mainSlots(3, in: .plain)))
        XCTAssertEqual(stack.count, 4)
        // Main 3 and Main 4 share the left middle, one diagonal step apart.
        XCTAssertTrue(stack[2].frame.intersects(stack[3].frame))
        XCTAssertLessThan(abs(stack[2].frame.minX - stack[3].frame.minX), stack[2].frame.width / 4)
        XCTAssertLessThan(stack[2].frame.midX, S.large.midX)
    }

    func testFewerHullsThanSlotsUseFewerMiddles() {
        // One main app and three slots: the main app on the left and the others round a second middle.
        let result = plan([S.t3, S.finder, S.claude, S.unknown], area: S.large, setup: S.mainSlots(3, in: .plain))
        let t3 = result.targets.first { $0.id == 0 }!
        XCTAssertLessThan(t3.frame.midX, S.large.midX)
        XCTAssertEqual(mains(result).count, 2, "T3 Code, and the window in front of the other middle")
        // One main app alone: one middle, in the centre.
        let alone = plan([S.t3], area: S.large, setup: S.mainSlots(3, in: .plain)).targets[0]
        XCTAssertEqual(alone.frame.midX, S.large.midX, accuracy: 2)
    }

    func testMainSlotsAlsoSplitAHalfRoom() {
        for room in [ZoneRoom.leftHalf, .rightHalf, .topHalf, .bottomHalf] {
            var setup = S.mainSlots(2, in: .plain)
            let middle = setup.zones.firstIndex { $0.id == "middle" }!
            setup.zones[middle].room = room
            let result = plan(twoHulls, area: S.ultrawide, setup: setup)
            let inner = room.rect(in: S.ultrawide).insetBy(dx: 8, dy: 8)
            let targets = result.targets.filter { $0.zone == "middle" }
            XCTAssertEqual(targets.count, twoHulls.count, "\(room)")
            for target in targets { XCTAssertTrue(inner.contains(target.frame), "\(room): \(target.frame)") }
            let stack = mains(result)
            XCTAssertNotEqual(stack[0].frame.minX, stack[1].frame.minX, "\(room): two middles")
            // With one slot the same room has one stack.
            setup = ArrangeSetup.plain
            setup.zones[middle].room = room
            let one = mains(plan(twoHulls, area: S.ultrawide, setup: setup))
            XCTAssertTrue(one[0].frame.intersects(one[1].frame), "\(room): one middle")
            XCTAssertLessThan(abs(one[0].frame.minX - one[1].frame.minX), one[0].frame.width / 4, "\(room): one middle")
        }
    }

    func testASavedSetupWithNoMainSlotsLoadsWithOne() throws {
        let json = #"{"overlap": 0.6, "aroundShare": 0.5, "start": "left", "direction": "anticlockwise"}"#
        let values = try JSONDecoder().decode(MainAndAround.self, from: Data(json.utf8))
        XCTAssertEqual(values.mainSlots, 1)
        XCTAssertEqual(values.overlap, 0.6)
        let saved = try JSONDecoder().decode(MainAndAround.self,
                                             from: JSONEncoder().encode(MainAndAround(mainSlots: 3)))
        XCTAssertEqual(saved.mainSlots, 3)
    }

    func testMainSlotsStayInTheirRange() {
        for (value, expected) in [(0, 1), (-4, 1), (2, 2), (3, 3), (9, 3)] {
            var setup = ArrangeSetup.plain
            let middle = setup.zones.firstIndex { $0.id == "middle" }!
            setup.zones[middle].layout = .mainAndAround(MainAndAround(mainSlots: value))
            guard case .mainAndAround(let values) = setup.normalized().zones[middle].layout else {
                return XCTFail("not Main and around")
            }
            XCTAssertEqual(values.mainSlots, expected, "\(value)")
        }
        var model = ZoneEditorModel(setup: .plain, selectedID: "middle")
        model.setMainSlots(2, for: "middle")
        guard case .mainAndAround(let values) = model.setup.zone(id: "middle")?.layout else { return XCTFail() }
        XCTAssertEqual(values.mainSlots, 2)
    }
}
