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

    /// The Oars Overlap that a zone had before the Overlap settings were global
    /// (`ArrangeSetup.overlaps`). Read only once, to move it there; `normalized` then sets the default.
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
    /// Where the first main window of the stack goes: at the top or at the bottom. It is in front.
    public var firstBoat: FirstPlace
    /// The Boats Overlap that a zone had before the Overlap settings were global, as `overlap`.
    public var boatOverlap: Double

    public init(overlap: Double = Double(WindowLayout.overlap), aroundShare: Double = Double(WindowLayout.satelliteShare),
                start: AroundStart = .topRight, direction: AroundDirection = .clockwise,
                mainSlots: Int = 1, firstBoat: FirstPlace = .top,
                boatOverlap: Double = Double(WindowLayout.boatOverlap)) {
        self.overlap = overlap
        self.aroundShare = aroundShare
        self.start = start
        self.direction = direction
        self.mainSlots = mainSlots
        self.firstBoat = firstBoat
        self.boatOverlap = boatOverlap
    }

    private enum CodingKeys: String, CodingKey {
        case overlap, aroundShare, start, direction, mainSlots, firstBoat, boatOverlap
    }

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
        // A saved `stack` (straight or diagonal) is no longer read: every stack is diagonal.
        firstBoat = (try? values.decodeIfPresent(FirstPlace.self, forKey: .firstBoat)) ?? .top
        // A saved setup from before Boat overlap has none: it loads with the default.
        boatOverlap = (try? values.decodeIfPresent(Double.self, forKey: .boatOverlap)) ?? Double(WindowLayout.boatOverlap)
    }

    /// The values with the default Overlaps: the Overlap settings are global now
    /// (`ArrangeSetup.overlaps`), so the zone's own are not kept.
    var withoutOverlaps: MainAndAround {
        var result = self
        result.overlap = Double(WindowLayout.overlap)
        result.boatOverlap = Double(WindowLayout.boatOverlap)
        return result
    }

    /// Every value inside its range.
    var clamped: MainAndAround {
        func fit(_ value: Double, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : fallback
        }
        return MainAndAround(overlap: fit(overlap, Self.overlapRange, Double(WindowLayout.overlap)),
                             aroundShare: fit(aroundShare, Self.aroundShareRange, Double(WindowLayout.satelliteShare)),
                             start: start, direction: direction,
                             mainSlots: min(max(mainSlots, Self.mainSlotsRange.lowerBound), Self.mainSlotsRange.upperBound),
                             firstBoat: firstBoat,
                             boatOverlap: fit(boatOverlap, Self.overlapRange, Double(WindowLayout.boatOverlap)))
    }
}

/// The three Overlap settings, the same in every zone and on every display (the owner's request
/// of 9 December 2026: "make overlap settings global settings somewhere not per zone. and just make
/// them number inputs as % not presets"). Each is the share of the area of the window behind that
/// the window in front hides (`WindowLayout.shareEachWay`), in whole percents.
public struct Overlaps: Codable, Equatable, Sendable {
    public static let range = 0.0...1.0
    public static let standard = Overlaps(boats: Double(WindowLayout.boatOverlap), oars: Double(WindowLayout.overlap),
                                          diagonal: Double(WindowLayout.diagonalOverlap))

    /// How much of each boat the boat in front of it hides (Boat and oars zones).
    public var boats: Double
    /// How much of each oar the boat hides (Boat and oars zones).
    public var oars: Double
    /// How much of each window the next window hides (Diagonal zones).
    public var diagonal: Double

    public init(boats: Double, oars: Double, diagonal: Double) {
        self.boats = boats
        self.oars = oars
        self.diagonal = diagonal
    }

    private enum CodingKeys: String, CodingKey { case boats, oars, diagonal }

    /// A value that is not there loads with its default.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        boats = (try? values.decodeIfPresent(Double.self, forKey: .boats)) ?? Self.standard.boats
        oars = (try? values.decodeIfPresent(Double.self, forKey: .oars)) ?? Self.standard.oars
        diagonal = (try? values.decodeIfPresent(Double.self, forKey: .diagonal)) ?? Self.standard.diagonal
    }

    /// Every value inside its range, in whole percents.
    public func clamped() -> Overlaps {
        func fit(_ value: Double, _ fallback: Double) -> Double {
            guard value.isFinite else { return fallback }
            return (min(max(value, Self.range.lowerBound), Self.range.upperBound) * 100).rounded() / 100
        }
        return Overlaps(boats: fit(boats, Self.standard.boats), oars: fit(oars, Self.standard.oars),
                        diagonal: fit(diagonal, Self.standard.diagonal))
    }

    /// The values that the zones had before the Overlap settings were global: of each, the first
    /// value that is not the default (Boats and Oars from a Boat and oars zone, Diagonal from
    /// another zone), else the default.
    static func gathered(from zones: [Zone]) -> Overlaps {
        var result = standard
        let own = zones.compactMap { zone -> MainAndAround? in
            if case .mainAndAround(let values) = zone.layout { return values }
            return nil
        }
        if let boats = own.map(\.boatOverlap).first(where: { abs($0 - standard.boats) > 0.0001 }) { result.boats = boats }
        if let oars = own.map(\.overlap).first(where: { abs($0 - standard.oars) > 0.0001 }) { result.oars = oars }
        if let diagonal = zones.filter({ !$0.isMainAndAround }).compactMap(\.overlap)
            .first(where: { abs($0 - standard.diagonal) > 0.0001 }) { result.diagonal = diagonal }
        return result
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
///   fixed size in `size`, the user's own sizes;
/// - the size the person chooses for one app (`ZoneApp.size`): a template, `rule`, a share of each
///   screen.
/// A sixth size, Tall, was removed (the owner's request of 6 December 2026: System Settings did
/// not take it, and its edge sat in the wrong place); an app's own switch now swaps the width and
/// the height of any size (`ZoneApp.flipped`). A saved Tall loads as Small.
public enum ZoneWindowSize: String, Codable, CaseIterable, Sendable {
    case extraSmall, small, medium, large, extraLarge

    public var size: CGSize {
        switch self {
        case .extraSmall: CGSize(width: 960, height: 680)
        case .small: CGSize(width: 1152, height: 768)
        case .medium: CGSize(width: 1280, height: 800)
        case .large: CGSize(width: 1440, height: 860)
        case .extraLarge: CGSize(width: 1600, height: 940)
        }
    }

    /// The raw value of the removed Tall size.
    static let legacyTall = "tall"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "xxSmall" { self = .extraSmall; return }
        if raw == "xxLarge" { self = .extraLarge; return }
        if raw == Self.legacyTall { self = .small; return }
        guard let size = ZoneWindowSize(rawValue: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Unknown window size \(raw)"))
        }
        self = size
    }
}

extension ZoneWindowSize {
    /// The one size for every other app, in every zone: Medium (the owner's request: "just pick a
    /// default"). It is the size of an app with no known shape and no size of its own. Each place
    /// had its own before (Middle Extra large, Top left Large, Top right Small, Bottom right Extra
    /// small), so the size menu of most apps in the Middle zone showed Extra large. The Zones
    /// window does not show this value, so a saved zone gets it too (`ArrangeSetup.normalized`).
    /// Small since 22 December 2026 (the owner's choice; Medium from 10 December, Small before).
    public static let usual: ZoneWindowSize = .small
}

/// Whether an app's windows are main windows or go round them (Main and around only).
public enum AppRole: String, Codable, CaseIterable, Sendable {
    case main, around
}

/// An app that the person listed in a zone.
public struct ZoneApp: Codable, Equatable, Sendable {
    /// Matches beta and development builds too (`com.example.app.beta` for `com.example.app`).
    public var bundleIdentifier: String
    /// Nil: around. An app is main only when it is listed as main.
    public var role: AppRole?
    /// Nil: the window's own size (`AppProfiles.ownSize`). Else a template (`ZoneWindowSize.rule`): a
    /// share of each screen, so one choice scales on every screen.
    public var size: ZoneWindowSize?
    /// Portrait: the size narrower and taller (`AppProfiles.flippedSize`). Nil: Landscape.
    public var flipped: Bool?

    public init(bundleIdentifier: String, role: AppRole? = nil, size: ZoneWindowSize? = nil, flipped: Bool? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.role = role
        self.size = size
        self.flipped = flipped
    }

    private enum CodingKeys: String, CodingKey { case bundleIdentifier, role, size, flipped, shape }

    /// A value saved before sizes had templates has a `shape` and no `size`: each shape becomes
    /// the template nearest to it (`ZoneWindowSize.init(legacyShape:)`). A value that is not known
    /// gives the app's own size. A saved Tall size, or the tall list's shape, loads as Small with
    /// the width and the height swapped.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        bundleIdentifier = try values.decode(String.self, forKey: .bundleIdentifier)
        role = (try? values.decodeIfPresent(AppRole.self, forKey: .role)) ?? nil
        flipped = (try? values.decodeIfPresent(Bool.self, forKey: .flipped)) ?? nil
        let rawSize = (try? values.decodeIfPresent(String.self, forKey: .size)) ?? nil
        if let size = (try? values.decodeIfPresent(ZoneWindowSize.self, forKey: .size)) ?? nil {
            self.size = size
            if rawSize == ZoneWindowSize.legacyTall, flipped == nil { flipped = true }
        } else {
            let shape = (try? values.decodeIfPresent(String.self, forKey: .shape)) ?? nil
            size = shape.flatMap(ZoneWindowSize.init(legacyShape:))
            if shape == AppShape.tallList.rawValue, flipped == nil { flipped = true }
        }
    }

    /// Writes `size` and `flipped` only: the old `shape` key is not written again.
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(bundleIdentifier, forKey: .bundleIdentifier)
        try values.encodeIfPresent(role, forKey: .role)
        try values.encodeIfPresent(size, forKey: .size)
        try values.encodeIfPresent(flipped, forKey: .flipped)
    }
}

/// Where the first window goes (UI: sort order; the owner's request: "let users pick"): the first
/// boat of a stack, or the first place of a Diagonal zone. It is always in front. At the top: each
/// next one a step lower, behind it. At the bottom: each next one a step higher, behind it.
/// Boats start at the top; Diagonal zones start at the bottom (the order before this choice).
public enum FirstPlace: String, Codable, CaseIterable, Sendable {
    case top, bottom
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
    /// The kinds of app that come here when no list names the app.
    public var takes: Set<AppKind>
    public var otherAppsSize: ZoneWindowSize
    /// Listed apps, in order: the first is in front and lowest (or highest, `firstPlace`) in the
    /// steps, or fills the first place round the main windows. The first main app is the first
    /// main window on a very wide screen.
    public var apps: [ZoneApp]
    /// Diagonal only: whether the first window is the lowest or the highest (UI: Window sort
    /// order). Main and around has its own (`MainAndAround.firstBoat`).
    public var firstPlace: FirstPlace
    /// The Diagonal overlap that a zone had before the Overlap settings were global
    /// (`ArrangeSetup.overlaps`). Read only once, to move it there; `normalized` then clears it.
    public var overlap: Double?

    /// The Boat and oars settings. Nil for a zone with another layout. A kind of display had
    /// settings of its own before (`screens`, removed at the owner's request of 9 December 2026);
    /// a saved value of them is not read.
    public var values: MainAndAround? {
        guard case .mainAndAround(let values) = layout else { return nil }
        return values
    }

    public init(id: String, name: String, anchor: ZoneAnchor, room: ZoneRoom = .wholeScreen,
                layout: ZoneLayout, spacing: ZoneSpacing = .normal,
                takes: Set<AppKind> = [], otherAppsSize: ZoneWindowSize, apps: [ZoneApp] = [],
                firstPlace: FirstPlace = .bottom) {
        self.id = id
        self.name = name
        self.anchor = anchor
        self.room = room
        self.layout = layout
        self.spacing = spacing
        self.takes = takes
        self.otherAppsSize = otherAppsSize
        self.apps = apps
        self.firstPlace = firstPlace
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, anchor, room, layout, spacing, takes, otherAppsSize, apps, firstPlace, overlap
    }

    /// The Diagonal overlap of before is saved only when there is one.
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(anchor, forKey: .anchor)
        try values.encode(room, forKey: .room)
        try values.encode(layout, forKey: .layout)
        try values.encode(spacing, forKey: .spacing)
        try values.encode(takes, forKey: .takes)
        try values.encode(otherAppsSize, forKey: .otherAppsSize)
        try values.encode(apps, forKey: .apps)
        try values.encode(firstPlace, forKey: .firstPlace)
        try values.encodeIfPresent(overlap, forKey: .overlap)
    }

    /// A zone saved before the sort order has none: its first window is the lowest, as before.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        anchor = try values.decode(ZoneAnchor.self, forKey: .anchor)
        room = try values.decode(ZoneRoom.self, forKey: .room)
        layout = try values.decode(ZoneLayout.self, forKey: .layout)
        spacing = try values.decode(ZoneSpacing.self, forKey: .spacing)
        takes = try values.decode(Set<AppKind>.self, forKey: .takes)
        otherAppsSize = try values.decode(ZoneWindowSize.self, forKey: .otherAppsSize)
        apps = try values.decode([ZoneApp].self, forKey: .apps)
        firstPlace = (try? values.decodeIfPresent(FirstPlace.self, forKey: .firstPlace)) ?? .bottom
        overlap = try? values.decodeIfPresent(Double.self, forKey: .overlap)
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
    /// The size for other apps that the person chose in the Zones window (the owner's request of
    /// 2 December 2026): the size of an app with no shape and no size of its own, in every zone.
    /// Nil is the built-in one (`ZoneWindowSize.usual`), so a person who never chose gets a later
    /// default. `normalized` gives it to every zone (`Zone.otherAppsSize`).
    public var otherAppsSize: ZoneWindowSize?
    /// Boat or oar for an app that no zone lists, in a Boat and oars zone (the owner's request of
    /// 4 December 2026, in Other apps). Nil is Oar, the default. There is no Automatic choice any
    /// more (the owner's request of 9 December 2026: "remove the automatic thing i think it gets
    /// confusing"): before, nil made an app of the large kind (the document shape) a boat.
    public var otherAppsRole: AppRole?

    /// Boat or oar for an app that no zone lists: the person's choice, else Oar.
    public var roleForOtherApps: AppRole { otherAppsRole ?? .around }
    /// The limits of the five sizes that the person changed on the Sizes page (the owner's
    /// request of 9 December 2026). Nil is the built-in limits, so a person who never changed
    /// them gets a later default. A setup saved before has none.
    public var sizes: WindowSizes?
    /// The three Overlap settings, the same in every zone (the owner's request of 9 December
    /// 2026). Nil is the defaults. A setup saved before has none: `normalized` takes the values
    /// that its zones had (`Overlaps.gathered`).
    public var overlaps: Overlaps?
    /// The apps that the person took out of every list (the − button, the Delete key). They go to
    /// the zone for other apps, not to the zone of their kind (the owner's report of 9 December
    /// 2026: removed apps did not follow Other apps, as the Zones tab says they do). An app that
    /// a zone lists again leaves this list (`normalized`). Nil when there are none.
    public var followsOtherApps: [String]?

    public init(zones: [Zone], version: Int = ArrangeSetup.version, otherAppsSize: ZoneWindowSize? = nil,
                otherAppsRole: AppRole? = nil, sizes: WindowSizes? = nil, overlaps: Overlaps? = nil,
                followsOtherApps: [String]? = nil) {
        self.version = version
        self.zones = zones
        self.otherAppsSize = otherAppsSize
        self.otherAppsRole = otherAppsRole
        self.sizes = sizes
        self.overlaps = overlaps
        self.followsOtherApps = followsOtherApps
    }

    /// The Overlap settings in use: the person's, else the defaults.
    public var overlapsInUse: Overlaps { overlaps ?? .standard }

    /// The limits of the five sizes in use: the person's, else the built-in ones.
    public var windowSizes: WindowSizes { sizes ?? .standard }

    /// The size for other apps in use: the person's choice, else the built-in one.
    public var sizeForOtherApps: ZoneWindowSize { otherAppsSize ?? .usual }

    /// A zone at each of the 9 places (the owner's request: zones are made only at a place, so
    /// every place has one). The corners and the middle take the kinds that the five old regions
    /// took; the four edges take no apps until the person moves one there. The lists, sizes, roles
    /// and first places are the owner's own setup of 22 December 2026, first of 10 December (the owner's request: "the
    /// settings i have now at each zone should be the app default on a new install"). On a new
    /// install the lists keep only the apps that are in the Dock (`withDockApps`), so an app that
    /// is not on the Mac changes nothing.
    public static let standard = ArrangeSetup(zones: [
        Zone(id: "topLeft", name: "Top left", anchor: .topLeft, layout: .cornerSteps,
             takes: [.browsers], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.ardia.browser", size: .large),
                    ZoneApp(bundleIdentifier: "com.google.Chrome", size: .large)], firstPlace: .top),
        Zone(id: "topRight", name: "Top right", anchor: .topRight, layout: .cornerSteps,
             takes: [.reading], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.microsoft.teams2", size: .small)], firstPlace: .top),
        Zone(id: "bottomLeft", name: "Bottom left", anchor: .bottomLeft, layout: .cornerSteps,
             takes: [.planning], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.apple.mail", size: .medium),
                    ZoneApp(bundleIdentifier: "com.apple.iCal", size: .small),
                    ZoneApp(bundleIdentifier: "com.apple.Notes"),
                    ZoneApp(bundleIdentifier: "com.apple.reminders", size: .extraSmall)],
             firstPlace: .top),
        Zone(id: "bottomRight", name: "Bottom right", anchor: .bottomRight, layout: .cornerSteps,
             takes: [.chat], otherAppsSize: .usual,
             apps: ["com.apple.MobileSMS", "com.facebook.archon", "com.facebook.messenger.desktop",
                    "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"]
                 .map { ZoneApp(bundleIdentifier: $0, size: .extraSmall) },
             firstPlace: .top),
        Zone(id: "top", name: "Top", anchor: .top, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "left", name: "Left", anchor: .left, layout: .diagonal, otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.ardia.browser.app.lodlkdfmihgonocnmddehnfgiljnadcf",
                            size: .medium, flipped: true)], firstPlace: .top),
        Zone(id: "right", name: "Right", anchor: .right, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "bottom", name: "Bottom", anchor: .bottom, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "middle", name: "Middle", anchor: .middle, layout: .mainAndAround(MainAndAround()),
             takes: [.work, .other], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main, size: .medium),
                    ZoneApp(bundleIdentifier: "ai.openclaw.mac", size: .large),
                    ZoneApp(bundleIdentifier: "com.anthropic.claudefordesktop", role: .main, size: .medium),
                    ZoneApp(bundleIdentifier: "com.microsoft.Outlook", role: .main, size: .large),
                    ZoneApp(bundleIdentifier: "com.apple.Music", size: .large),
                    ZoneApp(bundleIdentifier: "com.anthropic.aibo.macOS"),
                    ZoneApp(bundleIdentifier: "org.moonfin.app", size: .large),
                    ZoneApp(bundleIdentifier: "com.nousresearch.hermes-bundled", role: .main),
                    ZoneApp(bundleIdentifier: "com.electron.pocket-casts")]),
    ], otherAppsRole: .main,
       // The apps that the owner took out of the lists.
       followsOtherApps: ["com.apple.systempreferences", "com.apple.Terminal", "com.openai.codex",
                          "com.butterpaper.desktop.beta", "app.reeder", "io.raindrop.macapp"])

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
    /// - the Main and around values are inside their ranges;
    /// - every zone has the one size for other apps: the person's choice (`otherAppsSize`, one of
    ///   the five steps; the built-in size is saved as no choice), else `ZoneWindowSize.usual`.
    public func normalized() -> ArrangeSetup {
        var result = self
        result.version = Self.version
        if result.zones.isEmpty { return Self.standard }
        if let chosen = result.otherAppsSize, chosen == .usual || !ZoneWindowSize.steps.contains(chosen) {
            result.otherAppsSize = nil
        }
        // Oar is the default, so it is saved as no choice.
        if result.otherAppsRole == .around { result.otherAppsRole = nil }
        // The built-in limits are saved as no choice.
        result.sizes = result.sizes?.normalized()
        if result.sizes?.limits.isEmpty == true { result.sizes = nil }
        // The Overlap settings are global. A setup from before takes the values of its zones once;
        // the zones' own values are then cleared, so they are not read again.
        let overlaps = (result.overlaps ?? Overlaps.gathered(from: result.zones)).clamped()
        result.overlaps = overlaps == .standard ? nil : overlaps
        let size = result.sizeForOtherApps

        var seenIDs = Set<String>()
        result.zones = result.zones.filter { seenIDs.insert($0.id).inserted }
        result.zones = Self.onePerPlace(result.zones)

        var seenKinds = Set<AppKind>()
        var seenApps = Set<String>()
        for index in result.zones.indices {
            result.zones[index].takes = result.zones[index].takes.filter { seenKinds.insert($0).inserted }
            result.zones[index].otherAppsSize = size
            // The zones' own Overlap values are in `overlaps` now.
            result.zones[index].overlap = nil
            if case .mainAndAround(let values) = result.zones[index].layout {
                result.zones[index].layout = .mainAndAround(values.withoutOverlaps)
            }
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
        // An app that a zone lists does not follow Other apps; each app once.
        let follows = (result.followsOtherApps ?? []).filter {
            !$0.isEmpty && seenApps.insert($0.lowercased()).inserted
        }
        result.followsOtherApps = follows.isEmpty ? nil : follows
        return result
    }

    /// One zone at each of the 9 places (the owner's request: the Zones window shows the places,
    /// and a click on one opens its zone). A second zone at a place gives its apps and kinds
    /// to the first; a place with no zone gets an empty one (Diagonal, Across the
    /// corner at a corner), just before the last zone, so the last zone stays in front.
    static func onePerPlace(_ zones: [Zone]) -> [Zone] {
        var byPlace: [ZoneAnchor: Int] = [:]
        var merged: [Zone] = []
        for zone in zones {
            if let index = byPlace[zone.anchor] {
                merged[index].apps += zone.apps
                merged[index].takes.formUnion(zone.takes)
            } else {
                byPlace[zone.anchor] = merged.count
                merged.append(zone)
            }
        }
        var ids = Set(merged.map(\.id))
        let missing = ZoneAnchor.allCases.filter { byPlace[$0] == nil }.map { anchor -> Zone in
            var id = anchor.rawValue
            var number = 2
            while ids.contains(id) {
                id = "\(anchor.rawValue)-\(number)"
                number += 1
            }
            ids.insert(id)
            return Zone(id: id, name: anchor.title, anchor: anchor,
                        layout: anchor.corner == nil ? .diagonal : .cornerSteps, otherAppsSize: .usual)
        }
        merged.insert(contentsOf: missing, at: max(merged.count - 1, 0))
        return merged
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

    /// Reset Settings: no saved setup and no old choices, so the next load is `.standard`, no
    /// record of the Dock apps listed before (`DockApps`), so the Dock's apps are listed again, and
    /// no sizes that apps kept (`KeptSizeStore`), so each app is asked for its own size again.
    public static func reset(in defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey)
        defaults.removeObject(forKey: LegacyRegion.defaultsKey)
        defaults.removeObject(forKey: DockApps.seenKey)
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
