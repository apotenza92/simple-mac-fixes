import AppKit

/// The apps that the person keeps in the Dock (the owner's request): they are the apps that the
/// zones list. A new install lists only those, and an app added to the Dock later is listed too.
/// An app taken out of the Dock stays listed: nothing is removed.
public enum DockApps {
    /// The Dock apps that were listed once already (lower case). An app that the person took out
    /// of a zone's list stays in this set, so it does not come back while it is in the Dock.
    public static let seenKey = "arrangeWindows.dockAppsSeen"

    /// Dock items that have no windows to arrange, and Finder, which the Dock does not keep here.
    static let skipped: Set<String> = ["com.apple.apps.launcher", "com.apple.launchpad.launcher", "com.apple.finder"]

    /// The apps kept in the Dock, in the Dock's order: the apps the person put there, not the
    /// apps that only show while they run. Reads the Dock's settings and each app's bundle, so
    /// call it off the main thread.
    public static func kept() -> [AppInfo] {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        guard let tiles = CFPreferencesCopyAppValue("persistent-apps" as CFString, domain) as? [[String: Any]] else {
            return []
        }
        let browsers = WindowArranger.browsers()
        let own = Bundle.main.bundleIdentifier
        return tiles.compactMap { tile in
            guard let data = tile["tile-data"] as? [String: Any],
                  let id = data["bundle-identifier"] as? String,
                  !skipped.contains(id.lowercased()), id != own else { return nil }
            let url = ((data["file-data"] as? [String: Any])?["_CFURLString"] as? String).flatMap(URL.init(string:))
            return AppInfo(bundleURL: url, bundleIdentifier: id, browsers: browsers)
        }
    }

    /// `seen` with the apps of the Dock added.
    public static func seen(_ seen: Set<String>?, adding dock: [AppInfo]) -> Set<String> {
        (seen ?? []).union(dock.compactMap { $0.bundleIdentifier?.lowercased() })
    }
}

extension ArrangeSetup {
    /// The setup with the apps of the Dock listed. `seen` is the Dock apps listed before
    /// (`DockApps.seenKey`), nil the first time.
    /// - The first time, on the standard zones (a new install): the built-in lists keep only the
    ///   apps that are in the Dock, in their built-in order.
    /// - Each Dock app that is not in `seen` and that no list names goes to the end of the list
    ///   of the zone that it sorts to by itself, in the Dock's order. So its windows go to the
    ///   same zone as before, and it has a row in the Zones window.
    /// - Each Dock app in `seen` that no list names was taken out by the person, so it follows
    ///   Other apps (`followsOtherApps`).
    /// - Nothing else is removed: an app that left the Dock stays listed.
    public func withDockApps(_ dock: [AppInfo], seen: Set<String>?) -> ArrangeSetup {
        var setup = normalized()
        let ids = dock.compactMap(\.bundleIdentifier)
        if seen == nil, setup == .standard {
            for index in setup.zones.indices {
                setup.zones[index].apps.removeAll { listed in
                    !ids.contains { AppProfiles.matches(listed: listed.bundleIdentifier, $0) }
                }
            }
        }
        for app in dock {
            guard let id = app.bundleIdentifier else { continue }
            let zones = AppZones(setup: setup)
            guard zones.listing(for: app) == nil else { continue }
            // A new install: the standard setup sends some apps to Other apps.
            if seen == nil, (setup.followsOtherApps ?? []).contains(where: { $0.lowercased() == id.lowercased() }) { continue }
            if (seen ?? []).contains(id.lowercased()) {
                // A Dock app listed once and not listed now: the person took it out, so it
                // follows Other apps. This also covers apps taken out before that rule.
                setup.followsOtherApps = (setup.followsOtherApps ?? []) + [id]
            } else {
                setup.zones[zones.zoneIndex(for: app)].apps.append(ZoneApp(bundleIdentifier: id))
            }
        }
        return setup.normalized()
    }
}
