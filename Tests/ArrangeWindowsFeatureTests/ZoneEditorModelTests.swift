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
        XCTAssertEqual(zone.layout, .cornerSteps, "Diagonal, across the corner")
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

    func testDeleteQuestionSaysTheAppsSortByThemselvesAndNamesNoKinds() {
        var setup = ArrangeSetup.standard
        setup.zones[1].apps = ["com.example.a", "com.example.b", "com.example.c"].map { ZoneApp(bundleIdentifier: $0) }
        let model = ZoneEditorModel(setup: setup)
        let note = model.deletionNote(for: "topRight")
        XCTAssertEqual(note?.title, "Delete Top right?")
        XCTAssertEqual(note?.message, "Its apps will go back to sorting by themselves.")
        // The same words for a zone with no listed apps, with one app, and for the zone that takes every other app.
        for zone in model.setup.zones {
            XCTAssertEqual(model.deletionNote(for: zone.id)?.message, "Its apps will go back to sorting by themselves.")
        }
        let words = ["kind", "browser", "chat", "reading", "work apps", "all other"]
        for zone in model.setup.zones {
            let text = (model.deletionNote(for: zone.id)?.message ?? "").lowercased()
            for word in words { XCTAssertFalse(text.contains(word), "\(zone.id): \(word)") }
        }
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

    /// The window shows neither Room nor Size for other apps. A new zone has the whole screen,
    /// and the size for other apps that its place gives: the standard zones' own for the corners
    /// and the middle, medium for the edges.
    func testANewZoneGetsItsSizeForOtherAppsFromItsPlace() {
        XCTAssertEqual(ZoneWindowSize.usual(at: .topLeft), .large)
        XCTAssertEqual(ZoneWindowSize.usual(at: .topRight), .small)
        XCTAssertEqual(ZoneWindowSize.usual(at: .bottomLeft), .medium)
        XCTAssertEqual(ZoneWindowSize.usual(at: .bottomRight), .extraSmall)
        XCTAssertEqual(ZoneWindowSize.usual(at: .middle), .extraLarge)
        for edge in [ZoneAnchor.top, .bottom, .left, .right] {
            XCTAssertEqual(ZoneWindowSize.usual(at: edge), .medium, "\(edge)")
        }
        // The standard zones hold exactly these values, so the rule and the defaults agree.
        for zone in ArrangeSetup.standard.zones {
            XCTAssertEqual(zone.otherAppsSize, .usual(at: zone.anchor), zone.id)
        }
        // New zones take the places in order: free corners, edges, then the middle.
        var model = ZoneEditorModel(setup: ArrangeSetup(zones: [ArrangeSetup.standard.zones.last!]))
        for _ in 0..<5 {
            let id = model.addZone()
            let zone = model.setup.zone(id: id)
            XCTAssertEqual(zone?.otherAppsSize, .usual(at: zone!.anchor), "\(zone!.anchor)")
            XCTAssertEqual(zone?.room, .wholeScreen)
        }
        assertValid(model)
    }

    func testChangingAZonesPlaceChangesItsSizeForOtherAppsAndNothingElseOfTheRoom() {
        var model = model()
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.otherAppsSize, .large)
        model.setAnchor(.bottomRight, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.anchor, .bottomRight)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.otherAppsSize, .extraSmall)
        model.setAnchor(.left, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.otherAppsSize, .medium)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.room, .wholeScreen)
        // The same place again keeps what the zone has.
        var kept = model
        kept.setAnchor(.left, for: "topLeft")
        XCTAssertEqual(kept, model)
        // And a setup that was saved with another size keeps it until the place changes.
        var saved = ArrangeSetup.standard
        saved.zones[0].otherAppsSize = .extraSmall
        var other = ZoneEditorModel(setup: saved)
        other.setAnchor(.topLeft, for: "topLeft")
        XCTAssertEqual(other.setup.zone(id: "topLeft")?.otherAppsSize, .extraSmall)
        other.setAnchor(.top, for: "topLeft")
        XCTAssertEqual(other.setup.zone(id: "topLeft")?.otherAppsSize, .medium)
    }

    func testRoomAndSizeForOtherAppsStayInTheDataAndInTheGoldenPlans() {
        // The data model keeps both, so saved zones decode and plan as they did.
        let zone = ArrangeSetup.standard.zones[0]
        let decoded = try? JSONDecoder().decode(Zone.self, from: JSONEncoder().encode(zone))
        XCTAssertEqual(decoded, zone)
        XCTAssertEqual(decoded?.room, .wholeScreen)
        XCTAssertEqual(decoded?.otherAppsSize, .large)
        // An edit that is not about the place leaves them as they are.
        var model = ZoneEditorModel(setup: .standard)
        model.setSpacing(.wide, for: "topLeft")
        model.setLayout(.diagonal, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.otherAppsSize, .large)
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.room, .wholeScreen)
    }

    func testSetPlace() {
        var model = model()
        model.setAnchor(.bottom, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.anchor, .bottom)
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
        model.setStepsAcrossCorner(true, for: "topLeft")
        model.setAnchor(.top, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diagonal)
        model.setStepsAcrossCorner(true, for: "topLeft")
        XCTAssertEqual(model.setup.zone(id: "topLeft")?.layout, .diagonal)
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

    func testCoverAndSizeStayInTheirRangesAndOnlyApplyToMainAndAround() {
        var model = model()
        model.setCover(5, for: "middle")
        model.setSize(-1, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: 1.0, aroundShare: 0.05)))
        model.setCover(.nan, for: "middle")
        XCTAssertEqual(model.setup.zone(id: "middle")?.layout,
                       .mainAndAround(MainAndAround(overlap: 0.5, aroundShare: 0.05)))
        let before = model.setup
        model.setCover(0.5, for: "topLeft")
        model.setSize(0.5, for: "topLeft")
        XCTAssertEqual(model.setup, before, "a corner zone has no Cover or Size")
    }

    func testSpacingAndKeepInReach() {
        var model = model()
        model.setSpacing(.wide, for: "topLeft")
        model.setKeepsInReach(true, for: "topLeft")
        let zone = model.setup.zone(id: "topLeft")
        XCTAssertEqual(zone?.spacing, .wide)
        XCTAssertEqual(zone?.keepsInReach, true)
        model.setKeepsInReach(false, for: "bottomRight")
        XCTAssertEqual(model.setup.zone(id: "bottomRight")?.keepsInReach, false)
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

    // MARK: The size that the menu shows

    func testTheShownSizeIsTheChosenSizeElseTheNearestToTheAppsShape() {
        var model = model()
        let cases: [(String, String?, ZoneWindowSize)] = [
            ("com.apple.MobileSMS", "public.app-category.social-networking", .extraSmall), // chat
            ("com.apple.mail", nil, .medium),                                              // three panes
            ("com.apple.Music", "public.app-category.music", .medium),                     // player
            ("com.t3tools.t3code", nil, .large),                                           // document
            ("com.ardia.browser", nil, .extraLarge),                                       // browser
            ("com.apple.reminders", nil, .tall),                                           // tall list
        ]
        for (id, category, size) in cases {
            let info = AppInfo(bundleIdentifier: id, category: category, isBrowser: false)
            XCTAssertEqual(model.shownSize(of: id, in: "middle", info: info), size, id)
        }
        // With no installed app, the identifier alone gives a known shape.
        XCTAssertEqual(model.shownSize(of: "com.apple.reminders", in: "bottomLeft", info: nil), .tall)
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
        // Podcasts is not listed; its shown size is Medium (a player).
        model.chooseAppSize(.medium, for: "com.apple.podcasts", in: "topRight", info: nil)
        XCTAssertEqual(model, before, "an app is not listed for no reason")
        // Mail is listed with no size: its shown size changes nothing too.
        model.chooseAppSize(.medium, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertEqual(model, before)
    }

    func testChoosingAnotherSizeSavesIt() {
        var model = model()
        // A listed app keeps its place and gets the size.
        model.chooseAppSize(.tall, for: "com.apple.mail", in: "bottomLeft", info: nil)
        XCTAssertEqual(model.setup.zone(id: "bottomLeft")?.apps.first,
                       ZoneApp(bundleIdentifier: "com.apple.mail", size: .tall))
        // An app that is not listed is listed at the end of the zone, with the size.
        model.chooseAppSize(.large, for: "com.apple.podcasts", in: "topRight", info: nil)
        XCTAssertEqual(model.setup.zone(id: "topRight")?.apps.last,
                       ZoneApp(bundleIdentifier: "com.apple.podcasts", size: .large))
        assertValid(model)
    }

    func testTallIsTheTallListsShape() {
        XCTAssertEqual(ZoneWindowSize.tall.rule, AppShape.tallList.rule)
        XCTAssertEqual(ZoneWindowSize.tall.size, CGSize(width: 600, height: 1000))
        XCTAssertEqual(ZoneWindowSize.steps, ZoneWindowSize.allCases.filter { $0 != .tall })
        // It is saved and read back like the others.
        let app = ZoneApp(bundleIdentifier: "com.apple.reminders", size: .tall)
        XCTAssertEqual(try JSONDecoder().decode(ZoneApp.self, from: JSONEncoder().encode(app)), app)
        // No place gives it as a zone's size for other apps.
        XCTAssertFalse(ZoneAnchor.allCases.contains { ZoneWindowSize.usual(at: $0) == .tall })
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
        // The catch-all survives a new zone and the deletion of another.
        model.addZone()
        model.deleteZone(id: "bottomLeft")
        XCTAssertEqual(model.catchAllID, "topRight")
        assertValid(model)
    }

    // MARK: The words

    func testTheWordsAreThoseOfTheDesign() {
        XCTAssertEqual(ZoneWindowSize.allCases.map(\.title),
                       ["Extra small", "Small", "Medium", "Large", "Extra large", "Tall"])
        XCTAssertFalse(ZoneWindowSize.allCases.map(\.title).contains("Usual"), "the menu never shows Usual")
        XCTAssertEqual(AppRole.allCases.map(\.title), ["Main", "Around"])
        XCTAssertEqual(ZoneLayoutKind.allCases.map(\.title),
                       ["Diagonal", "Main and around"])
        XCTAssertEqual(ZoneRoom.allCases.map(\.title),
                       ["Whole screen", "Left half", "Right half", "Top half", "Bottom half"])
        XCTAssertEqual(ZoneSpacing.allCases.map(\.title), ["Close", "Normal", "Wide"])
        XCTAssertEqual(ZonePreviewScreen.allCases.map(\.title),
                       ["This screen", "Laptop", "Large screen", "Very wide screen"])
        XCTAssertEqual(ZoneAnchor.gridOrder.count, 9)
        XCTAssertEqual(Set(ZoneAnchor.gridOrder), Set(ZoneAnchor.allCases))
        let words = ["hull", "satellite", "region", "category", "bundle", "boat", "star"]
        let text = ZoneWindowSize.allCases.map(\.title) + AppRole.allCases.flatMap { [$0.title, $0.detail] } + ZoneLayoutKind.allCases.map(\.title) + [ZoneLayout.cornerSteps, .diagonal, .mainAndAround(MainAndAround())].flatMap { layout in ZoneAnchor.allCases.map { ZoneLayoutKind.detail(of: layout, at: $0) } }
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
        for step in 0..<200 {
            let zones = model.setup.zones
            let zone = zones[step % zones.count].id
            switch step % 9 {
            case 0: model.addZone()
            case 1: model.moveApp("com.example.app\(step % 5)", to: zones[(step / 9) % zones.count].id)
            case 2: model.addApp("com.example.app\(step % 7)", to: zone)
            case 3: model.setAnchor(ZoneAnchor.allCases[step % 9], for: zone)
            case 4: model.setLayout(ZoneLayoutKind.allCases[step % 2], for: zone); model.setStepsAcrossCorner(step % 4 < 2, for: zone)
            case 5: if step % 18 == 5 { model.deleteZone(id: zone) }
            case 6: model.moveZones(from: [step % zones.count], to: (step * 3) % (zones.count + 1))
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
}
