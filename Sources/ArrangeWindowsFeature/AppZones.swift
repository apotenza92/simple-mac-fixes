import Foundation

/// Which zone each app's windows go to. In order: a zone that lists the app, the zone for other
/// apps when the person took the app out of every list (`ArrangeSetup.followsOtherApps`), the app's kind
/// (a fixed list of well-known apps, then its own category, then whether it is a browser, then
/// large work apps), the zone that takes that kind, and last the zone that takes every other app.
/// Built once for each arrange, so sorting an app is a few dictionary reads.
public struct AppZones: Sendable {
    public let setup: ArrangeSetup
    /// Lower-case listed identifier to the zone and the place in its list.
    private let listed: [String: (zone: Int, rank: Int)]
    private let zoneOfKind: [AppKind: Int]
    private let catchAll: Int
    /// Lower-case identifiers of the apps that the person took out of every list.
    private let followsOther: Set<String>

    public init(setup: ArrangeSetup) {
        let setup = setup.normalized()
        self.setup = setup
        var listed: [String: (zone: Int, rank: Int)] = [:]
        var zoneOfKind: [AppKind: Int] = [:]
        for (index, zone) in setup.zones.enumerated() {
            for (rank, app) in zone.apps.enumerated() {
                listed[app.bundleIdentifier.lowercased()] = (index, rank)
            }
            for kind in zone.takes { zoneOfKind[kind] = index }
        }
        self.listed = listed
        self.zoneOfKind = zoneOfKind
        catchAll = zoneOfKind[.other] ?? setup.zones.count - 1
        followsOther = Set((setup.followsOtherApps ?? []).map { $0.lowercased() })
    }

    /// The id of the zone for an app.
    public func zone(for app: AppInfo) -> Zone.ID {
        setup.zones[zoneIndex(for: app)].id
    }

    /// The place of the app in its zone's list, when a zone lists it: first is in front and lowest.
    public func rank(for app: AppInfo) -> Int? {
        app.bundleIdentifier.flatMap { Self.longestMatch($0, in: listed)?.rank }
    }

    /// The listed app that matches, with its role and shape.
    public func listedApp(for app: AppInfo) -> ZoneApp? {
        guard let id = app.bundleIdentifier, let place = Self.longestMatch(id, in: listed) else { return nil }
        return setup.zones[place.zone].apps[place.rank]
    }

    /// The zone that lists the app, its place in that list and the listed app, in one lookup.
    func listing(for app: AppInfo) -> (zone: Int, rank: Int, app: ZoneApp)? {
        guard let id = app.bundleIdentifier, let place = Self.longestMatch(id, in: listed) else { return nil }
        return (place.zone, place.rank, setup.zones[place.zone].apps[place.rank])
    }

    func zoneIndex(for app: AppInfo) -> Int {
        if let id = app.bundleIdentifier, let place = Self.longestMatch(id, in: listed) { return place.zone }
        // An app taken out of every list follows Other apps, not its kind.
        if let id = app.bundleIdentifier, followsOther.contains(id.lowercased()) { return catchAll }
        return zoneOfKind[Self.kind(for: app)] ?? catchAll
    }

    public static func zone(for app: AppInfo, in setup: ArrangeSetup) -> Zone.ID {
        AppZones(setup: setup).zone(for: app)
    }

    /// The kind of an app, from the app alone: no setup counts here.
    public static func kind(for app: AppInfo) -> AppKind {
        if let id = app.bundleIdentifier, let kind = longestMatch(id, in: knownKindsByLowercase) { return kind }
        if let category = app.category, let kind = categoryKinds[category] { return kind }
        if app.isBrowser { return .browsers }
        return AppProfiles.shape(for: app) == .document ? .work : .other
    }

    /// Apps whose category does not say where they belong. "Productivity" holds Mail and
    /// Calendar but also Word and Excel, so it sorts nothing by itself.
    public static let knownKinds: [String: AppKind] = {
        var known: [String: AppKind] = [:]
        let lists: [AppKind: [String]] = [
            .browsers: ["com.ardia.browser"],
            .reading: ["io.raindrop.macapp", "com.apple.podcasts", "com.ranchero.NetNewsWire-Evergreen"],
            // Finder is a work app at the user's request.
            .work: ["com.t3tools.t3code", "com.anthropic.claudefordesktop", "com.microsoft.Word",
                    "com.microsoft.Excel", "com.butterpaper.desktop", "com.apple.finder"],
            .planning: [
                "com.apple.mail", "com.apple.Notes", "com.apple.reminders", "com.apple.iCal",
                "com.apple.AddressBook", "com.microsoft.Outlook", "com.microsoft.onenote.mac", "md.obsidian",
                "com.flexibits.fantastical2.mac", "com.culturedcode.ThingsMac", "com.todoist.mac.Todoist",
                "com.omnigroup.OmniFocus4", "com.mimestream.Mimestream", "com.readdle.SparkDesktop",
            ],
            .chat: ["com.apple.mobilephone", "com.tinyspeck.slackmacgap", "com.microsoft.teams2",
                    "us.zoom.xos", "ru.keepcoder.Telegram"],
        ]
        for (kind, ids) in lists {
            for id in ids { known[id] = kind }
        }
        return known
    }()

    static let categoryKinds: [String: AppKind] = [
        "public.app-category.social-networking": .chat,
        "public.app-category.music": .reading,
        "public.app-category.news": .reading,
        "public.app-category.books": .reading,
        "public.app-category.video": .reading,
        "public.app-category.entertainment": .reading,
    ]

    private static let knownKindsByLowercase = Dictionary(
        uniqueKeysWithValues: knownKinds.map { ($0.key.lowercased(), $0.value) })

    /// The value for the longest listed identifier that matches (table keys in lower case): the
    /// identifier itself or one of its parents, so a beta (`com.example.app.beta`) matches
    /// `com.example.app`, and `com.apple.mailextra` does not match `com.apple.mail`.
    static func longestMatch<Value>(_ bundleIdentifier: String, in table: [String: Value]) -> Value? {
        var candidate = Substring(bundleIdentifier.lowercased())
        while true {
            if let value = table[String(candidate)] { return value }
            guard let dot = candidate.lastIndex(of: ".") else { return nil }
            candidate = candidate[..<dot]
        }
    }
}
