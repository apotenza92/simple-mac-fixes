import CoreGraphics
import Foundation
import os

// The zones of Arrange Windows: what the person edits. A setup is a list of zones, each with a
// place on the screen, a layout, the kinds of app it takes and the apps listed in it. The
// engine runs on a setup (`ArrangePlanner`), and Settings saves the setup. This file holds the
// model, its storage and its checks.
//
// UI word -> engine word: Main app = hull, Around app = satellite (`StarLayout`).

/// A group of apps that the app sorts by itself. A zone takes kinds.
public enum AppKind: String, Codable, CaseIterable, Hashable, Sendable {
    /// Web browsers.
    case browsers
    /// Reading, music and video.
    case reading
    /// Mail, notes, files and plans.
    case planning
    /// Chat and calls.
    case chat
    /// Large work apps.
    case work
    /// Every other app. Exactly one zone takes it.
    case other
}

/// Where in a zone's room the zone keeps its windows.
public enum ZoneAnchor: String, Codable, CaseIterable, Sendable {
    case topLeft, top, topRight, left, middle, right, bottomLeft, bottom, bottomRight

    /// The screen corner, for the four corner places only.
    public var corner: WindowLayout.Corner? {
        switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        default: nil
        }
    }
}

/// A share of a screen's usable area, so one setup works on every screen.
public enum ZoneRoom: String, Codable, CaseIterable, Sendable {
    case wholeScreen, leftHalf, rightHalf, topHalf, bottomHalf

    /// The room inside a usable area. Screen coordinates: y grows downward.
    public func rect(in area: CGRect) -> CGRect {
        switch self {
        case .wholeScreen: area
        case .leftHalf: CGRect(x: area.minX, y: area.minY, width: area.width / 2, height: area.height)
        case .rightHalf: CGRect(x: area.midX, y: area.minY, width: area.width / 2, height: area.height)
        case .topHalf: CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height / 2)
        case .bottomHalf: CGRect(x: area.minX, y: area.midY, width: area.width, height: area.height / 2)
        }
    }
}

/// How the windows of a zone sit in it.
public enum ZoneLayout: Codable, Equatable, Sendable {
    /// Each window touches the corner, each next one a step along both edges. Corner places only.
    case cornerSteps
    /// Windows round a diamond, each the furthest out in one direction.
    case diamond
    /// The classic cascade: each window a step down and to the right. At a corner place, the
    /// steps go along the corner's diagonal, out of the corner towards the middle.
    case diagonal
    /// Main windows stack in the centre, the others sit round them.
    case mainAndAround(MainAndAround)
}

/// Where the round of around windows starts (UI: Start at): one of the 8 dots of a 3 × 3 grid
/// round the main window. A corner or a side is the place of the first around window. Top and
/// bottom are only a start for the round, since the middle of the main window's top and bottom
/// edges stays free: the first window goes to the next corner in the direction chosen.
public enum AroundStart: String, Codable, CaseIterable, Sendable {
    case topLeft, top, topRight, left, right, bottomLeft, bottom, bottomRight
}

/// Which way the around windows follow the first one (UI: Direction).
public enum AroundDirection: String, Codable, CaseIterable, Sendable {
    case clockwise, anticlockwise
}

/// The values of the Main and around layout.
public struct MainAndAround: Codable, Equatable, Sendable {
    /// Every 5% that the Zones window offers (the owner's request: "show all % options").
    public static let overlapRange = 0.0...1.0
    public static let aroundShareRange = 0.05...1.0
    public static let mainSlotsRange = 1...3

    /// How much of each around window lies over the main windows (`StarLayout` `overlap`).
    public var overlap: Double
    /// The largest an around window can be, as a share of the main window (`satelliteShare`).
    public var aroundShare: Double
    /// Where the round starts. The others follow in `direction`.
    public var start: AroundStart
    /// The way the corners go round from `start`.
    public var direction: AroundDirection
    /// How many middles the zone has, side by side (UI: Main slots), 1 to 3. Each middle has its
    /// own main windows and its own round of around windows. The same on every screen and in
    /// every room: the shape of the screen does not change it.
    public var mainSlots: Int

    public init(overlap: Double = Double(WindowLayout.overlap), aroundShare: Double = Double(WindowLayout.satelliteShare),
                start: AroundStart = .topRight, direction: AroundDirection = .clockwise,
                mainSlots: Int = 1) {
        self.overlap = overlap
        self.aroundShare = aroundShare
        self.start = start
        self.direction = direction
        self.mainSlots = mainSlots
    }

    private enum CodingKeys: String, CodingKey { case overlap, aroundShare, start, direction, mainSlots }

    /// A saved setup from before the start corner and the direction has neither: it loads as it
    /// always did (top right, clockwise). A value that is not known also gives the default.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        overlap = try values.decode(Double.self, forKey: .overlap)
        aroundShare = try values.decode(Double.self, forKey: .aroundShare)
        start = (try? values.decodeIfPresent(AroundStart.self, forKey: .start)) ?? .topRight
        direction = (try? values.decodeIfPresent(AroundDirection.self, forKey: .direction)) ?? .clockwise
        // A saved setup from before Main slots has none: it loads with 1.
        mainSlots = (try? values.decodeIfPresent(Int.self, forKey: .mainSlots)) ?? 1
    }

    /// Every value inside its range.
    var clamped: MainAndAround {
        func fit(_ value: Double, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : fallback
        }
        return MainAndAround(overlap: fit(overlap, Self.overlapRange, Double(WindowLayout.overlap)),
                             aroundShare: fit(aroundShare, Self.aroundShareRange, Double(WindowLayout.satelliteShare)),
                             start: start, direction: direction,
                             mainSlots: min(max(mainSlots, Self.mainSlotsRange.lowerBound), Self.mainSlotsRange.upperBound))
    }
}

/// How far apart the windows of a zone step.
public enum ZoneSpacing: String, Codable, CaseIterable, Sendable {
    case close, normal, wide

    /// The step along each edge. `normal` is the step the app always had.
    public var step: CGSize {
        switch self {
        case .close: CGSize(width: 32, height: 20)
        case .normal: CGSize(width: 48, height: 32)
        case .wide: CGSize(width: 72, height: 48)
        }
    }

    /// The least step when the windows do not fit: half of `step`.
    public var minimumStep: CGSize {
        CGSize(width: step.width / 2, height: step.height / 2)
    }
}

/// A size of window. Two uses, kept apart:
/// - a zone's size for other apps (`Zone.otherAppsSize`), for an app with no shape of its own: the
///   fixed size in `size`, the user's Raycast sizes;
/// - the size the person chooses for one app (`ZoneApp.size`): a template, `rule`, a share of each
///   screen.
/// The last, Tall, is the tall list's shape (Reminders, to-do apps), not a step of the other five.
public enum ZoneWindowSize: String, Codable, CaseIterable, Sendable {
    case extraSmall, small, medium, large, extraLarge, tall

    public var size: CGSize {
        switch self {
        case .extraSmall: CGSize(width: 768, height: 576)
        case .small: CGSize(width: 960, height: 680)
        case .medium: CGSize(width: 1152, height: 768)
        case .large: CGSize(width: 1280, height: 800)
        case .extraLarge: CGSize(width: 1440, height: 860)
        case .tall: CGSize(width: 600, height: 1000)
        }
    }
}

extension ZoneWindowSize {
    /// The size for other apps that a place gives: the standard zones' own for the four corners
    /// and the middle, medium for the edges. The Zones window does not show this value, so it
    /// follows the place of a new zone and of a zone that moves.
    public static func usual(at anchor: ZoneAnchor) -> ZoneWindowSize {
        switch anchor {
        case .topLeft: .large
        case .topRight: .small
        case .bottomLeft: .medium
        case .bottomRight: .extraSmall
        case .middle: .extraLarge
        case .top, .bottom, .left, .right: .medium
        }
    }
}

/// Whether an app's windows are main windows or go round them (Main and around only).
public enum AppRole: String, Codable, CaseIterable, Sendable {
    case main, around
}

/// An app that the person listed in a zone.
public struct ZoneApp: Codable, Equatable, Sendable {
    /// Matches beta and development builds too (`com.example.app.beta` for `com.example.app`).
    public var bundleIdentifier: String
    /// Nil: automatic (main when its shape is `.document`).
    public var role: AppRole?
    /// Nil: the app's own size (`AppProfiles.shape`). Else a template (`ZoneWindowSize.rule`): a
    /// share of each screen, so one choice scales on every screen.
    public var size: ZoneWindowSize?

    public init(bundleIdentifier: String, role: AppRole? = nil, size: ZoneWindowSize? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.role = role
        self.size = size
    }

    private enum CodingKeys: String, CodingKey { case bundleIdentifier, role, size, shape }

    /// A value saved before sizes had templates has a `shape` and no `size`: each shape becomes
    /// the template nearest to it (`ZoneWindowSize.init(legacyShape:)`). A value that is not known
    /// gives the app's own size.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        bundleIdentifier = try values.decode(String.self, forKey: .bundleIdentifier)
        role = (try? values.decodeIfPresent(AppRole.self, forKey: .role)) ?? nil
        if let size = (try? values.decodeIfPresent(ZoneWindowSize.self, forKey: .size)) ?? nil {
            self.size = size
        } else {
            size = ((try? values.decodeIfPresent(String.self, forKey: .shape)) ?? nil)
                .flatMap(ZoneWindowSize.init(legacyShape:))
        }
    }

    /// Writes `size` only: the old `shape` key is not written again.
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(bundleIdentifier, forKey: .bundleIdentifier)
        try values.encodeIfPresent(role, forKey: .role)
        try values.encodeIfPresent(size, forKey: .size)
    }
}

/// A named part of the screen that holds the windows of some apps.
public struct Zone: Codable, Equatable, Sendable, Identifiable {
    /// Stable. The five standard zones keep the raw values of the old `LegacyRegion`.
    public var id: String
    public var name: String
    public var anchor: ZoneAnchor
    public var room: ZoneRoom
    public var layout: ZoneLayout
    public var spacing: ZoneSpacing
    /// A part of these windows always shows, over every other zone (the old bottom right region's priority).
    public var keepsInReach: Bool
    /// The kinds of app that come here when no list names the app.
    public var takes: Set<AppKind>
    public var otherAppsSize: ZoneWindowSize
    /// Listed apps, in order: the first is in front and lowest in the steps, or fills the first
    /// place round the main windows. The first main app is the first main window on a very wide
    /// screen.
    public var apps: [ZoneApp]

    public init(id: String, name: String, anchor: ZoneAnchor, room: ZoneRoom = .wholeScreen,
                layout: ZoneLayout, spacing: ZoneSpacing = .normal, keepsInReach: Bool = false,
                takes: Set<AppKind> = [], otherAppsSize: ZoneWindowSize, apps: [ZoneApp] = []) {
        self.id = id
        self.name = name
        self.anchor = anchor
        self.room = room
        self.layout = layout
        self.spacing = spacing
        self.keepsInReach = keepsInReach
        self.takes = takes
        self.otherAppsSize = otherAppsSize
        self.apps = apps
    }

    var isMainAndAround: Bool {
        if case .mainAndAround = layout { return true }
        return false
    }
}

/// The zones, back to front: a later zone is raised later, so it ends in front.
public struct ArrangeSetup: Codable, Equatable, Sendable {
    public static let version = 1
    public static let defaultsKey = "arrangeWindows.zones"

    public var version: Int
    public var zones: [Zone]

    public init(zones: [Zone], version: Int = ArrangeSetup.version) {
        self.version = version
        self.zones = zones
    }

    /// The five regions the app always had, with the same ids, places, kinds and sizes.
    public static let standard = ArrangeSetup(zones: [
        Zone(id: "topLeft", name: "Top left", anchor: .topLeft, layout: .cornerSteps,
             takes: [.browsers], otherAppsSize: .large),
        Zone(id: "topRight", name: "Top right", anchor: .topRight, layout: .cornerSteps,
             takes: [.reading], otherAppsSize: .small),
        Zone(id: "bottomLeft", name: "Bottom left", anchor: .bottomLeft, layout: .cornerSteps,
             takes: [.planning], otherAppsSize: .medium,
             apps: ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"]
                 .map { ZoneApp(bundleIdentifier: $0) }),
        Zone(id: "bottomRight", name: "Bottom right", anchor: .bottomRight, layout: .cornerSteps,
             keepsInReach: true, takes: [.chat], otherAppsSize: .extraSmall,
             apps: ["com.apple.MobileSMS", "com.facebook.archon", "com.facebook.messenger.desktop",
                    "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"]
                 .map { ZoneApp(bundleIdentifier: $0) }),
        Zone(id: "middle", name: "Middle", anchor: .middle, layout: .mainAndAround(MainAndAround()),
             takes: [.work, .other], otherAppsSize: .extraLarge,
             apps: [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main)]),
    ])

    public func zone(id: Zone.ID) -> Zone? {
        zones.first { $0.id == id }
    }

    /// Every bundle identifier listed in any zone, in zone order.
    public var listedBundleIdentifiers: [String] {
        zones.flatMap { $0.apps.map(\.bundleIdentifier) }
    }

    /// The zone that takes every other app.
    public var catchAllZone: Zone? {
        zones.first { $0.takes.contains(.other) }
    }

    // MARK: Keeping a setup valid

    /// The setup with these rules applied (idempotent; call it at load and after each edit):
    /// - at least one zone, with a different id each;
    /// - a kind belongs to one zone, the first that has it, and exactly one zone takes `.other`
    ///   (when none does, the first Main and around zone takes it, else the last zone);
    /// - an app is listed once, in the first zone that lists it;
    /// - Diagonal is one choice for the person (the owner's request). At a corner place it steps
    ///   across the corner (`.cornerSteps`) or out of the corner (`.diagonal`, along the corner's
    ///   diagonal); at any other place it is the plain diagonal, so Steps into the corner there
    ///   becomes `.diagonal`. Diamond is no longer offered: a saved Diamond becomes
    ///   `.cornerSteps` at a corner and `.diagonal` elsewhere;
    /// - the Main and around values are inside their ranges.
    public func normalized() -> ArrangeSetup {
        var result = self
        result.version = Self.version
        if result.zones.isEmpty { return Self.standard }

        var seenIDs = Set<String>()
        result.zones = result.zones.filter { seenIDs.insert($0.id).inserted }

        var seenKinds = Set<AppKind>()
        var seenApps = Set<String>()
        for index in result.zones.indices {
            result.zones[index].takes = result.zones[index].takes.filter { seenKinds.insert($0).inserted }
            result.zones[index].apps = result.zones[index].apps.filter {
                seenApps.insert($0.bundleIdentifier.lowercased()).inserted
            }
            switch result.zones[index].layout {
            case .cornerSteps where result.zones[index].anchor.corner == nil:
                result.zones[index].layout = .diagonal
            case .diamond:
                result.zones[index].layout = result.zones[index].anchor.corner == nil ? .diagonal : .cornerSteps
            case .mainAndAround(let values):
                result.zones[index].layout = .mainAndAround(values.clamped)
            default:
                break
            }
        }
        if !seenKinds.contains(.other) {
            let target = result.zones.firstIndex(where: \.isMainAndAround) ?? result.zones.count - 1
            result.zones[target].takes.insert(.other)
        }
        return result
    }

    /// The setup without one zone, or this setup when the zone does not exist or is the last one.
    /// Its kinds go to the zone that takes every other app; its listed apps are not moved, so they
    /// go back to sorting by their kind. When the zone that takes every other app is the one
    /// deleted, that and its kinds go to the first Main and around zone left, else the last zone.
    public func deletingZone(id: Zone.ID) -> ArrangeSetup {
        guard zones.count > 1, let index = zones.firstIndex(where: { $0.id == id }) else { return self }
        var result = self
        let removed = result.zones.remove(at: index)
        let target: Int
        if removed.takes.contains(.other) {
            target = result.zones.firstIndex(where: \.isMainAndAround) ?? result.zones.count - 1
        } else {
            target = result.zones.firstIndex { $0.takes.contains(.other) } ?? result.zones.count - 1
        }
        result.zones[target].takes.formUnion(removed.takes)
        return result.normalized()
    }

    // MARK: Storage

    /// The saved setup. No saved value gives `.standard`, after a one-time move of the choices the
    /// person saved before zones existed (`migrated`): the result is saved and the old key
    /// removed. A value that does not decode, or has a newer version, gives `.standard` and is
    /// left in place; the first `save` over it keeps a copy under `unreadableKey`, so a newer
    /// app or a repair does not lose it.
    public static func load(from defaults: UserDefaults) -> ArrangeSetup {
        guard let data = defaults.data(forKey: defaultsKey) else {
            let old = (defaults.dictionary(forKey: LegacyRegion.defaultsKey) as? [String: String] ?? [:])
                .filter { LegacyRegion(rawValue: $0.value) != nil }
            if !old.isEmpty {
                let setup = migrated(choices: old)
                setup.save(to: defaults)
                defaults.removeObject(forKey: LegacyRegion.defaultsKey)
                return setup
            }
            return .standard
        }
        guard let setup = decoded(data) else {
            if !Self.loggedUnreadable.withLock({ logged in defer { logged = true }; return logged }) {
                Logger(subsystem: "com.apotenza.SimpleMacFixes", category: "ArrangeSetup")
                    .error("The saved zones cannot be read; using the standard zones")
            }
            return .standard
        }
        return setup.normalized()
    }

    /// The saved key that holds a copy of a value that could not be read (`save` keeps it).
    public static let unreadableKey = "arrangeWindows.zones.unreadable"

    /// The setup in saved data, or nil when it does not decode or has a newer version.
    private static func decoded(_ data: Data) -> ArrangeSetup? {
        struct Header: Decodable { var version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.version <= version else { return nil }
        return try? JSONDecoder().decode(ArrangeSetup.self, from: data)
    }

    /// Saves the setup. A setup equal to `.standard` removes the key, so a person who never edits
    /// gets the next built-in improvements. A saved value that cannot be read (it does not decode,
    /// or it is from a newer app) is copied once to `unreadableKey` first; an existing copy stays.
    public func save(to defaults: UserDefaults) {
        if let old = defaults.data(forKey: Self.defaultsKey), Self.decoded(old) == nil,
           defaults.object(forKey: Self.unreadableKey) == nil {
            defaults.set(old, forKey: Self.unreadableKey)
        }
        let setup = normalized()
        if setup == Self.standard {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(setup) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    /// Reset Settings: no saved setup and no old choices, so the next load is `.standard`, and
    /// no sizes that apps kept (`KeptSizeStore`), so each app is asked for its own size again.
    public static func reset(in defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey)
        defaults.removeObject(forKey: LegacyRegion.defaultsKey)
        KeptSizeStore.clear(in: defaults)
    }

    private static let loggedUnreadable = OSAllocatedUnfairLock(initialState: false)

    // MARK: Migration

    /// `.standard` with the app choices saved before zones existed (`LegacyRegion.defaultsKey`:
    /// bundle identifier to old region raw value). A choice that changes nothing is skipped: the
    /// app already goes to that zone under `base` (listed there, or sorted there by its bundle
    /// identifier alone). Each other chosen app leaves every list and goes to the end of the list
    /// of its zone; a choice naming no zone is ignored. The only change for an existing person: an
    /// app whose zone the person changed now has a place in its zone's order, after the listed ones.
    public static func migrated(choices: [String: String], from base: ArrangeSetup = .standard) -> ArrangeSetup {
        var setup = base
        let current = AppZones(setup: base)
        // Sorted, so the same choices always give the same lists.
        for (bundleIdentifier, regionID) in choices.sorted(by: { $0.key < $1.key }) {
            guard let target = setup.zones.firstIndex(where: { $0.id == regionID }) else { continue }
            if current.zone(for: AppInfo(bundleIdentifier: bundleIdentifier, category: nil, isBrowser: false)) == regionID { continue }
            for index in setup.zones.indices {
                setup.zones[index].apps.removeAll { $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
            }
            setup.zones[target].apps.append(ZoneApp(bundleIdentifier: bundleIdentifier))
        }
        return setup.normalized()
    }
}
