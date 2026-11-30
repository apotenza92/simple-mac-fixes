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

/// What a window is in the order of its zone: Main 1, Around 2, or a plain number. Read from the
/// plan (`ArrangePlanner.Plan.Target.order`), never counted again.
public struct OrderLabel: Sendable, Equatable {
    public let role: ArrangePlanner.Plan.Role
    /// Counted from 1.
    public let number: Int

    public init(role: ArrangePlanner.Plan.Role, number: Int) {
        self.role = role
        self.number = number
    }

    /// "Main 1", "Around 2" or "3".
    public var title: String {
        switch role {
        case .main: "Main \(number)"
        case .around: "Around \(number)"
        case .place: "\(number)"
        }
    }

    /// "M1", "A2" or "3", for a window too small for the long form.
    public var shortTitle: String {
        switch role {
        case .main: "M\(number)"
        case .around: "A\(number)"
        case .place: "\(number)"
        }
    }
}

/// A picture of a setup for the Zones window: the windows that are open now, placed by the real
/// planner for the screen that the person chose. A zone with no open window shows one or two
/// faint sample windows from its apps, so it stays in the picture. Pure, so a test can check it
/// without any drawing. (`ZoneSample` is the small picture of Settings, with sample windows.)
public struct LiveSample: Sendable, Equatable {
    public struct Item: Sendable, Equatable {
        /// Where the planner puts the window, in the sample screen's coordinates.
        public let frame: CGRect
        public let bundleIdentifier: String?
        public let appName: String
        public let label: OrderLabel
        /// The corner of the window that no other window of the zone covers: where a label shows.
        public let freeCorner: WindowLayout.Corner
        /// A sample for a zone with no open window: drawn faint.
        public let isSample: Bool
    }

    public struct Block: Sendable, Equatable {
        public let zone: Zone
        /// The windows, back to front, so the last one is in front.
        public let items: [Item]
    }

    /// The sample screen's usable area. Its origin is zero.
    public let screen: CGRect
    /// The zones that have windows or samples, in the setup's order (back to front).
    public let blocks: [Block]

    /// The most windows that one zone plans: more would only crowd the picture.
    public static let mostWindowsInAZone = 12

    /// `windows` are the open windows front to back. `installed` are the apps that a zone with no
    /// open window takes its samples from: its listed apps first, then the apps that sort there.
    /// Windows go to zones, sizes and order exactly as Arrange Now does them, with the setup being edited.
    public static func make(setup: ArrangeSetup, screen: CGRect, windows: [OpenWindow],
                            installed: [InstalledApp] = []) -> LiveSample {
        let setup = setup.normalized()
        let zones = AppZones(setup: setup)
        var entries: [PlanEntry] = []
        var items: [(name: String, bundle: String?, isSample: Bool)] = []
        var perZone: [Zone.ID: Int] = [:]
        func add(_ app: AppInfo, name: String, isSample: Bool) {
            let facts = PlanApp(info: app, zones: zones, screen: screen.size)
            guard perZone[facts.zone, default: 0] < mostWindowsInAZone else { return }
            perZone[facts.zone, default: 0] += 1
            entries.append(PlanEntry(id: entries.count, frame: .zero, depth: entries.count, app: facts))
            items.append((name, app.bundleIdentifier, isSample))
        }
        for window in windows { add(window.app, name: window.name, isSample: false) }
        // Samples for the zones with nothing open.
        for zone in setup.zones where perZone[zone.id, default: 0] == 0 {
            for app in samples(for: zone, in: setup, zones: zones, installed: installed, screen: screen.size) {
                add(app.info, name: app.name, isSample: true)
            }
        }
        let plan = ArrangePlanner.plan(entries: entries, area: screen, gap: ZoneSample.sampleGap,
                                       screen: screen.size, setup: setup)
        var blocks: [Block] = []
        for zone in setup.zones {
            let targets = plan.targets.filter { $0.zone == zone.id }
            guard !targets.isEmpty else { continue }
            // Back to front: the first in the order is in front, a main window in front of the others.
            let ordered = targets.sorted {
                ($0.role == .main ? 1 : 0, -$0.order) < ($1.role == .main ? 1 : 0, -$1.order)
            }
            blocks.append(Block(zone: zone, items: ordered.map { target in
                let item = items[target.id]
                return Item(frame: target.trimmed, bundleIdentifier: item.bundle, appName: item.name,
                            label: OrderLabel(role: target.role, number: target.order + 1),
                            freeCorner: target.freeCorner, isSample: item.isSample)
            }))
        }
        return LiveSample(screen: screen, blocks: blocks)
    }

    /// One or two apps to show in a zone that has no open window: the listed apps first, then the
    /// apps that sort there. A Main and around zone takes a main app and an around app when it can.
    static func samples(for zone: Zone, in setup: ArrangeSetup, zones: AppZones,
                        installed: [InstalledApp], screen: CGSize) -> [InstalledApp] {
        let byID = Dictionary(installed.map { ($0.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        var candidates: [InstalledApp] = zone.apps.map { listed in
            byID[listed.bundleIdentifier.lowercased()]
                ?? InstalledApp(name: listed.bundleIdentifier.split(separator: ".").last.map(String.init) ?? "App",
                                info: AppInfo(bundleIdentifier: listed.bundleIdentifier, category: nil, isBrowser: false))
        }
        let listedIDs = Set(candidates.map { $0.id.lowercased() })
        candidates += installed
            .filter { zones.listing(for: $0.info) == nil && zones.zone(for: $0.info) == zone.id
                && !listedIDs.contains($0.id.lowercased()) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard zone.isMainAndAround else { return Array(candidates.prefix(2)) }
        func isMain(_ app: InstalledApp) -> Bool {
            PlanApp(info: app.info, zones: zones, screen: screen).isHull
        }
        let main = candidates.first(where: isMain)
        let around = candidates.first { !isMain($0) }
        let chosen = [main, around].compactMap { $0 }
        return chosen.count == 2 ? chosen : Array(candidates.prefix(2))
    }
}
