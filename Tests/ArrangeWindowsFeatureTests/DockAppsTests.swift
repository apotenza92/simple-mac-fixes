import Foundation
import XCTest
@testable import ArrangeWindowsFeature

/// The zones list the apps kept in the Dock (the owner's request).
final class DockAppsTests: XCTestCase {
    private func app(_ id: String, category: String? = nil, browser: Bool = false) -> AppInfo {
        AppInfo(bundleIdentifier: id, category: category, isBrowser: browser)
    }

    private func listed(_ setup: ArrangeSetup, _ zone: String) -> [String] {
        setup.zone(id: zone)?.apps.map(\.bundleIdentifier) ?? []
    }

    /// A new install lists only the apps of the Dock: the built-in apps that are there, in their
    /// built-in order, then the other Dock apps, each in the zone that it sorts to by itself.
    func testANewInstallListsOnlyTheAppsOfTheDock() {
        let dock = [app("com.google.Chrome", browser: true), app("com.apple.Notes"), app("com.apple.mail"),
                    app("com.apple.Music", category: "public.app-category.music"),
                    app("com.facebook.messenger.desktop.beta"), app("com.apple.MobileSMS"),
                    app("com.apple.systempreferences")]
        let setup = ArrangeSetup.standard.withDockApps(dock, seen: nil)
        XCTAssertEqual(listed(setup, "topLeft"), ["com.google.Chrome"])
        // Music is listed in the middle zone of the standard setup (the owner's own setup).
        XCTAssertEqual(listed(setup, "topRight"), [])
        XCTAssertEqual(listed(setup, "bottomLeft"), ["com.apple.mail", "com.apple.Notes"])
        // A beta build in the Dock keeps the built-in listing that covers it, and is not listed twice.
        XCTAssertEqual(listed(setup, "bottomRight"), ["com.apple.MobileSMS", "com.facebook.messenger.desktop"])
        // T3 Code is not in this Dock, so it is not listed.
        // System Settings follows Other apps in the standard setup, so it is not listed.
        XCTAssertEqual(listed(setup, "middle"), ["com.apple.Music"])
        XCTAssertEqual(setup.followsOtherApps, ArrangeSetup.standard.followsOtherApps)
        XCTAssertEqual(setup, setup.normalized())
        // Listing an app does not change its zone.
        for info in dock {
            XCTAssertEqual(AppZones(setup: setup).zone(for: info), AppZones(setup: .standard).zone(for: info))
        }
    }

    /// Later, an app added to the Dock is listed at the end of its zone's list; an app that left
    /// the Dock stays; an app that the person took out of a list does not come back.
    func testLaterOnlyNewDockAppsAreAddedAndNothingIsRemoved() {
        let first = [app("com.apple.mail"), app("com.apple.Notes"), app("com.apple.MobileSMS")]
        var setup = ArrangeSetup.standard.withDockApps(first, seen: nil)
        var seen = DockApps.seen(nil, adding: first)
        // The person takes Notes out of its list.
        setup.zones[setup.zones.firstIndex { $0.id == "bottomLeft" }!].apps.removeAll { $0.bundleIdentifier == "com.apple.Notes" }
        // Mail leaves the Dock and Safari arrives.
        let second = [app("com.apple.Notes"), app("com.apple.MobileSMS"), app("com.apple.Safari", browser: true)]
        setup = setup.withDockApps(second, seen: seen)
        seen = DockApps.seen(seen, adding: second)
        XCTAssertEqual(listed(setup, "bottomLeft"), ["com.apple.mail"])
        XCTAssertEqual(listed(setup, "topLeft"), ["com.apple.Safari"])
        XCTAssertEqual(listed(setup, "bottomRight"), ["com.apple.MobileSMS"])
        XCTAssertEqual(seen, ["com.apple.mail", "com.apple.notes", "com.apple.mobilesms", "com.apple.safari"])
        // Notes, taken out by the person, follows Other apps (the Middle zone), not its kind.
        XCTAssertEqual(setup.followsOtherApps, (ArrangeSetup.standard.followsOtherApps ?? []) + ["com.apple.Notes"])
        XCTAssertEqual(AppZones(setup: setup).zone(for: app("com.apple.Notes")), "middle")
        // The same Dock again changes nothing.
        XCTAssertEqual(setup.withDockApps(second, seen: seen), setup)
    }

    /// A person who edited the zones before this keeps every listed app: Dock apps are only added.
    func testAnEditedSetupKeepsItsListsTheFirstTime() {
        var edited = ArrangeSetup.standard
        edited.zones[0].apps.append(ZoneApp(bundleIdentifier: "com.example.kept", size: .small))
        let setup = edited.withDockApps([app("com.apple.Safari", browser: true)], seen: nil)
        XCTAssertEqual(listed(setup, "topLeft"), ["com.ardia.browser", "com.google.Chrome", "com.example.kept", "com.apple.Safari"])
        XCTAssertEqual(listed(setup, "bottomRight"), listed(.standard, "bottomRight"))
        // An app listed in another zone stays there.
        var moved = ArrangeSetup.standard
        moved.zones[0].apps.append(ZoneApp(bundleIdentifier: "com.apple.Music"))
        let after = moved.withDockApps([app("com.apple.Music", category: "public.app-category.music")], seen: [])
        XCTAssertEqual(after, moved.normalized())
    }

    func testResetForgetsTheDockAppsListedBefore() {
        let defaults = UserDefaults(suiteName: "DockAppsTests-\(UUID().uuidString)")!
        defaults.set(["com.apple.mail"], forKey: DockApps.seenKey)
        ArrangeSetup.reset(in: defaults)
        XCTAssertNil(defaults.object(forKey: DockApps.seenKey))
    }
}
