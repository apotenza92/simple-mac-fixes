import CoreGraphics
import Foundation

/// A window that is open now, as the Zones window's preview sees it. The caller reads the window
/// list (`OpenWindowsReader`); this value holds only what the planner needs, so tests need no windows.
public struct OpenWindow: Sendable, Equatable {
    public let app: AppInfo
    /// The app's name, as the person knows it.
    public let name: String

    public init(app: AppInfo, name: String) {
        self.app = app
        self.name = name
    }

    /// Whether a row of the window server's list is a window that Arrange Now would move: an
    /// ordinary window (layer 0) that shows (not clear), and not so small that it is a helper.
    public static func isOrdinary(layer: Int, alpha: Double, bounds: CGRect) -> Bool {
        layer == 0 && alpha > 0.01 && bounds.width >= 120 && bounds.height >= 80
    }

    /// Whether the window belongs to the screen `screen` (in the window server's coordinates):
    /// the screen that has its middle, as Arrange Now decides.
    public static func belongs(_ bounds: CGRect, to screen: CGRect) -> Bool {
        screen.contains(CGPoint(x: bounds.midX, y: bounds.midY))
    }
}

/// What a window is in the order of its zone: Boat 1, Oar 1.2 (the second oar of boat 1), or a
/// plain number. Read from the plan (`ArrangePlanner.Plan.Target.order` and `oar`), never counted
/// again.
public struct OrderLabel: Sendable, Equatable {
    public let role: ArrangePlanner.Plan.Role
    /// Counted from 1, across the whole zone (the app list's order reads it).
    public let number: Int
    /// For an oar: the number of its boat, and its place round that boat, from 1.
    public let boat: Int?
    public let oar: Int?

    public init(role: ArrangePlanner.Plan.Role, number: Int, boat: Int? = nil, oar: Int? = nil) {
        self.role = role
        self.number = number
        self.boat = boat
        self.oar = oar
    }

    /// The number that people see: "1.2" for the second oar of boat 1, else the number.
    private var shown: String {
        if role == .around, let boat, let oar { return "\(boat).\(oar)" }
        return "\(number)"
    }

    /// "Boat 1", "Oar 1.2" or "3".
    public var title: String {
        switch role {
        case .main: "Boat \(number)"
        case .around: "Oar \(shown)"
        case .place: "\(number)"
        }
    }

    /// "B1", "O1.2" or "3", for a window too small for the long form.
    public var shortTitle: String {
        switch role {
        case .main: "B\(number)"
        case .around: "O\(shown)"
        case .place: "\(number)"
        }
    }
}

/// A picture of one zone for the Zones window: the windows that are open now, placed by the real
/// planner for the screen that the person chose. They take the first places of the zone. Then faint placeholder windows with no app fill the
/// zone until its layout shows: in Main and around, a main window for each main slot and the six
/// places round each one; in the other layouts, three windows. So every setting (Cover, Size, Main
/// slots, Start at) changes the picture, also with few windows open. Pure, so a test can check it
/// without any drawing. (`ZoneSample` is the small picture of Settings, with sample windows.)
public struct LiveSample: Sendable, Equatable {
    public struct Item: Sendable, Equatable {
        /// Where the planner puts the window, in the sample screen's coordinates.
        public let frame: CGRect
        public let bundleIdentifier: String?
        /// The app's name; empty for a placeholder.
        public let appName: String
        public let label: OrderLabel
        /// The corner of the window that no other window of the zone covers: where a label shows.
        public let freeCorner: WindowLayout.Corner
        /// A placeholder, not an open window: drawn faint, with its order only.
        public let isPlaceholder: Bool
    }

    public struct Block: Sendable, Equatable {
        public let zone: Zone
        /// The windows, back to front, so the last one is in front.
        public let items: [Item]
    }

    /// The sample screen's usable area. Its origin is zero.
    public let screen: CGRect
    /// The zones that have windows, in the setup's order (back to front). With a zone given to
    /// `make`, only that zone.
    public let blocks: [Block]

    /// The most open windows that one zone plans: more would only crowd the picture.
    public static let mostWindowsInAZone = 12
    /// The windows a zone with places (not Main and around) shows at least.
    public static let leastPlaces = 3
    /// The rank of an open window whose app no list names: after every listed app.
    static let unlistedRank = 10_000
    /// The places round each main window: the four corners and the two sides.
    public static let aroundPlaces = WindowLayout.StarPlace.allCases.count

    /// `windows` are the open windows front to back. Windows go to zones, sizes and order exactly as
    /// Arrange Now does them, with the setup being edited. With `zone`, the sample holds only that
    /// zone, filled with placeholders after its open windows; the other zones' windows still count
    /// in the plan (a zone that keeps in reach cuts the others).
    public static func make(setup: ArrangeSetup, screen: CGRect, windows: [OpenWindow],
                            zone shown: Zone.ID? = nil) -> LiveSample {
        let setup = setup.normalized()
        let zones = AppZones(setup: setup)
        var entries: [PlanEntry] = []
        var items: [(name: String, bundle: String?, isPlaceholder: Bool)] = []
        var perZone: [Zone.ID: [PlanApp]] = [:]
        for window in windows {
            var facts = PlanApp(info: window.app, zones: zones, screen: screen.size)
            // The open windows take the first places of their zone: the listed apps in the list's
            // order, then the others front to back. The placeholders take the places that are left.
            if facts.rank == nil { facts.rank = unlistedRank + entries.count }
            guard perZone[facts.zone, default: []].count < mostWindowsInAZone else { continue }
            perZone[facts.zone, default: []].append(facts)
            entries.append(PlanEntry(id: entries.count, frame: .zero, depth: entries.count, app: facts))
            items.append((window.name, window.app.bundleIdentifier, false))
        }
        if let shown, let zone = setup.zone(id: shown) {
            for facts in placeholders(for: zone, open: perZone[zone.id] ?? [], screen: screen.size) {
                // Far from every place, so the open windows take their places first.
                entries.append(PlanEntry(id: entries.count, frame: CGRect(origin: CGPoint(x: 1e6, y: 1e6), size: facts.size),
                                         depth: entries.count, app: facts))
                items.append(("", nil, true))
            }
        }
        let plan = ArrangePlanner.plan(entries: entries, area: screen, gap: ZoneSample.sampleGap,
                                       screen: screen.size, setup: setup)
        var blocks: [Block] = []
        for zone in setup.zones where shown == nil || zone.id == shown {
            let targets = plan.targets.filter { $0.zone == zone.id }
            guard !targets.isEmpty else { continue }
            // Back to front, as the arrange leaves them (`Plan.stacks`, the owner's request: the
            // windows layered as they will be).
            let stack = plan.stacks.first { $0.zone == zone.id }?.ids ?? []
            let depth = Dictionary(stack.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            let ordered = targets.sorted { (depth[$0.id] ?? -1, $0.id) < (depth[$1.id] ?? -1, $1.id) }
            blocks.append(Block(zone: zone, items: ordered.map { target in
                let item = items[target.id]
                return Item(frame: target.frame, bundleIdentifier: item.bundle, appName: item.name,
                            label: OrderLabel(role: target.role, number: target.order + 1,
                                              boat: target.oar?.boat, oar: target.oar?.index),
                            freeCorner: target.freeCorner, isPlaceholder: item.isPlaceholder)
            }))
        }
        return LiveSample(screen: screen, blocks: blocks)
    }

    /// The placeholder windows that a zone needs after its open windows (`open`) to show its layout.
    /// Main and around: one main window for each main slot, and no more (the owner's request: placeholder
    /// boats stacked behind looked messy; open boat windows still stack), and six around windows
    /// for each main slot. A
    /// placeholder is the size of the first open boat (else of a main window), so an around one is
    /// as large as Size lets it be, and the Size choice shows. The other layouts: three windows, at the zone's size for other apps.
    static func placeholders(for zone: Zone, open: [PlanApp], screen: CGSize) -> [PlanApp] {
        // The settings of this kind of display (`Zone.screens`), as the planner takes them.
        guard let values = zone.values(on: ScreenKind(size: screen, isBuiltIn: false)) else {
            let size = AppProfiles.size(for: AppInfo(bundleIdentifier: nil, category: nil, isBrowser: false),
                                        otherAppsSize: zone.otherAppsSize, screen: screen)
            return Array(repeating: PlanApp(zone: zone.id, size: size),
                         count: max(0, leastPlaces - open.count))
        }
        let slots = min(max(values.mainSlots, MainAndAround.mainSlotsRange.lowerBound),
                        MainAndAround.mainSlotsRange.upperBound)
        // The size of the open boat that comes first (its app's own size or the size chosen in the
        // list), so the stack shows that size: the stack takes its largest boat's size, and a
        // document-sized placeholder hid the choice (the owner's report). With no boat open, a
        // main window's usual size.
        let firstBoat = open.filter(\.isHull).min { ($0.mainRank ?? .max) < ($1.mainRank ?? .max) }
        let size = firstBoat?.size ?? AppShape.document.rule.size(on: screen)
        let mains = max(0, slots - open.filter(\.isHull).count)
        let arounds = max(0, slots * aroundPlaces - open.filter { !$0.isHull }.count)
        return Array(repeating: PlanApp(zone: zone.id, size: size, isHull: true), count: mains)
            + Array(repeating: PlanApp(zone: zone.id, size: size, neverHull: true), count: arounds)
    }
}
