import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The order of the apps in a zone's list in the Zones window: the placed apps in list order, then
/// the apps with a window open now in the live preview's order, then all the others by name.
final class OpenAppOrderTests: XCTestCase {
    private typealias S = Sample
    private let screen = ZoneSample.sampleScreen

    private func window(_ info: AppInfo, _ name: String) -> OpenWindow { OpenWindow(app: info, name: name) }
    private func app(_ info: AppInfo, _ name: String) -> InstalledApp { InstalledApp(name: name, info: info) }

    private var model: ZoneEditorModel { ZoneEditorModel(setup: .standard, selectedID: "middle") }

    /// Middle's apps by name: Claude, Finder, Other, T3 Code (listed main), Word (main by itself), Zebra.
    private var installed: [InstalledApp] {
        [app(S.claude, "Claude"), app(S.finder, "Finder"), app(S.other, "Other"), app(S.t3, "T3 Code"),
         app(S.word, "Word"), app(S.unknown, "Zebra")]
    }

    // MARK: The three groups

    func testOpenAppsFollowThePlacedOnesInThePreviewsOrderAndTheRestComeByName() {
        // The open windows take the first places front to back: Claude Around 1, Zebra Around 2 and
        // Finder Around 3 (T3 Code is the main window).
        let open = [window(S.t3, "T3 Code"), window(S.claude, "Claude"), window(S.unknown, "Zebra"),
                    window(S.finder, "Finder")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        let columns = model.columns(in: "middle", installed: installed, openRanks: ranks)
        XCTAssertEqual(columns.main, ["com.t3tools.t3code", "com.microsoft.Word"], "T3 Code is placed; Word is not open")
        XCTAssertEqual(columns.around, ["com.anthropic.claudefordesktop", "com.example.unknown", "com.apple.finder",
                                        "com.example.other"],
                       "open apps by Around 1, 2, 3, then the closed app")
        XCTAssertEqual(columns.placedMain, 1)
        XCTAssertEqual(columns.placedAround, 0)
    }

    func testTheOpenOrderIsTheOrderOfTheAroundLabelsOfTheSamePlan() throws {
        let open = [window(S.t3, "T3 Code"), window(S.finder, "Finder"), window(S.unknown, "Zebra"),
                    window(S.claude, "Claude")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        let sample = LiveSample.make(setup: .standard, screen: screen, windows: open, zone: "middle")
        let block = try XCTUnwrap(sample.blocks.first { $0.zone.id == "middle" })
        let byLabel = block.items.filter { $0.label.role == .around }.sorted { $0.label.number < $1.label.number }
            .compactMap { $0.bundleIdentifier }
        let rows = model.columns(in: "middle", installed: installed, openRanks: ranks).around
        XCTAssertEqual(Array(rows.prefix(byLabel.count)), byLabel)
    }

    func testAPlacedAppThatIsOpenStaysInTheFirstGroupOnly() {
        var model = model
        model.moveAppToColumn("com.apple.finder", role: .around, before: 0, in: "middle", installed: installed)
        let open = [window(S.t3, "T3 Code"), window(S.claude, "Claude"), window(S.finder, "Finder")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        let around = model.columns(in: "middle", installed: installed, openRanks: ranks).around
        XCTAssertEqual(around.first, "com.apple.finder", "placed: first, whatever the preview says")
        XCTAssertEqual(around.filter { $0 == "com.apple.finder" }.count, 1)
        XCTAssertEqual(around, ["com.apple.finder", "com.anthropic.claudefordesktop", "com.example.other",
                                "com.example.unknown"])
    }

    func testWithNoOpenWindowTheOrderIsAsBefore() {
        let model = model
        XCTAssertEqual(model.openRanks(in: "middle", windows: [], screen: screen), [:])
        XCTAssertEqual(model.columns(in: "middle", installed: installed, openRanks: [:]),
                       model.columns(in: "middle", installed: installed))
        XCTAssertEqual(model.columns(in: "middle", installed: installed).around,
                       ["com.anthropic.claudefordesktop", "com.apple.finder", "com.example.other", "com.example.unknown"],
                       "by name")
    }

    func testAnOpenAppOfAnotherZoneHasNoRankHere() {
        let open = [window(S.t3, "T3 Code"), window(S.ardia, "Ardia"), window(S.mail, "Mail")]
        XCTAssertEqual(model.openRanks(in: "middle", windows: open, screen: screen).keys.sorted(),
                       ["com.t3tools.t3code"])
    }

    func testAnAppWithTwoWindowsTakesItsFirstPlace() {
        let open = [window(S.t3, "T3 Code"), window(S.finder, "Finder"), window(S.claude, "Claude"),
                    window(S.finder, "Finder")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        // Front to back: Finder Around 1, Claude Around 2, Finder again Around 3.
        XCTAssertEqual(ranks["com.apple.finder"], 1)
        XCTAssertEqual(ranks["com.anthropic.claudefordesktop"], 2)
        XCTAssertEqual(ranks.count, 3, "T3 Code, Finder and Claude; no placeholder")
    }

    func testAPlainListOrdersOpenAppsAfterThePlacedOnes() {
        // Bottom right lists Messages, Messenger, WhatsApp and Signal; two other chat apps are not listed.
        let chatB = S.app("com.example.chatb", "public.app-category.social-networking")
        let chatC = S.app("com.example.chatc", "public.app-category.social-networking")
        let apps = [app(S.messages, "Messages"), app(chatB, "Bbb"), app(chatC, "Ccc"), app(S.whatsapp, "WhatsApp")]
        let model = ZoneEditorModel(setup: .standard, selectedID: "bottomRight")
        let open = [window(chatC, "Ccc"), window(S.whatsapp, "WhatsApp")]
        let ranks = model.openRanks(in: "bottomRight", windows: open, screen: screen)
        let rows = model.appIdentifiers(in: "bottomRight", installed: apps, openRanks: ranks)
        let placed = model.setup.zone(id: "bottomRight")?.apps.map(\.bundleIdentifier) ?? []
        XCTAssertEqual(Array(rows.prefix(placed.count)), placed, "the placed apps, in their order")
        XCTAssertEqual(Array(rows.dropFirst(placed.count)), ["com.example.chatc", "com.example.chatb"],
                       "open Ccc, then closed Bbb; the open, placed WhatsApp is not repeated")
        XCTAssertEqual(rows.count, Set(rows).count)
    }

    // MARK: The pure function

    func testOrderedPutsRankedAppsFirstByRankAndKeepsTheRestInTheirOrder() {
        let a = app(S.claude, "A"), b = app(S.finder, "B"), c = app(S.other, "C"), d = app(S.unknown, "D")
        let ranks = [d.id.lowercased(): 1, b.id.lowercased(): 2]
        XCTAssertEqual(ZoneEditorModel.ordered([a, b, c, d], openRanks: ranks).map(\.name), ["D", "B", "A", "C"])
        XCTAssertEqual(ZoneEditorModel.ordered([a, b, c, d], openRanks: [:]).map(\.name), ["A", "B", "C", "D"])
        let tied = [a.id.lowercased(): 1, c.id.lowercased(): 1]
        XCTAssertEqual(ZoneEditorModel.ordered([a, b, c, d], openRanks: tied).map(\.name), ["A", "C", "B", "D"],
                       "equal ranks keep their order")
    }

    // MARK: Drag and drop with the open order

    func testADropCountsOnlyThePlacedAppsAboveIt() {
        var model = model
        let open = [window(S.t3, "T3 Code"), window(S.claude, "Claude"), window(S.finder, "Finder")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        // Around: Claude, Finder (open), Other, Zebra. A drop of Zebra before row 2 puts it before every
        // other placed app, since no app of the column is placed.
        model.moveAppToColumn("com.example.unknown", role: .around, before: 2, in: "middle",
                              installed: installed, openRanks: ranks)
        let listed = model.setup.zone(id: "middle")?.apps.map(\.bundleIdentifier)
        XCTAssertEqual(listed, ["com.t3tools.t3code", "com.example.unknown"])
        let columns = model.columns(in: "middle", installed: installed, openRanks: ranks)
        XCTAssertEqual(columns.around.first, "com.example.unknown", "now placed: first")
        XCTAssertEqual(columns.placedAround, 1)
        XCTAssertEqual(model.setup, model.setup.normalized())
    }

    func testADropOfAnAppWhereItIsChangesNothingWithTheOpenOrder() {
        var model = model
        let open = [window(S.t3, "T3 Code"), window(S.claude, "Claude"), window(S.finder, "Finder")]
        let ranks = model.openRanks(in: "middle", windows: open, screen: screen)
        let before = model.setup
        // Finder is the second row of Around (after open Claude): dropping it before itself or after.
        model.moveAppToColumn("com.apple.finder", role: .around, before: 1, in: "middle",
                              installed: installed, openRanks: ranks)
        model.moveAppToColumn("com.apple.finder", role: .around, before: 2, in: "middle",
                              installed: installed, openRanks: ranks)
        XCTAssertEqual(model.setup, before)
    }

    func testARowDragInAPlainListUsesTheRowsAsShown() {
        let chatB = S.app("com.example.chatb", "public.app-category.social-networking")
        let chatC = S.app("com.example.chatc", "public.app-category.social-networking")
        let apps = [app(chatB, "Bbb"), app(chatC, "Ccc")]
        var model = ZoneEditorModel(setup: .standard, selectedID: "bottomRight")
        let ranks = model.openRanks(in: "bottomRight", windows: [window(chatC, "Ccc")], screen: screen)
        let rows = model.appIdentifiers(in: "bottomRight", installed: apps, openRanks: ranks)
        XCTAssertEqual(Array(rows.suffix(2)), ["com.example.chatc", "com.example.chatb"])
        // Drag the open app (shown first of the two) to the very top: it is listed first.
        model.moveAppRow(from: rows.count - 2, to: 0, in: "bottomRight", installed: apps, openRanks: ranks)
        XCTAssertEqual(model.setup.zone(id: "bottomRight")?.apps.first?.bundleIdentifier, "com.example.chatc")
    }
}

/// The apps that are not placed and not open come by the date the person last opened them.
final class RecentUseOrderTests: XCTestCase {
    private typealias S = Sample

    func testAppsOpenedMostRecentlyComeFirstAndAppsWithNoRecordComeLastByName() {
        let now = Date()
        let apps = [InstalledApp(name: "Claude", info: S.claude, lastUsed: now.addingTimeInterval(-86_400)),
                    InstalledApp(name: "Finder", info: S.finder, lastUsed: now),
                    InstalledApp(name: "Zebra", info: S.unknown),
                    InstalledApp(name: "Other", info: S.other)]
        let model = ZoneEditorModel(setup: .standard, selectedID: "middle")
        XCTAssertEqual(model.columns(in: "middle", installed: apps).around,
                       ["com.apple.finder", "com.anthropic.claudefordesktop", "com.example.other", "com.example.unknown"])
    }

    func testAnOpenAppStillComesBeforeAnAppOpenedMoreRecently() {
        let apps = [InstalledApp(name: "Claude", info: S.claude, lastUsed: .distantPast),
                    InstalledApp(name: "Finder", info: S.finder, lastUsed: Date())]
        let ranks = ["com.anthropic.claudefordesktop": 1]
        XCTAssertEqual(ZoneEditorModel.ordered(apps.sorted(by: InstalledApp.byRecentUse), openRanks: ranks).map(\.name),
                       ["Claude", "Finder"])
    }
}
