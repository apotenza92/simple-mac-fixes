import CoreGraphics
import XCTest
@testable import ArrangeWindowsFeature

/// The edits of the Zones window, with no AppKit: each one, the rules that hold after it, and the
/// words of the delete question.
final class ZoneEditorModelTests: XCTestCase {
    private func model(selected: Zone.ID? = nil) -> ZoneEditorModel {
        ZoneEditorModel(setup: .standard, selectedID: selected)
    }

    private func installed(_ id: String, name: String? = nil, category: String? = nil,
                           browser: Bool = false) -> InstalledApp {
        InstalledApp(name: name ?? id, info: AppInfo(bundleIdentifier: id, category: category, isBrowser: browser))
    }

    /// The rules of `normalized()`: nothing to repair after an edit.
    private func assertValid(_ model: ZoneEditorModel, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(model.setup, model.setup.normalized(), file: file, line: line)
        XCTAssertEqual(model.setup.zones.filter { $0.takes.contains(.other) }.count, 1, file: file, line: line)
        XCTAssertTrue(model.setup.zones.contains { $0.id == model.selectedID }, file: file, line: line)
    }

    // MARK: Choosing

    func testOpensOnTheZoneChosenOrTheFirst() {
        XCTAssertEqual(model().selectedID, "topLeft")
        XCTAssertEqual(model(selected: "bottomRight").selectedID, "bottomRight")
        XCTAssertEqual(model(selected: "gone").selectedID, "topLeft")
    }

    func testSelectIgnoresAZoneThatDoesNotExist() {
        var model = model()
        model.select("middle")
        model.select("nothing")
        XCTAssertEqual(model.selectedID, "middle")
    }

    // MARK: Adding

    // MARK: Deleting

    // MARK: The delete question (design 4.3)

    // MARK: Moving and renaming

    func testRenameTrimsAndRefusesAnEmptyName() {
        var model = model()
        model.rename(id: "topLeft", to: "  Browsers  ")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name, "Browsers")
        model.rename(id: "topLeft", to: "   ")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name, "Browsers")
        model.rename(id: "topLeft", to: String(repeating: "x", count: 100))
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name.count, ZoneEditorModel.longestName)
    }

    /// The window shows neither Room nor Size for other apps. Every zone has the whole screen
    /// and one size for other apps, Medium (the owner's request: each place had its own before).
    func testTheSizeForOtherAppsIsThePersonsChoiceInEveryZone() throws {
        var model = model()
        XCTAssertNil(model.setup.otherAppsSize)
        model.setOtherAppsSize(.large)
        XCTAssertEqual(model.setup.otherAppsSize, .large)
        for zone in model.setup.zones {
            XCTAssertEqual(zone.otherAppsSize, .large, zone.id)
            XCTAssertEqual(model.shownSize(of: "com.example.plain", in: zone.id, info: nil), .large, zone.id)
        }
        // It stays through a save and a load.
        let loaded = try JSONDecoder().decode(ArrangeSetup.self, from: JSONEncoder().encode(model.setup)).normalized()
        XCTAssertEqual(loaded, model.setup)
        // The built-in size is saved as no choice.
        model.setOtherAppsSize(.usual)
        XCTAssertEqual(model.setup, .standard)
    }

    func testAKindOfDisplayIsFoundFromItsUsableArea() {
        // The laptop's own screen is a laptop, whatever its size.
        XCTAssertEqual(ScreenKind(size: CGSize(width: 1470, height: 956), isBuiltIn: true), .laptop)
        XCTAssertEqual(ScreenKind(size: CGSize(width: 2056, height: 1329), isBuiltIn: true), .laptop)
        // Any other screen goes by its shape.
        XCTAssertEqual(ScreenKind(size: CGSize(width: 1280, height: 720), isBuiltIn: false), .large)
        XCTAssertEqual(ScreenKind(size: CGSize(width: 1920, height: 1080), isBuiltIn: false), .large)
        XCTAssertEqual(ScreenKind(size: CGSize(width: 2560, height: 1440), isBuiltIn: false), .large)
        XCTAssertEqual(ScreenKind(size: CGSize(width: 3440, height: 1440), isBuiltIn: false), .veryWide)
        XCTAssertEqual(ScreenKind(size: CGSize(width: 5120, height: 1440), isBuiltIn: false), .veryWide)
    }

    func testAKindOfDisplayHasItsOwnBoatSettings() throws {
        var model = model()
        model.screenKind = .veryWide
        XCTAssertEqual(model.shownValues(in: "middle")?.mainSlots, 1)
        model.setMainSlots(2, for: "middle")
        // Only that kind changed: the zone's own settings and the other kinds keep 1 boat.
        let zone = try XCTUnwrap(model.setup.zone(id: "middle"))
        XCTAssertEqual(zone.layout, .mainAndAround(MainAndAround()))
        XCTAssertEqual(zone.values(on: .veryWide)?.mainSlots, 2)
        XCTAssertEqual(zone.values(on: .laptop)?.mainSlots, 1)
        XCTAssertEqual(zone.values(on: nil)?.mainSlots, 1)
        XCTAssertTrue(model.hasOwnValues(.veryWide, in: "middle"))
        // It stays through a save and a load.
        let loaded = try JSONDecoder().decode(ArrangeSetup.self, from: JSONEncoder().encode(model.setup)).normalized()
        XCTAssertEqual(loaded, model.setup)
        // The planner uses it on a very wide screen only: two boats side by side there.
        func boats(on area: CGRect) -> [CGRect] {
            let scenario = Scenario(name: "kinds", area: area, gap: 8,
                                    windows: Sample.windows([Sample.t3, Sample.butter], in: area, depths: [0, 1]))
            return ArrangePlanner.plan(entries: planEntries(for: scenario, setup: model.setup), area: area, gap: 8,
                                       setup: model.setup).targets.map(\.frame)
        }
        let wide = boats(on: CGRect(x: 0, y: 0, width: 3440, height: 1380))
        XCTAssertFalse(wide[0].intersects(wide[1]), "two boats side by side on a very wide screen")
        let large = boats(on: Sample.large)
        XCTAssertTrue(large[0].intersects(large[1]), "one stack of boats on a large screen")
        // An edit for All displays leaves the kind's own settings.
        model.screenKind = nil
        model.setFirstBoat(.bottom, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: .veryWide)?.firstBoat, .top)
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: .large)?.firstBoat, .bottom)
        // The kind goes back to the zone's settings, and settings equal to the zone's are not kept.
        model.useAllDisplaysValues(for: .veryWide, in: "middle")
        XCTAssertFalse(model.hasOwnValues(.veryWide, in: "middle"))
        model.screenKind = .laptop
        model.setFirstBoat(.bottom, for: "middle")
        XCTAssertFalse(model.hasOwnValues(.laptop, in: "middle"))
        // A zone with another layout keeps none.
        model.screenKind = .large
        model.setMainSlots(3, for: "middle")
        model.setLayout(.diagonal, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.screens, [:])
    }

    /// In a Diagonal zone each window hides the Diagonal overlap share of the area of the last
    /// one: it lies the square root of it over it, across and down, when the windows fit. It is 90%
    /// by default, whatever the boats' Overlap is.
    func testDiagonalOverlapSetsTheStepsOfADiagonalZone() {
        XCTAssertEqual(WindowLayout.diagonalOverlap, 0.9)
        let size = CGSize(width: 800, height: 600)
        for overlap in [0.7, 0.9] as [CGFloat] {
            let slots = WindowLayout.slots(count: 2, size: size, anchor: .top, layout: .diagonal, in: Sample.large, overlap: overlap)
            let over = slots[0].frame.intersection(slots[1].frame)
            XCTAssertEqual(over.width / size.width, overlap.squareRoot(), accuracy: 0.01)
            XCTAssertEqual(over.height / size.height, overlap.squareRoot(), accuracy: 0.01)
            XCTAssertEqual(over.width * over.height / (size.width * size.height), overlap, accuracy: 0.01)
        }
        // With no overlap given, the fixed step.
        let fixed = WindowLayout.slots(count: 2, size: size, anchor: .top, layout: .diagonal, in: Sample.large)
        XCTAssertEqual(abs(fixed[1].frame.minX - fixed[0].frame.minX), WindowLayout.step.width)
    }

    func testASizeGoesToEveryChosenApp() {
        var model = model()
        let apps = ["com.apple.mail", "com.apple.iCal", "com.apple.Notes"]
        model.chooseAppSize(.extraLarge, for: apps, in: "bottomLeft") { _ in nil }
        let listed = model.setup.zone(id: "bottomLeft")?.apps ?? []
        for app in apps {
            XCTAssertEqual(listed.first { $0.bundleIdentifier == app }?.size, .extraLarge, app)
        }
        XCTAssertNil(listed.first { $0.bundleIdentifier == "com.apple.reminders" }?.size)
    }

    func testEveryZoneHasTheSameSizeForOtherApps() {
        XCTAssertEqual(ZoneWindowSize.usual, .small)
        for zone in ArrangeSetup.standard.zones {
            XCTAssertEqual(zone.otherAppsSize, .usual, zone.id)
        }
        // A zone saved with another size gets the usual one when it loads.
        var saved = ArrangeSetup.standard
        saved.zones[0].otherAppsSize = .extraLarge
        XCTAssertEqual(saved.normalized().zones[0].otherAppsSize, .usual)
        // A setup with a zone at one place only gets a zone at every other place, each with the
        // size its place gives and the whole screen.
        let model = ZoneEditorModel(setup: ArrangeSetup(zones: [ArrangeSetup.standard.zones.last!]))
        XCTAssertEqual(Set(model.setup.zones.map(\.anchor)), Set(ZoneAnchor.allCases))
        for zone in model.setup.zones {
            XCTAssertEqual(zone.otherAppsSize, .usual, "\(zone.anchor)")
            XCTAssertEqual(zone.room, .wholeScreen)
        }
        XCTAssertEqual(model.setup.zones.last?.id, "middle", "the last zone stays in front")
        assertValid(model)
    }

    func testRoomAndSizeForOtherAppsStayInTheDataAndInTheGoldenPlans() {
        // The data model keeps both, so saved zones decode and plan as they did.
        let zone = ArrangeSetup.standard.zones[0]
        let decoded = try? JSONDecoder().decode(Zone.self, from: JSONEncoder().encode(zone))
        XCTAssertEqual(decoded, zone)
        XCTAssertEqual(decoded?.room, .wholeScreen)
        XCTAssertEqual(decoded?.otherAppsSize, .usual)
        // An edit that is not about the place leaves them as they are.
        var model = ZoneEditorModel(setup: .standard)
        model.setSpacing(.wide, for: "topLeft")
        model.setLayout(.diagonal, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.otherAppsSize, .usual)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.room, .wholeScreen)
    }

    func testDiagonalStepsAcrossOrOutOfACornerAndIsPlainElsewhere() {
        var model = model()
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .cornerSteps)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout.kind, .diagonal)
        // Out of the corner, then back across it.
        model.setStepsAcrossCorner(false, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diagonal)
        model.setStepsAcrossCorner(true, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .cornerSteps)
        // Choosing Diagonal again keeps the way it steps.
        model.setStepsAcrossCorner(false, for: "topLeft")
        model.setLayout(.diagonal, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diagonal)
        // A place that is not a corner has the plain diagonal only.
        XCTAssertEqual(model.setup.zone(id: "top")?.layout, .diagonal)
        model.setStepsAcrossCorner(true, for: "top")
        XCTAssertEqual(model.setup.zone(id: "top")?.layout, .diagonal)
        // A saved Diamond becomes Diagonal: across a corner, plain elsewhere.
        var setup = ArrangeSetup.standard
        setup.zones[0].layout = .diamond
        setup.zones[4].layout = .diamond
        XCTAssertEqual(setup.normalized().zones[0].layout, .cornerSteps)
        XCTAssertEqual(setup.normalized().zones[4].layout, .diagonal)
    }

    func testEveryLayoutCanBeChosenAndTheValuesOfMainAndAroundStay() {
        var model = model()
        for kind in ZoneLayoutKind.allCases {
            model.setLayout(kind, for: "middle")
            XCTAssertEqual(model.setup.zone(id: "middle")?.layout.kind, kind)
        }
        XCTAssertEqual(ZoneLayoutKind.allCases, [.diagonal, .mainAndAround])
        model.setLayout(.mainAndAround, for: "middle")
        model.setCover(0.5, for: "middle")
        model.setSize(0.7, for: "middle")
        model.setLayout(.mainAndAround, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout, .mainAndAround(MainAndAround(overlap: 0.5, aroundShare: 0.7)))
    }

    /// Boat overlap is its own value, apart from the oars' Overlap, inside its range, and only in a
    /// Boat and oars zone. A setup saved before it loads with the default.
    func testBoatOverlap() throws {
        var model = model()
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: nil)?.boatOverlap, Double(WindowLayout.boatOverlap))
        model.setBoatOverlap(0.8, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: nil)?.boatOverlap, 0.8)
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: nil)?.overlap, Double(WindowLayout.overlap))
        model.setBoatOverlap(3, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.values(on: nil)?.boatOverlap, 1)
        let before = model.setup
        model.setBoatOverlap(0.5, for: "topLeft")
        XCTAssertEqual(model.setup, before, "a Diagonal zone has no boats")
        let old = #"{"overlap":0.7,"aroundShare":0.75,"stack":"diagonal"}"#
        let loaded = try JSONDecoder().decode(MainAndAround.self, from: Data(old.utf8))
        XCTAssertEqual(loaded.boatOverlap, Double(WindowLayout.boatOverlap))
    }

    func testCoverAndSizeStayInTheirRangesAndOnlyApplyToMainAndAround() {
        var model = model()
        model.setCover(5, for: "middle")
        model.setSize(-1, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: 1.0, aroundShare: 0.05)))
        model.setCover(.nan, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: WindowLayout.overlap, aroundShare: 0.05)))
        let before = model.setup
        model.setCover(0.5, for: "topLeft")
        model.setSize(0.5, for: "topLeft")
        XCTAssertEqual(model.setup, before, "a corner zone has no Cover or Size")
        // A Diagonal zone has its own overlap, apart from the boats': the default is no choice.
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.shownOverlap, 0.9)
        model.setDiagonalOverlap(0.5, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.overlap, 0.5)
        model.setDiagonalOverlap(7, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.overlap, 1)
        model.setDiagonalOverlap(0.9, for: "topLeft")
        XCTAssertEqual(model.setup, before)
        model.setDiagonalOverlap(0.5, for: "middle")
        XCTAssertEqual(model.setup, before, "a Boat and oars zone has no Diagonal overlap")
    }

    func testSpacing() {
        var model = model()
        model.setSpacing(.wide, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.spacing, .wide)
    }

    // MARK: Listed apps

    func testAddAppListsItAtTheEndOrAtAPlace() {
        var model = model()
        model.addApp("com.example.one", to: "topLeft")
        model.addApp("com.example.two", to: "topLeft")
        model.addApp("com.example.zero", to: "topLeft", at: 0)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps.map(\.bundleIdentifier),
                       ["com.example.zero", "com.example.one", "com.example.two"])
        model.addApp("com.example.far", to: "topLeft", at: 99)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps.last?.bundleIdentifier, "com.example.far")
        assertValid(model)
    }

    func testAddingAnAppToOneZoneRemovesItFromAnother() {
        var model = model()
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.first?.bundleIdentifier, "com.apple.mail")
        model.addApp("com.apple.mail", to: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps.map(\.bundleIdentifier), ["com.apple.mail"])
        XCTAssertFalse(model.setup.zone(id: "bottomLeft")?.apps.contains { $0.bundleIdentifier == "com.apple.mail" } ?? true)
        XCTAssertEqual(model.setup.listedBundleIdentifiers.filter { $0 == "com.apple.mail" }.count, 1)
        XCTAssertEqual(AppZones(setup: model.setup).zone(for: installed("com.apple.mail").info), "topLeft")
        // Case does not matter.
        model.addApp("COM.APPLE.MAIL", to: "topRight")
        XCTAssertEqual(model.setup.listedBundleIdentifiers.filter { $0.lowercased() == "com.apple.mail" }.count, 1)
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.count, 1)
        assertValid(model)
    }

    func testAnAppMovedToAnotherZoneKeepsItsRoleAndSize() {
        var model = model()
        model.setRole(.around, for: "com.t3tools.t3code", in: "middle")
        model.setAppSize(.extraSmall, for: "com.t3tools.t3code", in: "middle")
        model.addApp("com.t3tools.t3code", to: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps, [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .around, size: .extraSmall)])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps, [])
    }

    func testAddingAnAppAlreadyInTheZoneMovesIt() {
        var model = model()
        model.addApp("com.apple.Notes", to: "bottomLeft", at: 0)
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.Notes", "com.apple.mail", "com.apple.iCal", "com.apple.reminders"])
    }

    func testSortAutomaticallyTakesItOutOfTheList() {
        var model = model()
        model.sortAutomatically("com.apple.iCal")
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.mail", "com.apple.Notes", "com.apple.reminders"])
        // An app that is in no list changes nothing.
        let before = model.setup
        model.sortAutomatically("com.example.nothing")
        XCTAssertEqual(model.setup, before)
        // Calendar goes where its kind goes (Mail, notes, files and plans: Bottom left).
        XCTAssertEqual(AppZones(setup: model.setup).zone(for: installed("com.apple.iCal").info), "bottomLeft")
    }

    func testSortAutomaticallySendsAnAppToItsKindsZoneEvenFromAnotherZone() {
        var model = model()
        let safari = installed("com.apple.Safari", browser: true)
        model.moveApp("com.apple.Safari", to: "middle")
        XCTAssertEqual(model.zoneID(for: safari), "middle")
        model.sortAutomatically("com.apple.Safari")
        XCTAssertEqual(model.zoneID(for: safari), "topLeft", "browsers go to Top left again")
        XCTAssertFalse(model.setup.zones.contains { $0.apps.contains { $0.bundleIdentifier == "com.apple.Safari" } })
        assertValid(model)
    }

    func testMoveAppFromAutomaticListsItAtTheEndOfTheTarget() {
        var model = model()
        let outlook = installed("com.microsoft.Outlook")
        XCTAssertEqual(model.zoneID(for: outlook), "bottomLeft", "sorted by its kind, in no list")
        model.moveApp("com.microsoft.Outlook", to: "topRight")
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.last?.bundleIdentifier, "com.microsoft.Outlook")
        XCTAssertEqual(model.zoneID(for: outlook), "topRight")
        assertValid(model)
    }

    func testMoveAppFromAnotherZonesListRemovesItThereAndKeepsRoleAndSize() {
        var model = model()
        model.setRole(.around, for: "com.apple.Notes", in: "bottomLeft")
        model.setAppSize(.large, for: "com.apple.Notes", in: "bottomLeft")
        model.moveApp("com.apple.Notes", to: "middle")
        XCTAssertFalse(model.setup.zone(id: "bottomLeft")!.apps.contains { $0.bundleIdentifier == "com.apple.Notes" })
        let moved = model.setup.zone(id: "middle")?.apps.last
        XCTAssertEqual(moved?.bundleIdentifier, "com.apple.Notes")
        XCTAssertEqual(moved?.role, .around)
        XCTAssertEqual(moved?.size, .large)
        assertValid(model)
    }

    func testMoveAppToItsOwnZoneChangesNothingExceptListingAnAutomaticApp() {
        var model = model()
        // Listed already: nothing moves, not even in the list.
        let before = model.setup
        model.moveApp("com.apple.mail", to: "bottomLeft")
        XCTAssertEqual(model.setup, before)
        // Sorted there by its kind: it is listed at the end.
        model.moveApp("com.microsoft.Outlook", to: "bottomLeft")
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders", "com.microsoft.Outlook"])
        // A zone that is not there changes nothing.
        let listed = model.setup
        model.moveApp("com.apple.mail", to: "nowhere")
        XCTAssertEqual(model.setup, listed)
    }

    func testMoveAppIsCaseBlind() {
        var model = model()
        model.moveApp("COM.APPLE.MAIL", to: "middle")
        XCTAssertEqual(model.setup.zones.flatMap(\.apps).filter { $0.bundleIdentifier.lowercased() == "com.apple.mail" }.count, 1)
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.last?.bundleIdentifier.lowercased(), "com.apple.mail")
    }

    func testEveryListedAppKeepsItsListOrderAfterMoves() {
        var model = model()
        model.moveApps(in: "bottomRight", from: [4], to: 0)
        XCTAssertEqual(model.setup.zone(id: "bottomRight")?.apps.map(\.bundleIdentifier),
                       ["org.whispersystems.signal-desktop", "com.apple.MobileSMS", "com.facebook.archon",
                        "com.facebook.messenger.desktop", "net.whatsapp.WhatsApp"])
        let zones = AppZones(setup: model.setup)
        XCTAssertEqual(zones.rank(for: installed("org.whispersystems.signal-desktop").info), 0)
        XCTAssertEqual(zones.rank(for: installed("com.apple.MobileSMS").info), 1)
        model.moveApps(in: "bottomRight", from: [0], to: 3)
        XCTAssertEqual(model.setup.zone(id: "bottomRight")?.apps.map(\.bundleIdentifier).first, "com.apple.MobileSMS")
    }

    func testRoleAndShapeCanBeSetAndCleared() {
        var model = model()
        model.setRole(.around, for: "com.t3tools.t3code", in: "middle")
        model.setAppSize(.small, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .around, size: .small))
        model.setRole(nil, for: "com.t3tools.t3code", in: "middle")
        model.setAppSize(nil, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.t3tools.t3code"))
        // A zone that is not there changes nothing.
        let before = model.setup
        model.setRole(.main, for: "com.example.app", in: "nowhere")
        model.setAppSize(.extraSmall, for: "com.example.app", in: "nowhere")
        XCTAssertEqual(model.setup, before)
    }

    /// A role or a size on an app that is not listed yet lists it, at the end of the zone's list,
    /// with that value. Going back to the usual value on such an app lists nothing.
    func testARoleOrASizeListsAnAppThatIsNotListedYet() {
        var model = model()
        let outlook = installed("com.microsoft.Outlook")
        XCTAssertEqual(model.zoneID(for: outlook), "bottomLeft", "sorted there by its kind")
        model.setAppSize(.extraSmall, for: "com.microsoft.Outlook", in: "bottomLeft")
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.microsoft.Outlook", size: .extraSmall))
        XCTAssertEqual(model.automaticApps(in: "bottomLeft", installed: [outlook]), [], "now listed")

        model.setRole(.main, for: "com.example.thing", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.example.thing", role: .main))
        // The list was only added to: the other apps and the other zones are as they were.
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.map(\.bundleIdentifier), ["com.t3tools.t3code", "com.example.thing"])
        assertValid(model)

        // The usual size or role of an app that is not listed lists nothing.
        let before = model.setup
        model.setAppSize(nil, for: "com.example.unlisted", in: "middle")
        model.setRole(nil, for: "com.example.unlisted", in: "middle")
        XCTAssertEqual(model.setup, before)
    }

    func testARoleOnAnAppListedInAnotherZoneListsItHereOnly() {
        var model = model()
        model.setAppSize(.medium, for: "com.apple.Notes", in: "bottomLeft")
        model.setRole(.around, for: "com.apple.Notes", in: "middle")
        XCTAssertFalse(model.setup.zone(id: "bottomLeft")!.apps.contains { $0.bundleIdentifier == "com.apple.Notes" })
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.apple.Notes", role: .around, size: .medium),
                       "it keeps the size it had")
    }

    // MARK: The one list of apps

    func testTheListHasTheListedAppsInTheirOrderThenTheOthersByName() {
        var model = model(selected: "bottomLeft")
        let apps = [installed("com.microsoft.Outlook", name: "Outlook"), installed("com.apple.Notes", name: "Notes"),
                    installed("com.apple.news", name: "Aardvark", category: "public.app-category.productivity")]
        let sorted = model.automaticApps(in: "bottomLeft", installed: apps).map(\.id)
        XCTAssertEqual(model.appIdentifiers(in: "bottomLeft", installed: apps),
                       ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"] + sorted)
        XCTAssertTrue(sorted.contains("com.microsoft.Outlook"))
        // A listed app that is not installed still has its row.
        XCTAssertEqual(model.appIdentifiers(in: "bottomLeft", installed: []).count, 4)
        model.addApp("com.microsoft.Outlook", to: "bottomLeft", at: 0)
        XCTAssertEqual(model.appIdentifiers(in: "bottomLeft", installed: apps).first, "com.microsoft.Outlook")
        XCTAssertEqual(model.appIdentifiers(in: "nowhere", installed: apps), [])
    }

    /// Row numbers in the list are the listed apps, then the apps that go there by themselves.
    /// A drop counts only the listed apps above it.
    func testADragListsTheAppAtThePlaceAmongTheListedAppsAbove() {
        let apps = [installed("com.example.alpha", name: "Alpha", category: "public.app-category.productivity"),
                    installed("com.microsoft.Outlook", name: "Outlook")]
        // Bottom left lists Mail, Calendar, Notes, Reminders (rows 0 to 3). Outlook is row 4.
        func model() -> ZoneEditorModel {
            let model = ZoneEditorModel(setup: .standard, selectedID: "bottomLeft")
            XCTAssertEqual(model.appIdentifiers(in: "bottomLeft", installed: apps).last, "com.microsoft.Outlook")
            return model
        }
        func listed(_ model: ZoneEditorModel) -> [String] { model.setup.zone(id: "bottomLeft")!.apps.map(\.bundleIdentifier) }

        var up = model()
        up.moveAppRow(from: 4, to: 1, in: "bottomLeft", installed: apps)
        XCTAssertEqual(listed(up), ["com.apple.mail", "com.microsoft.Outlook", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"])

        var top = model()
        top.moveAppRow(from: 4, to: 0, in: "bottomLeft", installed: apps)
        XCTAssertEqual(listed(top).first, "com.microsoft.Outlook")

        // Dropped on the first row of the others, it is the next listed app after the last.
        var below = model()
        below.moveAppRow(from: 4, to: 5, in: "bottomLeft", installed: apps)
        XCTAssertEqual(listed(below).count, 4, "the row stays where it is: nothing is listed")

        // A listed app dragged down past the others: it keeps its place after the listed apps.
        var down = model()
        down.moveAppRow(from: 0, to: 5, in: "bottomLeft", installed: apps)
        XCTAssertEqual(listed(down), ["com.apple.iCal", "com.apple.Notes", "com.apple.reminders", "com.apple.mail"])

        // A listed app dragged down inside the list counts only the listed apps above the drop.
        var middle = model()
        middle.moveAppRow(from: 0, to: 3, in: "bottomLeft", installed: apps)
        XCTAssertEqual(listed(middle), ["com.apple.iCal", "com.apple.Notes", "com.apple.mail", "com.apple.reminders"])

        // A drop that leaves a listed row where it is changes nothing.
        var same = model()
        same.moveAppRow(from: 2, to: 2, in: "bottomLeft", installed: apps)
        same.moveAppRow(from: 2, to: 3, in: "bottomLeft", installed: apps)
        XCTAssertEqual(same.setup, model().setup)

        // Rows out of range change nothing.
        var range = model()
        range.moveAppRow(from: 9, to: 0, in: "bottomLeft", installed: apps)
        XCTAssertEqual(range.setup, model().setup)
        assertValid(up)
    }

    func testADragOfAnAppFromAnotherZoneWorksThroughItsRowOnlyInItsOwnZone() {
        // An app in the list of this zone only: the rows are this zone's.
        let apps = [installed("com.example.alpha", name: "Alpha"), installed("com.example.beta", name: "Beta")]
        var model = ZoneEditorModel(setup: .standard, selectedID: "middle")
        XCTAssertEqual(model.appIdentifiers(in: "middle", installed: apps), ["com.t3tools.t3code", "com.example.alpha", "com.example.beta"])
        // The second row of the others goes above T3 Code: it is first in the list.
        model.moveAppRow(from: 2, to: 0, in: "middle", installed: apps)
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.map(\.bundleIdentifier), ["com.example.beta", "com.t3tools.t3code"])
        XCTAssertEqual(model.appIdentifiers(in: "middle", installed: apps), ["com.example.beta", "com.t3tools.t3code", "com.example.alpha"])
        assertValid(model)
    }

    func testTheRoleShownIsTheOneTheAppHasNow() {
        var model = model(selected: "middle")
        let word = installed("com.microsoft.Word", name: "Word").info
        let notes = installed("com.apple.Notes", name: "Notes").info
        // T3 Code is listed as main; others come from their usual shape.
        XCTAssertEqual(model.role(of: "com.t3tools.t3code", in: "middle", info: nil), .main)
        XCTAssertEqual(model.role(of: "com.microsoft.Word", in: "middle", info: word), AppProfiles.shape(for: word) == .document ? .main : .around)
        XCTAssertEqual(model.role(of: "com.example.unknown", in: "middle", info: nil), .around)
        model.setRole(.main, for: "com.apple.Notes", in: "middle")
        XCTAssertEqual(model.role(of: "com.apple.Notes", in: "middle", info: notes), .main)
        model.setRole(.around, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.role(of: "com.t3tools.t3code", in: "middle", info: nil), .around)
    }

    func testMovingListedAppsWithAnImpossibleOffsetChangesNothing() {
        var model = model()
        let before = model.setup
        model.moveApps(in: "bottomLeft", from: [9], to: 0)
        XCTAssertEqual(model.setup, before)
    }

    // MARK: What sorting gives

    func testAutomaticAppsAreTheOnesNoListNamesSortedByName() {
        let model = model()
        func app(_ id: String, _ name: String, browser: Bool = false) -> InstalledApp {
            installed(id, name: name, browser: browser)
        }
        let apps = [
            app("com.apple.mail", "Mail"),                           // listed in Bottom left
            app("com.apple.reminders", "Reminders"),                 // listed
            app("com.microsoft.Outlook", "Outlook"),                 // planning kind
            app("com.example.alpha", "Alpha"),                       // every other app
            app("com.apple.Safari", "Safari", browser: true),        // browsers kind
            app("com.example.unknown", "Zed"),                       // every other app
            app("com.example.other", "Beta"),                        // every other app
            app("com.t3tools.t3code", "T3 Code"),                    // listed in Middle
            app("com.microsoft.Word", "Word"),                       // work kind
        ]
        XCTAssertEqual(model.automaticApps(in: "bottomLeft", installed: apps).map(\.id), ["com.microsoft.Outlook"])
        XCTAssertEqual(model.automaticApps(in: "topLeft", installed: apps).map(\.id), ["com.apple.Safari"])
        XCTAssertEqual(model.automaticApps(in: "middle", installed: apps).map(\.name), ["Alpha", "Beta", "Word", "Zed"],
                       "by name, not in the order they were given")
        XCTAssertEqual(model.automaticApps(in: "topRight", installed: apps), [])
    }

    func testListingAnAutomaticAppTakesItOutOfTheAutomaticRows() {
        var model = model()
        let outlook = installed("com.microsoft.Outlook")
        XCTAssertEqual(model.automaticApps(in: "bottomLeft", installed: [outlook]).count, 1)
        model.addApp("com.microsoft.Outlook", to: "bottomLeft")
        XCTAssertEqual(model.automaticApps(in: "bottomLeft", installed: [outlook]), [])
        XCTAssertEqual(model.zoneID(for: outlook), "bottomLeft")
        XCTAssertEqual(model.zoneName(for: outlook), "Bottom left")
        // And a role set at the same time keeps it listed here.
        model.sortAutomatically("com.microsoft.Outlook")
        model.addApp("com.microsoft.Outlook", to: "bottomLeft")
        model.setRole(.main, for: "com.microsoft.Outlook", in: "bottomLeft")
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.last?.role, .main)
    }

    func testZoneNameFollowsASetupChange() {
        var model = model()
        let safari = installed("com.apple.Safari", browser: true)
        XCTAssertEqual(model.zoneName(for: safari), "Top left")
        model.addApp("com.apple.Safari", to: "middle")
        XCTAssertEqual(model.zoneName(for: safari), "Middle")
    }

    // MARK: Restore Defaults

    func testRestoreDefaultsGivesTheStandardSetupAndKeepsAZoneThatIsStillThere() {
        var model = model(selected: "bottomRight")
        model.rename(id: "topLeft", to: "Browsers")
        model.setLayout(.mainAndAround, for: "top")
        model.addApp("com.example.one", to: "middle")
        model.select("bottomRight")
        model.restoreDefaults()
        XCTAssertEqual(model.setup, .standard)
        XCTAssertEqual(model.selectedID, "bottomRight")
    }

    // MARK: The size that the menu shows

    func testTheShownSizeIsTheChosenSizeElseTheNearestToTheAppsShape() {
        var model = model()
        let cases: [(String, String?, ZoneWindowSize)] = [
            ("com.apple.MobileSMS", "public.app-category.social-networking", .small),      // no size of its own
            ("com.apple.mail", nil, .medium),                                              // the owner's choice
            ("com.apple.Music", "public.app-category.music", .small),                      // no size of its own
            ("com.t3tools.t3code", nil, .small),                                           // no size of its own
            ("com.ardia.browser", nil, .large),                                            // browser
            ("com.apple.reminders", nil, .small),                                          // tall list, flipped
        ]
        for (id, category, size) in cases {
            let info = AppInfo(bundleIdentifier: id, category: category, isBrowser: false)
            XCTAssertEqual(model.shownSize(of: id, in: "middle", info: info), size, id)
        }
        // With no installed app, the identifier alone gives a known shape.
        XCTAssertEqual(model.shownSize(of: "com.apple.reminders", in: "bottomLeft", info: nil), .small)
        XCTAssertTrue(model.shownFlipped(of: "com.apple.reminders", in: "bottomLeft", info: nil))
        // A size the person chose wins.
        model.setAppSize(.small, for: "com.apple.mail", in: "bottomLeft")
        XCTAssertEqual(model.shownSize(of: "com.apple.mail", in: "bottomLeft", info: nil), .small)
    }

    func testAnAppWithNoShapeShowsItsZonesSizeForOtherApps() {
        let model = model()
        let info = AppInfo(bundleIdentifier: "com.example.plain", category: nil, isBrowser: false)
        XCTAssertNil(AppProfiles.shape(for: info))
        for zone in model.setup.zones {
            XCTAssertEqual(model.shownSize(of: "com.example.plain", in: zone.id, info: info), zone.otherAppsSize, zone.id)
        }
    }

    func testChoosingTheShownSizeChangesNothing() {
        var model = model()
        let before = model
        // Podcasts is not listed; its shown size is Small (the size for other apps).
        model.chooseAppSize(.small, for: "com.apple.podcasts", in: "topRight", info: nil)
        XCTAssertEqual(model, before, "an app is not listed for no reason")
        // Mail is listed with no size: its shown size changes nothing too.
        model.chooseAppSize(.medium, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertEqual(model, before)
    }

    func testChoosingAnotherSizeSavesIt() {
        var model = model()
        // A listed app keeps its place and gets the size.
        model.chooseAppSize(.extraLarge, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.first,
                       ZoneApp(bundleIdentifier: "com.apple.mail", size: .extraLarge))
        // An app that is not listed is listed at the end of the zone, with the size.
        model.chooseAppSize(.large, for: "com.apple.podcasts", in: "topRight", info: nil)
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.apple.podcasts", size: .large))
        assertValid(model)
    }

    func testASavedTallSizeLoadsAsSmallFlipped() throws {
        let json = #"{"bundleIdentifier":"com.apple.reminders","size":"tall"}"#
        let app = try JSONDecoder().decode(ZoneApp.self, from: Data(json.utf8))
        XCTAssertEqual(app, ZoneApp(bundleIdentifier: "com.apple.reminders", size: .small, flipped: true))
        // The switch is saved and read back.
        XCTAssertEqual(try JSONDecoder().decode(ZoneApp.self, from: JSONEncoder().encode(app)), app)
        // A saved size for other apps of Tall loads as Small, so the setup still loads.
        XCTAssertEqual(try JSONDecoder().decode(ZoneWindowSize.self, from: Data(#""tall""#.utf8)), .small)
    }

    func testFlippingSwapsTheWidthAndTheHeight() {
        // On a screen where every size fits on its side, a flip only swaps the two sides.
        let portrait = CGSize(width: 1336, height: 2560)
        for step in ZoneWindowSize.steps {
            let wide = step.rule.size(on: portrait)
            XCTAssertEqual(AppProfiles.flippedSize(step, screen: portrait), CGSize(width: wide.height, height: wide.width))
        }
        // Never narrower than the app's least width (Finder's toolbar).
        let finder = AppInfo(bundleIdentifier: "com.apple.finder", category: nil, isBrowser: false)
        XCTAssertEqual(AppProfiles.size(for: finder, otherAppsSize: .small, flipped: true,
                                        screen: AppProfiles.referenceArea).width, 900)
    }

    func testEveryFlippedSizeHasItsOwnHeight() {
        // The owner's report: on the laptop Medium, Large and Extra large were all as high as the
        // screen. The heights now go up in equal steps to the screen's height, each in its shape.
        for screen in [AppProfiles.referenceArea, AppProfiles.compactArea] {
            let sizes = ZoneWindowSize.steps.map { AppProfiles.flippedSize($0, screen: screen) }
            let heights = sizes.map(\.height)
            XCTAssertEqual(heights.first, ZoneWindowSize.extraSmall.rule.size(on: screen).width)
            XCTAssertEqual(heights.last, screen.height)
            let steps = zip(heights.dropFirst(), heights).map { $0 - $1 }
            XCTAssertTrue(steps.allSatisfy { $0 > 0 }, "\(heights)")
            XCTAssertLessThanOrEqual((steps.max() ?? 0) - (steps.min() ?? 0), 1, "\(heights)")
            for (step, size) in zip(ZoneWindowSize.steps, sizes) {
                let wide = step.rule.size(on: screen)
                XCTAssertEqual(size.width / size.height, wide.height / wide.width, accuracy: 0.01)
            }
        }
    }

    func testTheFlipSwitchSavesOnlyAChange() {
        var model = model()
        let before = model
        // Reminders is flipped by itself: turning it on changes nothing.
        model.chooseAppFlipped(true, for: "com.apple.reminders", in: "bottomLeft", info: nil)
        XCTAssertEqual(model, before)
        // Mail is not: turning it on saves it, and off again saves no choice.
        model.chooseAppFlipped(true, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.first?.flipped, true)
        XCTAssertTrue(model.shownFlipped(of: "com.apple.mail", in: "bottomLeft", info: nil))
        model.chooseAppFlipped(false, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertNil(model.setup.zone(id: "bottomLeft")?.apps.first?.flipped)
        // An app that is not listed is listed when the switch changes.
        model.chooseAppFlipped(true, for: "com.apple.podcasts", in: "topRight", info: nil)
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.apple.podcasts", flipped: true))
        assertValid(model)
    }

    // MARK: All Apps

    func testAllAppsListsTheInstalledAppsByRecentUseThenTheListedAppsThatAreNotInstalled() {
        var model = model()
        model.addApp("com.example.gone", to: "topRight")
        let now = Date()
        let apps = [InstalledApp(name: "Old", info: AppInfo(bundleIdentifier: "com.example.old", category: nil, isBrowser: false),
                                 lastUsed: now.addingTimeInterval(-86_400)),
                    InstalledApp(name: "New", info: AppInfo(bundleIdentifier: "com.example.new", category: nil, isBrowser: false),
                                 lastUsed: now),
                    installed("com.apple.MobileSMS", name: "Messages")]
        let rows = model.allAppIdentifiers(installed: apps)
        XCTAssertEqual(Array(rows.prefix(3)), ["com.example.new", "com.example.old", "com.apple.MobileSMS"])
        // The listed apps of the standard setup that are not installed follow, in zone order, once each.
        XCTAssertTrue(rows.contains("com.example.gone"))
        XCTAssertEqual(rows.count, Set(rows.map { $0.lowercased() }).count)
        XCTAssertFalse(rows.dropFirst(3).contains("com.apple.MobileSMS"), "an installed app shows once")
    }

    func testChoosingTheZoneAnAppGoesToNowChangesNothing() {
        var model = model()
        let before = model
        let mail = AppInfo(bundleIdentifier: "com.apple.mail", category: nil, isBrowser: false)
        XCTAssertEqual(model.zoneID(of: "com.apple.mail", info: mail), "bottomLeft")
        model.setZone("bottomLeft", for: "com.apple.mail", info: mail)
        XCTAssertEqual(model, before)
        model.setZone("nothing", for: "com.apple.mail", info: mail)
        XCTAssertEqual(model, before)
    }

    func testChoosingAnotherZoneListsTheAppThereOnly() {
        var model = model()
        // Messages is listed in Bottom right in the standard setup.
        let messages = AppInfo(bundleIdentifier: "com.apple.MobileSMS", category: nil, isBrowser: false)
        model.setZone("topRight", for: "com.apple.MobileSMS", info: messages)
        XCTAssertEqual(model.zoneID(of: "com.apple.MobileSMS", info: messages), "topRight")
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.last?.bundleIdentifier, "com.apple.MobileSMS")
        XCTAssertFalse(model.setup.zone(id: "bottomRight")!.apps.contains { $0.bundleIdentifier == "com.apple.MobileSMS" })
        // An app that sorts by itself is listed at the end of the new zone.
        let plain = AppInfo(bundleIdentifier: "com.example.plain", category: nil, isBrowser: false)
        model.setZone("topLeft", for: "com.example.plain", info: plain)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps.last?.bundleIdentifier, "com.example.plain")
        assertValid(model)
    }

    // MARK: Everything else goes to

    func testTheOverviewShowsListedAppsThenAppsOfTheZonesKindsButNotEveryOtherApp() {
        let model = model()
        let installed = [
            InstalledApp(name: "Chrome", info: AppInfo(bundleIdentifier: "com.google.Chrome", category: nil, isBrowser: true)),
            InstalledApp(name: "Plain", info: AppInfo(bundleIdentifier: "com.example.plain", category: nil, isBrowser: false)),
        ]
        XCTAssertEqual(model.overviewApps(in: "topLeft", installed: installed), ["com.google.Chrome"])
        XCTAssertEqual(model.overviewApps(in: "bottomLeft", installed: installed).prefix(2), ["com.apple.mail", "com.apple.iCal"])
        // An app of no kind goes to the zone for every other app, which shows one icon for them all.
        XCTAssertFalse(model.overviewApps(in: "middle", installed: installed).contains("com.example.plain"))
        XCTAssertEqual(model.overviewApps(in: "top", installed: installed), [])
    }

    func testTheCatchAllIsTheZoneThatTakesEveryOtherApp() {
        XCTAssertEqual(model().catchAllID, "middle")
    }

    func testSetCatchAllMovesTheOtherKindOnly() {
        var model = model()
        let plain = AppInfo(bundleIdentifier: "com.example.plain", category: nil, isBrowser: false)
        model.setCatchAll("topRight")
        XCTAssertEqual(model.catchAllID, "topRight")
        XCTAssertEqual(model.zoneID(of: "com.example.plain", info: plain), "topRight")
        XCTAssertFalse(model.setup.zone(id: "middle")!.takes.contains(.other))
        XCTAssertTrue(model.setup.zone(id: "middle")!.takes.contains(.work), "its other kinds stay")
        XCTAssertEqual(model.setup.zone(id: "topRight")!.takes, [.reading, .other])
        XCTAssertEqual(model.setup.zones.map(\.apps), ArrangeSetup.standard.zones.map(\.apps), "the lists stay")
        assertValid(model)
        // The same zone again, or a zone that is not there, changes nothing.
        let after = model
        model.setCatchAll("topRight")
        model.setCatchAll("nothing")
        XCTAssertEqual(model, after)
    }

    // MARK: The words

    func testTheWordsAreThoseOfTheDesign() {
        XCTAssertEqual(ZoneWindowSize.allCases.map(\.title),
                       ["Extra small", "Small", "Medium", "Large", "Extra large"])
        XCTAssertFalse(ZoneWindowSize.allCases.map(\.title).contains("Usual"), "the menu never shows Usual")
        XCTAssertEqual(AppRole.allCases.map(\.title), ["Boats", "Oars"])
        XCTAssertEqual(ZoneLayoutKind.allCases.map(\.title),
                       ["Diagonal", "Boat and oars"])
        XCTAssertEqual(ZoneRoom.allCases.map(\.title),
                       ["Whole screen", "Left half", "Right half", "Top half", "Bottom half"])
        XCTAssertEqual(ZoneSpacing.allCases.map(\.title), ["Close", "Normal", "Wide"])
        XCTAssertEqual(ZonePreviewScreen.allCases.map(\.title),
                       ["This screen", "Laptop", "Large screen", "Very wide screen"])
        XCTAssertEqual(ZoneAnchor.gridOrder.count, 9)
        XCTAssertEqual(Set(ZoneAnchor.gridOrder), Set(ZoneAnchor.allCases))
        let words = ["hull", "satellite", "region", "category", "bundle", "star", "main", "around"]
        let text = ZoneWindowSize.allCases.map(\.title) + AppRole.allCases.map(\.title) + ZoneLayoutKind.allCases.map(\.title)
        for string in text {
            for word in words { XCTAssertFalse(string.lowercased().contains(word), "\(string): \(word)") }
        }
    }

    func testPreviewScreens() {
        XCTAssertEqual(ZonePreviewScreen.thisScreen.area(thisScreen: CGSize(width: 1800, height: 1000)).size,
                       CGSize(width: 1800, height: 1000))
        XCTAssertEqual(ZonePreviewScreen.thisScreen.area(thisScreen: nil).size, CGSize(width: 2560, height: 1336))
        XCTAssertEqual(ZonePreviewScreen.laptop.area(thisScreen: nil).size, CGSize(width: 1470, height: 890))
        XCTAssertEqual(ZonePreviewScreen.veryWideScreen.area(thisScreen: nil).size, CGSize(width: 3440, height: 1336))
        // The sample is drawn from the real planner on each, and every zone has a block.
        for screen in ZonePreviewScreen.allCases {
            let area = screen.area(thisScreen: nil)
            let sample = ZoneSample.make(setup: .standard, screen: area)
            XCTAssertEqual(sample.blocks.count, 9, screen.title)
            XCTAssertEqual(sample.screen, area)
        }
    }

    // MARK: Every edit leaves a valid setup

    func testAnyChainOfEditsLeavesAValidSetup() {
        var model = model()
        for step in 0..<200 {
            let zones = model.setup.zones
            let zone = zones[step % zones.count].id
            switch step % 9 {
            case 0: model.setSpacing(ZoneSpacing.allCases[step % 3], for: zone)
            case 1: model.moveApp("com.example.app\(step % 5)", to: zones[(step / 9) % zones.count].id)
            case 2: model.addApp("com.example.app\(step % 7)", to: zone)
            case 3: model.setCatchAll(zone)
            case 4: model.setLayout(ZoneLayoutKind.allCases[step % 2], for: zone); model.setStepsAcrossCorner(step % 4 < 2, for: zone)
            case 5: model.setMainSlots(step % 4, for: zone)
            case 6: model.rename(id: zone, to: "Zone \(step)")
            case 7: model.sortAutomatically("com.example.app\(step % 7)")
            default: model.setCover(Double(step % 11) / 10, for: zone)
            }
            assertValid(model)
        }
    }
}

final class LastZoneRaiseTests: XCTestCase {
    private func entries(_ list: [(AppInfo, Int)], setup: ArrangeSetup = .standard) -> [PlanEntry] {
        let zones = AppZones(setup: setup)
        return list.enumerated().map { index, item in
            PlanEntry(id: index, frame: CGRect(x: CGFloat(index) * 50, y: 100, width: 900, height: 650), depth: item.1,
                      app: PlanApp(info: item.0, zones: zones, screen: Sample.large.size))
        }
    }

    /// Only the last zone of the setup is raised again after an earlier group (the old rule for
    /// the middle). With no window in it, a screen of corner windows raises only the corner that is
    /// out of order: Mail and Notes are, Messages and WhatsApp are in order.
    func testACornersOnlyScreenRaisesOnlyTheGroupOutOfOrder() {
        let list = entries([(Sample.mail, 1), (Sample.notes, 0), (Sample.messages, 2), (Sample.whatsapp, 3)])
        let plan = ArrangePlanner.plan(entries: list, area: Sample.large, gap: 8)
        XCTAssertEqual(plan.raiseGroups.map(\.zone), ["bottomLeft"])
        XCTAssertEqual(plan.raiseGroups.map(\.ids), [[1, 0]])
    }

    /// A zone with no listed apps has no order of its own, so it is not raised, unless it is the
    /// last zone and an earlier group was raised.
    func testAZoneWithNoListedAppsIsRaisedLastWhenItIsTheLastZone() {
        var setup = ArrangeSetup.standard
        let topLeft = setup.zones.remove(at: 0)
        setup.zones.append(topLeft) // browsers now in front of everything
        // Chat out of order (Signal in front of Messages) and two browser windows.
        let list = entries([(Sample.chrome, 5), (Sample.chrome, 6), (Sample.signal, 0), (Sample.messages, 1)], setup: setup)
        let plan = ArrangePlanner.plan(entries: list, area: Sample.large, gap: 8, setup: setup.normalized())
        XCTAssertEqual(plan.raiseGroups.map(\.zone), ["bottomRight", "topLeft"])
        // The chat group in the zone's order, then the browser windows as they were, back to front.
        XCTAssertEqual(plan.raiseGroups.map(\.ids), [[2, 3], [1, 0]])
    }

    /// The same zone, last, is not raised when nothing before it was.
    func testAZoneWithNoListedAppsIsNotRaisedWhenNothingBeforeIt() {
        var setup = ArrangeSetup.standard
        let topLeft = setup.zones.remove(at: 0)
        setup.zones.append(topLeft)
        let list = entries([(Sample.chrome, 5), (Sample.chrome, 6), (Sample.messages, 0), (Sample.signal, 1)], setup: setup)
        let plan = ArrangePlanner.plan(entries: list, area: Sample.large, gap: 8, setup: setup.normalized())
        XCTAssertTrue(plan.raiseGroups.isEmpty)
    }

    /// The five sizes are on one line (the owner's request): equal steps in width and in height
    /// on the owner's screen, equal steps in the least width, squarer when small and wider when
    /// large, and each size keeps its shape on every screen.
    func testTheFiveSizesAreEquidistant() {
        let sizes = ZoneWindowSize.steps.map { $0.rule.size(on: AppProfiles.referenceArea) }
        XCTAssertEqual(sizes[2].width, 1280)
        let widths = zip(sizes.dropFirst(), sizes).map { $0.width - $1.width }
        let heights = zip(sizes.dropFirst(), sizes).map { $0.height - $1.height }
        for step in widths { XCTAssertEqual(step, widths[0], accuracy: 1.5, "\(widths)") }
        for step in heights { XCTAssertEqual(step, heights[0], accuracy: 1.5, "\(heights)") }
        let least = ZoneWindowSize.steps.map(\.rule.minWidth)
        XCTAssertEqual(least, [660, 810, 960, 1110, 1260])
        let ratios = ZoneWindowSize.steps.map { $0.rule.ratios.lowerBound }
        XCTAssertEqual(ratios, ratios.sorted())
        XCTAssertEqual(ratios.first ?? 0, 1.25, accuracy: 0.01)
        XCTAssertEqual(ratios.last ?? 0, 1.6, accuracy: 0.01)
        for screen in [AppProfiles.compactArea, CGSize(width: 1920, height: 1012), CGSize(width: 3840, height: 2060)] {
            for (size, ratio) in zip(ZoneWindowSize.steps, ratios) {
                let made = size.rule.size(on: screen)
                XCTAssertEqual(made.width / made.height, ratio, accuracy: 0.01, "\(size) on \(screen)")
            }
        }
    }
}
