import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The planner on zones other than the standard ones: every layout, anchor, room and spacing.
final class ZoneEngineTests: XCTestCase {
    private typealias S = Sample

    /// A setup with one zone that takes every app.
    private func oneZone(anchor: ZoneAnchor, room: ZoneRoom, layout: ZoneLayout,
                         spacing: ZoneSpacing = .normal) -> ArrangeSetup {
        ArrangeSetup(zones: [Zone(id: "only", name: "Only", anchor: anchor, room: room, layout: layout,
                                  spacing: spacing, takes: Set(AppKind.allCases), otherAppsSize: .medium)])
    }

    private func plan(_ apps: [AppInfo], area: CGRect, setup: ArrangeSetup, gap: CGFloat = 8,
                      depths: [Int]? = nil, front: Int? = nil) -> ArrangePlanner.Plan {
        let scenario = Scenario(name: "zones", area: area, gap: gap, windows: S.windows(apps, in: area, depths: depths))
        return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: gap, setup: setup,
                                   front: front)
    }

    /// Apps of different shapes, none of them a main app.
    private let mixed: [AppInfo] = [S.mail, S.reeder, S.chrome, S.messages, S.music, S.unknown, S.reminders, S.claude]

    /// Points along a window's edges that, when outside every other window, show it.
    private func handles(of frame: CGRect) -> [CGPoint] {
        let inset: CGFloat = 4
        let xs = [frame.minX + inset, frame.midX, frame.maxX - inset]
        let ys = [frame.minY + inset, frame.midY, frame.maxY - inset]
        return xs.flatMap { x in ys.map { CGPoint(x: x, y: $0) } }.filter { $0 != CGPoint(x: frame.midX, y: frame.midY) }
    }

    private func cornerIsFree(_ frame: CGRect, among others: [CGRect]) -> Bool {
        WindowLayout.Corner.allCases.contains { corner in
            let point = corner.inside(frame, by: 4)
            return !others.contains { $0.contains(point) }
        }
    }

    /// Whether the places fit the room at their closest and smallest. When they do not, they run
    /// past the room and are pulled back onto it, and some windows can hide (the user's choice
    /// for small screens).
    private func fits(_ sizes: ArraySlice<CGSize>, layout: ZoneLayout, in inner: CGRect) -> Bool {
        let count = sizes.count
        let span: (x: Int, y: Int)
        switch layout {
        case .diamond:
            let points = WindowLayout.diamond(count: count)
            span = (points.map(\.x).max() ?? 0, points.map(\.y).max() ?? 0)
        default: span = (count - 1, count - 1)
        }
        // As the layout does: the largest window, no larger than the room.
        let largest = sizes.reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
        let width = min(largest.width, inner.width), height = min(largest.height, inner.height)
        let step = ZoneSpacing.normal.minimumStep
        return width * WindowLayout.smallestShare + CGFloat(span.x) * step.width <= inner.width
            && height * WindowLayout.smallestShare + CGFloat(span.y) * step.height <= inner.height
    }

    /// The places of the other layouts, on every anchor and room of the nine screens: every
    /// window stays inside the gap, and keeps a corner outside every other window of its zone
    /// when the places fit the room.
    func testEveryPlaceLayoutAnchorAndRoomKeepsAPartToClick() {
        var checked = 0, crowded = 0
        for screen in S.screens {
            for room in ZoneRoom.allCases {
                for anchor in ZoneAnchor.allCases {
                    let layouts: [ZoneLayout] = anchor.corner == nil ? [.diamond, .diagonal]
                        : [.cornerSteps, .diamond, .diagonal]
                    for layout in layouts {
                        let setup = oneZone(anchor: anchor, room: room, layout: layout)
                        let inner = room.rect(in: screen.area).insetBy(dx: 8, dy: 8)
                        // A diagonal needs about twice the room of a diamond.
                        let most = layout == .diagonal ? 6 : 8
                        let zones = AppZones(setup: setup)
                        let sizes = mixed.prefix(most).map { PlanApp(info: $0, zones: zones, screen: screen.area.size).size }
                        for count in 1...most {
                            let frames = plan(Array(mixed.prefix(count)), area: screen.area, setup: setup)
                                .targets.map(\.frame)
                            var label: String { "\(screen.name) \(room) \(anchor) \(layout) \(count)" }
                            let fit = fits(sizes.prefix(count), layout: layout, in: inner)
                            if !fit { crowded += 1 }
                            for (index, frame) in frames.enumerated() {
                                XCTAssertTrue(inner.contains(frame), "\(label): \(frame) is outside the room")
                                guard fit else { continue }
                                let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                                XCTAssertTrue(cornerIsFree(frame, among: others), "\(label): window \(index) has no part to click")
                                checked += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 10_000)
        // Only a few plans are too crowded to check: half rooms of the smallest screens.
        print("place layouts: \(checked) windows with a part to click, \(crowded) plans too crowded to check")
        XCTAssertLessThan(crowded, 120)
    }

    /// A Main and around zone at a corner or an edge sits at its place, not in the middle of the
    /// screen (the owner's report): its main window leans to that side.
    func testMainAndAroundSitsAtItsPlace() {
        let apps = [S.t3, S.finder, S.claude, S.unknown, S.other]
        for screen in S.screens {
            let middle = plan(apps, area: screen.area, setup: oneZone(anchor: .middle, room: .wholeScreen,
                                                                     layout: .mainAndAround(MainAndAround())))
            guard let centre = middle.targets.first(where: { $0.role == .main })?.frame else { return XCTFail(screen.name) }
            for anchor in ZoneAnchor.allCases where anchor != .middle {
                let result = plan(apps, area: screen.area, setup: oneZone(anchor: anchor, room: .wholeScreen,
                                                                         layout: .mainAndAround(MainAndAround())))
                guard let main = result.targets.first(where: { $0.role == .main })?.frame else { return XCTFail() }
                let label = "\(screen.name) \(anchor)"
                // A main window that already fills the screen one way has no room to move that way.
                let roomAcross = screen.area.width - centre.width > 100
                let roomDown = screen.area.height - centre.height > 100
                switch anchor.across {
                case -1 where roomAcross: XCTAssertLessThan(main.midX, centre.midX - 20, label)
                case 1 where roomAcross: XCTAssertGreaterThan(main.midX, centre.midX + 20, label)
                case 0: XCTAssertEqual(main.midX, centre.midX, accuracy: 2, label)
                default: break
                }
                switch anchor.down {
                case -1 where roomDown: XCTAssertLessThan(main.midY, centre.midY - 20, label)
                case 1 where roomDown: XCTAssertGreaterThan(main.midY, centre.midY + 20, label)
                case 0: XCTAssertEqual(main.midY, centre.midY, accuracy: 2, label)
                default: break
                }
            }
        }
    }

    /// Main and around on every anchor and room of the nine screens, with no main app, one and
    /// two: every window stays inside the gap. Every window shows a part where the standard
    /// middle does today: rooms 1920 points wide or more with one main window, 2560 or more
    /// with two (on a 1920 screen, two main windows and three round them can hide the back one,
    /// today as well). On smaller rooms windows stay usable and may hide one another (the
    /// user's choice).
    func testMainAndAroundOnEveryAnchorAndRoomKeepsAPartToClick() throws {
        let oneMain = [S.t3, S.finder, S.claude, S.unknown, S.other]
        let twoMains = [S.t3, S.word, S.finder, S.claude, S.unknown]
        // Keep the unlisted fallback cases as well as explicit main apps.
        let groups: [(apps: [AppInfo], listed: Int)] = [
            ([S.finder, S.claude, S.unknown, S.other, S.unknown], 0),
            (oneMain, 0), (twoMains, 0),
            (oneMain, 1), (twoMains, 2),
        ]
        for screen in S.screens {
            for room in ZoneRoom.allCases {
                let roomRect = room.rect(in: screen.area)
                let inner = roomRect.insetBy(dx: 8, dy: 8)
                for anchor in ZoneAnchor.allCases {
                    let base = oneZone(anchor: anchor, room: room, layout: .mainAndAround(MainAndAround()))
                    for (apps, listed) in groups {
                        var setup = base
                        setup.zones[0].apps = try apps.prefix(listed).map {
                            ZoneApp(bundleIdentifier: try XCTUnwrap($0.bundleIdentifier), role: .main)
                        }
                        for count in 1...apps.count {
                            let mains = min(listed, count)
                            let result = plan(Array(apps.prefix(count)), area: screen.area, setup: setup)
                            let frames = result.targets.map(\.frame)
                            // Front to back after the arrange: the raised group's last window is in front.
                            let raised = result.raiseGroups.last?.ids ?? []
                            func inFront(_ a: Int, of b: Int) -> Bool {
                                let ia = raised.firstIndex(of: result.targets[a].id), ib = raised.firstIndex(of: result.targets[b].id)
                                guard let ia, let ib else { return true }
                                return ia > ib
                            }
                            var label: String { "\(screen.name) \(room) \(anchor) \(count) of \(apps.map { $0.bundleIdentifier ?? "" })" }
                            let mainIDs = result.targets.filter { $0.role == .main }.map(\.id)
                            if mains == 0 {
                                XCTAssertEqual(mainIDs.count, 1, label)
                            } else {
                                XCTAssertEqual(mainIDs.sorted(), Array(0..<mains), label)
                            }
                            for (index, frame) in frames.enumerated() {
                                XCTAssertTrue(inner.contains(frame), "\(label): \(frame) is outside the room")
                                guard roomRect.width >= (mains >= 2 ? 2560 : 1920), roomRect.height >= 1000 else { continue }
                                // Every window keeps its own size and lies 70% over the main window
                                // (the owner's requests). In a zone at a corner place, a window pulled
                                // back onto the screen can then be hidden behind another of the same size.
                                guard anchor.corner == nil else { continue }
                                // Only the windows in front of it can hide it.
                                let others = frames.enumerated().filter { $0.offset != index && inFront($0.offset, of: index) }
                                    .map(\.element)
                                let shows = handles(of: frame).contains { point in !others.contains { $0.contains(point) } }
                                XCTAssertTrue(shows, "\(label): window \(index) has no part to click")
                            }
                        }
                    }
                }
            }
        }
    }

    /// An edge anchor centres the block along that edge; a corner anchor puts it in the corner.
    func testAnchorsPutTheBlockAgainstTheirEdges() {
        let area = S.large
        for room in ZoneRoom.allCases {
            let inner = room.rect(in: area).insetBy(dx: 8, dy: 8)
            for anchor in ZoneAnchor.allCases {
                for layout in [ZoneLayout.diamond, .diagonal] {
                    let block = WindowLayout.slots(count: 4, size: CGSize(width: 600, height: 400), anchor: anchor,
                                                   layout: layout, in: room.rect(in: area))
                        .map(\.frame).reduce(CGRect.null) { $0.union($1) }
                    let label = "\(room) \(anchor) \(layout)"
                    switch anchor.across {
                    case -1: XCTAssertEqual(block.minX, inner.minX, accuracy: 1, label)
                    case 1: XCTAssertEqual(block.maxX, inner.maxX, accuracy: 1, label)
                    default: XCTAssertEqual(block.midX, inner.midX, accuracy: 1, label)
                    }
                    switch anchor.down {
                    case -1: XCTAssertEqual(block.minY, inner.minY, accuracy: 1, label)
                    case 1: XCTAssertEqual(block.maxY, inner.maxY, accuracy: 1, label)
                    default: XCTAssertEqual(block.midY, inner.midY, accuracy: 1, label)
                    }
                }
            }
        }
    }

    /// The diagonal steps down and to the right, one spacing step each way.
    func testTheDiagonalStepsDownAndRight() {
        for spacing in ZoneSpacing.allCases {
            let slots = WindowLayout.slots(count: 4, size: CGSize(width: 800, height: 600), anchor: .topLeft,
                                           layout: .diagonal, spacing: spacing, in: S.large)
            for (a, b) in zip(slots, slots.dropFirst()) {
                XCTAssertEqual(b.frame.minX - a.frame.minX, spacing.step.width, "\(spacing)")
                XCTAssertEqual(b.frame.minY - a.frame.minY, spacing.step.height, "\(spacing)")
            }
        }
        XCTAssertEqual(WindowLayout.diagonal(count: 8).map(\.x).max(), 7)
    }

    /// Normal spacing is the step the app always had; close and wide change every layout.
    func testSpacingChangesTheSteps() {
        XCTAssertEqual(ZoneSpacing.normal.step, WindowLayout.step)
        XCTAssertEqual(ZoneSpacing.normal.minimumStep, WindowLayout.minimumStep)
        func corners(_ spacing: ZoneSpacing) -> [CGFloat] {
            WindowLayout.slots(count: 3, size: CGSize(width: 800, height: 600), anchor: .bottomRight,
                               layout: .cornerSteps, spacing: spacing, in: S.large).map(\.frame.maxX)
        }
        XCTAssertEqual(corners(.close).max()! - corners(.close).min()!, 2 * ZoneSpacing.close.step.width)
        XCTAssertEqual(corners(.wide).max()! - corners(.wide).min()!, 2 * ZoneSpacing.wide.step.width)
        // The star's rounds go out by the spacing step too.
        let hull = CGSize(width: 1440, height: 860)
        let normal = WindowLayout.star(hull: hull, satellite: hull, count: 7, in: S.large)
        let wide = WindowLayout.star(hull: hull, satellite: hull, count: 7, in: S.large, step: ZoneSpacing.wide.step)
        XCTAssertNotEqual(normal.satellites[6].frame, wide.satellites[6].frame)
    }

    /// Cover changes the windows round the main ones. Size does not: every window keeps its own
    /// size (the owner's request), so the saved value is not used.
    func testCoverChangesTheStarAndSizeDoesNot() {
        XCTAssertEqual(CGFloat(MainAndAround().overlap), WindowLayout.overlap)
        XCTAssertEqual(CGFloat(MainAndAround().aroundShare), WindowLayout.satelliteShare)
        let hull = CGSize(width: 1440, height: 860)
        let standard = WindowLayout.star(hull: hull, satellite: hull, count: 4, in: S.large)
        let smaller = WindowLayout.star(hull: hull, satellite: hull, count: 4, in: S.large, aroundShare: 0.4)
        XCTAssertEqual(smaller, standard)
        XCTAssertEqual(standard.hull.size, hull)
        XCTAssertEqual(standard.satellites[0].frame.size, hull)
        let less = WindowLayout.star(hull: hull, satellite: hull, count: 4, in: S.large, overlap: 0.4)
        // Less over the hull: the top-right window sticks out further.
        XCTAssertGreaterThan(less.satellites[0].frame.maxX - less.hull.maxX,
                             standard.satellites[0].frame.maxX - standard.hull.maxX)
        // Through the planner: the Oars Overlap reaches the star.
        var setup = ArrangeSetup.plain
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].layout = .mainAndAround(MainAndAround(aroundShare: 0.4))
        setup.overlaps = Overlaps(boats: Overlaps.standard.boats, oars: 0.4, diagonal: Overlaps.standard.diagonal)
        let apps = [S.t3, S.unknown]
        let before = plan(apps, area: S.large, setup: .plain).targets.first { $0.id == 1 }!
        let after = plan(apps, area: S.large, setup: setup).targets.first { $0.id == 1 }!
        XCTAssertEqual(after.frame.size, before.frame.size)
        XCTAssertNotEqual(after.frame, before.frame)
    }

    /// The first listed main app is hull 1 with two main slots; an app listed as Around is never a
    /// main window; a listed shape sets the size.
    func testListedRolesAndShapes() {
        let apps = [S.t3, S.butter, S.finder, S.unknown]
        var setup = ArrangeSetup.plain
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        // Butter Paper first: now it goes to the right middle.
        setup.zones[middle].apps = [ZoneApp(bundleIdentifier: "com.butterpaper.desktop", role: .main),
                                    ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main)]
        // Butter Paper is listed as a boat after T3 Code (an unlisted app is an oar).
        let standard = plan(apps, area: S.ultrawide, setup: S.withBoats(S.twoMainSlots)).targets
        let changed = plan(apps, area: S.ultrawide, setup: S.mainSlots(2, in: setup)).targets
        XCTAssertGreaterThan(standard.first { $0.id == 0 }!.frame.midX, S.ultrawide.midX, "T3 Code on the right")
        XCTAssertGreaterThan(changed.first { $0.id == 1 }!.frame.midX, S.ultrawide.midX, "Butter Paper on the right")

        // T3 Code as an Around app: no main window, so the front window that may be one is.
        setup.zones[middle].apps = [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .around)]
        let zones = AppZones(setup: setup)
        let t3 = PlanApp(info: S.t3, zones: zones, screen: S.large.size)
        XCTAssertFalse(t3.isHull)
        XCTAssertTrue(t3.neverHull)
        // Claude as a main app.
        setup.zones[middle].apps = [ZoneApp(bundleIdentifier: "com.anthropic.claudefordesktop", role: .main)]
        XCTAssertTrue(PlanApp(info: S.claude, zones: AppZones(setup: setup), screen: S.large.size).isHull)
        // A listed size: Messages at Extra large is the size of that template on any screen.
        setup.zones[3].apps = [ZoneApp(bundleIdentifier: "com.apple.MobileSMS", size: .extraLarge)]
        for screen in [S.large.size, AppProfiles.compactArea] {
            XCTAssertEqual(PlanApp(info: S.messages, zones: AppZones(setup: setup), screen: screen).size,
                           AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, chosen: .extraLarge, screen: screen))
        }
        XCTAssertGreaterThan(PlanApp(info: S.messages, zones: AppZones(setup: setup), screen: S.large.size).size.width,
                             AppShape.chat.rule.size(on: S.large.size).width, "larger than Messages' own size")
        // A size is not a role: with no role an app that is not a document app is not a main app.
        setup.zones[middle].apps = [ZoneApp(bundleIdentifier: "com.example.unknown", size: .large)]
        XCTAssertFalse(PlanApp(info: S.unknown, zones: AppZones(setup: setup), screen: S.large.size).isHull)
    }

    /// Ranks come from the zone's list: the first listed app is lowest and in front.
    func testRanksFollowTheZoneList() {
        var setup = ArrangeSetup.plain
        let chat = setup.zones.firstIndex { $0.id == "bottomRight" }!
        setup.zones[chat].apps = ["org.whispersystems.signal-desktop", "com.apple.MobileSMS"].map { ZoneApp(bundleIdentifier: $0) }
        let result = plan([S.messages, S.signal], area: S.large, setup: setup, depths: [0, 1])
        let messages = result.targets.first { $0.id == 0 }!, signal = result.targets.first { $0.id == 1 }!
        XCTAssertGreaterThan(signal.frame.maxY, messages.frame.maxY, "Signal lowest")
        XCTAssertEqual(result.raiseGroups.first { $0.zone == "bottomRight" }?.ids, [0, 1], "Signal raised last")
    }

    /// Zones are raised in the setup's order; the last zone is raised again after any earlier
    /// group, whichever zone it is.
    func testTheLastZoneIsRaisedAgain() {
        var setup = ArrangeSetup.plain
        // The middle first, chat last.
        let middle = setup.zones.remove(at: setup.zones.firstIndex { $0.id == "middle" }!)
        setup.zones.insert(middle, at: 0)
        let chat = setup.zones.remove(at: setup.zones.firstIndex { $0.id == "bottomRight" }!)
        setup.zones.append(chat)
        // Mail out of order (raised); chat in order, Messages in front.
        let result = plan([S.notes, S.mail, S.messages, S.whatsapp, S.unknown], area: S.large, setup: setup,
                          depths: [2, 3, 0, 1, 4])
        XCTAssertEqual(result.raiseGroups.map(\.zone), ["bottomLeft", "bottomRight"])
        XCTAssertEqual(result.raiseGroups.last?.ids, [3, 2])
        // Nothing earlier raised: the last zone in its order stays as it is.
        let quiet = plan([S.messages, S.whatsapp, S.unknown], area: S.large, setup: setup, depths: [0, 1, 4])
        XCTAssertTrue(quiet.raiseGroups.isEmpty)
    }

    /// The zone of the window in use comes in front: it is raised last, after the other zones in
    /// the setup's order, also when nothing else was raised but a window of another zone is in
    /// front of one of its windows.
    func testTheZoneOfTheWindowInUseComesInFront() {
        let setup = ArrangeSetup.plain
        // Messages (chat) in use; Mail and Notes (bottom left) and an unknown app (middle) in front of WhatsApp.
        let apps = [S.notes, S.mail, S.messages, S.whatsapp, S.unknown]
        let result = plan(apps, area: S.large, setup: setup, depths: [2, 3, 0, 4, 1], front: 2)
        XCTAssertEqual(result.raiseGroups.last?.zone, "bottomRight", "the zone in use last, so in front")
        XCTAssertFalse(result.raiseGroups.contains { $0.zone == "middle" && $0 != result.raiseGroups.last },
                       "the middle is not raised again after it")
        // With no window in use, the last zone of the setup stays in front, as before.
        let before = plan(apps, area: S.large, setup: setup, depths: [2, 3, 0, 4, 1])
        XCTAssertEqual(before.raiseGroups.last?.zone, "middle")
        // The zone in use already in front and in order: nothing is raised.
        let quiet = plan([S.messages, S.whatsapp, S.unknown], area: S.large, setup: setup, depths: [0, 1, 2], front: 0)
        XCTAssertTrue(quiet.raiseGroups.isEmpty)
    }

    /// Every app in every zone of a setup gets a target, also when an entry names a zone the
    /// setup does not have (it goes to the zone that takes every other app).
    func testAnUnknownZoneGoesToTheCatchAll() {
        let entry = PlanEntry(id: 0, frame: S.large, depth: 0, app: PlanApp(zone: "gone", size: CGSize(width: 800, height: 600)))
        let result = ArrangePlanner.plan(entries: [entry], area: S.large, gap: 8)
        XCTAssertEqual(result.targets.map(\.zone), ["middle"])
    }
}
