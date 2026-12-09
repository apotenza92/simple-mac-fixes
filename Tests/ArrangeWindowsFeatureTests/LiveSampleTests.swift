import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The Zones window's live preview: open windows planned by the real planner, with their order
/// labels read from the plan.
final class LiveSampleTests: XCTestCase {
    private func window(_ id: String, _ name: String, category: String? = nil, browser: Bool = false) -> OpenWindow {
        OpenWindow(app: AppInfo(bundleIdentifier: id, category: category, isBrowser: browser), name: name)
    }

    private var t3: OpenWindow { window("com.t3tools.t3code", "T3 Code") }
    private var claude: OpenWindow { window("com.anthropic.claudefordesktop", "Claude") }
    private var finder: OpenWindow { window("com.apple.finder", "Finder") }
    private var mail: OpenWindow { window("com.apple.mail", "Mail") }
    private var messages: OpenWindow {
        window("com.apple.MobileSMS", "Messages", category: "public.app-category.social-networking")
    }
    private var whatsapp: OpenWindow {
        window("net.whatsapp.WhatsApp", "WhatsApp", category: "public.app-category.social-networking")
    }

    private let large = ZoneSample.sampleScreen
    private let wide = CGRect(x: 0, y: 0, width: 3440, height: 1336)

    private func middle(of sample: LiveSample) throws -> LiveSample.Block {
        try XCTUnwrap(sample.blocks.first { $0.zone.id == "middle" })
    }

    private func item(_ label: String, in block: LiveSample.Block) throws -> LiveSample.Item {
        try XCTUnwrap(block.items.first { $0.label.title == label }, label)
    }

    private func setup(start: AroundStart? = nil, direction: AroundDirection? = nil, cover: Double? = nil,
                       size: Double? = nil, mainSlots: Int? = nil) -> ArrangeSetup {
        var setup = ArrangeSetup.standard
        let index = setup.zones.firstIndex { $0.id == "middle" }!
        if case .mainAndAround(var values) = setup.zones[index].layout {
            if let start { values.start = start }
            if let direction { values.direction = direction }
            if let size { values.aroundShare = size }
            if let mainSlots { values.mainSlots = mainSlots }
            setup.zones[index].layout = .mainAndAround(values)
        }
        if let cover { setup.overlaps = Overlaps(boats: Overlaps.standard.boats, oars: cover, diagonal: Overlaps.standard.diagonal) }
        return setup
    }

    // MARK: Order labels follow the planner

    func testDefaultAroundOrderGoesClockwiseFromTheTopRight() throws {
        let sample = LiveSample.make(setup: .standard, screen: large,
                                     windows: [t3, claude, finder, finder])
        let block = try middle(of: sample)
        let main = try item("Centre 1", in: block)
        let first = try item("Around 1.1", in: block), second = try item("Around 1.2", in: block)
        let third = try item("Around 1.3", in: block)
        // The default start is the top right, clockwise: top right, right, bottom right.
        XCTAssertGreaterThan(first.frame.midX, main.frame.midX)
        XCTAssertLessThan(first.frame.midY, main.frame.midY)
        XCTAssertGreaterThan(second.frame.maxX, main.frame.maxX)
        XCTAssertLessThan(abs(second.frame.midY - main.frame.midY), main.frame.height / 4)
        XCTAssertGreaterThan(third.frame.midX, main.frame.midX)
        XCTAssertGreaterThan(third.frame.midY, main.frame.midY)
    }

    func testAround1IsTheBottomLeftCornerForStartBottomLeftAnticlockwise() throws {
        let sample = LiveSample.make(setup: setup(start: .bottomLeft, direction: .anticlockwise), screen: large,
                                     windows: [t3, claude, finder, finder])
        let block = try middle(of: sample)
        let main = try item("Centre 1", in: block)
        let first = try item("Around 1.1", in: block), second = try item("Around 1.2", in: block)
        let third = try item("Around 1.3", in: block)
        XCTAssertLessThan(first.frame.midX, main.frame.midX)
        XCTAssertGreaterThan(first.frame.midY, main.frame.midY)
        // Anticlockwise from the bottom left: the bottom right, then the right side.
        XCTAssertGreaterThan(second.frame.midX, main.frame.midX)
        XCTAssertGreaterThan(second.frame.midY, main.frame.midY)
        XCTAssertGreaterThan(third.frame.maxX, main.frame.maxX)
        XCTAssertLessThan(abs(third.frame.midY - main.frame.midY), main.frame.height / 4)
    }

    func testEveryAroundOrderChangesWithStartAtAndDirection() throws {
        let windows = [t3, claude, finder, finder, mail]
        for start in AroundStart.allCases {
            for direction in AroundDirection.allCases {
                let block = try middle(of: LiveSample.make(setup: setup(start: start, direction: direction),
                                                          screen: large, windows: windows))
                let arounds = block.items.filter { $0.label.role == .around }
                XCTAssertEqual(arounds.map(\.label.number).sorted(), Array(1...arounds.count), "\(start) \(direction)")
                // The numbers are the places of the round: no two windows have the same one.
                XCTAssertEqual(Set(arounds.map(\.label.number)).count, arounds.count)
            }
        }
    }

    func testTheStackOfMainWindowsNumbersTheFrontOneFirst() throws {
        var setup = ArrangeSetup.standard
        let index = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[index].apps = [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main),
                                   ZoneApp(bundleIdentifier: "com.anthropic.claudefordesktop", role: .main)]
        let block = try middle(of: LiveSample.make(setup: setup, screen: large, windows: [claude, t3, finder]))
        let one = try item("Centre 1", in: block), two = try item("Centre 2", in: block)
        XCTAssertEqual(one.appName, "T3 Code")
        XCTAssertEqual(two.appName, "Claude")
        // Boat 1 is highest and in front (the first boat at the top, the default): the last window
        // of the block.
        XCTAssertEqual(block.items.last, one)
        XCTAssertLessThan(one.frame.minY, two.frame.minY)
    }

    func testWithTwoMainSlotsTheMainWindowsSplitAndTheLabelsShowIt() throws {
        var setup = setup(mainSlots: 2)
        let index = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[index].apps = [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main),
                                   ZoneApp(bundleIdentifier: "com.anthropic.claudefordesktop", role: .main)]
        let block = try middle(of: LiveSample.make(setup: setup, screen: wide,
                                                  windows: [t3, claude, finder, finder, mail]))
        let main1 = try item("Centre 1", in: block), main2 = try item("Centre 2", in: block)
        // Main 1 is in the right middle, Main 2 in the left one.
        XCTAssertGreaterThan(main1.frame.midX, wide.midX)
        XCTAssertLessThan(main2.frame.midX, wide.midX)
        // The oars share the boats in turn, the right one first, each numbered under its boat.
        let around1 = try item("Around 1.1", in: block), around2 = try item("Around 2.1", in: block)
        XCTAssertGreaterThan(around1.frame.midX, wide.midX)
        XCTAssertLessThan(around2.frame.midX, wide.midX)
    }

    func testOtherLayoutsNumberTheListOrderFromOne() throws {
        let sample = LiveSample.make(setup: .standard, screen: large, windows: [whatsapp, messages])
        let block = try XCTUnwrap(sample.blocks.first { $0.zone.id == "bottomRight" })
        XCTAssertEqual(block.items.map(\.label.role), [.place, .place])
        // The standard list is Messages, Messenger, WhatsApp, Signal: Messages is 1.
        XCTAssertEqual(block.items.first { $0.appName == "Messages" }?.label.number, 1)
        XCTAssertEqual(block.items.first { $0.appName == "WhatsApp" }?.label.number, 2)
        XCTAssertEqual(block.items.last?.appName, "Messages")   // 1 is in front
        XCTAssertEqual(OrderLabel(role: .place, number: 2).title, "2")
    }

    func testPlannerReportsRoleAndOrderForEveryTarget() {
        let setup = ArrangeSetup.standard
        let zones = AppZones(setup: setup)
        let apps = [t3, claude, finder, messages]
        let entries = apps.enumerated().map { index, window in
            PlanEntry(id: index, frame: .zero, depth: index,
                      app: PlanApp(info: window.app, zones: zones, screen: large.size))
        }
        let plan = ArrangePlanner.plan(entries: entries, area: large, gap: 16, setup: setup)
        XCTAssertEqual(plan.targets.count, 4)
        XCTAssertEqual(plan.targets.first { $0.id == 0 }?.role, .main)
        XCTAssertEqual(plan.targets.first { $0.id == 0 }?.order, 0)
        XCTAssertEqual(plan.targets.first { $0.id == 1 }?.role, .around)
        XCTAssertEqual(plan.targets.first { $0.id == 3 }?.role, .place)
    }

    func testLabelsShortForm() {
        XCTAssertEqual(OrderLabel(role: .main, number: 1).title, "Centre 1")
        XCTAssertEqual(OrderLabel(role: .main, number: 1).shortTitle, "C1")
        XCTAssertEqual(OrderLabel(role: .around, number: 2).title, "Around 2")
        XCTAssertEqual(OrderLabel(role: .around, number: 5, boat: 2, oar: 3).title, "Around 2.3")
        XCTAssertEqual(OrderLabel(role: .around, number: 5, boat: 2, oar: 3).shortTitle, "A2.3")
        XCTAssertEqual(OrderLabel(role: .around, number: 2).shortTitle, "A2")
        XCTAssertEqual(OrderLabel(role: .place, number: 3).shortTitle, "3")
    }

    // MARK: Windows and samples

    func testEveryOpenWindowIsPlannedInsideTheScreen() {
        for area in [large, wide, CGRect(origin: .zero, size: AppProfiles.compactArea)] {
            let sample = LiveSample.make(setup: .standard, screen: area,
                                         windows: [t3, claude, finder, finder, mail, messages, whatsapp])
            let all = sample.blocks.flatMap(\.items)
            XCTAssertEqual(all.count, 7)
            XCTAssertFalse(all.contains(where: \.isPlaceholder))
            for item in all {
                XCTAssertTrue(area.insetBy(dx: -0.5, dy: -0.5).contains(item.frame), "\(item.appName) \(item.frame)")
            }
        }
    }

    // MARK: One zone, filled with placeholders

    func testOnlyTheChosenZoneIsInTheSample() throws {
        let sample = LiveSample.make(setup: .standard, screen: large, windows: [t3, mail, messages], zone: "middle")
        XCTAssertEqual(sample.blocks.map(\.zone.id), ["middle"])
        XCTAssertEqual(LiveSample.make(setup: .standard, screen: large, windows: [mail], zone: "bottomRight")
            .blocks.map(\.zone.id), ["bottomRight"])
    }

    func testOpenWindowsComeFirstThenPlaceholdersFillTheMainAndAroundPlaces() throws {
        let block = try middle(of: LiveSample.make(setup: .standard, screen: large, windows: [t3, claude], zone: "middle"))
        let real = block.items.filter { !$0.isPlaceholder }
        let placeholders = block.items.filter(\.isPlaceholder)
        XCTAssertEqual(Set(real.map(\.appName)), ["T3 Code", "Claude"])
        // One main slot: T3 Code is Boat 1, with no placeholder boats behind it; Claude and five
        // placeholders fill the six places round it.
        XCTAssertEqual(block.items.filter { $0.label.role == .main }.map(\.appName), ["T3 Code"])
        XCTAssertEqual(block.items.first { $0.label.title == "Centre 1" }?.appName, "T3 Code")
        XCTAssertEqual(block.items.filter { $0.label.role == .around }.map(\.label.number).sorted(), Array(1...6))
        XCTAssertEqual(placeholders.count, 5)
        for item in placeholders {
            XCTAssertEqual(item.appName, "")
            XCTAssertNil(item.bundleIdentifier)
        }
    }

    func testWithNoOpenWindowAPlaceholderIsTheMainWindow() throws {
        let block = try middle(of: LiveSample.make(setup: .standard, screen: large, windows: [], zone: "middle"))
        XCTAssertTrue(block.items.allSatisfy(\.isPlaceholder))
        // One boat only: no placeholder boats stacked behind it.
        XCTAssertEqual(block.items.filter { $0.label.role == .main }.map(\.label.title), ["Centre 1"])
        XCTAssertEqual(block.items.filter { $0.label.role == .around }.count, LiveSample.aroundPlaces)
    }

    func testEachMainSlotGetsAMainWindowAndItsOwnPlaces() throws {
        for slots in 1...3 {
            let block = try middle(of: LiveSample.make(setup: setup(mainSlots: slots), screen: large,
                                                      windows: [t3, claude, finder], zone: "middle"))
            let mains = block.items.filter { $0.label.role == .main }
            XCTAssertEqual(mains.map(\.label.number).sorted(), Array(1...slots), "\(slots)")
            XCTAssertEqual(block.items.filter { $0.label.role == .around }.count, slots * LiveSample.aroundPlaces, "\(slots)")
            // The main windows sit side by side, apart from one another.
            let xs = Set(mains.map { $0.frame.midX.rounded() }).sorted()
            XCTAssertEqual(xs.count, slots, "\(slots): one stack in each middle")
            for (a, b) in zip(xs, xs.dropFirst()) { XCTAssertGreaterThan(b - a, 300, "\(slots)") }
            for item in block.items {
                XCTAssertTrue(large.insetBy(dx: -0.5, dy: -0.5).contains(item.frame), "\(slots): \(item.label.title)")
            }
        }
    }

    func testOtherLayoutsShowAtLeastThreeWindows() throws {
        let empty = try XCTUnwrap(LiveSample.make(setup: .standard, screen: large, windows: [], zone: "topLeft").blocks.first)
        XCTAssertEqual(empty.items.map(\.label.title).sorted(), ["1", "2", "3"])
        XCTAssertTrue(empty.items.allSatisfy(\.isPlaceholder))
        let one = try XCTUnwrap(LiveSample.make(setup: .standard, screen: large, windows: [mail], zone: "bottomLeft").blocks.first)
        XCTAssertEqual(one.items.count, 3)
        XCTAssertEqual(one.items.filter { !$0.isPlaceholder }.map(\.appName), ["Mail"])
        // Mail is listed first in Bottom left: number 1, before the placeholders.
        XCTAssertEqual(one.items.first { !$0.isPlaceholder }?.label.number, 1)
        // A zone with three or more open windows needs none.
        let four = try XCTUnwrap(LiveSample.make(setup: .standard, screen: large,
                                                 windows: [messages, whatsapp, messages, whatsapp], zone: "bottomRight").blocks.first)
        XCTAssertEqual(four.items.count, 4)
        XCTAssertFalse(four.items.contains(where: \.isPlaceholder))
    }

    private func aroundFrames(_ setup: ArrangeSetup) throws -> [Int: CGRect] {
        let block = try middle(of: LiveSample.make(setup: setup, screen: large, windows: [t3], zone: "middle"))
        return Dictionary(uniqueKeysWithValues: block.items.filter { $0.label.role == .around }.map { ($0.label.number, $0.frame) })
    }

    func testCoverChangesThePicture() throws {
        let less = try aroundFrames(setup(cover: 0.4)), more = try aroundFrames(setup(cover: 0.9))
        XCTAssertEqual(less.count, LiveSample.aroundPlaces)
        XCTAssertNotEqual(less, more)
        // More cover: the corner windows lie further over the main window, so closer to its middle.
        let main = try middle(of: LiveSample.make(setup: .standard, screen: large, windows: [t3], zone: "middle"))
            .items.first { $0.label.role == .main }!.frame
        let distance = { (frame: CGRect) in hypot(frame.midX - main.midX, frame.midY - main.midY) }
        XCTAssertLessThan(distance(more[1]!), distance(less[1]!))
    }

    /// Every window keeps its own size (the owner's request), so a saved Size changes nothing.
    func testASavedSizeChangesNothing() throws {
        let small = try aroundFrames(setup(size: 0.4)), large = try aroundFrames(setup(size: 0.8))
        XCTAssertEqual(small.count, LiveSample.aroundPlaces)
        XCTAssertEqual(small, large)
    }

    func testTheSampleFollowsTheSetupBeingEdited() throws {
        let before = LiveSample.make(setup: .standard, screen: large, windows: [t3, claude, finder, finder])
        let after = LiveSample.make(setup: setup(start: .bottomLeft, direction: .anticlockwise), screen: large,
                                    windows: [t3, claude, finder, finder])
        XCTAssertNotEqual(before, after)
        XCTAssertEqual(LiveSample.make(setup: .standard, screen: large, windows: [t3]),
                       LiveSample.make(setup: .standard, screen: large, windows: [t3]))
    }

    func testAZoneKeepsAtMostSomeWindows() throws {
        let many = Array(repeating: finder, count: LiveSample.mostWindowsInAZone + 8)
        let block = try middle(of: LiveSample.make(setup: .standard, screen: large, windows: many))
        XCTAssertEqual(block.items.count, LiveSample.mostWindowsInAZone)
    }

    func testWhichWindowsCount() {
        XCTAssertTrue(OpenWindow.isOrdinary(layer: 0, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 800, height: 600)))
        XCTAssertFalse(OpenWindow.isOrdinary(layer: 25, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 800, height: 600)))
        XCTAssertFalse(OpenWindow.isOrdinary(layer: 0, alpha: 0, bounds: CGRect(x: 0, y: 0, width: 800, height: 600)))
        XCTAssertFalse(OpenWindow.isOrdinary(layer: 0, alpha: 1, bounds: CGRect(x: 0, y: 0, width: 60, height: 30)))
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        XCTAssertTrue(OpenWindow.belongs(CGRect(x: 900, y: 100, width: 300, height: 300), to: screen) == false)
        XCTAssertTrue(OpenWindow.belongs(CGRect(x: 500, y: 100, width: 300, height: 300), to: screen))
    }

    /// The size chosen for the open boat shows in the preview (document-sized placeholder boats hid
    /// it before).
    func testTheChosenBoatSizeShows() throws {
        let laptop = CGRect(x: 0, y: 0, width: 1512, height: 897)
        func boat(_ size: ZoneWindowSize) throws -> CGSize {
            var setup = ArrangeSetup.standard
            let index = setup.zones.firstIndex { $0.id == "middle" }!
            setup.zones[index].apps = [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main, size: size)]
            let block = try middle(of: LiveSample.make(setup: setup, screen: laptop, windows: [t3, claude], zone: "middle"))
            let first = try item("Centre 1", in: block)
            return first.frame.size
        }
        XCTAssertLessThan(try boat(.small).width, try boat(.large).width)
    }

    /// A side oar that must be larger than its place (Finder keeps a smallest size for its toolbar)
    /// stays level with the boat: its middle is level with the boat's middle (the owner's report).
    func testALargerSideOarStaysLevelWithTheBoat() throws {
        for screen in [CGRect(x: 0, y: 0, width: 1512, height: 897), large] {
            let block = try middle(of: LiveSample.make(setup: .standard, screen: screen,
                                                       windows: [t3, claude, finder], zone: "middle"))
            let boat = try item("Centre 1", in: block), side = try item("Around 1.2", in: block)
            XCTAssertEqual(side.appName, "Finder")
            XCTAssertEqual(side.frame.midY, boat.frame.midY, accuracy: 1, "\(screen)")
        }
    }
}
