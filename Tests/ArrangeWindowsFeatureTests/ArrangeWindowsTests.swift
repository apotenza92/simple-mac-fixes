import CoreGraphics
import Foundation
import XCTest
@testable import ArrangeWindowsFeature

// The layout tests below were written for the five regions. These give each region the values
// of its standard zone, so they test the zone engine with today's setup.
extension LegacyRegion {
    var standardZone: Zone { ArrangeSetup.standard.zone(id: rawValue)! }

    // What the old region enum held, kept here as the reference for the standard zones.
    var title: String {
        switch self {
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .middle: "Middle"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        }
    }

    var corner: WindowLayout.Corner? {
        switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        case .middle: nil
        }
    }

    var isPriority: Bool { self == .bottomRight }

    var windowSize: CGSize {
        switch self {
        case .bottomRight: CGSize(width: 768, height: 576)
        case .topRight: CGSize(width: 960, height: 680)
        case .bottomLeft: CGSize(width: 1152, height: 768)
        case .topLeft: CGSize(width: 1280, height: 800)
        case .middle: CGSize(width: 1440, height: 860)
        }
    }
}

extension WindowLayout {
    static func slots(count: Int, size: CGSize, region: LegacyRegion, in area: CGRect,
                      gap: CGFloat = margin) -> [Slot] {
        let zone = region.standardZone
        // The middle's places, as the region had them: a diamond in the centre.
        return slots(count: count, size: size, anchor: zone.anchor,
                     layout: zone.isMainAndAround ? .diamond : zone.layout, spacing: zone.spacing,
                     in: area, gap: gap)
    }
}

extension AppProfiles {
    static func size(for app: AppInfo, in region: LegacyRegion, screen: CGSize = referenceArea) -> CGSize {
        size(for: app, otherAppsSize: region.standardZone.otherAppsSize, screen: screen)
    }
}

final class WindowLayoutTests: XCTestCase {
    /// The usable part of a 2560 × 1440 screen, below a 30-point menu bar, above a 74-point Dock.
    private let area = CGRect(x: 0, y: 30, width: 2560, height: 1336)

    /// Window sizes, as from apps of different shapes in one region.
    private func sizes(_ count: Int, seed: Int) -> [CGSize] {
        let shapes = AppShape.allCases.map(\.size) + [CGSize(width: 800, height: 600)]
        return (0..<count).map { shapes[($0 * 5 + seed) % shapes.count] }
    }

    private func largest(_ sizes: [CGSize]) -> CGSize {
        sizes.reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
    }

    private func layout(_ sizes: [CGSize], region: LegacyRegion, in area: CGRect) -> [CGRect] {
        let slots = WindowLayout.slots(count: sizes.count, size: largest(sizes), region: region, in: area)
        return zip(sizes, slots).map { WindowLayout.frame(of: $0, in: $1) }
    }

    /// Usable areas, in points, of screens from a small laptop to a 6K screen, and one
    /// turned on its side. Points, not pixels, so a Retina screen is the same as any other.
    private let screens: [CGRect] = [
        CGRect(x: 0, y: 25, width: 1280, height: 775),     // 13-inch at its largest text
        CGRect(x: 0, y: 33, width: 1470, height: 923),     // 13-inch MacBook Air
        CGRect(x: 0, y: 38, width: 1512, height: 944),     // 14-inch MacBook Pro
        CGRect(x: 0, y: 25, width: 1920, height: 1001),    // 1080p
        CGRect(x: 0, y: 30, width: 2560, height: 1336),    // the user's 2560 × 1440
        CGRect(x: 0, y: 25, width: 3008, height: 1592),    // Pro Display XDR at its default
        CGRect(x: 0, y: 25, width: 3840, height: 2060),    // 6K at more space
        CGRect(x: 0, y: 25, width: 1080, height: 1820),    // 1080p turned on its side
        CGRect(x: -1920, y: 25, width: 1920, height: 1055), // a screen that starts left of zero
    ]

    /// One app of each kind, as the arranger sizes them on `screen`.
    private func appSizes(_ count: Int, on screen: CGSize, region: LegacyRegion) -> [CGSize] {
        let apps = [
            AppInfo(bundleIdentifier: "com.apple.reminders", category: nil, isBrowser: false),
            AppInfo(bundleIdentifier: "com.apple.mail", category: nil, isBrowser: false),
            AppInfo(bundleIdentifier: "app.reeder", category: nil, isBrowser: false),
            AppInfo(bundleIdentifier: "com.t3tools.t3code", category: nil, isBrowser: false),
            AppInfo(bundleIdentifier: "net.whatsapp.WhatsApp", category: "public.app-category.social-networking",
                    isBrowser: false),
            AppInfo(bundleIdentifier: "com.apple.Music", category: "public.app-category.music", isBrowser: false),
            AppInfo(bundleIdentifier: "com.google.Chrome", category: nil, isBrowser: true),
            AppInfo(bundleIdentifier: "com.example.unknown", category: nil, isBrowser: false),
        ]
        return (0..<count).map { AppProfiles.size(for: apps[$0 % apps.count], in: region, screen: screen) }
    }

    func testEveryScreenSize() {
        for screen in screens {
            let inner = screen.insetBy(dx: WindowLayout.margin, dy: WindowLayout.margin)
            for count in 1...8 {
                var framesByRegion: [LegacyRegion: [CGRect]] = [:]
                var free: [CGRect] = []
                for region in LegacyRegion.allCases {
                    let sizes = appSizes(count, on: screen.size, region: region)
                    let slots = WindowLayout.slots(count: count, size: largest(sizes), region: region, in: screen)
                    framesByRegion[region] = zip(sizes, slots).map { WindowLayout.frame(of: $0, in: $1) }
                    if region.isPriority { free = slots.map(\.freeArea) }
                }
                for (region, frames) in framesByRegion {
                    for (index, frame) in frames.enumerated() {
                        XCTAssertTrue(inner.contains(frame), "\(screen.size) \(region) \(count): \(frame) is off the screen")
                        let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                        let hasFreeCorner = WindowLayout.Corner.allCases.contains { corner in
                            let point = corner.inside(frame, by: 4)
                            return !others.contains { $0.contains(point) }
                        }
                        XCTAssertTrue(hasFreeCorner, "\(screen.size) \(region) window \(index) of \(count) has no part to click")
                    }
                }
                // Chat stays in reach from every other region, and the cut leaves the others usable.
                let untrimmed = Array(framesByRegion.filter { !$0.key.isPriority }.values.joined())
                let others = untrimmed.map { WindowLayout.trim($0, avoiding: free) }
                for area in free {
                    let point = CGPoint(x: area.midX, y: area.midY)
                    XCTAssertFalse(others.contains { $0.contains(point) }, "\(screen.size) \(count): chat covered")
                }
                for (before, after) in zip(untrimmed, others) {
                    XCTAssertGreaterThan(after.width * after.height, before.width * before.height * 0.6,
                                         "\(screen.size) \(count): \(before) cut to \(after)")
                }
            }
        }
    }

    func testSmallScreensKeepWindowsUsable() {
        let air = CGRect(x: 0, y: 33, width: 1470, height: 923)
        let inner = air.insetBy(dx: WindowLayout.margin, dy: WindowLayout.margin)
        let size = CGSize(width: 900, height: 700)
        for region in LegacyRegion.allCases {
            for slot in WindowLayout.slots(count: 12, size: size, region: region, in: air) {
                XCTAssertTrue(inner.contains(slot.frame), "\(region): \(slot.frame)")
                XCTAssertGreaterThanOrEqual(slot.frame.width, size.width * WindowLayout.smallestShare - 1)
                XCTAssertGreaterThanOrEqual(slot.frame.height, size.height * WindowLayout.smallestShare - 1)
            }
        }
        let star = WindowLayout.star(hull: CGSize(width: 1000, height: 700), satellite: CGSize(width: 1000, height: 700),
                                     count: 12, in: air)
        XCTAssertGreaterThanOrEqual(star.hull.width, 1000 * WindowLayout.smallestShare - 1)
        for frame in [star.hull] + star.satellites.map(\.frame) {
            XCTAssertTrue(inner.contains(frame), "star: \(frame)")
        }
    }

    func testSizesFollowTheScreen() {
        let mail = AppInfo(bundleIdentifier: "com.apple.mail", category: nil, isBrowser: false)
        let reeder = AppInfo(bundleIdentifier: "app.reeder", category: nil, isBrowser: false)
        let onScreen = AppProfiles.size(for: mail, in: .bottomLeft)
        // Smaller on a laptop, larger on a 6K screen.
        XCTAssertLessThan(AppProfiles.size(for: mail, in: .bottomLeft, screen: CGSize(width: 1470, height: 923)).width, onScreen.width)
        XCTAssertGreaterThan(AppProfiles.size(for: mail, in: .bottomLeft, screen: CGSize(width: 3840, height: 2060)).width, onScreen.width)
        // Reeder shows its sidebar (1200) on the user's screen, and its list and article on a laptop.
        XCTAssertEqual(AppProfiles.size(for: reeder, in: .topRight).width, 1200)
        XCTAssertEqual(AppProfiles.size(for: reeder, in: .topRight, screen: CGSize(width: 1470, height: 923)).width, 960)
    }

    func testEveryWindowKeepsACornerOutsideTheOthersOfItsRegion() {
        for region in LegacyRegion.allCases {
            for count in 1...12 {
                for seed in 0..<4 {
                    let frames = layout(sizes(count, seed: seed), region: region, in: area)
                    for (index, frame) in frames.enumerated() {
                        let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                        // Outside every other window, so it shows whichever of them is in front.
                        let free = WindowLayout.Corner.allCases.filter { corner in
                            let point = corner.inside(frame, by: 4)
                            return !others.contains { $0.contains(point) }
                        }
                        XCTAssertFalse(free.isEmpty,
                                       "\(region) window \(index) of \(count) (sizes \(seed)) has no part to click")
                    }
                }
            }
        }
    }

    func testCornerRegionsKeepTheirWindowsTightInTheCorner() {
        let inner = area.insetBy(dx: WindowLayout.margin, dy: WindowLayout.margin)
        for region in LegacyRegion.allCases {
            guard let corner = region.corner else { continue }
            for count in 1...8 {
                let frames = layout(sizes(count, seed: count), region: region, in: area)
                let screenCorner = corner.point(of: inner)
                for frame in frames {
                    // Each window's own corner is within the steps of the screen's corner.
                    let point = corner.point(of: frame)
                    XCTAssertLessThanOrEqual(abs(point.x - screenCorner.x), CGFloat(count - 1) * WindowLayout.step.width + 1,
                                             "\(region) \(count): \(frame)")
                    XCTAssertLessThanOrEqual(abs(point.y - screenCorner.y), CGFloat(count - 1) * WindowLayout.step.height + 1,
                                             "\(region) \(count): \(frame)")
                }
            }
        }
    }

    func testChatStaysInReachWhicheverWindowIsInFront() {
        for count in 1...8 {
            let chatSizes = Array(repeating: AppShape.chat.size, count: count)
            let chat = WindowLayout.slots(count: count, size: AppShape.chat.size, region: .bottomRight, in: area)
            let free = chat.map(\.freeArea)
            var others: [CGRect] = []
            for region in LegacyRegion.allCases where !region.isPriority {
                others += layout(sizes(6, seed: count), region: region, in: area)
                    .map { WindowLayout.trim($0, avoiding: free) }
            }
            let chatFrames = zip(chatSizes, chat).map { WindowLayout.frame(of: $0, in: $1) }
            for (index, slot) in chat.enumerated() {
                let point = CGPoint(x: slot.freeArea.midX, y: slot.freeArea.midY)
                XCTAssertTrue(chatFrames[index].contains(point))
                let covering = (others + chatFrames.enumerated().filter { $0.offset != index }.map(\.element))
                    .filter { $0.contains(point) }
                XCTAssertTrue(covering.isEmpty, "chat window \(index) of \(count) is covered by \(covering)")
            }
        }
    }

    func testTrimKeepsTheLargestPart() {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let trimmed = WindowLayout.trim(frame, avoiding: [CGRect(x: 900, y: 700, width: 48, height: 32)])
        XCTAssertEqual(trimmed, CGRect(x: 0, y: 0, width: 900, height: 800))
        XCTAssertEqual(WindowLayout.trim(frame, avoiding: [CGRect(x: 2000, y: 0, width: 10, height: 10)]), frame)
    }

    /// Points along a window's edges that, when outside every other window, show it.
    private func handles(of frame: CGRect) -> [CGPoint] {
        let inset: CGFloat = 4
        let xs = [frame.minX + inset, frame.midX, frame.maxX - inset]
        let ys = [frame.minY + inset, frame.midY, frame.maxY - inset]
        return xs.flatMap { x in ys.map { CGPoint(x: x, y: $0) } }.filter { $0 != CGPoint(x: frame.midX, y: frame.midY) }
    }

    func testTheStarKeepsAPartOfEveryWindowInView() {
        for screen in screens {
            for count in 0...13 {
                let hull = AppProfiles.size(for: AppInfo(bundleIdentifier: "com.t3tools.t3code", category: nil, isBrowser: false),
                                            in: .middle, screen: screen.size)
                let star = WindowLayout.star(hull: hull, satellite: hull, count: count, in: screen)
                let frames = [star.hull] + star.satellites.map(\.frame)
                let inner = screen.insetBy(dx: WindowLayout.margin, dy: WindowLayout.margin)
                for (index, frame) in frames.enumerated() {
                    XCTAssertTrue(inner.contains(frame), "\(screen.size) \(count): \(frame) is off the screen")
                    // On a small screen windows stay usable and may hide one another. With the
                    // defaults of 50% overlap and 75% size (the owner's choice), a 1920 screen keeps
                    // every window in view up to 12 windows round the main window; at 13 the first
                    // window of the second round can be hidden.
                    guard screen.width >= 2560 || (screen.width >= 1920 && count <= 12) else { continue }
                    let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                    let shows = handles(of: frame).contains { point in !others.contains { $0.contains(point) } }
                    XCTAssertTrue(shows, "\(screen.size) star window \(index) of \(count + 1) has no part to click")
                }
            }
        }
    }

    func testStackedHullsAndTheStarRoundThemAllShow() {
        let screen = CGRect(x: 0, y: 30, width: 2560, height: 1336)
        let hull = CGSize(width: 1440, height: 860)
        // Two hulls both show; with three or more a middle one can hide (the user's choice).
        for hulls in 1...2 {
            for count in 0...6 {
                let star = WindowLayout.star(hull: WindowLayout.stackSize(of: hull, count: hulls),
                                             satellite: CGSize(width: 1152, height: 768), count: count, in: screen,
                                             places: WindowLayout.places(hulls: hulls))
                let stack = WindowLayout.stack(count: hulls, in: star.hull)
                let frames = stack.map(\.frame) + star.satellites.map(\.frame)
                for (index, frame) in frames.enumerated() {
                    XCTAssertTrue(screen.insetBy(dx: 8, dy: 8).contains(frame), "\(hulls) \(count): \(frame)")
                    let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
                    let shows = handles(of: frame).contains { point in !others.contains { $0.contains(point) } }
                    XCTAssertTrue(shows, "\(hulls) hulls, \(count) round: window \(index) has no part to click")
                }
                // Hulls keep most of their size: they are the large work windows.
                XCTAssertGreaterThan(stack[0].frame.width, hull.width * 0.75, "\(hulls) \(count)")
            }
        }
        XCTAssertTrue(AppProfiles.isHull(AppInfo(bundleIdentifier: "com.butterpaper.desktop.beta", category: nil, isBrowser: false)))
        XCTAssertTrue(AppProfiles.isHull(AppInfo(bundleIdentifier: "com.microsoft.Excel", category: "public.app-category.productivity", isBrowser: false)))
        XCTAssertFalse(AppProfiles.isHull(AppInfo(bundleIdentifier: "com.apple.finder", category: nil, isBrowser: false)))
    }

    func testTwoMiddlesSitSideBySide() {
        let ultrawide = CGRect(x: 0, y: 30, width: 3440, height: 1336)
        XCTAssertEqual(WindowLayout.middleArea(0, of: ultrawide, count: 1), ultrawide)
        let left = WindowLayout.middleArea(0, of: ultrawide)
        let right = WindowLayout.middleArea(1, of: ultrawide)
        XCTAssertLessThan(left.midX, right.midX)
        XCTAssertTrue(ultrawide.contains(left) && ultrawide.contains(right))
        // Each middle's star keeps a part of every window in view, and the two hardly overlap.
        let hull = CGSize(width: 1440, height: 810)
        let one = WindowLayout.star(hull: hull, satellite: CGSize(width: 900, height: 600), count: 2, in: left)
        let two = WindowLayout.star(hull: hull, satellite: CGSize(width: 900, height: 600), count: 2, in: right)
        XCTAssertLessThan(one.hull.intersection(two.hull).width, 200)
    }

    func testThreeMiddlesSitSideBySideInsideTheRoom() {
        let middles = (0..<3).map { WindowLayout.middleArea($0, of: area, count: 3) }
        XCTAssertEqual(middles.map(\.midX), [area.minX + area.width * 0.2, area.midX, area.minX + area.width * 0.8])
        for middle in middles {
            XCTAssertTrue(area.contains(middle))
            XCTAssertEqual(middle.width, area.width * 0.4, accuracy: 0.01)
        }
        XCTAssertEqual(WindowLayout.middleOrder(count: 1), [0])
        XCTAssertEqual(WindowLayout.middleOrder(count: 2), [1, 0])
        XCTAssertEqual(WindowLayout.middleOrder(count: 3), [1, 2, 0])
    }

    func testTheHullStaysInTheCentreOnALaptop() {
        let laptop = CGRect(x: 0, y: 38, width: 1512, height: 944)
        let star = WindowLayout.star(hull: CGSize(width: 1050, height: 700), satellite: CGSize(width: 682, height: 455),
                                     count: 1, in: laptop, gap: 8)
        XCTAssertEqual(star.hull.midX, laptop.midX, accuracy: 2)
        XCTAssertEqual(star.hull.midY, laptop.midY, accuracy: 2)
        // The window round it is pulled onto the screen.
        XCTAssertLessThanOrEqual(star.satellites[0].frame.maxX, laptop.maxX)
    }

    func testTheStarFillsOneRoundClockwiseFromTheTopRight() {
        let hull = CGSize(width: 1440, height: 860)
        let star = WindowLayout.star(hull: hull, satellite: hull, count: 6, in: area)
        let h = star.hull
        let s = star.satellites.map(\.frame)
        // One unbroken round: top right, right, bottom right, bottom left, left, top left.
        XCTAssertTrue(s[0].maxX > h.maxX && s[0].minY < h.minY, "top right")
        XCTAssertTrue(s[1].maxX > h.maxX && abs(s[1].midY - h.midY) < h.height / 4, "right")
        XCTAssertTrue(s[2].maxX > h.maxX && s[2].maxY > h.maxY, "bottom right")
        XCTAssertTrue(s[3].minX < h.minX && s[3].maxY > h.maxY, "bottom left")
        XCTAssertTrue(s[4].minX < h.minX && abs(s[4].midY - h.midY) < h.height / 4, "left")
        XCTAssertTrue(s[5].minX < h.minX && s[5].minY < h.minY, "top left")
        // Sides stick out further than the corners.
        XCTAssertGreaterThan(s[1].maxX, s[0].maxX)
        XCTAssertLessThan(s[4].minX, s[5].minX)
        // Windows round the hull are smaller than it.
        XCTAssertLessThan(s[0].width, h.width)
        XCTAssertEqual(h.midX, area.midX, accuracy: 2)
    }

    func testOrderPutsTheFirstAppLowest() {
        let sizes = Array(repeating: AppShape.chat.size, count: 4)
        let slots = WindowLayout.slots(count: 4, size: AppShape.chat.size, region: .bottomRight, in: area)
        let lowestFirst = slots.indices.sorted { slots[$0].frame.maxY > slots[$1].frame.maxY }
        // Windows anywhere now; ranks Signal 3, Messages 0, none, WhatsApp 2.
        let current = Array(repeating: CGRect(x: 100, y: 100, width: 800, height: 680), count: 4)
        let result = WindowLayout.order(ranks: [3, 0, nil, 2], current: current, sizes: sizes, slots: slots,
                                        fillOrder: lowestFirst)
        XCTAssertEqual(result[1], lowestFirst[0], "Messages lowest")
        XCTAssertEqual(result[3], lowestFirst[1], "WhatsApp next")
        XCTAssertEqual(result[0], lowestFirst[2], "Signal next")
        XCTAssertEqual(result[2], lowestFirst[3], "no order last")
    }

    func testWindowsStayOnTheScreenWithTheGap() {
        for gap: CGFloat in [0, 8, 16, 32] {
            let inner = area.insetBy(dx: gap, dy: gap)
            for region in LegacyRegion.allCases {
                for count in 1...20 {
                    let slots = WindowLayout.slots(count: count, size: CGSize(width: 1440, height: 1000),
                                                   region: region, in: area, gap: gap)
                    for slot in slots {
                        XCTAssertTrue(inner.contains(slot.frame), "\(region) \(count) gap \(gap): \(slot.frame)")
                    }
                }
            }
        }
    }

    func testTheDiamondNeedsAboutHalfTheRoomOfADiagonal() {
        // Steps across: 4 windows 2, 8 windows 4, 12 windows 6 (a diagonal: 3, 7 and 11).
        XCTAssertEqual(WindowLayout.diamond(count: 4).map(\.x).max(), 2)
        XCTAssertEqual(WindowLayout.diamond(count: 8).map(\.x).max(), 4)
        XCTAssertEqual(WindowLayout.diamond(count: 12).map(\.x).max(), 6)
    }

    func testRegionsStartInTheirCorner() {
        let inner = area.insetBy(dx: 8, dy: 8)
        func block(_ region: LegacyRegion) -> CGRect {
            WindowLayout.slots(count: 4, size: CGSize(width: 800, height: 600), region: region, in: area)
                .map(\.frame).reduce(CGRect.null) { $0.union($1) }
        }
        XCTAssertEqual(block(.topLeft).origin, inner.origin)
        XCTAssertEqual(block(.topRight).maxX, inner.maxX)
        XCTAssertEqual(block(.topRight).minY, inner.minY)
        XCTAssertEqual(block(.bottomLeft).minX, inner.minX)
        XCTAssertEqual(block(.bottomLeft).maxY, inner.maxY)
        XCTAssertEqual(block(.bottomRight).maxX, inner.maxX)
        XCTAssertEqual(block(.bottomRight).maxY, inner.maxY)
        XCTAssertEqual(block(.middle).midX, inner.midX, accuracy: 1)
        XCTAssertEqual(block(.middle).midY, inner.midY, accuracy: 1)
    }

    func testALaptopScreenBringsPlacesCloserThenMakesThemSmaller() {
        let laptop = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let slots = WindowLayout.slots(count: 8, size: CGSize(width: 1440, height: 860), region: .middle, in: laptop)
        let block = slots.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        XCTAssertTrue(laptop.insetBy(dx: 8, dy: 8).contains(block))
        XCTAssertLessThan(slots[0].frame.width, 1440)
    }

    func testArrangingAgainKeepsEachWindowInItsPlace() {
        for region in LegacyRegion.allCases {
            let sizes = sizes(6, seed: 1)
            let frames = layout(sizes, region: region, in: area)
            let slots = WindowLayout.slots(count: 6, size: largest(sizes), region: region, in: area)
            let order = [3, 0, 5, 1, 4, 2]
            let assignment = WindowLayout.assign(current: order.map { frames[$0] }, sizes: order.map { sizes[$0] },
                                                 to: slots)
            XCTAssertEqual(assignment, order, "\(region)")
        }
    }
}

final class AppProfilesTests: XCTestCase {
    private func app(_ id: String?, category: String? = nil, browser: Bool = false) -> AppInfo {
        AppInfo(bundleIdentifier: id, category: category, isBrowser: browser)
    }

    private func zone(_ app: AppInfo) -> String {
        AppZones.zone(for: app, in: .standard)
    }

    func testKnownApps() {
        XCTAssertEqual(zone(app("com.ardia.browser")), "topLeft")
        XCTAssertEqual(zone(app("io.raindrop.macapp")), "topRight")
        XCTAssertEqual(zone(app("com.t3tools.t3code", category: "public.app-category.developer-tools")), "middle")
        XCTAssertEqual(zone(app("com.apple.finder")), "middle")
        XCTAssertEqual(zone(app("com.apple.mail", category: "public.app-category.productivity")), "bottomLeft")
    }

    func testAppsSortThemselvesByTheirCategory() {
        XCTAssertEqual(zone(app("net.whatsapp.WhatsApp", category: "public.app-category.social-networking")), "bottomRight")
        XCTAssertEqual(zone(app("com.spotify.client", category: "public.app-category.music")), "topRight")
        XCTAssertEqual(zone(app("app.reeder", category: "public.app-category.news")), "topRight")
        XCTAssertEqual(zone(app("com.microsoft.Excel", category: "public.app-category.productivity")), "middle")
    }

    func testBrowsersGoTopLeftAndOtherAppsToTheMiddle() {
        XCTAssertEqual(zone(app("com.google.Chrome", browser: true)), "topLeft")
        XCTAssertEqual(zone(app("com.example.unknown")), "middle")
        XCTAssertEqual(zone(app(nil)), "middle")
    }

    func testBetaBuildsMatchTheirApp() {
        XCTAssertEqual(zone(app("com.butterpaper.desktop.beta")), "middle")
        XCTAssertEqual(zone(app("com.apple.mail.beta")), "bottomLeft")
        // A longer identifier that only starts the same is another app.
        XCTAssertEqual(zone(app("com.apple.mailextra")), "middle")
        XCTAssertEqual(AppProfiles.shape(for: app("com.apple.mail.beta")), .threePanes)
        XCTAssertNil(AppProfiles.shape(for: app("com.apple.mailextra")))
    }

    func testSizesFollowACurve() {
        // From a small laptop to a 6K screen, by size: no app gets smaller on a larger screen
        // (the user's request: a browser was larger on 1080p than on 2560).
        let screens = [CGSize(width: 1280, height: 775), AppProfiles.compactArea, CGSize(width: 1512, height: 907),
                       CGSize(width: 1920, height: 1012), AppProfiles.referenceArea, CGSize(width: 3840, height: 2060)]
        let apps: [(AppInfo, LegacyRegion)] = [
            (AppInfo(bundleIdentifier: "company.thebrowser.Browser", category: nil, isBrowser: true), .topLeft),
            (app("com.apple.mail"), .bottomLeft), (app("app.reeder"), .topRight), (app("com.apple.MobileSMS"), .bottomRight),
            (app("com.apple.reminders"), .bottomLeft), (app("com.apple.Music"), .topRight),
            (app("com.t3tools.t3code"), .middle), (app("com.example.unknown"), .middle),
        ]
        for (info, region) in apps {
            let sizes = screens.map { AppProfiles.size(for: info, in: region, screen: $0) }
            for (smaller, larger) in zip(sizes, sizes.dropFirst()) {
                XCTAssertLessThanOrEqual(smaller.width, larger.width, "\(info.bundleIdentifier ?? "") width")
                XCTAssertLessThanOrEqual(smaller.height, larger.height, "\(info.bundleIdentifier ?? "") height")
            }
        }
        // A browser is larger on 2560 than on 1080p, and larger on 1080p than on a laptop.
        let browser = apps[0].0
        let laptop = AppProfiles.size(for: browser, in: .topLeft, screen: CGSize(width: 1512, height: 907))
        let hd = AppProfiles.size(for: browser, in: .topLeft, screen: CGSize(width: 1920, height: 1012))
        let large = AppProfiles.size(for: browser, in: .topLeft)
        XCTAssertLessThan(laptop.width, hd.width)
        XCTAssertLessThan(hd.width, large.width)
        // Main panes show on a laptop: T3 Code's sidebar and chat, Mail's mailboxes.
        XCTAssertGreaterThanOrEqual(AppProfiles.size(for: app("com.t3tools.t3code"), in: .middle, screen: AppProfiles.compactArea).width, 1050)
        XCTAssertGreaterThanOrEqual(AppProfiles.size(for: app("com.apple.mail"), in: .bottomLeft, screen: AppProfiles.compactArea).width, 914)
        // Every pane where there is room: Reeder's sidebar on the user's screen.
        XCTAssertEqual(AppProfiles.size(for: app("app.reeder"), in: .topRight).width, 1200)
    }

    func testSizesKeepTheirShapes() {
        for shape in AppShape.allCases {
            for screen in [AppProfiles.compactArea, CGSize(width: 1920, height: 1012), AppProfiles.referenceArea,
                           CGSize(width: 3440, height: 1380), CGSize(width: 3840, height: 2060)] {
                let size = shape.rule.size(on: screen)
                let ratio = size.width / size.height
                XCTAssertGreaterThanOrEqual(ratio, shape.rule.ratios.lowerBound - 0.01, "\(shape) on \(screen)")
                XCTAssertLessThanOrEqual(ratio, shape.rule.ratios.upperBound + 0.01, "\(shape) on \(screen)")
            }
        }
    }

    func testTeamsIsLargerThanAChatApp() {
        XCTAssertEqual(AppProfiles.shape(for: app("com.microsoft.teams2")), .threePanes)
        XCTAssertGreaterThan(AppProfiles.size(for: app("com.microsoft.teams2"), in: .bottomRight).width,
                             AppProfiles.size(for: app("com.apple.MobileSMS"), in: .bottomRight).width)
    }

    func testT3CodeIsTheRightHull() {
        // The first listed main app is hull 1: T3 Code, and not Butter Paper.
        let zones = AppZones(setup: .standard)
        XCTAssertEqual(PlanApp(info: app("com.t3tools.t3code"), zones: zones, screen: AppProfiles.referenceArea).mainRank, 0)
        XCTAssertNil(PlanApp(info: app("com.butterpaper.desktop"), zones: zones, screen: AppProfiles.referenceArea).mainRank)
    }

    func testFinderIsWideEnoughForItsToolbar() {
        let finder = app("com.apple.finder")
        XCTAssertEqual(AppProfiles.leastSize(for: finder), CGSize(width: 900, height: 600))
        XCTAssertGreaterThanOrEqual(AppProfiles.size(for: finder, in: .bottomLeft, screen: AppProfiles.compactArea).width, 900)
        XCTAssertNil(AppProfiles.leastSize(for: app("com.apple.mail")))
    }

    func testFinderIsNeverTheHull() {
        XCTAssertTrue(AppProfiles.isNeverHull(app("com.apple.finder")))
        XCTAssertFalse(AppProfiles.isNeverHull(app("com.t3tools.t3code")))
    }

    func testShapesFollowTheSlidingScale() {
        func ratio(_ id: String, _ category: String? = nil, _ region: LegacyRegion, screen: CGSize = AppProfiles.referenceArea) -> CGFloat {
            let size = AppProfiles.size(for: app(id, category: category), in: region, screen: screen)
            return (size.width / size.height * 100).rounded() / 100
        }
        XCTAssertEqual(ratio("net.whatsapp.WhatsApp", "public.app-category.social-networking", .bottomRight), 1.33)
        XCTAssertEqual(ratio("com.apple.mail", nil, .bottomLeft), 1.44)
        // A hull is 3:2, taller than the scale gives its width (the user's request).
        XCTAssertEqual(ratio("com.t3tools.t3code", "public.app-category.developer-tools", .middle), 1.5)
        // A tall list keeps its tall shape.
        XCTAssertLessThan(ratio("com.apple.reminders", nil, .bottomLeft), 1)
        // On a laptop an app keeps a shape inside its kind's shapes.
        XCTAssertEqual(ratio("com.apple.mail", nil, .bottomLeft, screen: AppProfiles.compactArea), 1.6)
        XCTAssertEqual(WindowLayout.aspectRatio(forWidth: 500, screenWidth: 2560), 1)
        // A paper's shape between 4:3 and 3:2.
        XCTAssertEqual(WindowLayout.aspectRatio(forWidth: 1000, screenWidth: 2560), 2.0.squareRoot())
    }

    func testAnUltrawideKeepsTheNormalSizes() {
        let ultrawide = CGSize(width: 3440, height: 1336)
        let messages = app("com.apple.MobileSMS", category: "public.app-category.social-networking")
        // The same size and shape as on the user's 2560 screen: more room, not larger windows.
        XCTAssertEqual(AppProfiles.size(for: messages, in: .bottomRight, screen: ultrawide),
                       AppProfiles.size(for: messages, in: .bottomRight))
        // A screen larger both ways still gives larger windows.
        XCTAssertGreaterThan(AppProfiles.size(for: messages, in: .bottomRight, screen: CGSize(width: 3840, height: 2060)).width,
                             AppProfiles.size(for: messages, in: .bottomRight).width)
    }

    func testTheUsersOrder() {
        // Each app is in front of the next one in its zone's list. (The two Messenger builds
        // shared a place before zones; now one is next.)
        let zones = AppZones(setup: .standard)
        let chat = ["com.apple.MobileSMS", "com.facebook.messenger.desktop.beta", "net.whatsapp.WhatsApp",
                    "org.whispersystems.signal-desktop"].map { zones.rank(for: app($0)) }
        XCTAssertEqual(chat.compactMap { $0 }.count, 4)
        XCTAssertEqual(chat.compactMap { $0 }, chat.compactMap { $0 }.sorted())
        let organise = ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"]
            .map { zones.rank(for: app($0)) }
        XCTAssertEqual(organise, [0, 1, 2, 3])
        XCTAssertNil(zones.rank(for: app("com.apple.mobilephone")))
    }

    func testShapes() {
        XCTAssertEqual(AppProfiles.shape(for: app("com.apple.reminders")), .tallList)
        XCTAssertEqual(AppProfiles.shape(for: app("com.apple.mail")), .threePanes)
        XCTAssertEqual(AppProfiles.shape(for: app("net.whatsapp.WhatsApp", category: "public.app-category.social-networking")),
                       .chat)
        XCTAssertEqual(AppProfiles.shape(for: app("com.apple.Music", category: "public.app-category.music")), .player)
        XCTAssertEqual(AppProfiles.shape(for: app("com.google.Chrome", browser: true)), .browser)
        XCTAssertNil(AppProfiles.shape(for: app("com.example.unknown")))
        // An app with no shape takes its region's size.
        XCTAssertEqual(AppProfiles.size(for: app("com.example.unknown"), in: .bottomRight),
                       CGSize(width: 768, height: 576))
    }
}
