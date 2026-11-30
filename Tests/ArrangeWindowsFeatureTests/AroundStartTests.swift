import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The start and the direction of the around windows in a Main and around zone.
final class AroundStartTests: XCTestCase {
    private typealias P = WindowLayout.StarPlace

    /// The order of the six places for each of the 8 starts and 2 directions.
    private let orders: [(AroundStart, AroundDirection, [P])] = [
        (.topRight, .clockwise, [.topRight, .bottomRight, .bottomLeft, .topLeft, .right, .left]),
        (.topRight, .anticlockwise, [.topRight, .topLeft, .bottomLeft, .bottomRight, .right, .left]),
        (.right, .clockwise, [.right, .bottomRight, .bottomLeft, .topLeft, .topRight, .left]),
        (.right, .anticlockwise, [.right, .topRight, .topLeft, .bottomLeft, .bottomRight, .left]),
        (.bottomRight, .clockwise, [.bottomRight, .bottomLeft, .topLeft, .topRight, .right, .left]),
        (.bottomRight, .anticlockwise, [.bottomRight, .topRight, .topLeft, .bottomLeft, .right, .left]),
        (.bottom, .clockwise, [.bottomLeft, .topLeft, .topRight, .bottomRight, .left, .right]),
        (.bottom, .anticlockwise, [.bottomRight, .topRight, .topLeft, .bottomLeft, .right, .left]),
        (.bottomLeft, .clockwise, [.bottomLeft, .topLeft, .topRight, .bottomRight, .left, .right]),
        (.bottomLeft, .anticlockwise, [.bottomLeft, .bottomRight, .topRight, .topLeft, .left, .right]),
        (.left, .clockwise, [.left, .topLeft, .topRight, .bottomRight, .bottomLeft, .right]),
        (.left, .anticlockwise, [.left, .bottomLeft, .bottomRight, .topRight, .topLeft, .right]),
        (.topLeft, .clockwise, [.topLeft, .topRight, .bottomRight, .bottomLeft, .left, .right]),
        (.topLeft, .anticlockwise, [.topLeft, .bottomLeft, .bottomRight, .topRight, .left, .right]),
        (.top, .clockwise, [.topRight, .bottomRight, .bottomLeft, .topLeft, .right, .left]),
        (.top, .anticlockwise, [.topLeft, .bottomLeft, .bottomRight, .topRight, .left, .right]),
    ]

    func testThePlaceOrderOfEveryStartAndDirection() {
        XCTAssertEqual(orders.count, AroundStart.allCases.count * AroundDirection.allCases.count)
        for (start, direction, expected) in orders {
            XCTAssertEqual(WindowLayout.places(hulls: 1, start: start, direction: direction), expected,
                           "\(start) \(direction)")
        }
    }

    func testEveryOrderHasEachPlaceOnce() {
        for start in AroundStart.allCases {
            for direction in AroundDirection.allCases {
                let places = WindowLayout.places(hulls: 1, start: start, direction: direction)
                XCTAssertEqual(Set(places), Set(P.allCases), "\(start) \(direction)")
                XCTAssertEqual(places.count, P.allCases.count)
            }
        }
    }

    func testTheDefaultsAreTheOrderTheAppAlwaysHad() {
        let always: [P] = [.topRight, .bottomRight, .bottomLeft, .topLeft, .right, .left]
        XCTAssertEqual(WindowLayout.places(hulls: 1), always)
        XCTAssertEqual(WindowLayout.places(hulls: 2), always)
        XCTAssertEqual(WindowLayout.places(hulls: 1), P.allCases)
        XCTAssertEqual(MainAndAround().start, .topRight)
        XCTAssertEqual(MainAndAround().direction, .clockwise)
        XCTAssertEqual(ArrangeSetup.standard.zone(id: "middle")?.layout, .mainAndAround(MainAndAround()))
    }

    func testASavedSetupWithoutThemLoadsWithTheDefaults() throws {
        let old = Data(#"{"overlap":0.5,"aroundShare":0.6}"#.utf8)
        let values = try JSONDecoder().decode(MainAndAround.self, from: old)
        XCTAssertEqual(values, MainAndAround(overlap: 0.5, aroundShare: 0.6))
        XCTAssertEqual(values.start, .topRight)
        XCTAssertEqual(values.direction, .clockwise)
        // A value this version does not know gives the default too.
        let odd = Data(#"{"overlap":0.5,"aroundShare":0.6,"start":"middle","direction":"sideways"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(MainAndAround.self, from: odd), values)
        // A whole old setup: the standard one saved without the two fields.
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ArrangeSetup.standard))
        func strip(_ value: Any) -> Any {
            if var dictionary = value as? [String: Any] {
                dictionary.removeValue(forKey: "start")
                dictionary.removeValue(forKey: "direction")
                return dictionary.mapValues(strip)
            }
            if let array = value as? [Any] { return array.map(strip) }
            return value
        }
        let old2 = try JSONSerialization.data(withJSONObject: strip(json))
        XCTAssertFalse(String(decoding: old2, as: UTF8.self).contains("\"direction\""))
        XCTAssertEqual(try JSONDecoder().decode(ArrangeSetup.self, from: old2), ArrangeSetup.standard)
    }

    func testTheChoicesAreSavedAndKept() throws {
        let values = MainAndAround(overlap: 0.5, aroundShare: 0.6, start: .bottomLeft, direction: .anticlockwise)
        XCTAssertEqual(try JSONDecoder().decode(MainAndAround.self, from: JSONEncoder().encode(values)), values)
        XCTAssertEqual(values.clamped.start, .bottomLeft)
        XCTAssertEqual(values.clamped.direction, .anticlockwise)
    }

    func testTheModelSetsThemOnlyInMainAndAround() {
        var model = ZoneEditorModel(setup: .standard, selectedID: "middle")
        model.setStart(.bottomLeft, for: "middle")
        model.setDirection(.anticlockwise, for: "middle")
        guard case .mainAndAround(let values) = model.setup.zone(id: "middle")!.layout else { return XCTFail() }
        XCTAssertEqual(values.start, .bottomLeft)
        XCTAssertEqual(values.direction, .anticlockwise)
        let before = model.setup
        model.setStart(.left, for: "topLeft")
        model.setDirection(.anticlockwise, for: "topLeft")
        XCTAssertEqual(model.setup, before)
    }

    /// The first around window goes to the start place, through the planner.
    func testTheFirstAroundWindowGoesToTheBottomLeftOnAnAnticlockwiseBottomLeftStart() {
        let area = Sample.large
        var setup = ArrangeSetup.standard
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        func firstAround(_ values: MainAndAround) -> (hull: CGRect, around: CGRect) {
            setup.zones[middle].layout = .mainAndAround(values)
            let scenario = Scenario(name: "start", area: area, gap: 8, windows: Sample.windows([Sample.t3, Sample.unknown], in: area))
            let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: 8, setup: setup)
            return (plan.targets.first { $0.id == 0 }!.frame, plan.targets.first { $0.id == 1 }!.frame)
        }
        let bottomLeft = firstAround(MainAndAround(start: .bottomLeft, direction: .anticlockwise))
        XCTAssertLessThan(bottomLeft.around.midX, bottomLeft.hull.minX + bottomLeft.hull.width / 2)
        XCTAssertGreaterThan(bottomLeft.around.midY, bottomLeft.hull.maxY - bottomLeft.hull.height / 2)
        XCTAssertGreaterThan(bottomLeft.around.maxY, bottomLeft.hull.maxY - 1)
        XCTAssertLessThan(bottomLeft.around.minX, bottomLeft.hull.minX)
        let standard = firstAround(MainAndAround())
        XCTAssertGreaterThan(standard.around.maxX, standard.hull.maxX)
        XCTAssertLessThan(standard.around.minY, standard.hull.minY)
        // Anticlockwise from the bottom left, the second window is at the bottom right.
        setup.zones[middle].layout = .mainAndAround(MainAndAround(start: .bottomLeft, direction: .anticlockwise))
        let scenario = Scenario(name: "start", area: area, gap: 8,
                                windows: Sample.windows([Sample.t3, Sample.unknown, Sample.other], in: area))
        let plan = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: 8, setup: setup)
        let hull = plan.targets.first { $0.id == 0 }!.frame
        let around = plan.targets.filter { $0.id != 0 }.map(\.frame)
        XCTAssertEqual(around.count, 2)
        XCTAssertTrue(around.contains { $0.minX < hull.minX && $0.maxY > hull.maxY - 1 }, "bottom left")
        XCTAssertTrue(around.contains { $0.maxX > hull.maxX && $0.maxY > hull.maxY - 1 }, "bottom right")
    }

    /// Every start and direction keeps a part to click on every window, with one and two main
    /// windows.
    func testEveryStartKeepsAPartOfEveryWindowToClick() {
        let screen = CGRect(x: 0, y: 30, width: 2560, height: 1336)
        let hull = CGSize(width: 1440, height: 860)
        for start in AroundStart.allCases {
            for direction in AroundDirection.allCases {
                for hulls in 1...2 {
                    for count in 0...8 {
                        let star = WindowLayout.star(hull: WindowLayout.stackSize(of: hull, count: hulls),
                                                     satellite: CGSize(width: 1152, height: 768), count: count, in: screen,
                                                     places: WindowLayout.places(hulls: hulls, start: start, direction: direction))
                        let stack = WindowLayout.stack(count: hulls, in: star.hull)
                        let frames = stack.map(\.frame) + star.satellites.map(\.frame)
                        for (index, frame) in frames.enumerated() {
                            XCTAssertTrue(screen.insetBy(dx: 8, dy: 8).contains(frame), "\(start) \(direction) \(hulls) \(count)")
                            let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                            let xs = [frame.minX + 4, frame.midX, frame.maxX - 4]
                            let ys = [frame.minY + 4, frame.midY, frame.maxY - 4]
                            let shows = xs.contains { x in ys.contains { y in !others.contains { $0.contains(CGPoint(x: x, y: y)) } } }
                            XCTAssertTrue(shows, "\(start) \(direction) \(hulls) hulls \(count) round: window \(index)")
                        }
                    }
                }
            }
        }
    }
}
