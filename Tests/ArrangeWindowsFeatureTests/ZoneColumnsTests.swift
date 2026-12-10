import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The two columns of a Main and around zone (Main, Around), the size choice on each app, and the
/// planner's use of the list order for both roles.
final class ZoneColumnsTests: XCTestCase {
    private typealias S = Sample

    private func installed(_ info: AppInfo, name: String) -> InstalledApp {
        InstalledApp(name: name, info: info)
    }

    /// Installed apps for the Middle zone: Word (a main app by itself), T3 Code (listed main in
    /// the standard setup), Finder and an unknown app (both around by themselves).
    private var apps: [InstalledApp] {
        [installed(S.word, name: "Word"), installed(S.t3, name: "T3 Code"),
         installed(S.finder, name: "Finder"), installed(S.unknown, name: "Zebra")]
    }

    private func model() -> ZoneEditorModel { ZoneEditorModel(setup: .plain, selectedID: "middle") }

    private func listed(_ model: ZoneEditorModel, _ id: Zone.ID = "middle") -> [String] {
        model.setup.zone(id: id)?.apps.map(\.bundleIdentifier) ?? []
    }

    private func assertValid(_ model: ZoneEditorModel, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(model.setup, model.setup.normalized(), file: file, line: line)
    }

    // MARK: At least one boat

    /// A Boat and oars zone with no boat gets the first oar as its boat; an app just moved to
    /// Oars is not sent straight back while another app can be the boat.
    func testEveryBoatAndOarsZoneHasABoat() {
        let plain = [installed(S.finder, name: "Finder"), installed(S.unknown, name: "Zebra")]
        var model = model()
        model.setLayout(.mainAndAround, for: "top")
        model.addApp("com.apple.finder", to: "top")
        model.addApp(S.unknown.bundleIdentifier!, to: "top")
        XCTAssertEqual(model.columns(in: "top", installed: plain).main, [])
        model.ensureBoats(installed: plain)
        XCTAssertEqual(model.columns(in: "top", installed: plain).main, ["com.apple.finder"])
        // The person moves Finder to Oars: Zebra becomes the boat, not Finder again.
        model.moveAppToColumn("com.apple.finder", role: .around, before: 0, in: "top", installed: plain)
        model.ensureBoats(installed: plain, except: "com.apple.finder")
        XCTAssertEqual(model.columns(in: "top", installed: plain).main, [S.unknown.bundleIdentifier!])
        // A zone with a boat already, and a zone with no apps, stay as they are.
        let before = model
        model.setLayout(.mainAndAround, for: "bottom")
        var after = model
        after.ensureBoats(installed: plain)
        XCTAssertEqual(after, model)
        XCTAssertNotEqual(before, model)
        assertValid(model)
    }

    // MARK: Columns

    func testTheColumnsHaveThePlacedAppsFirstThenTheOthersByName() {
        let columns = model().columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.t3tools.t3code"], "T3 Code is placed, Word is not")
        XCTAssertEqual(columns.placedMain, 1)
        XCTAssertEqual(columns.around, ["com.apple.finder", "com.microsoft.Word", "com.example.unknown"], "by name")
        XCTAssertEqual(columns.placedAround, 0)
    }

    func testAListedAppWithNoRoleIsAroundInTheListOrder() {
        // An app is main only when it is listed as main (the owner's request of 9 December 2026:
        // "Remove all special cases"), so Word with no role is around, as any other app.
        var model = model()
        model.addApp("com.microsoft.Word", to: "middle", at: 0)
        model.addApp("com.example.unknown", to: "middle")
        let columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.t3tools.t3code"])
        XCTAssertEqual(columns.placedMain, 1)
        XCTAssertEqual(columns.around, ["com.microsoft.Word", "com.example.unknown", "com.apple.finder"])
        XCTAssertEqual(columns.placedAround, 2)
    }

    // MARK: Drag and drop

    func testDraggingAnUnplacedAppIntoItsColumnPlacesItAfterThePlacedApps() {
        var model = model()
        // Word is the second row of Main (after T3 Code): a drop before the first row puts it first.
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 0, in: "middle", installed: apps)
        XCTAssertEqual(listed(model), ["com.microsoft.Word", "com.t3tools.t3code"])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first?.role, .main)
        XCTAssertEqual(model.columns(in: "middle", installed: apps).main, ["com.microsoft.Word", "com.t3tools.t3code"])
        assertValid(model)
    }

    func testAPlacedAppMovesInsideItsColumn() {
        var model = model()
        // Word is unplaced, so an oar (Around: Finder, Word, the unknown app): a drop before its
        // own row, or just after it, places nothing.
        let before = model.setup
        model.moveAppToColumn("com.microsoft.Word", role: .around, before: 1, in: "middle", installed: apps)
        model.moveAppToColumn("com.microsoft.Word", role: .around, before: 2, in: "middle", installed: apps)
        XCTAssertEqual(model.setup, before)
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 0, in: "middle", installed: apps)
        XCTAssertEqual(listed(model), ["com.microsoft.Word", "com.t3tools.t3code"])
        // Down: a drop at the end of the column (before the row after the last).
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 2, in: "middle", installed: apps)
        XCTAssertEqual(listed(model), ["com.t3tools.t3code", "com.microsoft.Word"])
        // Back to the top: the order is the priority.
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 0, in: "middle", installed: apps)
        XCTAssertEqual(listed(model), ["com.microsoft.Word", "com.t3tools.t3code"])
        assertValid(model)
    }

    func testDraggingBetweenColumnsChangesTheRoleAndKeepsTheOrderOfEachColumn() {
        var model = model()
        // Finder (never placed, in Around) goes to Main, before T3 Code.
        model.moveAppToColumn("com.apple.finder", role: .main, before: 0, in: "middle", installed: apps)
        var columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.apple.finder", "com.t3tools.t3code"])
        XCTAssertEqual(columns.around, ["com.microsoft.Word", "com.example.unknown"])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.apple.finder", role: .main))

        // T3 Code goes from Main to Around, at the top.
        model.moveAppToColumn("com.t3tools.t3code", role: .around, before: 0, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.apple.finder"])
        XCTAssertEqual(columns.around, ["com.t3tools.t3code", "com.microsoft.Word", "com.example.unknown"])

        // The unknown app goes to the top of Around, before T3 Code.
        model.moveAppToColumn("com.example.unknown", role: .around, before: 0, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.t3tools.t3code", "com.microsoft.Word"])
        XCTAssertEqual(columns.placedAround, 2)
        assertValid(model)
    }

    func testTheOrderOfEachColumnIsTheOrderOfTheList() {
        var model = model()
        model.moveAppToColumn("com.example.unknown", role: .around, before: 0, in: "middle", installed: apps)
        model.moveAppToColumn("com.apple.finder", role: .around, before: 0, in: "middle", installed: apps)
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 0, in: "middle", installed: apps)
        let columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.apple.finder", "com.example.unknown"])
        XCTAssertEqual(columns.main, ["com.microsoft.Word", "com.t3tools.t3code"])
        // The list holds both, and each column's apps keep their order in it.
        let list = listed(model)
        for column in [columns.around, columns.main] {
            XCTAssertEqual(list.filter(column.contains), column)
        }
        // And the engine ranks follow the list.
        let zones = AppZones(setup: model.setup)
        XCTAssertLessThan(zones.rank(for: S.finder)!, zones.rank(for: S.unknown)!)
        XCTAssertLessThan(zones.rank(for: S.word)!, zones.rank(for: S.t3)!)
    }

    func testADropAmongTheUnplacedAppsPlacesAfterTheLastPlacedApp() {
        var model = model()
        let apps = self.apps + [installed(S.other, name: "Alpha"), installed(app("com.example.beta"), name: "Beta")]
        // Around has four unplaced rows, by name: Alpha, Beta, Finder, Zebra. Zebra goes to the top.
        XCTAssertEqual(model.columns(in: "middle", installed: apps).around,
                       ["com.example.other", "com.example.beta", "com.apple.finder", "com.microsoft.Word", "com.example.unknown"])
        model.moveAppToColumn("com.example.unknown", role: .around, before: 0, in: "middle", installed: apps)
        var columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.example.other", "com.example.beta", "com.apple.finder", "com.microsoft.Word"])
        XCTAssertEqual(columns.placedAround, 1)
        // Finder dropped before Alpha (an unplaced row): only Zebra is placed above, so it goes after Zebra.
        model.moveAppToColumn("com.apple.finder", role: .around, before: 1, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder", "com.example.other", "com.example.beta", "com.microsoft.Word"])
        XCTAssertEqual(columns.placedAround, 2)
        // Alpha dropped at the very end of the column goes after the last placed app, not at the end.
        model.moveAppToColumn("com.example.other", role: .around, before: 4, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder", "com.example.other", "com.example.beta", "com.microsoft.Word"])
        XCTAssertEqual(columns.placedAround, 3)
    }

    private func app(_ id: String) -> AppInfo { S.app(id) }

    func testAClickAndDragThatLeavesTheRowWhereItIsPlacesNothing() {
        var model = model()
        let before = model.setup
        // Finder is the first row of Around: dropped before itself or before the row after it.
        model.moveAppToColumn("com.apple.finder", role: .around, before: 0, in: "middle", installed: apps)
        model.moveAppToColumn("com.apple.finder", role: .around, before: 1, in: "middle", installed: apps)
        XCTAssertEqual(model.setup, before)
    }

    func testADragKeepsTheSizeAndTakesTheAppOutOfAnotherZonesList() {
        var model = model()
        model.setAppSize(.small, for: "com.apple.Notes", in: "bottomLeft")
        model.moveAppToColumn("com.apple.Notes", role: .around, before: 0, in: "middle", installed: apps)
        XCTAssertFalse(listed(model, "bottomLeft").contains("com.apple.Notes"))
        // Nothing is placed in Around yet, so it goes at the end of the list: first in its column.
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.apple.Notes", role: .around, size: .small))
        assertValid(model)
    }

    // MARK: Size on a row

    func testASizeOnAPlacedAppKeepsItsPlace() {
        var model = model()
        model.setAppSize(.extraLarge, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps, [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main, size: .extraLarge)])
        model.setAppSize(nil, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps, [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main)])
    }

    func testASizeOnAnUnplacedAppPlacesItAtTheEndOfItsColumn() {
        var model = model()
        model.setAppSize(.large, for: "com.example.unknown", in: "middle")
        XCTAssertEqual(listed(model), ["com.t3tools.t3code", "com.example.unknown"])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.last, ZoneApp(bundleIdentifier: "com.example.unknown", size: .large))
        let columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder", "com.microsoft.Word"], "placed first, still Around")
        XCTAssertEqual(columns.placedAround, 1)
        assertValid(model)
    }

    func testTheUsualSizeOnAnUnplacedAppChangesNothing() {
        var model = model()
        let before = model.setup
        model.setAppSize(nil, for: "com.example.unknown", in: "middle")
        XCTAssertEqual(model.setup, before)
    }

    // MARK: The five sizes

    /// On every screen a larger choice is never smaller, across or down, and on a larger screen
    /// no choice is smaller.
    func testTheFiveSizesGoUpInStepOnEveryScreen() {
        var screens = S.screens.map(\.area.size) + [S.ultrawide.size, CGSize(width: 6016, height: 3200)]
        screens.append(AppProfiles.compactArea)
        for screen in screens {
            let sizes = ZoneWindowSize.steps.map { $0.rule.size(on: screen) }
            for (small, large) in zip(sizes, sizes.dropFirst()) {
                XCTAssertLessThanOrEqual(small.width, large.width, "\(screen)")
                XCTAssertLessThanOrEqual(small.height, large.height, "\(screen)")
            }
            XCTAssertLessThan(sizes[0].width, sizes[4].width, "\(screen)")
        }
        let sorted = screens.filter { $0.height >= $0.width * 0.4 }.sorted { $0.width < $1.width }
        for size in ZoneWindowSize.allCases {
            let widths = sorted.map { size.rule.size(on: $0).width }
            XCTAssertEqual(widths, widths.sorted(), "\(size) on a larger screen is never narrower")
        }
    }

    func testTheTemplatesAreTheRulesTheAppShapesUse() {
        XCTAssertEqual(ZoneWindowSize.extraSmall.rule, AppShape.chat.rule)
        XCTAssertEqual(ZoneWindowSize.medium.rule, AppShape.threePanes.rule)
        // A browser is Large (the owner found Ardia too big at Extra large).
        XCTAssertEqual(ZoneWindowSize.large.rule, AppShape.browser.rule)
        // Small lies between extra small and medium, in every limit.
        let small = ZoneWindowSize.small.rule, xs = ZoneWindowSize.extraSmall.rule, medium = ZoneWindowSize.medium.rule
        XCTAssertTrue((xs.width...medium.width).contains(small.width))
        XCTAssertTrue((xs.height...medium.height).contains(small.height))
        XCTAssertTrue((xs.minWidth...medium.minWidth).contains(small.minWidth))
        XCTAssertTrue((xs.maxWidth...medium.maxWidth).contains(small.maxWidth))
    }

    func testAChosenSizeReplacesTheSizeForOtherApps() {
        let reference = AppProfiles.referenceArea
        // Messages at Extra large is larger than the size for other apps.
        let own = AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, screen: reference)
        let chosen = AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, chosen: .extraLarge, screen: reference)
        XCTAssertEqual(chosen, ZoneWindowSize.extraLarge.rule.size(on: reference))
        XCTAssertGreaterThan(chosen.width, own.width)
        // The same choice is smaller on a laptop: it scales with the screen.
        XCTAssertLessThan(AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, chosen: .extraLarge,
                                           screen: AppProfiles.compactArea).width, chosen.width)
        // No app has a least width of its own: Mail at Extra small is the template's size.
        XCTAssertEqual(AppProfiles.size(for: S.mail, otherAppsSize: .medium, chosen: .extraSmall,
                                        screen: AppProfiles.compactArea),
                       ZoneWindowSize.extraSmall.rule.size(on: AppProfiles.compactArea))
    }

    // MARK: Old saved values

    func testAnOldShapeBecomesTheNearestSize() throws {
        let cases: [(String, ZoneWindowSize?)] = [
            ("chat", .extraSmall), ("threePanes", .medium), ("player", .medium),
            ("document", .medium), ("browser", .large), ("tallList", .small), ("somethingNew", nil),
        ]
        for (shape, size) in cases {
            let json = #"{"bundleIdentifier":"com.example.app","role":"around","shape":"\#(shape)"}"#
            let app = try JSONDecoder().decode(ZoneApp.self, from: Data(json.utf8))
            // A tall list is Small with the width and the height swapped.
            XCTAssertEqual(app, ZoneApp(bundleIdentifier: "com.example.app", role: .around, size: size,
                                        flipped: shape == "tallList" ? true : nil), shape)
        }
        // No shape and no size: nothing chosen. A size wins over a shape.
        XCTAssertEqual(try JSONDecoder().decode(ZoneApp.self, from: Data(#"{"bundleIdentifier":"a"}"#.utf8)),
                       ZoneApp(bundleIdentifier: "a"))
        XCTAssertEqual(try JSONDecoder().decode(ZoneApp.self, from: Data(#"{"bundleIdentifier":"a","size":"small","shape":"chat"}"#.utf8)).size,
                       .small)
    }

    func testANewSaveWritesTheSizeAndNotTheShape() throws {
        let data = try JSONEncoder().encode(ZoneApp(bundleIdentifier: "a", role: .main, size: .large))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains(#""size":"large""#), text)
        XCTAssertFalse(text.contains("shape"), text)
        let plain = String(decoding: try JSONEncoder().encode(ZoneApp(bundleIdentifier: "a")), as: UTF8.self)
        XCTAssertFalse(plain.contains("size") || plain.contains("shape") || plain.contains("role"), plain)
    }

    func testAWholeSavedSetupWithOldShapesLoads() throws {
        let suite = "ZoneColumnsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ArrangeSetup.plain)) as! [String: Any]
        var zones = object["zones"] as! [[String: Any]]
        let middle = zones.firstIndex { $0["id"] as? String == "middle" }!
        zones[middle]["apps"] = [["bundleIdentifier": "com.t3tools.t3code", "role": "main", "shape": "document"],
                                 ["bundleIdentifier": "com.example.newapp", "shape": "browser"]]
        object["zones"] = zones
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: ArrangeSetup.defaultsKey)
        let setup = ArrangeSetup.load(from: defaults)
        XCTAssertEqual(setup.zone(id: "middle")?.apps, [
            ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main, size: .medium),
            ZoneApp(bundleIdentifier: "com.example.newapp", size: .large),
        ])
    }

    // MARK: The planner uses the list order

    private func plan(_ list: [ZoneApp], windows: [AppInfo], area: CGRect, depths: [Int]? = nil,
                      mainSlots: Int = 1) -> [Int: CGRect] {
        var setup = S.mainSlots(mainSlots)
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].apps = list
        let scenario = Scenario(name: "columns", area: area, gap: 8, windows: S.windows(windows, in: area, depths: depths))
        let result = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: 8, setup: setup)
        return Dictionary(uniqueKeysWithValues: result.targets.map { ($0.id, $0.frame) })
    }

    /// Apps that no standard zone lists, so a list in the Middle zone is the only one that names them.
    private let a = S.app("com.example.a"), b = S.app("com.example.b"), c = S.app("com.example.c"), d = S.app("com.example.d")

    private func entry(_ info: AppInfo, _ role: AppRole) -> ZoneApp {
        ZoneApp(bundleIdentifier: info.bundleIdentifier!, role: role)
    }

    /// Oars go round the whole stack of boats, not the front boat alone (the owner's request of
    /// 6 December 2026): the oar at the top right is as far right as the one at the bottom right,
    /// and the oar at the bottom left as far left as the one at the top left, so each lies over
    /// the stack by the same share.
    func testOarsGoRoundTheWholeStack() {
        let e = S.app("com.example.e"), f = S.app("com.example.f")
        let area = CGRect(x: 0, y: 0, width: 6000, height: 4000)
        let frames = plan([entry(S.t3, .main), entry(S.butter, .main)] + [a, b, c, d, e, f].map { entry($0, .around) },
                          windows: [S.t3, S.butter, a, b, c, d, e, f], area: area)
        let stack = frames[0]!.union(frames[1]!)
        XCTAssertNotEqual(frames[0]!.minX, frames[1]!.minX, "the boats step across")
        // Clockwise from the top right: a top right, b right, c bottom right, d bottom left, e left, f top left.
        XCTAssertEqual(frames[2]!.maxX, frames[4]!.maxX, accuracy: 1)
        XCTAssertEqual(frames[5]!.minX, frames[7]!.minX, accuracy: 1)
        XCTAssertGreaterThan(frames[2]!.maxX, stack.maxX)
        XCTAssertLessThan(frames[5]!.minX, stack.minX)
    }

    /// The first listed main app is the highest of the stack, in front; the next is a step below it
    /// (and so on): the order of the list sets the order of the stack, whatever the windows' own order.
    func testTheMainStackFollowsTheListOrder() {
        let windows = [S.t3, S.butter, S.word]
        for depths in [[0, 1, 2], [2, 1, 0], [1, 2, 0]] {
            let forward = plan([entry(S.t3, .main), entry(S.butter, .main), entry(S.word, .main)], windows: windows,
                               area: S.large, depths: depths)
            XCTAssertLessThan(forward[0]!.minY, forward[1]!.minY, "\(depths)")
            XCTAssertLessThan(forward[1]!.minY, forward[2]!.minY, "\(depths)")
            let reversed = plan([entry(S.word, .main), entry(S.butter, .main), entry(S.t3, .main)], windows: windows,
                                area: S.large, depths: depths)
            XCTAssertGreaterThan(reversed[0]!.minY, reversed[1]!.minY, "\(depths)")
            XCTAssertGreaterThan(reversed[1]!.minY, reversed[2]!.minY, "\(depths)")
        }
    }

    /// The first listed around app takes the first place round the main windows (Start at), the
    /// next the next place, whatever the windows' own order. Start at top right, clockwise.
    func testTheAroundWindowsTakeTheirPlacesInTheListOrder() {
        let windows = [S.t3, a, b, c, d]
        for depths in [[0, 1, 2, 3, 4], [0, 4, 3, 2, 1], [4, 2, 0, 3, 1]] {
            for order in [[1, 2, 3, 4], [4, 3, 2, 1], [3, 1, 4, 2]] {
                let list = [entry(S.t3, .main)] + order.map { entry(windows[$0], .around) }
                let frames = plan(list, windows: windows, area: S.large, depths: depths)
                let hull = frames[0]!
                // The places in order: top right, right, bottom right, bottom left.
                let place: (CGRect) -> String = { frame in
                    let side = frame.midX > hull.midX ? "Right" : "Left"
                    // A corner window lies 70% over the main window, so its middle is a little above or below.
                    if abs(frame.midY - hull.midY) < hull.height / 40 { return side.lowercased() }
                    return (frame.midY < hull.midY ? "top" : "bottom") + side
                }
                XCTAssertEqual(order.map { place(frames[$0]!) }, ["topRight", "right", "bottomRight", "bottomLeft"],
                               "\(depths) \(order)")
            }
        }
    }

    /// Start at and Direction set where the round begins, and the list still sets who goes first.
    func testTheFirstAroundAppGoesToTheChosenStart() {
        var setup = ArrangeSetup.plain
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].layout = .mainAndAround(MainAndAround(start: .bottomLeft, direction: .anticlockwise))
        setup.zones[middle].apps = [entry(S.t3, .main), entry(b, .around), entry(a, .around)]
        let area = S.large
        let scenario = Scenario(name: "start", area: area, gap: 8, windows: S.windows([S.t3, a, b], in: area))
        let result = ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: area, gap: 8, setup: setup)
        let frames = Dictionary(uniqueKeysWithValues: result.targets.map { ($0.id, $0.frame) })
        let hull = frames[0]!
        // B (listed first) takes the bottom left; A takes the next place anticlockwise: bottom right.
        XCTAssertTrue(frames[2]!.midX < hull.midX && frames[2]!.midY > hull.midY)
        XCTAssertTrue(frames[1]!.midX > hull.midX && frames[1]!.midY > hull.midY)
    }

    /// With two main slots and two main apps the two middles take the around apps in turn, in the
    /// list's order: the first and the third go with the right main window, the second and the
    /// fourth with the left one, whatever the windows' own order.
    func testTwoMiddlesShareTheAroundAppsInTheListOrder() {
        let windows = [S.t3, S.butter, a, b, c, d]
        for depths in [[0, 1, 2, 3, 4, 5], [5, 4, 3, 2, 1, 0], [2, 5, 0, 3, 1, 4]] {
            let list = [entry(S.t3, .main), entry(S.butter, .main),
                        entry(c, .around), entry(a, .around), entry(d, .around), entry(b, .around)]
            let frames = plan(list, windows: windows, area: S.ultrawide, depths: depths, mainSlots: 2)
            let middle = S.ultrawide.midX
            XCTAssertGreaterThan(frames[0]!.midX, middle, "T3 Code, listed first, is the right main window")
            XCTAssertLessThan(frames[1]!.midX, middle)
            // C and D (first and third) are on the right; A and B on the left.
            XCTAssertGreaterThan(frames[4]!.midX, middle, "\(depths)")
            XCTAssertGreaterThan(frames[5]!.midX, middle, "\(depths)")
            XCTAssertLessThan(frames[2]!.midX, middle, "\(depths)")
            XCTAssertLessThan(frames[3]!.midX, middle, "\(depths)")
        }
    }

    /// The plan's frames and the window in front of each zone, with the Middle zone's values changed.
    private func stackPlan(firstBoat: FirstPlace = .top, front: Int? = nil,
                           boatOverlap: Double = Double(WindowLayout.boatOverlap),
                           windows: [AppInfo] = [S.t3, S.butter, S.word]) -> ArrangePlanner.Plan {
        var setup = ArrangeSetup.plain
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].apps = [entry(S.t3, .main), entry(S.butter, .main), entry(S.word, .main)]
        setup.zones[middle].layout = .mainAndAround(MainAndAround(firstBoat: firstBoat))
        setup.overlaps = Overlaps(boats: boatOverlap, oars: Overlaps.standard.oars, diagonal: Overlaps.standard.diagonal)
        let scenario = Scenario(name: "stack", area: S.large, gap: 8,
                                windows: S.windows(windows, in: S.large, depths: Array(windows.indices)))
        return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: S.large, gap: 8,
                                   setup: setup, front: front)
    }

    /// Boat or oar for other apps (`ArrangeSetup.otherAppsRole`): it decides for an app that no
    /// zone lists, in the planner and in the menus alike; a listed app keeps its own role.
    func testTheRoleForOtherApps() {
        var setup = ArrangeSetup.plain
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].apps = [entry(S.t3, .main)]
        func role(_ info: AppInfo, _ setup: ArrangeSetup) -> (planned: Bool, shown: AppRole) {
            let facts = PlanApp(info: info, zones: AppZones(setup: setup), screen: S.large.size)
            let model = ZoneEditorModel(setup: setup, selectedID: nil)
            return (facts.isHull, model.role(of: info.bundleIdentifier!, in: facts.zone, info: info))
        }
        // Oar by default, also for an app of the large kind (no Automatic choice any more).
        XCTAssertFalse(role(S.unknown, setup).planned)
        XCTAssertEqual(role(S.unknown, setup).shown, .around)
        XCTAssertFalse(role(S.butter, setup).planned)
        XCTAssertEqual(role(S.butter, setup).shown, .around)
        setup.otherAppsRole = .main
        XCTAssertTrue(role(S.unknown, setup).planned)
        XCTAssertEqual(role(S.unknown, setup).shown, .main)
        setup.otherAppsRole = .around
        XCTAssertFalse(role(S.unknown, setup).planned)
        // An unlisted oar can still be the boat of a middle with no boat (the window in front).
        XCTAssertFalse(PlanApp(info: S.unknown, zones: AppZones(setup: setup), screen: S.large.size).neverHull)
        // A listed boat stays a boat.
        XCTAssertTrue(role(S.t3, setup).planned)
        XCTAssertEqual(role(S.t3, setup).shown, .main)
        // Saved and read back; Oar is the default, so it is saved as no choice.
        setup.otherAppsRole = .main
        let data = try! JSONEncoder().encode(setup)
        XCTAssertEqual(try! JSONDecoder().decode(ArrangeSetup.self, from: data).otherAppsRole, .main)
        setup.otherAppsRole = .around
        XCTAssertNil(setup.normalized().otherAppsRole)
    }

    /// The plan gives each zone's windows back to front as the arrange leaves them (the preview
    /// draws them in this order): every window once, the oars behind the boats, and Boat 1 in front.
    func testTheStacksGiveTheOrderAfterTheArrange() {
        let windows = [S.t3, S.butter, S.word, S.unknown, S.unknown]
        let plan = stackPlan(windows: windows)
        let stack = plan.stacks.first { $0.zone == "middle" }!.ids
        XCTAssertEqual(Set(stack), Set(plan.targets.filter { $0.zone == "middle" }.map(\.id)))
        XCTAssertEqual(stack.count, Set(stack).count)
        let role = Dictionary(uniqueKeysWithValues: plan.targets.map { ($0.id, $0) })
        let firstBoat = stack.firstIndex { role[$0]?.role == .main }!
        XCTAssertTrue(stack[..<firstBoat].allSatisfy { role[$0]?.role == .around })
        XCTAssertTrue(stack[firstBoat...].allSatisfy { role[$0]?.role == .main })
        XCTAssertEqual(role[stack.last!]?.order, 0, "Boat 1 is in front")
    }

    /// A window at a corner of the boats lies over the whole stack by the Overlap share, also at
    /// the corners that the diagonal stack leaves empty (the owner's request of 6 December 2026:
    /// the oars go round the whole stack, not round one boat).
    func testTheOverlapIsTheSameAtEveryCornerOfTheStack() {
        // Three boats, then four windows round them: top right, right, bottom right, bottom left.
        let windows = [S.t3, S.butter, S.word, S.unknown, S.unknown, S.unknown, S.unknown]
        let all = frames(stackPlan(windows: windows))
        let stack = (0...2).compactMap { all[$0] }.reduce(CGRect.null) { $0.union($1) }
        for oar in [3, 6] {
            let frame = all[oar]!, over = stack.intersection(frame)
            let each = WindowLayout.shareEachWay(hiding: WindowLayout.overlap)
            XCTAssertEqual(over.width / frame.width, each, accuracy: 0.01, "window \(oar) across")
            XCTAssertEqual(over.height / frame.height, each, accuracy: 0.01, "window \(oar) down")
        }
    }

    /// Each boat lies Boat overlap over the boat before it: the rest of its height and of its
    /// width shows (the owner's request). The default is 90%, as Diagonal overlap.
    func testTheBoatOverlapSetsTheStep() {
        XCTAssertEqual(WindowLayout.boatOverlap, 0.9)
        XCTAssertEqual(MainAndAround().boatOverlap, 0.9, accuracy: 0.0001)
        for overlap in [0.95, 0.9, 0.8, 0.7] {
            let boats = frames(stackPlan(boatOverlap: overlap))
            let first = boats[0]!, second = boats[1]!, third = boats[2]!
            // Each boat hides the Overlap share of the area of the one behind it: the square root
            // each way.
            let each = overlap.squareRoot()
            XCTAssertEqual(second.minY - first.minY, (first.height * (1 - each)).rounded(), accuracy: 1, "\(overlap) down")
            XCTAssertEqual(third.minY - second.minY, second.minY - first.minY, accuracy: 1, "\(overlap) even")
            XCTAssertEqual(second.minX - first.minX, (first.width * (1 - each)).rounded(), accuracy: 1, "\(overlap) across")
        }
    }

    private func frames(_ plan: ArrangePlanner.Plan) -> [Int: CGRect] {
        Dictionary(uniqueKeysWithValues: plan.targets.map { ($0.id, $0.frame) })
    }

    /// Every stack is diagonal: each next boat a step down and to the right. First boat at the
    /// top: the first is highest, each next one lower. At the bottom: the first is lowest, each
    /// next one higher. The first boat is always in front (raised last).
    func testTheFirstBoatChoices() {
        let top = frames(stackPlan())
        XCTAssertLessThan(top[0]!.minX, top[1]!.minX)
        XCTAssertLessThan(top[1]!.minX, top[2]!.minX)
        XCTAssertLessThan(top[0]!.minY, top[1]!.minY)
        XCTAssertLessThan(top[1]!.minY, top[2]!.minY)
        let bottom = frames(stackPlan(firstBoat: .bottom))
        XCTAssertGreaterThan(bottom[0]!.minY, bottom[1]!.minY)
        XCTAssertGreaterThan(bottom[1]!.minY, bottom[2]!.minY)
        XCTAssertGreaterThan(bottom[0]!.minX, bottom[1]!.minX)
        for plan in [stackPlan(), stackPlan(firstBoat: .bottom)] {
            let boat1 = plan.targets.first { $0.role == .main && $0.order == 0 }
            XCTAssertEqual(boat1?.id, 0, "T3 Code, first in the list, is Boat 1")
            if let group = plan.raiseGroups.first(where: { $0.zone == "middle" }) {
                XCTAssertEqual(group.ids.last, 0, "Boat 1 is raised last, so in front")
            }
        }
    }

    /// A Diagonal zone's sort order (Window sort order): at the bottom (the default, as before) the
    /// first listed app is lowest, each next one higher; at the top it is highest, each next one
    /// lower. Either way the first is in front (raised last) and is place 1.
    func testTheDiagonalSortOrder() {
        func plan(_ first: FirstPlace) -> ArrangePlanner.Plan {
            var setup = ArrangeSetup.plain
            let corner = setup.zones.firstIndex { $0.id == "bottomRight" }!
            XCTAssertEqual(setup.zones[corner].firstPlace, .bottom)
            setup.zones[corner].firstPlace = first
            let windows = [S.messages, S.messenger, S.signal]
            let scenario = Scenario(name: "diagonal order", area: S.large, gap: 8,
                                    windows: S.windows(windows, in: S.large, depths: Array(windows.indices)))
            return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: S.large, gap: 8,
                                       setup: setup, front: nil)
        }
        let bottom = frames(plan(.bottom))
        XCTAssertGreaterThan(bottom[0]!.minY, bottom[1]!.minY)
        XCTAssertGreaterThan(bottom[1]!.minY, bottom[2]!.minY)
        let top = frames(plan(.top))
        XCTAssertLessThan(top[0]!.minY, top[1]!.minY)
        XCTAssertLessThan(top[1]!.minY, top[2]!.minY)
        for each in [plan(.bottom), plan(.top)] {
            XCTAssertEqual(each.targets.first { $0.order == 0 }?.id, 0, "Messages, first in the list, is 1")
            if let group = each.raiseGroups.first(where: { $0.zone == "bottomRight" }) {
                XCTAssertEqual(group.ids.last, 0, "the first is raised last, so in front")
            }
        }
    }

    /// The window in use does not change any place: the list's order alone sets them (the owner's
    /// request of 5 December 2026). Word, third in the list, stays the third boat when it is in
    /// use, and an oar in use keeps its place.
    func testTheWindowInUseKeepsItsPlace() {
        let plain = stackPlan()
        XCTAssertEqual(plain.targets.first { $0.role == .main && $0.order == 0 }?.id, 0)
        for front in [0, 1, 2] {
            XCTAssertEqual(frames(stackPlan(front: front)), frames(plain), "window \(front) in use")
        }
        let windows = [S.t3, S.butter, S.word, S.finder]
        XCTAssertEqual(frames(stackPlan(front: 3, windows: windows)), frames(stackPlan(windows: windows)))
    }

    /// Apps that were never placed come after the placed ones: round the main windows they take the
    /// places the placed apps leave, and in the stack they sit behind the placed main apps.
    func testUnplacedAppsComeAfterThePlacedOnes() {
        let windows = [S.t3, S.butter, a, b]
        let frames = plan([entry(S.t3, .main), entry(b, .around)], windows: windows, area: S.large, depths: [0, 1, 2, 3])
        let hull = frames[0]!
        // B is placed: first place, top right.
        XCTAssertTrue(frames[3]!.midX > hull.midX && frames[3]!.midY < hull.midY)
        // Butter Paper is unplaced, so an oar: not on the first place either.
        XCTAssertFalse(frames[1]!.maxX > hull.maxX && frames[1]!.minY < hull.minY)
        // A is unplaced: not on the first place (the top right corner).
        XCTAssertFalse(frames[2]!.maxX > hull.maxX && frames[2]!.minY < hull.minY)
    }

    /// A boat stack that does not fit its room takes smaller steps and keeps the boats' size (the
    /// owner's report: on a laptop the boats jumped). T3 Code at 788 high and a second boat at 80%
    /// need 871 points; the laptop has 860.
    func testABoatStackThatDoesNotFitTakesSmallerSteps() {
        let inner = CGRect(x: 0, y: 41, width: 1496, height: 860)
        let boat = CGSize(width: 1260, height: 788)
        let step = WindowLayout.boatStep(for: boat, overlap: 0.8)
        XCTAssertEqual(step.height, 83)
        XCTAssertEqual(WindowLayout.fitting(step, boat: boat, count: 2, in: inner).height, 72)
        // A stack that fits keeps its step.
        XCTAssertEqual(WindowLayout.fitting(step, boat: boat, count: 2, in: inner.insetBy(dx: 0, dy: -100)).height, 83)
        // Never less than a title bar's height, and never more than asked.
        XCTAssertEqual(WindowLayout.fitting(step, boat: boat, count: 6, in: inner).height, WindowLayout.leastBoatStep)
        XCTAssertEqual(WindowLayout.fitting(CGSize(width: 0, height: 10), boat: boat, count: 6, in: inner).height, 10)
    }
}
