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

    private func model() -> ZoneEditorModel { ZoneEditorModel(setup: .standard, selectedID: "middle") }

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
        XCTAssertEqual(columns.main, ["com.t3tools.t3code", "com.microsoft.Word"], "T3 Code is placed, Word is not")
        XCTAssertEqual(columns.placedMain, 1)
        XCTAssertEqual(columns.around, ["com.apple.finder", "com.example.unknown"], "by name")
        XCTAssertEqual(columns.placedAround, 0)
    }

    func testAListedAppWithNoRoleIsInItsUsualColumnInTheListOrder() {
        var model = model()
        model.addApp("com.microsoft.Word", to: "middle", at: 0)
        model.addApp("com.example.unknown", to: "middle")
        let columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.microsoft.Word", "com.t3tools.t3code"])
        XCTAssertEqual(columns.placedMain, 2)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder"])
        XCTAssertEqual(columns.placedAround, 1)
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
        // Word is unplaced: a drop before its own row, or at the end of the column, places nothing.
        let before = model.setup
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 1, in: "middle", installed: apps)
        model.moveAppToColumn("com.microsoft.Word", role: .main, before: 2, in: "middle", installed: apps)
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
        XCTAssertEqual(columns.main, ["com.apple.finder", "com.t3tools.t3code", "com.microsoft.Word"])
        XCTAssertEqual(columns.around, ["com.example.unknown"])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.apple.finder", role: .main))

        // T3 Code goes from Main to Around, at the top.
        model.moveAppToColumn("com.t3tools.t3code", role: .around, before: 0, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.main, ["com.apple.finder", "com.microsoft.Word"])
        XCTAssertEqual(columns.around, ["com.t3tools.t3code", "com.example.unknown"])

        // The unknown app goes to the top of Around, before T3 Code.
        model.moveAppToColumn("com.example.unknown", role: .around, before: 0, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.t3tools.t3code"])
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
                       ["com.example.other", "com.example.beta", "com.apple.finder", "com.example.unknown"])
        model.moveAppToColumn("com.example.unknown", role: .around, before: 0, in: "middle", installed: apps)
        var columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.example.other", "com.example.beta", "com.apple.finder"])
        XCTAssertEqual(columns.placedAround, 1)
        // Finder dropped before Alpha (an unplaced row): only Zebra is placed above, so it goes after Zebra.
        model.moveAppToColumn("com.apple.finder", role: .around, before: 1, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder", "com.example.other", "com.example.beta"])
        XCTAssertEqual(columns.placedAround, 2)
        // Alpha dropped at the very end of the column goes after the last placed app, not at the end.
        model.moveAppToColumn("com.example.other", role: .around, before: 4, in: "middle", installed: apps)
        columns = model.columns(in: "middle", installed: apps)
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder", "com.example.other", "com.example.beta"])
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
        XCTAssertEqual(columns.around, ["com.example.unknown", "com.apple.finder"], "placed first, still Around")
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

    func testAChosenSizeReplacesTheAppsOwnSizeAndKeepsItsLeastWidth() {
        let reference = AppProfiles.referenceArea
        // Messages at Extra large is a browser's size; its own (chat) is smaller.
        let own = AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, screen: reference)
        let chosen = AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, chosen: .extraLarge, screen: reference)
        XCTAssertEqual(chosen, ZoneWindowSize.extraLarge.rule.size(on: reference))
        XCTAssertGreaterThan(chosen.width, own.width)
        // The same choice is smaller on a laptop: it scales with the screen.
        XCTAssertLessThan(AppProfiles.size(for: S.messages, otherAppsSize: .extraSmall, chosen: .extraLarge,
                                           screen: AppProfiles.compactArea).width, chosen.width)
        // Extra small never goes under what the app needs to show its panes (Mail: 914).
        XCTAssertGreaterThanOrEqual(AppProfiles.size(for: S.mail, otherAppsSize: .medium, chosen: .extraSmall,
                                                     screen: AppProfiles.compactArea).width, 914)
    }

    // MARK: Old saved values

    func testAnOldShapeBecomesTheNearestSize() throws {
        let cases: [(String, ZoneWindowSize?)] = [
            ("chat", .extraSmall), ("threePanes", .medium), ("player", .medium),
            ("document", .medium), ("browser", .large), ("tallList", .tall), ("somethingNew", nil),
        ]
        for (shape, size) in cases {
            let json = #"{"bundleIdentifier":"com.example.app","role":"around","shape":"\#(shape)"}"#
            let app = try JSONDecoder().decode(ZoneApp.self, from: Data(json.utf8))
            XCTAssertEqual(app, ZoneApp(bundleIdentifier: "com.example.app", role: .around, size: size), shape)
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
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ArrangeSetup.standard)) as! [String: Any]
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
        var setup = ArrangeSetup.standard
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
    private func stackPlan(stack: BoatStack = .straightDown, firstBoat: FirstPlace = .top, front: Int? = nil,
                           windows: [AppInfo] = [S.t3, S.butter, S.word]) -> ArrangePlanner.Plan {
        var setup = ArrangeSetup.standard
        let middle = setup.zones.firstIndex { $0.id == "middle" }!
        setup.zones[middle].apps = [entry(S.t3, .main), entry(S.butter, .main), entry(S.word, .main)]
        setup.zones[middle].layout = .mainAndAround(MainAndAround(stack: stack, firstBoat: firstBoat))
        let scenario = Scenario(name: "stack", area: S.large, gap: 8,
                                windows: S.windows(windows, in: S.large, depths: Array(windows.indices)))
        return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: setup), area: S.large, gap: 8,
                                   setup: setup, front: front)
    }

    /// A window at a corner of the boats lies over a boat by the Overlap share of its width, in a
    /// straight stack and in a diagonal one (the owner's report: the diagonal one showed less).
    func testTheOverlapIsTheSameInAStraightAndADiagonalStack() {
        // Three boats, then four windows round them: top right, right, bottom right, bottom left.
        let windows = [S.t3, S.butter, S.word, S.unknown, S.unknown, S.unknown, S.unknown]
        for stack in [BoatStack.straightDown, .diagonal] {
            let all = frames(stackPlan(stack: stack, windows: windows))
            let boats = (0...2).compactMap { all[$0] }
            // The top right window against the highest boat, the bottom left one against the lowest:
            // the same share across and down, so as much shows beside the boat as above or below it.
            let highest = boats.min { $0.minY < $1.minY }!, lowest = boats.max { $0.maxY < $1.maxY }!
            for (oar, boat) in [(3, highest), (6, lowest)] {
                let frame = all[oar]!, over = boat.intersection(frame)
                XCTAssertEqual(over.width / frame.width, WindowLayout.overlap, accuracy: 0.01, "\(stack) window \(oar) across")
                XCTAssertEqual(over.height / frame.height, WindowLayout.overlap, accuracy: 0.01, "\(stack) window \(oar) down")
            }
        }
    }

    private func frames(_ plan: ArrangePlanner.Plan) -> [Int: CGRect] {
        Dictionary(uniqueKeysWithValues: plan.targets.map { ($0.id, $0.frame) })
    }

    /// Straight down: the boats share their left edge, each next one a step lower. Diagonal: each
    /// next one also a step to the right. At the bottom: the first is lowest, each next one higher.
    /// The first boat is always in front (raised last).
    func testTheStackChoices() {
        let straight = frames(stackPlan())
        XCTAssertEqual(straight[0]!.minX, straight[1]!.minX)
        XCTAssertLessThan(straight[0]!.minY, straight[1]!.minY)
        XCTAssertLessThan(straight[1]!.minY, straight[2]!.minY)
        let diagonal = frames(stackPlan(stack: .diagonal))
        XCTAssertLessThan(diagonal[0]!.minX, diagonal[1]!.minX)
        XCTAssertLessThan(diagonal[1]!.minX, diagonal[2]!.minX)
        XCTAssertLessThan(diagonal[0]!.minY, diagonal[1]!.minY)
        let bottom = frames(stackPlan(firstBoat: .bottom))
        XCTAssertGreaterThan(bottom[0]!.minY, bottom[1]!.minY)
        XCTAssertGreaterThan(bottom[1]!.minY, bottom[2]!.minY)
        for plan in [stackPlan(), stackPlan(stack: .diagonal), stackPlan(firstBoat: .bottom)] {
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
            var setup = ArrangeSetup.standard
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

    /// The window in use takes the first place of its zone for that arrange only: Word, third in
    /// the list, becomes Boat 1 at the top when it is in use. The setup does not change.
    func testTheWindowInUseIsFirstForThatArrange() {
        let plan = stackPlan(front: 2)
        XCTAssertEqual(plan.targets.first { $0.role == .main && $0.order == 0 }?.id, 2)
        let all = frames(plan)
        XCTAssertLessThan(all[2]!.minY, all[0]!.minY)
        XCTAssertLessThan(all[0]!.minY, all[1]!.minY, "the others keep the list's order behind it")
        // With no window in use, the list's order again.
        XCTAssertEqual(stackPlan().targets.first { $0.role == .main && $0.order == 0 }?.id, 0)
        // An oar in use takes the first oar place.
        let withOar = stackPlan(front: 3, windows: [S.t3, S.butter, S.word, S.finder])
        let oar = withOar.targets.first { $0.id == 3 }
        XCTAssertEqual(oar?.role, .around)
        XCTAssertEqual(oar?.order, 0)
    }

    /// Apps that were never placed come after the placed ones: round the main windows they take the
    /// places the placed apps leave, and in the stack they sit behind the placed main apps.
    func testUnplacedAppsComeAfterThePlacedOnes() {
        let windows = [S.t3, S.butter, a, b]
        let frames = plan([entry(S.t3, .main), entry(b, .around)], windows: windows, area: S.large, depths: [0, 1, 2, 3])
        let hull = frames[0]!
        // B is placed: first place, top right.
        XCTAssertTrue(frames[3]!.midX > hull.midX && frames[3]!.midY < hull.midY)
        // Butter Paper is unplaced: behind T3 Code in the stack, so lower down.
        XCTAssertGreaterThan(frames[1]!.minY, frames[0]!.minY)
        // A is unplaced: not on the first place (the top right corner).
        XCTAssertFalse(frames[2]!.maxX > hull.maxX && frames[2]!.minY < hull.minY)
    }
}
