import XCTest
@testable import ArrangeWindowsFeature

final class ArrangeSetupTests: XCTestCase {
    // MARK: The old tables, copied, as the reference

    /// `AppRegions.known` (since removed) as it was before zones.
    private static let oldKnown: [String: String] = {
        var known: [String: String] = [:]
        let lists: [String: [String]] = [
            "topLeft": ["com.ardia.browser"],
            "topRight": ["io.raindrop.macapp", "com.apple.podcasts", "com.ranchero.NetNewsWire-Evergreen"],
            "middle": ["com.t3tools.t3code", "com.anthropic.claudefordesktop", "com.microsoft.Word",
                       "com.microsoft.Excel", "com.butterpaper.desktop", "com.apple.finder"],
            "bottomLeft": [
                "com.apple.mail", "com.apple.Notes", "com.apple.reminders", "com.apple.iCal",
                "com.apple.AddressBook", "com.microsoft.Outlook", "com.microsoft.onenote.mac", "md.obsidian",
                "com.flexibits.fantastical2.mac", "com.culturedcode.ThingsMac", "com.todoist.mac.Todoist",
                "com.omnigroup.OmniFocus4", "com.mimestream.Mimestream", "com.readdle.SparkDesktop",
            ],
            "bottomRight": ["com.apple.mobilephone", "com.tinyspeck.slackmacgap", "com.microsoft.teams2",
                            "us.zoom.xos", "ru.keepcoder.Telegram"],
        ]
        for (region, ids) in lists { for id in ids { known[id] = region } }
        return known
    }()

    /// `AppRegions.order` as it was.
    private static let oldOrder: [String: Int] = [
        "com.apple.MobileSMS": 0, "com.facebook.archon": 1, "com.facebook.messenger.desktop": 1,
        "net.whatsapp.WhatsApp": 2, "org.whispersystems.signal-desktop": 3,
        "com.apple.mail": 0, "com.apple.iCal": 1, "com.apple.Notes": 2, "com.apple.reminders": 3,
    ]

    /// `AppRegions.categoryRegions` as it was.
    private static let oldCategories: [String: String] = [
        "public.app-category.social-networking": "bottomRight",
        "public.app-category.music": "topRight",
        "public.app-category.news": "topRight",
        "public.app-category.books": "topRight",
        "public.app-category.video": "topRight",
        "public.app-category.entertainment": "topRight",
    ]

    private static let social = "public.app-category.social-networking"

    /// The removed `AppRegions`, as the reference: the person's choice, the known list, the
    /// category, then browser or middle.
    private struct OldRegions {
        var chosen: [String: String] = [:]

        func region(for app: AppInfo) -> String {
            if let id = app.bundleIdentifier,
               let region = AppProfiles.match(id, in: chosen) ?? AppProfiles.match(id, in: ArrangeSetupTests.oldKnown) {
                return region
            }
            if let category = app.category, let region = ArrangeSetupTests.oldCategories[category] { return region }
            return app.isBrowser ? "topLeft" : "middle"
        }
    }

    private func app(_ id: String?, category: String? = nil, browser: Bool = false) -> AppInfo {
        AppInfo(bundleIdentifier: id, category: category, isBrowser: browser)
    }

    private func zone(_ app: AppInfo, in setup: ArrangeSetup = .standard) -> String {
        AppZones.zone(for: app, in: setup)
    }

    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let suite = "ArrangeSetupTests.\(name)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    // MARK: The standard setup

    func testStandardHasTheFiveOldRegions() {
        // Back to front, as the arranger raises them.
        XCTAssertEqual(ArrangeSetup.standard.zones.map(\.id), ["topLeft", "topRight", "bottomLeft", "bottomRight", "middle"])
        XCTAssertEqual(Set(ArrangeSetup.standard.zones.map(\.id)), Set(LegacyRegion.allCases.map(\.rawValue)))
        for region in LegacyRegion.allCases {
            guard let zone = ArrangeSetup.standard.zone(id: region.rawValue) else { return XCTFail(region.rawValue) }
            XCTAssertEqual(zone.name, region.title)
            XCTAssertEqual(zone.keepsInReach, region.isPriority, region.rawValue)
            XCTAssertEqual(zone.otherAppsSize.size, region.windowSize, region.rawValue)
            XCTAssertEqual(zone.anchor.corner, region.corner, region.rawValue)
            XCTAssertEqual(zone.room, .wholeScreen)
            XCTAssertEqual(zone.spacing, .normal)
        }
        XCTAssertEqual(ArrangeSetup.standard.zone(id: "middle")?.layout, .mainAndAround(MainAndAround()))
    }

    func testStandardSpacingIsTheOldStep() {
        XCTAssertEqual(ZoneSpacing.normal.step, WindowLayout.step)
        XCTAssertEqual(ZoneSpacing.normal.minimumStep, WindowLayout.minimumStep)
    }

    func testStandardIsValid() {
        XCTAssertEqual(ArrangeSetup.standard.normalized(), ArrangeSetup.standard)
    }

    func testStandardSortsKnownAppsLikeTheOldRegions() {
        for (id, region) in Self.oldKnown {
            XCTAssertEqual(zone(app(id)), region, id)
            XCTAssertEqual(zone(app(id + ".beta")), region, id + ".beta")
            XCTAssertEqual(zone(app(id.uppercased())), region, id.uppercased())
        }
    }

    func testStandardSortsOrderedAppsLikeTheOldRegions() {
        // The chat apps get their region from their App Store category; a list names them too.
        for (id, _) in Self.oldOrder where Self.oldKnown[id] == nil {
            XCTAssertEqual(zone(app(id, category: Self.social)), "bottomRight", id)
            XCTAssertEqual(zone(app(id)), "bottomRight", "\(id) is listed, so it needs no category")
        }
        for id in ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"] {
            XCTAssertEqual(zone(app(id, category: "public.app-category.productivity")), "bottomLeft", id)
        }
    }

    func testStandardSortsCategoriesLikeTheOldRegions() {
        for (category, region) in Self.oldCategories {
            XCTAssertEqual(zone(app("com.example.unlisted", category: category)), region, category)
            XCTAssertEqual(zone(app(nil, category: category)), region, category)
        }
    }

    func testStandardSortsBrowsersAndOtherAppsLikeTheOldRegions() {
        XCTAssertEqual(zone(app("com.google.Chrome", browser: true)), "topLeft")
        XCTAssertEqual(zone(app("com.example.unknown")), "middle")
        XCTAssertEqual(zone(app(nil)), "middle")
        XCTAssertEqual(zone(app("com.example.dev", category: "public.app-category.developer-tools")), "middle")
        // A longer identifier that only starts the same is another app.
        XCTAssertEqual(zone(app("com.apple.mailextra")), "middle")
    }

    /// Every kind of input, against the old region rules, for every app the old tables name.
    func testStandardAgreesWithTheOldRegionsEverywhere() {
        let old = OldRegions()
        let ids = Set(Self.oldKnown.keys).union(Self.oldOrder.keys).union(["com.example.unlisted", "com.google.Chrome"])
        // The chat apps that only the old order names have no region of their own without a category.
        let listedOnly: Set<String> = ["com.apple.MobileSMS", "com.facebook.archon", "com.facebook.messenger.desktop",
                                      "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"]
        let categories: [String?] = [nil, "public.app-category.productivity", "public.app-category.developer-tools"]
            + Self.oldCategories.keys.map { Optional($0) }
        for id in ids {
            for category in categories {
                for browser in [false, true] {
                    if listedOnly.contains(id), category != Self.social { continue }
                    let info = app(id, category: category, browser: browser)
                    XCTAssertEqual(zone(info), old.region(for: info), "\(id) \(category ?? "-") \(browser)")
                }
            }
        }
    }

    func testRanksFollowTheOldOrder() {
        let zones = AppZones(setup: .standard)
        for (id, _) in Self.oldOrder {
            XCTAssertNotNil(zones.rank(for: app(id)), id)
        }
        // The same order inside each region. The two Messenger builds shared a place; now one is next.
        for region in ["bottomLeft", "bottomRight"] {
            let ids = Self.oldOrder.keys.filter { id in
                zone(app(id, category: Self.social)) == region
                    || (region == "bottomLeft" && Self.oldKnown[id] == "bottomLeft")
            }
            let byOld = ids.sorted { (Self.oldOrder[$0]!, $0) < (Self.oldOrder[$1]!, $1) }
            let byNew = ids.sorted { zones.rank(for: app($0))! < zones.rank(for: app($1))! }
            XCTAssertEqual(byOld.filter { $0 != "com.facebook.messenger.desktop" },
                           byNew.filter { $0 != "com.facebook.messenger.desktop" }, region)
        }
        XCTAssertNil(zones.rank(for: app("com.example.unlisted")))
        XCTAssertEqual(zones.rank(for: app("com.apple.mail.beta")), 0)
        XCTAssertEqual(zones.listedApp(for: app("com.t3tools.t3code"))?.role, .main)
    }

    func testAListingWinsOverTheKind() {
        var setup = ArrangeSetup.standard
        setup.zones[0].apps.append(ZoneApp(bundleIdentifier: "com.apple.mail"))
        setup.zones[2].apps.removeAll { $0.bundleIdentifier == "com.apple.mail" }
        XCTAssertEqual(zone(app("com.apple.mail"), in: setup), "topLeft")
        XCTAssertEqual(zone(app("com.apple.mail.beta"), in: setup), "topLeft")
        XCTAssertEqual(zone(app("com.apple.Notes"), in: setup), "bottomLeft")
    }

    func testTheLongestListingWins() {
        var setup = ArrangeSetup.standard
        setup.zones[0].apps = [ZoneApp(bundleIdentifier: "com.example")]
        setup.zones[1].apps = [ZoneApp(bundleIdentifier: "com.example.sub")]
        XCTAssertEqual(zone(app("com.example.other"), in: setup), "topLeft")
        XCTAssertEqual(zone(app("com.example.sub.beta"), in: setup), "topRight")
    }

    func testAKindGoesToTheZoneThatTakesIt() {
        var setup = ArrangeSetup.standard
        setup.zones[0].takes.insert(.chat)
        setup.zones[3].takes.remove(.chat)
        XCTAssertEqual(zone(app("com.example.chat", category: Self.social), in: setup), "topLeft")
        XCTAssertEqual(zone(app("com.tinyspeck.slackmacgap"), in: setup), "topLeft")
    }

    // MARK: Storage

    func testCodableRoundTrip() throws {
        var setup = ArrangeSetup.standard
        setup.zones[0].layout = .diagonal
        setup.zones[0].room = .leftHalf
        setup.zones[0].spacing = .wide
        setup.zones[4].layout = .mainAndAround(MainAndAround(overlap: 0.5, aroundShare: 0.6))
        setup.zones[4].apps.append(ZoneApp(bundleIdentifier: "com.example.app", role: .around, size: .extraSmall))
        for value in [ArrangeSetup.standard, setup] {
            let data = try JSONEncoder().encode(value)
            XCTAssertEqual(try JSONDecoder().decode(ArrangeSetup.self, from: data), value)
        }
    }

    func testSavingStandardRemovesTheKey() throws {
        let defaults = try defaults()
        var setup = ArrangeSetup.standard
        setup.zones[0].name = "Browsers"
        setup.save(to: defaults)
        XCTAssertNotNil(defaults.data(forKey: ArrangeSetup.defaultsKey))
        XCTAssertEqual(ArrangeSetup.load(from: defaults), setup)
        ArrangeSetup.standard.save(to: defaults)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.defaultsKey))
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
    }

    func testNoKeyGivesStandard() throws {
        XCTAssertEqual(ArrangeSetup.load(from: try defaults()), .standard)
    }

    func testUndecodableValueGivesStandardAndStays() throws {
        let defaults = try defaults()
        let junk = Data("not json".utf8)
        defaults.set(junk, forKey: ArrangeSetup.defaultsKey)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.defaultsKey), junk)
        // Not even Data.
        defaults.set("text", forKey: ArrangeSetup.defaultsKey)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
    }

    func testNewerVersionGivesStandardAndStays() throws {
        let defaults = try defaults()
        var newer = ArrangeSetup.standard
        newer.zones[0].name = "Edited"
        newer.version = ArrangeSetup.version + 1
        let data = try JSONEncoder().encode(newer)
        defaults.set(data, forKey: ArrangeSetup.defaultsKey)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.defaultsKey), data)
        // A newer version whose shape this app does not know is the same.
        let future = Data(#"{"version": 99, "layers": []}"#.utf8)
        defaults.set(future, forKey: ArrangeSetup.defaultsKey)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.defaultsKey), future)
    }

    func testTheFirstSaveKeepsAnUnreadableValue() throws {
        let defaults = try defaults()
        let junk = Data("not json".utf8)
        defaults.set(junk, forKey: ArrangeSetup.defaultsKey)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.unreadableKey))
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.unreadableKey), "loading alone copies nothing")
        var edited = ArrangeSetup.standard
        edited.zones[0].name = "Browsers"
        edited.save(to: defaults)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.unreadableKey), junk)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), edited)
        // A second save does not touch the copy, and a readable value is never copied.
        edited.zones[0].name = "Web"
        edited.save(to: defaults)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.unreadableKey), junk)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), edited)
    }

    func testAnUnreadableValueFromANewerAppIsKeptAndTheOldCopyStays() throws {
        let defaults = try defaults()
        let future = Data(#"{"version": 99, "layers": []}"#.utf8)
        defaults.set(future, forKey: ArrangeSetup.defaultsKey)
        // Saving the standard setup removes the key, so the copy is the only one left.
        ArrangeSetup.standard.save(to: defaults)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.defaultsKey))
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.unreadableKey), future)
        // Another unreadable value later does not overwrite the first copy.
        defaults.set(Data("junk".utf8), forKey: ArrangeSetup.defaultsKey)
        var edited = ArrangeSetup.standard
        edited.zones[1].name = "Reading"
        edited.save(to: defaults)
        XCTAssertEqual(defaults.data(forKey: ArrangeSetup.unreadableKey), future)
    }

    func testASaveOverAReadableValueMakesNoCopy() throws {
        let defaults = try defaults()
        var edited = ArrangeSetup.standard
        edited.zones[0].name = "Browsers"
        edited.save(to: defaults)
        edited.zones[0].name = "Web"
        edited.save(to: defaults)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.unreadableKey))
    }

    func testLoadNormalizes() throws {
        let defaults = try defaults()
        var setup = ArrangeSetup.standard
        setup.zones[4].takes = [.work]
        // Written by hand, with no zone that takes every other app.
        defaults.set(try JSONEncoder().encode(setup), forKey: ArrangeSetup.defaultsKey)
        XCTAssertTrue(ArrangeSetup.load(from: defaults).zones[4].takes.contains(.other))
    }

    // MARK: Migration

    func testMigrationMovesChoicesToTheEndOfTheirZoneList() {
        let setup = ArrangeSetup.migrated(choices: [
            "com.apple.mail": "middle",          // a built-in listing moves
            "com.example.chat": "bottomRight",
            "com.example.news": "topLeft",
            "com.example.gone": "nowhere",        // names no zone
        ])
        XCTAssertEqual(setup.zone(id: "middle")?.apps.map(\.bundleIdentifier), ["com.t3tools.t3code", "com.apple.mail"])
        XCTAssertEqual(setup.zone(id: "bottomLeft")?.apps.map(\.bundleIdentifier),
                       ["com.apple.iCal", "com.apple.Notes", "com.apple.reminders"])
        XCTAssertEqual(setup.zone(id: "bottomRight")?.apps.map(\.bundleIdentifier).last, "com.example.chat")
        XCTAssertEqual(setup.zone(id: "topLeft")?.apps.map(\.bundleIdentifier), ["com.example.news"])
        XCTAssertEqual(zone(app("com.apple.mail"), in: setup), "middle")
        XCTAssertEqual(zone(app("com.example.chat"), in: setup), "bottomRight")
        XCTAssertEqual(zone(app("com.example.gone"), in: setup), "middle")
        XCTAssertEqual(AppZones(setup: setup).rank(for: app("com.example.chat")), 5)
    }

    /// A saved choice that names the zone the app already goes to changes nothing: Mail keeps its
    /// place in the list, and Finder (sorted to the middle by its kind) is not listed.
    func testMigrationSkipsAChoiceThatChangesNothing() {
        let setup = ArrangeSetup.migrated(choices: ["com.apple.mail": "bottomLeft", "com.apple.finder": "middle"])
        XCTAssertEqual(setup, .standard)
        XCTAssertEqual(AppZones(setup: setup).rank(for: app("com.apple.mail")), 0)
        XCTAssertNil(AppZones(setup: setup).rank(for: app("com.apple.finder")))
        // The same choices next to one that changes something: only that one moves.
        let mixed = ArrangeSetup.migrated(choices: ["com.apple.mail": "bottomLeft", "net.whatsapp.WhatsApp": "topRight"])
        XCTAssertEqual(mixed.zone(id: "bottomLeft")?.apps, ArrangeSetup.standard.zone(id: "bottomLeft")?.apps)
        XCTAssertEqual(mixed.zone(id: "topRight")?.apps.map(\.bundleIdentifier), ["net.whatsapp.WhatsApp"])
        XCTAssertFalse(mixed.zone(id: "bottomRight")?.apps.map(\.bundleIdentifier).contains("net.whatsapp.WhatsApp") ?? true)
    }

    func testMigrationWithNoChoicesIsStandard() {
        XCTAssertEqual(ArrangeSetup.migrated(choices: [:]), .standard)
    }

    func testLoadMigratesTheOldKeyOnce() throws {
        let defaults = try defaults()
        defaults.set(["com.example.app": "topRight", "com.apple.mail": "middle"], forKey: LegacyRegion.defaultsKey)
        let setup = ArrangeSetup.load(from: defaults)
        XCTAssertEqual(zone(app("com.example.app"), in: setup), "topRight")
        XCTAssertEqual(zone(app("com.apple.mail"), in: setup), "middle")
        XCTAssertNil(defaults.object(forKey: LegacyRegion.defaultsKey))
        XCTAssertNotNil(defaults.data(forKey: ArrangeSetup.defaultsKey))
        XCTAssertEqual(ArrangeSetup.load(from: defaults), setup)
    }

    func testLoadIgnoresAnEmptyOldKey() throws {
        let defaults = try defaults()
        defaults.set([String: String](), forKey: LegacyRegion.defaultsKey)
        XCTAssertEqual(ArrangeSetup.load(from: defaults), .standard)
        XCTAssertNil(defaults.object(forKey: ArrangeSetup.defaultsKey))
    }

    func testTheOldChoicesStillSortTheSameWay() {
        // What the person saw before (a choice wins over everything) is what they see after.
        var old = OldRegions()
        old.chosen = ["com.apple.mail": "middle", "net.whatsapp.WhatsApp": "topRight", "com.example.thing": "bottomLeft"]
        let setup = ArrangeSetup.migrated(choices: old.chosen)
        for id in ["com.apple.mail", "net.whatsapp.WhatsApp", "com.example.thing", "com.apple.Notes", "com.google.Chrome"] {
            let info = app(id, category: id.contains("WhatsApp") ? Self.social : nil, browser: id.contains("Chrome"))
            XCTAssertEqual(zone(info, in: setup), old.region(for: info), id)
        }
    }

    // MARK: Keeping a setup valid

    func testDeletingAZoneSendsItsKindsToTheCatchAll() {
        let setup = ArrangeSetup.standard.deletingZone(id: "topRight")
        XCTAssertNil(setup.zone(id: "topRight"))
        XCTAssertEqual(setup.zone(id: "middle")?.takes, [.work, .other, .reading])
        XCTAssertEqual(zone(app("com.apple.podcasts"), in: setup), "middle")
        XCTAssertEqual(zone(app("com.example.song", category: "public.app-category.music"), in: setup), "middle")
    }

    func testDeletingAZoneSendsItsAppsBackToSorting() {
        var setup = ArrangeSetup.standard
        setup.zones[1].apps = [ZoneApp(bundleIdentifier: "com.apple.mail"), ZoneApp(bundleIdentifier: "com.example.plain")]
        setup.zones[2].apps.removeAll { $0.bundleIdentifier == "com.apple.mail" }
        XCTAssertEqual(zone(app("com.apple.mail"), in: setup), "topRight")
        let after = setup.deletingZone(id: "topRight")
        // Mail is not moved to another list: its kind (planning) takes it to Bottom left again.
        XCTAssertEqual(zone(app("com.apple.mail"), in: after), "bottomLeft")
        XCTAssertEqual(zone(app("com.example.plain"), in: after), "middle")
        XCTAssertFalse(after.zones.flatMap(\.apps).contains { $0.bundleIdentifier == "com.example.plain" })
    }

    func testDeletingTheCatchAllMovesItsKindsToTheFirstMainAndAroundZone() {
        var setup = ArrangeSetup.standard
        // Make Top left the catch-all, and put a Main and around zone first.
        setup.zones[0].takes = [.browsers, .other]
        setup.zones[4].takes = [.work]
        setup.zones[1].layout = .mainAndAround(MainAndAround())
        let after = setup.deletingZone(id: "topLeft")
        XCTAssertEqual(after.zone(id: "topRight")?.takes, [.reading, .browsers, .other])
        XCTAssertEqual(zone(app("com.google.Chrome", browser: true), in: after), "topRight")
        // With no Main and around zone left, the last zone gets them.
        var plain = ArrangeSetup.standard
        plain.zones[4].layout = .diamond
        plain.zones[4].takes = [.work]
        plain.zones[0].takes = [.browsers, .other]
        let last = plain.deletingZone(id: "topLeft")
        XCTAssertEqual(last.zones.last?.takes, [.work, .browsers, .other])
    }

    func testTheLastZoneCannotBeDeleted() {
        let one = ArrangeSetup(zones: [ArrangeSetup.standard.zones[4]])
        XCTAssertEqual(one.deletingZone(id: "middle"), one)
        XCTAssertEqual(ArrangeSetup.standard.deletingZone(id: "nothing"), .standard)
    }

    func testTheCatchAllAlwaysExists() {
        var setup = ArrangeSetup.standard
        for index in setup.zones.indices { setup.zones[index].takes.remove(.other) }
        XCTAssertEqual(setup.normalized().catchAllZone?.id, "middle")
        // Without a Main and around zone it is the last zone.
        for index in setup.zones.indices { setup.zones[index].layout = .diamond }
        XCTAssertEqual(setup.normalized().catchAllZone?.id, "middle")
        setup.zones.removeLast()
        XCTAssertEqual(setup.normalized().catchAllZone?.id, "bottomRight")
        // Never two.
        var two = ArrangeSetup.standard
        two.zones[0].takes.insert(.other)
        XCTAssertEqual(two.normalized().zones.filter { $0.takes.contains(.other) }.map(\.id), ["topLeft"])
        // Never none, with every sort of delete.
        var current = ArrangeSetup.standard
        for id in ["middle", "topLeft", "bottomRight", "topRight"] {
            current = current.deletingZone(id: id)
            XCTAssertNotNil(current.catchAllZone, id)
        }
        XCTAssertEqual(current.zones.map(\.id), ["bottomLeft"])
        XCTAssertEqual(zone(app("com.example.unknown"), in: current), "bottomLeft")
        // No zone at all is the standard zones.
        XCTAssertEqual(ArrangeSetup(zones: []).normalized(), .standard)
    }

    func testStepsIntoTheCornerOnANonCornerPlaceBecomesDiamond() {
        var setup = ArrangeSetup.standard
        for anchor in ZoneAnchor.allCases {
            setup.zones[0].anchor = anchor
            setup.zones[0].layout = .cornerSteps
            let layout = setup.normalized().zones[0].layout
            XCTAssertEqual(layout, anchor.corner == nil ? .diamond : .cornerSteps, "\(anchor)")
        }
        // Other layouts stay on any place.
        setup.zones[0].anchor = .top
        setup.zones[0].layout = .diagonal
        XCTAssertEqual(setup.normalized().zones[0].layout, .diagonal)
    }

    func testAKindAndAnAppBelongToOneZone() {
        var setup = ArrangeSetup.standard
        setup.zones[0].takes.insert(.chat)
        setup.zones[0].apps = [ZoneApp(bundleIdentifier: "com.example.a"), ZoneApp(bundleIdentifier: "COM.EXAMPLE.A")]
        setup.zones[1].apps = [ZoneApp(bundleIdentifier: "com.example.a")]
        let normal = setup.normalized()
        XCTAssertEqual(normal.zones.filter { $0.takes.contains(.chat) }.map(\.id), ["topLeft"])
        XCTAssertEqual(normal.zones.flatMap(\.apps).filter { $0.bundleIdentifier.lowercased() == "com.example.a" }.count, 1)
        XCTAssertEqual(normal.zones[0].apps.map(\.bundleIdentifier), ["com.example.a"])
    }

    func testZonesNeedDifferentIDs() {
        var setup = ArrangeSetup.standard
        setup.zones.append(setup.zones[0])
        XCTAssertEqual(setup.normalized(), .standard)
    }

    func testMainAndAroundValuesStayInRange() {
        var setup = ArrangeSetup.standard
        setup.zones[4].layout = .mainAndAround(MainAndAround(overlap: 2, aroundShare: .nan))
        XCTAssertEqual(setup.normalized().zones[4].layout, .mainAndAround(MainAndAround(overlap: 0.9, aroundShare: 0.65)))
        setup.zones[4].layout = .mainAndAround(MainAndAround(overlap: 0, aroundShare: 0.1))
        XCTAssertEqual(setup.normalized().zones[4].layout, .mainAndAround(MainAndAround(overlap: 0.4, aroundShare: 0.4)))
    }

    func testNormalizingChangesNothingTwice() {
        var setup = ArrangeSetup.standard
        setup.zones[0].anchor = .left
        setup.zones[2].takes.insert(.work)
        setup.zones[3].apps.append(ZoneApp(bundleIdentifier: "com.apple.mail"))
        XCTAssertEqual(setup.normalized().normalized(), setup.normalized())
    }

    func testRoomsAreSharesOfTheArea() {
        let area = CGRect(x: 0, y: 25, width: 2000, height: 1000)
        XCTAssertEqual(ZoneRoom.wholeScreen.rect(in: area), area)
        XCTAssertEqual(ZoneRoom.leftHalf.rect(in: area), CGRect(x: 0, y: 25, width: 1000, height: 1000))
        XCTAssertEqual(ZoneRoom.rightHalf.rect(in: area), CGRect(x: 1000, y: 25, width: 1000, height: 1000))
        XCTAssertEqual(ZoneRoom.topHalf.rect(in: area), CGRect(x: 0, y: 25, width: 2000, height: 500))
        XCTAssertEqual(ZoneRoom.bottomHalf.rect(in: area), CGRect(x: 0, y: 525, width: 2000, height: 500))
    }
}
