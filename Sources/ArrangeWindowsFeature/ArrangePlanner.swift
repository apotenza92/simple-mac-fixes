import CoreGraphics

/// What the planner needs to know about an app, worked out from the app's bundle, the zones
/// (`AppZones`) and the tables in `AppProfiles`.
public struct PlanApp: Sendable, Equatable {
    /// The zone its windows go to.
    public var zone: Zone.ID
    /// The size of the app's windows on this screen (`AppProfiles.size`).
    public var size: CGSize
    /// Its place in its zone's list, when the zone lists it (`AppZones.rank`).
    public var rank: Int?
    /// Never the hull when no hull app is open (Finder, or an app set to Around).
    public var neverHull: Bool
    /// The least size of its windows, also round the hull (Finder's toolbar).
    public var least: CGSize?
    /// A main app (engine word: hull): its windows stack in the middle of a Main and around zone.
    public var isHull: Bool
    /// Its place in its zone's list when it is a listed main app. On an ultrawide with two hulls
    /// or more, the lowest goes to the right middle (T3 Code in the standard zones).
    public var mainRank: Int?

    public init(zone: Zone.ID, size: CGSize, rank: Int? = nil, neverHull: Bool = false,
                least: CGSize? = nil, isHull: Bool = false, mainRank: Int? = nil) {
        self.zone = zone
        self.size = size
        self.rank = rank
        self.neverHull = neverHull
        self.least = least
        self.isHull = isHull
        self.mainRank = mainRank
    }

    /// The app's facts on a screen whose usable area has the size `screen`. Its role is the one
    /// listed for it, else main when its own shape is a document's.
    public init(info: AppInfo, zones: AppZones, screen: CGSize) {
        let listing = zones.listing(for: info)
        let zone = zones.setup.zones[listing?.zone ?? zones.zoneIndex(for: info)]
        let isMain = listing?.app.role.map { $0 == .main } ?? (AppProfiles.shape(for: info) == .document)
        self.init(zone: zone.id,
                  size: AppProfiles.size(for: info, otherAppsSize: zone.otherAppsSize, chosen: listing?.app.size, screen: screen),
                  rank: listing?.rank,
                  neverHull: AppProfiles.isNeverHull(info) || listing?.app.role == .around,
                  least: AppProfiles.leastSize(for: info), isHull: isMain,
                  mainRank: isMain ? listing?.rank : nil)
    }
}

/// One window, as the planner sees it: plain values, so a plan needs no Accessibility.
public struct PlanEntry: Sendable, Equatable {
    /// Names the window in the plan. The caller picks it (its place in its own list).
    public var id: Int
    /// Where the window is now.
    public var frame: CGRect
    /// Its place front to back on the screen now: 0 is in front.
    public var depth: Int
    /// The size that the window kept for its app's size in the last 5 minutes, if it kept one.
    public var keptSize: CGSize?
    public var app: PlanApp

    public init(id: Int, frame: CGRect, depth: Int, keptSize: CGSize? = nil, app: PlanApp) {
        self.id = id
        self.frame = frame
        self.depth = depth
        self.keptSize = keptSize
        self.app = app
    }

    /// The size to ask for: the size the window kept, else its app's size.
    var size: CGSize { keptSize ?? app.size }
}

/// The layout of one screen's windows, with no Accessibility calls: which window goes where,
/// which parts of the windows that keep in reach must stay free, and in which order to raise
/// the windows. The arranger reads the windows, asks the planner, then places and raises. Pure
/// and fast (a few milliseconds for 40 windows), so tests can check the whole plan.
public enum ArrangePlanner {
    public struct Plan: Sendable, Equatable {
        public struct Target: Sendable, Equatable {
            public let id: Int
            public let zone: Zone.ID
            /// The place from the layout.
            public let frame: CGRect
            /// The frame to place the window at: `frame`, cut where it would cover the free
            /// corner of a window of another zone that keeps in reach.
            public let trimmed: CGRect
            /// The corner of the place that no other window of the zone covers.
            public let freeCorner: WindowLayout.Corner
            /// What the window is in its zone (the Zones window's labels).
            public let role: Role
            /// Its place in the zone's order, counted from 0: for a main window the stack's order (0 is
            /// the one lowest and in front); for an around window the place round the main windows
            /// (0 is the first place from Start at); for the other layouts the order of the places
            /// (0 is the lowest, in front). The order is read from the plan, so a label never counts
            /// it again.
            public let order: Int
        }

        /// What a window is in its zone.
        public enum Role: Sendable, Equatable {
            /// A place of a zone with steps, a diamond or a diagonal.
            case place
            /// A main window of a Main and around zone.
            case main
            /// A window round the main windows.
            case around
        }

        /// A group of windows to raise, back to front.
        public struct RaiseGroup: Sendable, Equatable {
            public let zone: Zone.ID
            public let ids: [Int]
        }

        /// Zone by zone, in the setup's order (back to front), and in each zone in the order of
        /// the entries.
        public let targets: [Target]
        /// The free corners of the windows that must stay in reach (chat), zone by zone.
        public let protected: [CGRect]
        /// The groups that must be raised, back to front. A group already in its order is not
        /// here (moving windows does not change the order front to back), unless it is the last
        /// zone of the setup and an earlier group was raised.
        public let raiseGroups: [RaiseGroup]
    }

    private struct Placed {
        var id: Int
        var frame: CGRect
        var corner: WindowLayout.Corner
        /// The zone's index in the setup.
        var zone: Int
        var role: Plan.Role = .place
        /// See `Plan.Target.order`. A main window's is counted in its own middle until the plan is done.
        var order = 0
        /// The middle that the window is in (a Main and around zone on an ultrawide has two).
        var middle = 0
    }

    /// The plan for the windows of one screen. `area` is the usable part of the screen (without
    /// the menu bar and the Dock), `gap` the space to the screen's edges. `screen` is the size
    /// that window shapes count against: the screen's own, which is the area's by default.
    /// `setup` must be the one the entries' apps were sorted with (`AppZones.setup`). An entry
    /// whose zone the setup does not have goes to the zone that takes every other app.
    public static func plan(entries: [PlanEntry], area: CGRect, gap: CGFloat, screen: CGSize? = nil,
                            setup: ArrangeSetup = .standard) -> Plan {
        let screen = screen ?? area.size
        let zones = setup.zones
        guard !zones.isEmpty else { return Plan(targets: [], protected: [], raiseGroups: []) }
        var indexOf: [Zone.ID: Int] = [:]
        for (index, zone) in zones.enumerated() where indexOf[zone.id] == nil { indexOf[zone.id] = index }
        let catchAll = zones.firstIndex { $0.takes.contains(.other) } ?? zones.count - 1
        var byZone = Array(repeating: [PlanEntry](), count: zones.count)
        for entry in entries { byZone[indexOf[entry.app.zone] ?? catchAll].append(entry) }
        var placed: [Placed] = []
        var protected: [(zone: Int, area: CGRect)] = []
        // Back to front, per zone, for raising at the end.
        var raiseOrder = Array(repeating: [PlanEntry](), count: zones.count)
        for (index, zone) in zones.enumerated() {
            let group = byZone[index]
            guard !group.isEmpty else { continue }
            let room = zone.room.rect(in: area)
            let free: [CGRect]
            if case .mainAndAround(let values) = zone.layout {
                // Only a whole-screen zone splits in two on an ultrawide.
                let split = zone.room == .wholeScreen && WindowLayout.hasTwoMiddles(area)
                let result = planMainAndAround(group, zone: index, anchor: zone.anchor, values: values,
                                               step: zone.spacing.step, split: split, room: room,
                                               gap: gap, screen: screen)
                placed += result.placed
                free = result.free
                raiseOrder[index] = result.raise
            } else {
                let result = planSlots(group, zone: index, zone, in: room, gap: gap)
                placed += result.placed
                free = result.free
                raiseOrder[index] = result.raise
            }
            if zone.keepsInReach { protected += free.map { (index, $0) } }
        }
        let allProtected = protected.map(\.area)
        let targets = placed.map { target in
            // A zone that keeps in reach is cut only for the other zones that keep in reach.
            let avoiding = zones[target.zone].keepsInReach
                ? protected.filter { $0.zone != target.zone }.map(\.area) : allProtected
            return Plan.Target(id: target.id, zone: zones[target.zone].id, frame: target.frame,
                               trimmed: WindowLayout.trim(target.frame, avoiding: avoiding),
                               freeCorner: target.corner, role: target.role, order: target.order)
        }
        // A group already in its order is not raised again. Raising a group brings it in front of
        // the later zones, so the last zone of the setup is raised again after any earlier group
        // (the old rule for the middle), when it has windows.
        var raiseGroups: [Plan.RaiseGroup] = []
        var raisedAny = false
        for index in zones.indices {
            let windows = raiseOrder[index]
            guard !windows.isEmpty else { continue }
            let inOrder = zip(windows, windows.dropFirst()).allSatisfy { $0.depth > $1.depth }
            guard !inOrder || (index == zones.count - 1 && raisedAny) else { continue }
            raisedAny = true
            raiseGroups.append(Plan.RaiseGroup(zone: zones[index].id, ids: windows.map(\.id)))
        }
        return Plan(targets: targets, protected: allProtected, raiseGroups: raiseGroups)
    }

    /// A zone of places: steps into the corner, a diamond or a diagonal.
    private static func planSlots(_ entries: [PlanEntry], zone index: Int, _ zone: Zone, in room: CGRect,
                                  gap: CGFloat) -> (placed: [Placed], free: [CGRect], raise: [PlanEntry]) {
        let sizes = entries.map(\.size)
        let largest = sizes.reduce(CGSize.zero) {
            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
        }
        let slots = WindowLayout.slots(count: entries.count, size: largest, anchor: zone.anchor, layout: zone.layout,
                                       spacing: zone.spacing, in: room, gap: gap)
        // The first app in the zone's list goes lowest, each next one a step up.
        let lowestFirst = slots.indices.sorted { slots[$0].frame.maxY > slots[$1].frame.maxY }
        let assignment = WindowLayout.order(ranks: entries.map(\.app.rank), current: entries.map(\.frame),
                                            sizes: sizes, slots: slots, fillOrder: lowestFirst)
        var placed: [Placed] = []
        var free: [CGRect] = []
        for (position, entry) in entries.enumerated() {
            let slot = slots[assignment[position]]
            placed.append(Placed(id: entry.id, frame: WindowLayout.frame(of: sizes[position], in: slot),
                                 corner: slot.freeCorner, zone: index, role: .place,
                                 order: lowestFirst.firstIndex(of: assignment[position]) ?? position))
            free.append(slot.freeArea)
        }
        // Apps with no place first (at the back), then the last in the order, so the first
        // ends in front. With no order at all, the order front to back stays as it was: the
        // windows in their current order, which is always "in order", so the group is raised
        // only when it is the last zone and an earlier group was raised.
        let raise = entries.indices
            .sorted { (entries[$0].app.rank ?? .max, entries[$0].depth) > (entries[$1].app.rank ?? .max, entries[$1].depth) }
            .map { entries[$0] }
        return (placed, free, raise)
    }

    /// Main and around: the hulls (main windows) stacked in the centre and the other windows
    /// round them. On an ultrawide, a whole-screen zone gets two middles (`split`).
    private static func planMainAndAround(_ entries: [PlanEntry], zone: Int, anchor: ZoneAnchor,
                                          values: MainAndAround, step: CGSize, split: Bool, room: CGRect,
                                          gap: CGFloat, screen: CGSize)
        -> (placed: [Placed], free: [CGRect], raise: [PlanEntry]) {
        let overlap = CGFloat(values.overlap)
        let aroundShare = CGFloat(values.aroundShare)
        let sizes = entries.map(\.size)
        let inner = room.insetBy(dx: gap, dy: gap)
        var targets: [Placed] = []
        var free: [CGRect] = []
        var raise: [PlanEntry] = []
        // An ultrawide has room for two middles (the user's idea), each with its own star.
        // With two hulls or more, hull 1 goes to the right middle (the user's choice), so
        // both show in full: the first listed main app's window in front (T3 Code), else the hull
        // in front. The other hulls stack in the left middle. The other apps go to the two
        // middles in turn, hull 1 first.
        // With one hull, the hull is on the left and the other apps on the right.
        let front = { (a: Int, b: Int) in entries[a].depth < entries[b].depth }
        let hullApps = entries.indices.filter { entries[$0].app.isHull }.sorted(by: front)
        // The list's order first (the first listed app is the first around window), then the order
        // front to back: two middles share the around apps in turn in that order.
        let otherApps = entries.indices.filter { !entries[$0].app.isHull }.sorted {
            let a = entries[$0].app.rank ?? .max, b = entries[$1].app.rank ?? .max
            return a != b ? a < b : front($0, $1)
        }
        let middles: [(group: [Int], area: CGRect)]
        if split, hullApps.count >= 2 {
            // `min` keeps the first of equal ones, so the hull in front among the first listed.
            let rightHull = hullApps.filter { entries[$0].app.mainRank != nil }
                .min { entries[$0].app.mainRank! < entries[$1].app.mainRank! } ?? hullApps[0]
            var left = hullApps.filter { $0 != rightHull }, right = [rightHull]
            var toLeft = false
            for index in otherApps {
                if toLeft { left.append(index) } else { right.append(index) }
                toLeft.toggle()
            }
            middles = [(left, WindowLayout.middleArea(0, of: room)),
                       (right, WindowLayout.middleArea(1, of: room))]
        } else if split, !hullApps.isEmpty, !otherApps.isEmpty {
            middles = [(hullApps, WindowLayout.middleArea(0, of: room)),
                       (otherApps, WindowLayout.middleArea(1, of: room))]
        } else {
            middles = [(Array(entries.indices), room)]
        }
        // Two hulls side by side (an ultrawide) line up at the top (the user's choice).
        // When a star cannot move that far, the right hull is the higher one.
        var firstHull: (top: CGFloat, targets: Range<Int>, bounds: CGRect)?
        for (middle, (group, middleArea)) in middles.enumerated() {
            // The main apps (T3 Code, Butter Paper, Word…) are hulls, stacked from top to
            // bottom in the centre; with none, the window in front is the hull. An app with
            // a place of its own round the hull (Finder) is never the hull (the user's
            // request). With only such apps, the star goes round an empty hull.
            var hulls = group.filter { entries[$0].app.isHull }
            if hulls.isEmpty, let front = group.filter({ !entries[$0].app.neverHull })
                .min(by: { entries[$0].depth < entries[$1].depth }) {
                hulls = [front]
            }
            let others = group.filter { !hulls.contains($0) }
            let satellite = others.map { sizes[$0] }.reduce(CGSize.zero) {
                CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
            }
            let hullSize = hulls.isEmpty
                ? CGSize(width: satellite.width / aroundShare, height: satellite.height / aroundShare)
                : hulls.map { sizes[$0] }.reduce(CGSize.zero) {
                    CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
                }
            // The star keeps room only for the places that windows fill (room for empty
            // places made the whole star smaller).
            let cycle = WindowLayout.places(hulls: hulls.count, start: values.start, direction: values.direction)
            var star = WindowLayout.star(hull: WindowLayout.stackSize(of: hullSize, count: hulls.count, step: step),
                                         satellite: satellite, count: others.count, in: middleArea,
                                         gap: gap, places: cycle, screen: screen, overlap: overlap,
                                         aroundShare: aroundShare, step: step)
            star = moved(star, towards: anchor, in: middleArea.insetBy(dx: gap, dy: gap))
            let bounds = star.satellites.map(\.frame).reduce(star.hull) { $0.union($1) }
            if middle == 1, let first = firstHull, !hulls.isEmpty, group.contains(where: { entries[$0].app.isHull }) {
                // Move this star up or down to the first hull's top, as far as the screen lets it.
                let wanted = first.top - star.hull.minY
                let dy = min(max(wanted, inner.minY - bounds.minY), inner.maxY - bounds.maxY)
                star = offset(star, dx: 0, dy: dy)
                // Still lower than the first hull: move the first star down to it, as far
                // as it can go, so the right hull is not the lower one.
                let lower = star.hull.minY - first.top
                if lower > 0 {
                    let down = min(lower, inner.maxY - first.bounds.maxY)
                    for i in first.targets {
                        targets[i].frame = targets[i].frame.offsetBy(dx: 0, dy: max(0, down))
                    }
                }
            }
            let targetsStart = targets.count
            // A staircase of title bars: the hull at the back goes at the top, each one
            // further in front a step lower, so every hull shows its top strip. The first listed
            // main app (T3 Code) is the primary hull (the user's choice): lowest, in front, in full.
            let stack = WindowLayout.stack(count: hulls.count, in: star.hull, step: step)
            let backFirst = hulls.sorted {
                let a = entries[$0].app.mainRank ?? .max, b = entries[$1].app.mainRank ?? .max
                return a != b ? a > b : entries[$0].depth > entries[$1].depth
            }
            // The last of the back-first stack is lowest and in front: main window 1.
            for (position, index) in backFirst.enumerated() {
                targets.append(Placed(id: entries[index].id, frame: stack[position].frame, corner: .topLeft, zone: zone,
                                      role: .main, order: backFirst.count - 1 - position, middle: middle))
            }
            // Every app, Finder too, fills the places in their order (the user's choice).
            var slotFor: [Int: Int] = [:]
            let rest = Array(others.indices)
            let fillOrder = Array(star.satellites.indices.prefix(rest.count))
            let order = WindowLayout.order(ranks: rest.map { entries[others[$0]].app.rank },
                                           current: rest.map { entries[others[$0]].frame },
                                           sizes: rest.map { _ in star.satellites.first?.frame.size ?? satellite },
                                           slots: star.satellites, fillOrder: fillOrder)
            for (offset, position) in rest.enumerated() { slotFor[position] = order[offset] }
            for (position, index) in others.enumerated() {
                guard let slotIndex = slotFor[position] else { continue }
                let slot = star.satellites[slotIndex]
                // Two middles share the other windows in turn, the right one first (hull 1's).
                let alternates = split && hullApps.count >= 2
                let number = alternates ? slotIndex * 2 + (middle == 1 ? 0 : 1) : slotIndex
                targets.append(Placed(id: entries[index].id,
                                      frame: grown(slot, to: [entries[index].app.least, entries[index].keptSize],
                                                   in: inner),
                                      corner: slot.freeCorner, zone: zone, role: .around, order: number, middle: middle))
                free.append(slot.freeArea)
            }
            if middle == 0 {
                firstHull = (star.hull.minY, targetsStart..<targets.count, bounds)
            }
            // The order front to back of the hulls stays as it was, in front of the others.
            raise += others.map { entries[$0] } + backFirst.map { entries[$0] }
        }
        // Main windows are counted across the middles: the right middle's first when there are two
        // hulls or more (hull 1 is there), else in the middles' order.
        let middleOrder = split && hullApps.count >= 2 ? Array(middles.indices.reversed()) : Array(middles.indices)
        var offset = 0
        for middle in middleOrder {
            let mains = targets.indices.filter { targets[$0].role == .main && targets[$0].middle == middle }
            for index in mains { targets[index].order += offset }
            offset += mains.count
        }
        return (targets, free, raise)
    }

    /// The star moved as far as it can towards the anchor's edges of `inner` (none for the
    /// middle), never further off it.
    private static func moved(_ star: WindowLayout.Star, towards anchor: ZoneAnchor, in inner: CGRect) -> WindowLayout.Star {
        guard anchor != .middle else { return star }
        let bounds = star.satellites.map(\.frame).reduce(star.hull) { $0.union($1) }
        let dx: CGFloat = switch anchor.across {
        case -1: min(0, inner.minX - bounds.minX)
        case 1: max(0, inner.maxX - bounds.maxX)
        default: 0
        }
        let dy: CGFloat = switch anchor.down {
        case -1: min(0, inner.minY - bounds.minY)
        case 1: max(0, inner.maxY - bounds.maxY)
        default: 0
        }
        return offset(star, dx: dx, dy: dy)
    }

    private static func offset(_ star: WindowLayout.Star, dx: CGFloat, dy: CGFloat) -> WindowLayout.Star {
        WindowLayout.Star(hull: star.hull.offsetBy(dx: dx, dy: dy),
                          satellites: star.satellites.map {
                              WindowLayout.Slot(frame: $0.frame.offsetBy(dx: dx, dy: dy), freeCorner: $0.freeCorner,
                                                freeArea: $0.freeArea.offsetBy(dx: dx, dy: dy))
                          },
                          places: star.places)
    }

    /// A place round the hull, made larger for a window that must not be smaller (Finder's
    /// toolbar, or a smallest size the window kept): its outer corner stays, and it stays on
    /// `area`. Asked for less, Finder stayed at its smallest width, stuck out of the screen, was
    /// pulled back and placed again, and jumped between the two.
    private static func grown(_ slot: WindowLayout.Slot, to least: [CGSize?], in area: CGRect) -> CGRect {
        var size = slot.frame.size
        for case let least? in least {
            size = CGSize(width: max(size.width, least.width), height: max(size.height, least.height))
        }
        guard size != slot.frame.size else { return slot.frame }
        let left = slot.freeCorner == .topLeft || slot.freeCorner == .bottomLeft
        let top = slot.freeCorner == .topLeft || slot.freeCorner == .topRight
        let frame = CGRect(x: left ? slot.frame.minX : slot.frame.maxX - size.width,
                           y: top ? slot.frame.minY : slot.frame.maxY - size.height,
                           width: size.width, height: size.height)
        return WindowLayout.keep(frame, in: area)
    }
}
