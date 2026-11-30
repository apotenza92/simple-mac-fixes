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

    func testAddZoneTakesTheFirstFreeCornerWithTheNewDefaults() {
        var model = model()
        model.deleteZone(id: "bottomLeft")
        let id = model.addZone()
        let zone = model.selectedZone
        XCTAssertEqual(zone.id, id)
        XCTAssertEqual(zone.name, "New zone")
        XCTAssertEqual(zone.anchor, .bottomLeft, "the first free corner")
        XCTAssertEqual(zone.layout, .diamond)
        XCTAssertEqual(zone.spacing, .normal)
        XCTAssertEqual(zone.otherAppsSize, .medium)
        XCTAssertTrue(zone.takes.isEmpty)
        XCTAssertTrue(zone.apps.isEmpty)
        XCTAssertFalse(zone.keepsInReach)
        XCTAssertEqual(zone.room, .wholeScreen)
        XCTAssertEqual(model.setup.zones.dropLast().last?.id, id, "just before the last zone")
        XCTAssertEqual(model.setup.zones.last?.id, "middle", "the middle stays in front")
        assertValid(model)
    }

    func testAddZoneGoesToAnEdgeWhenEveryCornerIsTaken() {
        var model = model()
        // Standard: all four corners and the middle are taken. The first free place is Top.
        model.addZone()
        XCTAssertEqual(model.selectedZone.anchor, .top)
        model.addZone()
        XCTAssertEqual(model.selectedZone.anchor, .bottom)
        model.addZone()
        XCTAssertEqual(model.selectedZone.anchor, .left)
        model.addZone()
        XCTAssertEqual(model.selectedZone.anchor, .right)
        // Every place is taken: the first corner again.
        model.addZone()
        XCTAssertEqual(model.selectedZone.anchor, .topLeft)
        assertValid(model)
    }

    func testNewZonesGetDifferentIDsAndNames() {
        var model = model()
        let first = model.addZone()
        let second = model.addZone()
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(model.setup.zone(id: first)?.name, "New zone")
        XCTAssertEqual(model.setup.zone(id: second)?.name, "New zone 2")
        // The id of a deleted zone can come back, and then no other zone has it.
        model.deleteZone(id: first)
        let third = model.addZone()
        XCTAssertEqual(Set(model.setup.zones.map(\.id)).count, model.setup.zones.count)
        XCTAssertEqual(model.setup.zone(id: third)?.name, "New zone")
    }

    func testANewZoneChangesNothingAboutTheSorting() {
        var model = model()
        let before = AppZones(setup: model.setup)
        model.addZone()
        let after = AppZones(setup: model.setup)
        for app in [installed("com.apple.mail"), installed("com.apple.Safari", browser: true),
                    installed("com.example.unknown")] {
            XCTAssertEqual(before.zone(for: app.info), after.zone(for: app.info), app.id)
        }
    }

    // MARK: Deleting

    func testDeleteZoneGoesThroughDeletingZone() {
        var model = model(selected: "topRight")
        let expected = ArrangeSetup.standard.deletingZone(id: "topRight")
        model.deleteZone(id: "topRight")
        XCTAssertEqual(model.setup, expected)
        XCTAssertEqual(model.selectedID, "topLeft", "the zone before it")
        XCTAssertEqual(model.setup.catchAllZone?.takes, [.work, .other, .reading])
        assertValid(model)
    }

    func testDeletingAnotherZoneKeepsTheChoice() {
        var model = model(selected: "middle")
        model.deleteZone(id: "topRight")
        XCTAssertEqual(model.selectedID, "middle")
    }

    func testTheLastZoneCannotBeDeleted() {
        var model = model()
        for id in ["topLeft", "topRight", "bottomLeft", "bottomRight"] { model.deleteZone(id: id) }
        XCTAssertEqual(model.setup.zones.map(\.id), ["middle"])
        XCTAssertFalse(model.canDeleteZone)
        XCTAssertNil(model.deletionNote(for: "middle"))
        model.deleteZone(id: "middle")
        XCTAssertEqual(model.setup.zones.map(\.id), ["middle"])
        XCTAssertEqual(model.selectedZone.takes, Set(AppKind.allCases), "every kind comes to the last zone")
    }

    func testDeletingTheCatchAllMovesEveryOtherAppToAMainAndAroundZone() {
        var model = model(selected: "middle")
        model.deleteZone(id: "middle")
        // No Main and around zone is left, so the last zone takes them.
        XCTAssertEqual(model.setup.catchAllZone?.id, "bottomRight")
        assertValid(model)
    }

    // MARK: The delete question (design 4.3)

    func testDeleteQuestionNamesTheAppsAndTheKindsAndWhereTheyGo() {
        var setup = ArrangeSetup.standard
        // Three listed apps in Top right, as in the design's example.
        setup.zones[1].apps = ["com.example.a", "com.example.b", "com.example.c"].map { ZoneApp(bundleIdentifier: $0) }
        let note = ZoneEditorModel(setup: setup).deletionNote(for: "topRight")
        XCTAssertEqual(note?.title, "Delete Top right?")
        XCTAssertEqual(note?.message,
                       "Its 3 apps go back to sorting by themselves. Reading, music and video apps go to Middle.")
    }

    func testDeleteQuestionForOneAppAndSeveralKinds() {
        var setup = ArrangeSetup.standard
        setup.zones[0].apps = [ZoneApp(bundleIdentifier: "com.example.a")]
        setup.zones[0].takes = [.browsers, .chat]
        setup.zones[3].takes = []
        let note = ZoneEditorModel(setup: setup).deletionNote(for: "topLeft")
        XCTAssertEqual(note?.message,
                       "Its app goes back to sorting by itself. Web browsers and Chat and calls apps go to Middle.")
    }

    func testDeleteQuestionWithNothingListedSaysSo() {
        var setup = ArrangeSetup.standard
        setup.zones[0].takes = []
        XCTAssertEqual(ZoneEditorModel(setup: setup).deletionNote(for: "topLeft")?.message,
                       "Nothing else changes.")
    }

    func testDeleteQuestionForTheCatchAllNamesTheNewHome() {
        var setup = ArrangeSetup.standard
        setup.zones[4].apps = []
        let note = ZoneEditorModel(setup: setup).deletionNote(for: "middle")
        // No other Main and around zone: the last zone, Bottom right, takes the kinds.
        XCTAssertEqual(note?.message, "Large work apps and All other apps go to Bottom right.")
    }

    func testDeleteQuestionNeverUsesEngineWords() {
        let model = model()
        for zone in model.setup.zones {
            let text = (model.deletionNote(for: zone.id)?.message ?? "").lowercased()
            for word in ["hull", "satellite", "region", "category", "bundle", "boat"] {
                XCTAssertFalse(text.contains(word), "\(zone.id): \(word)")
            }
        }
    }

    // MARK: Moving and renaming

    func testMoveZonesChangesTheOrderFrontToBack() {
        var model = model()
        // Drag the first zone below the third.
        model.moveZones(from: [0], to: 3)
        XCTAssertEqual(model.setup.zones.map(\.id), ["topRight", "bottomLeft", "topLeft", "bottomRight", "middle"])
        // Drag the last zone to the top.
        model.moveZones(from: [4], to: 0)
        XCTAssertEqual(model.setup.zones.map(\.id), ["middle", "topRight", "bottomLeft", "topLeft", "bottomRight"])
        // Several at once keep their order.
        model.moveZones(from: [0, 1], to: 5)
        XCTAssertEqual(model.setup.zones.map(\.id), ["bottomLeft", "topLeft", "bottomRight", "middle", "topRight"])
        assertValid(model)
    }

    func testMoveZoneToAnIndex() {
        var model = model()
        model.moveZone(id: "middle", toIndex: 0)
        XCTAssertEqual(model.setup.zones.first?.id, "middle")
        model.moveZone(id: "middle", toIndex: 99)
        XCTAssertEqual(model.setup.zones.last?.id, "middle")
        model.moveZone(id: "topLeft", toIndex: 1)
        XCTAssertEqual(model.setup.zones.map(\.id), ["topRight", "topLeft", "bottomLeft", "bottomRight", "middle"])
    }

    func testRenameTrimsAndRefusesAnEmptyName() {
        var model = model()
        model.rename(id: "topLeft", to: "  Browsers  ")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name, "Browsers")
        model.rename(id: "topLeft", to: "   ")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name, "Browsers")
        model.rename(id: "topLeft", to: String(repeating: "x", count: 100))
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.name.count, ZoneEditorModel.longestName)
    }

    // MARK: Place, room, layout and values

    func testSetPlaceAndRoom() {
        var model = model()
        model.setAnchor(.bottom, for: "topLeft")
        model.setRoom(.leftHalf, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.anchor, .bottom)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.room, .leftHalf)
    }

    func testStepsIntoTheCornerBecomesDiamondOnAPlaceThatIsNotACorner() {
        var model = model()
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .cornerSteps)
        model.setAnchor(.top, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diamond)
        // And the menu cannot choose it there.
        model.setLayout(.cornerSteps, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diamond)
        XCTAssertFalse(ZoneLayoutKind.cornerSteps.isAvailable(at: .top))
        XCTAssertTrue(ZoneLayoutKind.cornerSteps.isAvailable(at: .bottomRight))
        model.setAnchor(.topRight, for: "topLeft")
        model.setLayout(.cornerSteps, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .cornerSteps)
    }

    func testEveryLayoutCanBeChosenAndTheValuesOfMainAndAroundStay() {
        var model = model()
        for kind in [ZoneLayoutKind.diamond, .diagonal, .mainAndAround] {
            model.setLayout(kind, for: "middle")
            XCTAssertEqual(model.setup.zone(id: "middle")?.layout.kind, kind)
        }
        // Steps into the corner is not for the middle: the layout stays.
        model.setLayout(.cornerSteps, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout.kind, .mainAndAround)
        model.setLayout(.mainAndAround, for: "middle")
        model.setCover(0.5, for: "middle")
        model.setSize(0.7, for: "middle")
        model.setLayout(.mainAndAround, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout, .mainAndAround(MainAndAround(overlap: 0.5, aroundShare: 0.7)))
    }

    func testCoverAndSizeStayInTheirRangesAndOnlyApplyToMainAndAround() {
        var model = model()
        model.setCover(5, for: "middle")
        model.setSize(-1, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: 0.9, aroundShare: 0.4)))
        model.setCover(.nan, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: 0.7, aroundShare: 0.4)))
        let before = model.setup
        model.setCover(0.5, for: "topLeft")
        model.setSize(0.5, for: "topLeft")
        XCTAssertEqual(model.setup, before, "a corner zone has no Cover or Size")
    }

    func testSpacingKeepInReachAndSizeForOtherApps() {
        var model = model()
        model.setSpacing(.wide, for: "topLeft")
        model.setKeepsInReach(true, for: "topLeft")
        model.setOtherAppsSize(.extraSmall, for: "topLeft")
        let zone = model.setup.zone(id: "topLeft")
        XCTAssertEqual(zone?.spacing, .wide)
        XCTAssertEqual(zone?.keepsInReach, true)
        XCTAssertEqual(zone?.otherAppsSize, .extraSmall)
        model.setKeepsInReach(false, for: "bottomRight")
        XCTAssertEqual(model.setup.zone(id: "bottomRight")?.keepsInReach, false)
    }

    // MARK: Kinds

    func testTakingAKindMovesItFromItsOtherZone() {
        var model = model()
        XCTAssertEqual(model.zone(taking: .reading)?.id, "topRight")
        model.setTakes(.reading, true, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.takes, [.browsers, .reading])
        XCTAssertEqual(model.setup.zone(id: "topRight")?.takes, [])
        XCTAssertEqual(model.zone(taking: .reading)?.id, "topLeft")
        assertValid(model)
    }

    func testAKindCanBeUncheckedAndThenGoesToTheCatchAll() {
        var model = model()
        model.setTakes(.browsers, false, for: "topLeft")
        XCTAssertNil(model.zone(taking: .browsers))
        let zones = AppZones(setup: model.setup)
        XCTAssertEqual(zones.zone(for: installed("com.apple.Safari", browser: true).info), "middle")
    }

    func testEveryOtherAppCannotBeUncheckedOnlyMoved() {
        var model = model()
        model.setTakes(.other, false, for: "middle")
        XCTAssertEqual(model.setup.catchAllZone?.id, "middle")
        model.setTakes(.other, true, for: "topLeft")
        XCTAssertEqual(model.setup.catchAllZone?.id, "topLeft")
        XCTAssertEqual(model.setup.zone(id: "middle")?.takes, [.work])
        XCTAssertEqual(model.setup.zones.filter { $0.takes.contains(.other) }.count, 1)
        // Still cannot be unchecked in its new zone.
        model.setTakes(.other, false, for: "topLeft")
        XCTAssertEqual(model.setup.catchAllZone?.id, "topLeft")
        assertValid(model)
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
        model.setShape(.chat, for: "com.t3tools.t3code", in: "middle")
        model.addApp("com.t3tools.t3code", to: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.apps, [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .around, shape: .chat)])
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps, [])
    }

    func testAddingAnAppAlreadyInTheZoneMovesIt() {
        var model = model()
        model.addApp("com.apple.Notes", to: "bottomLeft", at: 0)
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.Notes", "com.apple.mail", "com.apple.iCal", "com.apple.reminders"])
    }

    func testRemoveAppTakesItOutOfTheList() {
        var model = model()
        model.removeApp("com.apple.iCal", from: "bottomLeft")
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.mail", "com.apple.Notes", "com.apple.reminders"])
        // Removing from the wrong zone changes nothing.
        let before = model.setup
        model.removeApp("com.apple.mail", from: "topLeft")
        XCTAssertEqual(model.setup, before)
        // Calendar goes where its kind goes (Mail, notes, files and plans: Bottom left).
        XCTAssertEqual(AppZones(setup: model.setup).zone(for: installed("com.apple.iCal").info), "bottomLeft")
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

    func testRoleAndShapeCanBeSetAndClearedAndOnlyForListedApps() {
        var model = model()
        model.setRole(.around, for: "com.t3tools.t3code", in: "middle")
        model.setShape(.tallList, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .around, shape: .tallList))
        model.setRole(nil, for: "com.t3tools.t3code", in: "middle")
        model.setShape(nil, for: "com.t3tools.t3code", in: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.apps.first, ZoneApp(bundleIdentifier: "com.t3tools.t3code"))
        let before = model.setup
        model.setRole(.main, for: "com.example.not.listed", in: "middle")
        XCTAssertEqual(model.setup, before)
    }

    func testMovingListedAppsWithAnImpossibleOffsetChangesNothing() {
        var model = model()
        let before = model.setup
        model.moveApps(in: "bottomLeft", from: [9], to: 0)
        XCTAssertEqual(model.setup, before)
    }

    // MARK: What sorting gives

    func testAppsHereByKindAreTheOnesNoListNames() {
        let model = model()
        let apps = [
            installed("com.apple.mail"),                              // listed in Bottom left
            installed("com.apple.reminders"),                         // listed
            installed("com.microsoft.Outlook"),                       // planning kind
            installed("com.apple.Safari", browser: true),             // browsers kind
            installed("com.example.unknown"),                         // every other app
            installed("com.t3tools.t3code"),                          // listed in Middle
            installed("com.microsoft.Word"),                          // work kind
        ]
        XCTAssertEqual(model.appsHereByKind(in: "bottomLeft", installed: apps).map(\.id), ["com.microsoft.Outlook"])
        XCTAssertEqual(model.appsHereByKind(in: "topLeft", installed: apps).map(\.id), ["com.apple.Safari"])
        XCTAssertEqual(model.appsHereByKind(in: "middle", installed: apps).map(\.id), ["com.example.unknown", "com.microsoft.Word"])
        XCTAssertEqual(model.appsHereByKind(in: "topRight", installed: apps), [])
    }

    func testKeepHereListsTheAppAndItLeavesTheKindList() {
        var model = model()
        let outlook = installed("com.microsoft.Outlook")
        XCTAssertEqual(model.appsHereByKind(in: "bottomLeft", installed: [outlook]).count, 1)
        model.addApp("com.microsoft.Outlook", to: "bottomLeft")
        XCTAssertEqual(model.appsHereByKind(in: "bottomLeft", installed: [outlook]), [])
        XCTAssertEqual(model.zoneID(for: outlook), "bottomLeft")
        XCTAssertEqual(model.zoneName(for: outlook), "Bottom left")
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
        model.addZone()
        model.deleteZone(id: "topLeft")
        model.addApp("com.example.one", to: "middle")
        model.select("bottomRight")
        model.restoreDefaults()
        XCTAssertEqual(model.setup, .standard)
        XCTAssertEqual(model.selectedID, "bottomRight")
        model.addZone()
        model.restoreDefaults()
        XCTAssertEqual(model.selectedID, "topLeft", "the new zone is gone, so the first is chosen")
    }

    // MARK: The words

    func testTheWordsAreThoseOfTheDesign() {
        XCTAssertEqual(AppKind.allCases.map(\.title), ["Web browsers", "Reading, music and video",
            "Mail, notes, files and plans", "Chat and calls", "Large work apps", "Every other app"])
        XCTAssertEqual(AppShape.allCases.map(\.title), ["Tall and narrow", "Wide, with sidebars", "Chat",
            "Music and video", "Web page", "Large document"])
        XCTAssertEqual(ZoneLayoutKind.allCases.map(\.title),
                       ["Steps into the corner", "Diamond", "Diagonal", "Main and around"])
        XCTAssertEqual(ZoneRoom.allCases.map(\.title),
                       ["Whole screen", "Left half", "Right half", "Top half", "Bottom half"])
        XCTAssertEqual(ZoneSpacing.allCases.map(\.title), ["Close", "Normal", "Wide"])
        XCTAssertEqual(ZonePreviewScreen.allCases.map(\.title),
                       ["This screen", "Laptop", "Large screen", "Very wide screen"])
        XCTAssertEqual(ZoneAnchor.gridOrder.count, 9)
        XCTAssertEqual(Set(ZoneAnchor.gridOrder), Set(ZoneAnchor.allCases))
        let words = ["hull", "satellite", "region", "category", "bundle", "boat", "star"]
        var text = AppKind.allCases.flatMap { [$0.title, $0.groupName] }
        text += AppShape.allCases.map(\.title) + ZoneLayoutKind.allCases.flatMap { [$0.title, $0.detail] }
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
            XCTAssertEqual(sample.blocks.count, 5, screen.title)
            XCTAssertEqual(sample.screen, area)
        }
    }

    // MARK: Every edit leaves a valid setup

    func testAnyChainOfEditsLeavesAValidSetup() {
        var model = model()
        let kinds = AppKind.allCases
        for step in 0..<200 {
            let zones = model.setup.zones
            let zone = zones[step % zones.count].id
            switch step % 9 {
            case 0: model.addZone()
            case 1: model.setTakes(kinds[step % kinds.count], step % 2 == 0, for: zone)
            case 2: model.addApp("com.example.app\(step % 7)", to: zone)
            case 3: model.setAnchor(ZoneAnchor.allCases[step % 9], for: zone)
            case 4: model.setLayout(ZoneLayoutKind.allCases[step % 4], for: zone)
            case 5: if step % 18 == 5 { model.deleteZone(id: zone) }
            case 6: model.moveZones(from: [step % zones.count], to: (step * 3) % (zones.count + 1))
            case 7: model.removeApp("com.example.app\(step % 7)", from: zone)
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
}
