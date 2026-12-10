import CoreGraphics

/// What the planner needs to know about an app, worked out from the app's bundle, the zones
/// (`AppZones`) and the sizes in `AppProfiles`.
public struct PlanApp: Sendable, Equatable {
    /// The zone its windows go to.
    public var zone: Zone.ID
    /// The size to ask for the window on this screen. An arrange gives each window its own size
    /// (`AppProfiles.ownSize`, `sized`). `init(info:zones:screen:)` gives the app's size
    /// (`AppProfiles.size`).
    public var size: CGSize
    /// Its place in its zone's list, when the zone lists it (`AppZones.rank`).
    public var rank: Int?
    /// Never the hull when no hull app is open (an app listed as Around).
    public var neverHull: Bool
    /// The least size of its windows, also round the hull. No app has one of its own now; the
    /// sizes that apps keep are learnt (`KeptSizeStore`).
    public var least: CGSize?
    /// A main app (engine word: hull): its windows stack in the middle of a Main and around zone.
    public var isHull: Bool
    /// Its place in its zone's list when it is a listed main app. With several main slots and a
    /// hull for each, the lowest is hull 1 (T3 Code in the standard zones).
    public var mainRank: Int?
    /// The person chose a size or an orientation for the app (the Zones tab or the menu bar
    /// menu). Then `sized` keeps that size.
    public var hasChosenSize: Bool = false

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
    /// listed for it, else the one chosen for other apps (`ArrangeSetup.roleForOtherApps`). A
    /// listed app with no role is around: an app is main only when a zone lists it as main.
    public init(info: AppInfo, zones: AppZones, screen: CGSize) {
        let listing = zones.listing(for: info)
        let zone = zones.setup.zones[listing?.zone ?? zones.zoneIndex(for: info)]
        let role = listing.map { $0.app.role } ?? .some(zones.setup.roleForOtherApps)
        let isMain = role == .main
        self.init(zone: zone.id,
                  size: AppProfiles.size(for: info, otherAppsSize: zone.otherAppsSize, chosen: listing?.app.size,
                                            flipped: listing?.app.flipped, screen: screen,
                                            sizes: zones.setup.windowSizes),
                  rank: listing?.rank,
                  // Only an app listed as an oar is never the boat. An app that no zone lists
                  // is an oar, but its window in front can still be the boat of a middle with
                  // no boat, as before.
                  neverHull: listing?.app.role == .around,
                  least: nil, isHull: isMain,
                  mainRank: isMain ? listing?.rank : nil)
        hasChosenSize = listing?.app.size != nil || listing?.app.flipped != nil
    }

    /// The same facts with the size of one window (`AppProfiles.ownSize`), for the zone plan. An
    /// app with a size or an orientation that the person chose keeps the size of that choice.
    public func sized(_ size: CGSize) -> PlanApp {
        guard !hasChosenSize else { return self }
        var app = self
        app.size = size
        return app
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

/// The layout of one screen's windows, with no Accessibility calls: which window goes where and
/// in which order to raise the windows. The arranger reads the windows, asks the planner, then places and raises. Pure
/// and fast (a few milliseconds for 40 windows), so tests can check the whole plan.
public enum ArrangePlanner {
    /// A plan with exactly one window goes to the middle of the usable area, at the size that the
    /// plan gives it (the owner's request of 9 December 2026: "if i have just an ardi aweb browser
    /// on another display i'd rather it just be centred instead of being forced into it's top left
    /// ardia zone"). This rule is for every app. Other plans do not change.
    public static func centringALoneWindow(_ plan: Plan, area: CGRect, gap: CGFloat) -> Plan {
        guard plan.targets.count == 1, let target = plan.targets.first else { return plan }
        let size = target.frame.size
        let centred = CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
                             width: size.width, height: size.height)
        var moved = Plan.Target(id: target.id, zone: target.zone,
                                frame: WindowLayout.keep(centred, in: area.insetBy(dx: gap, dy: gap)),
                                freeCorner: target.freeCorner, role: target.role, order: target.order)
        moved.oar = target.oar
        return Plan(targets: [moved], raiseGroups: plan.raiseGroups, stacks: plan.stacks)
    }

    public struct Plan: Sendable, Equatable {
        public struct Target: Sendable, Equatable {
            public let id: Int
            public let zone: Zone.ID
            /// The frame to place the window at.
            public let frame: CGRect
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
            /// For a window round the main windows: the number of the boat it goes round (the
            /// first main window of its middle, counted from 1) and its place round that boat
            /// (counted from 1), so the Zones window says "Around 1.2" (the owner's request: oars
            /// numbered under their boat). Nil for the other windows, and for a round with no boat.
            public var oar: (boat: Int, index: Int)? = nil

            public static func == (lhs: Target, rhs: Target) -> Bool {
                lhs.id == rhs.id && lhs.zone == rhs.zone && lhs.frame == rhs.frame
                    && lhs.freeCorner == rhs.freeCorner && lhs.role == rhs.role && lhs.order == rhs.order
                    && lhs.oar?.boat == rhs.oar?.boat && lhs.oar?.index == rhs.oar?.index
            }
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
        /// The groups that must be raised, back to front. A group already in its order is not
        /// here (moving windows does not change the order front to back), unless it is the last
        /// zone of the setup and an earlier group was raised.
        public let raiseGroups: [RaiseGroup]
        /// Every zone's windows, back to front, as they are after the arrange, zone by zone from
        /// the back zone to the front zone. A group in `raiseGroups` has this order; a group that
        /// is not raised has it already. The Zones tab's preview draws its windows in this order.
        public var stacks: [RaiseGroup] = []

        public init(targets: [Target], raiseGroups: [RaiseGroup], stacks: [RaiseGroup] = []) {
            self.targets = targets
            self.raiseGroups = raiseGroups
            self.stacks = stacks
        }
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
        /// The middle that the window is in (a Main and around zone has one for each main slot).
        var middle = 0
        /// See `Plan.Target.oar`.
        var oar: (boat: Int, index: Int)?
    }

    /// The plan for the windows of one screen. `area` is the usable part of the screen (without
    /// the menu bar and the Dock), `gap` the space to the screen's edges. `screen` is the size
    /// that window shapes count against: the screen's own, which is the area's by default.
    /// `setup` must be the one the entries' apps were sorted with (`AppZones.setup`). An entry
    /// whose zone the setup does not have goes to the zone that takes every other app.
    /// `front` is the id of the entry for the window in use, if it is one of them: its zone comes
    /// in front of the other zones (the owner's request). With none, the last zone of the setup does.
    /// It never changes a window's place: the lists' order alone sets the places, in every zone
    /// (the owner's request of 5 December 2026, so that an arrange from another app moves nothing).
    public static func plan(entries: [PlanEntry], area: CGRect, gap: CGFloat, screen: CGSize? = nil,
                            setup: ArrangeSetup = .standard, front: Int? = nil) -> Plan {
        let screen = screen ?? area.size
        let zones = setup.zones
        // A setup that is not normalized can still hold the zones' own Overlap values.
        let overlaps = (setup.overlaps ?? Overlaps.gathered(from: setup.zones)).clamped()
        guard !zones.isEmpty else { return Plan(targets: [], raiseGroups: []) }
        var indexOf: [Zone.ID: Int] = [:]
        for (index, zone) in zones.enumerated() where indexOf[zone.id] == nil { indexOf[zone.id] = index }
        let catchAll = zones.firstIndex { $0.takes.contains(.other) } ?? zones.count - 1
        // The window in use took the first place of its zone before (Boat 1 or Oar 1); on a laptop
        // the two boats then changed places with each arrange from the other one (the owner's
        // report of 5 December 2026), so the lists' order alone sets the places now.
        var byZone = Array(repeating: [PlanEntry](), count: zones.count)
        for entry in entries { byZone[indexOf[entry.app.zone] ?? catchAll].append(entry) }
        var placed: [Placed] = []
        // Back to front, per zone, for raising at the end.
        var raiseOrder = Array(repeating: [PlanEntry](), count: zones.count)
        for (index, zone) in zones.enumerated() {
            let group = byZone[index]
            guard !group.isEmpty else { continue }
            let room = zone.room.rect(in: area)
            if let values = zone.values {
                let result = planMainAndAround(group, zone: index, anchor: zone.anchor, values: values, overlaps: overlaps,
                                               step: zone.spacing.step, room: room,
                                               wholeScreen: zone.room == .wholeScreen, gap: gap, screen: screen)
                placed += result.placed
                raiseOrder[index] = result.raise
            } else {
                let result = planSlots(group, zone: index, zone, in: room, gap: gap, overlap: overlaps.diagonal)
                placed += result.placed
                raiseOrder[index] = result.raise
            }
        }
        let targets = placed.map { target in
            Plan.Target(id: target.id, zone: zones[target.zone].id, frame: target.frame,
                        freeCorner: target.corner, role: target.role, order: target.order, oar: target.oar)
        }
        // The zone in front is the zone of the window in use, else the last zone of the setup. It
        // is raised last; the other zones keep the setup's order.
        let frontIndex = front.flatMap { id in byZone.firstIndex { $0.contains { $0.id == id } } }
        var order = Array(zones.indices)
        if let frontIndex { order.removeAll { $0 == frontIndex }; order.append(frontIndex) }
        // A group already in its order is not raised again. Raising a group brings it in front of
        // the later zones, so the zone in front is raised again after any earlier group (the old
        // rule for the middle), when it has windows. A zone in front because of the window in use
        // is also raised when a window of another zone is in front of one of its windows.
        var raiseGroups: [Plan.RaiseGroup] = []
        var raisedAny = false
        for index in order {
            let windows = raiseOrder[index]
            guard !windows.isEmpty else { continue }
            let inOrder = zip(windows, windows.dropFirst()).allSatisfy { $0.depth > $1.depth }
            var behind = false
            if index == frontIndex, let back = windows.map(\.depth).max() {
                behind = entries.contains { entry in entry.depth < back && !windows.contains { $0.id == entry.id } }
            }
            guard !inOrder || behind || (index == order.last && raisedAny) else { continue }
            raisedAny = true
            raiseGroups.append(Plan.RaiseGroup(zone: zones[index].id, ids: windows.map(\.id)))
        }
        let stacks = order.compactMap { index -> Plan.RaiseGroup? in
            raiseOrder[index].isEmpty ? nil : Plan.RaiseGroup(zone: zones[index].id, ids: raiseOrder[index].map(\.id))
        }
        return Plan(targets: targets, raiseGroups: raiseGroups, stacks: stacks)
    }

    /// A zone of places: steps into the corner, a diamond or a diagonal.
    private static func planSlots(_ entries: [PlanEntry], zone index: Int, _ zone: Zone, in room: CGRect,
                                  gap: CGFloat, overlap: Double) -> (placed: [Placed], raise: [PlanEntry]) {
        let sizes = entries.map(\.size)
        let largest = sizes.reduce(CGSize.zero) {
            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
        }
        let slots = WindowLayout.slots(count: entries.count, size: largest, anchor: zone.anchor, layout: zone.layout,
                                       spacing: zone.spacing, in: room, gap: gap, overlap: CGFloat(overlap))
        // The first app in the zone's list goes lowest, each next one a step up; or highest, each
        // next one a step down (Window sort order).
        let firstFirst = zone.firstPlace == .top
            ? slots.indices.sorted { slots[$0].frame.minY < slots[$1].frame.minY }
            : slots.indices.sorted { slots[$0].frame.maxY > slots[$1].frame.maxY }
        let assignment = WindowLayout.order(ranks: entries.map(\.app.rank), current: entries.map(\.frame),
                                            sizes: sizes, slots: slots, fillOrder: firstFirst)
        var placed: [Placed] = []
        for (position, entry) in entries.enumerated() {
            let slot = slots[assignment[position]]
            placed.append(Placed(id: entry.id, frame: WindowLayout.frame(of: sizes[position], in: slot),
                                 corner: slot.freeCorner, zone: index, role: .place,
                                 order: firstFirst.firstIndex(of: assignment[position]) ?? position))
        }
        // Apps with no place first (at the back), then the last in the order, so the first
        // ends in front. With no order at all, the order front to back stays as it was: the
        // windows in their current order, which is always "in order", so the group is raised
        // only when it is the last zone and an earlier group was raised.
        let raise = entries.indices
            .sorted { (entries[$0].app.rank ?? .max, entries[$0].depth) > (entries[$1].app.rank ?? .max, entries[$1].depth) }
            .map { entries[$0] }
        return (placed, raise)
    }

    /// A window's own size inside its place, against the place's `corner` (in the middle of its
    /// height with `centredDown`, for a side place). A size larger than the place keeps the place.
    private static func ownSize(_ size: CGSize, in place: CGRect, at corner: WindowLayout.Corner,
                                centredDown: Bool = false) -> CGRect {
        let width = min(size.width, place.width), height = min(size.height, place.height)
        let isLeft = corner == .topLeft || corner == .bottomLeft
        let isTop = corner == .topLeft || corner == .topRight
        guard width < place.width || height < place.height else { return place }
        let x = isLeft ? place.minX : place.maxX - width
        let y = centredDown ? place.midY - height / 2 : (isTop ? place.minY : place.maxY - height)
        // On whole points, and never outside the place.
        return CGRect(x: min(max(x.rounded(), place.minX), place.maxX - width),
                      y: min(max(y.rounded(), place.minY), place.maxY - height), width: width, height: height)
    }

    /// Main and around: the hulls (main windows) stacked in the centre and the other windows
    /// round them. The zone has one middle for each main slot (`MainAndAround.mainSlots`), side by
    /// side, each with its own star.
    private static func planMainAndAround(_ entries: [PlanEntry], zone: Int, anchor: ZoneAnchor,
                                          values: MainAndAround, overlaps: Overlaps, step: CGSize, room zoneRoom: CGRect, wholeScreen: Bool,
                                          gap: CGFloat, screen: CGSize)
        -> (placed: [Placed], raise: [PlanEntry]) {
        let room = zoneRoom
        // Overlap is the share of an oar's area that the boat hides: at a corner, the square root
        // of it each way (`shareEachWay`).
        let overlap = WindowLayout.shareEachWay(hiding: CGFloat(overlaps.oars))
        // Every window keeps its own size, so the saved Size (`MainAndAround.aroundShare`) is not used.
        let aroundShare: CGFloat = 1
        let inner = room.insetBy(dx: gap, dy: gap)
        // Each window's own size; one larger than the room gets the room's size.
        // (A point less than the room, since places are put on whole points.)
        let most = CGSize(width: inner.width.rounded(.down) - 1, height: inner.height.rounded(.down) - 1)
        let sizes = entries.map { CGSize(width: min($0.size.width, most.width), height: min($0.size.height, most.height)) }
        var targets: [Placed] = []
        var raise: [PlanEntry] = []
        // Each main slot is a middle with its own star (the user's idea for an ultrawide, now a
        // setting for every screen). The middles in use: one for each hull, and one more for the
        // other apps when there are fewer hulls than slots, never more than the slots.
        // With a hull for every middle, hull 1 goes to the first middle of `middleOrder` (with
        // two, the right one: the user's choice), so it shows in full: the first listed main app's
        // window in front (T3 Code), else the hull in front. Hull 2 goes to the next middle of that
        // order, and so on; the last middle of the order takes the hulls that are left. The other
        // apps go to the middles in turn in that order, hull 1's first.
        // With fewer hulls than slots, each hull takes a middle from the left, and the other
        // apps share one more middle on the right, with the window in front as its main window.
        let front = { (a: Int, b: Int) in entries[a].depth < entries[b].depth }
        let hullApps = entries.indices.filter { entries[$0].app.isHull }.sorted(by: front)
        // The list's order first (the first listed app is the first around window), then the order
        // front to back: the middles share the around apps in turn in that order.
        let otherApps = entries.indices.filter { !entries[$0].app.isHull }.sorted {
            let a = entries[$0].app.rank ?? .max, b = entries[$1].app.rank ?? .max
            return a != b ? a < b : front($0, $1)
        }
        let slots = min(max(values.mainSlots, MainAndAround.mainSlotsRange.lowerBound),
                        MainAndAround.mainSlotsRange.upperBound)
        let used = min(slots, max(1, hullApps.count + (otherApps.isEmpty ? 0 : 1)))
        // The hulls by the list's order, then front to back: hull 1 first.
        let ranked = hullApps.enumerated().sorted {
            ($0.element.mainRankKey(entries), $0.offset) < ($1.element.mainRankKey(entries), $1.offset)
        }.map(\.element)
        let alternates = used >= 2 && hullApps.count >= used
        let middleOrder = WindowLayout.middleOrder(count: used)
        let middles: [(group: [Int], area: CGRect)]
        if used == 1 {
            middles = [(Array(entries.indices), room)]
        } else if alternates {
            var groups = Array(repeating: [Int](), count: used)
            for (position, middle) in middleOrder.enumerated() where position < used - 1 {
                groups[middle] = [ranked[position]]
            }
            let taken = Set(ranked.prefix(used - 1))
            groups[middleOrder[used - 1]] = hullApps.filter { !taken.contains($0) }
            for (turn, index) in otherApps.enumerated() {
                groups[middleOrder[turn % used]].append(index)
            }
            middles = groups.enumerated().map { ($1, WindowLayout.middleArea($0, of: room, count: used)) }
        } else {
            // Fewer hulls than middles: `used` is one more than the hulls.
            let groups = ranked.map { [$0] } + [otherApps]
            middles = groups.enumerated().map { ($1, WindowLayout.middleArea($0, of: room, count: used)) }
        }
        // Hulls side by side line up at the top (the user's choice), as far as the screen lets
        // them. When a star cannot move that far, the first (left) hull is moved down to it.
        var firstHull: (top: CGFloat, targets: Range<Int>, bounds: CGRect)?
        for (middle, (group, middleArea)) in middles.enumerated() {
            // The main apps (T3 Code, Butter Paper, Word…) are hulls, stacked from top to
            // bottom in the centre; with none, the window in front is the hull, Finder too (no
            // app is special since 9 December 2026, the owner's request). An app listed as
            // around is never the hull. With only such apps, the star goes round an
            // empty hull the size of its largest window, so each window goes where it would go
            // round a real centre window of that size (the owner's request of 9 December 2026).
            var hulls = group.filter { entries[$0].app.isHull }
            if hulls.isEmpty, let front = group.filter({ !entries[$0].app.neverHull })
                .min(by: { entries[$0].depth < entries[$1].depth }) {
                hulls = [front]
            }
            let others = group.filter { !hulls.contains($0) }
            let satellite = others.map { sizes[$0] }.reduce(CGSize.zero) {
                CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
            }
            var hullSize = hulls.isEmpty
                ? satellite
                : hulls.map { sizes[$0] }.reduce(CGSize.zero) {
                    CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
                }
            // Three middles are 30% of the room apart: a main window no wider than that, in its own
            // shape, so the three main windows sit side by side and none hides another.
            if middles.count >= 3 {
                let widest = room.width * WindowLayout.threeMiddlesSpacing - gap
                if hullSize.width > widest {
                    hullSize = CGSize(width: widest, height: (hullSize.height * widest / hullSize.width).rounded())
                }
            }
            // The star keeps room only for the places that windows fill (room for empty
            // places made the whole star smaller).
            let cycle = WindowLayout.places(hulls: hulls.count, start: values.start, direction: values.direction)
            // Each boat lies Boat overlap over the one before it, so the rest of it shows.
            // A stack that does not fit the room takes smaller steps, so every boat keeps its size.
            let boatStep = WindowLayout.fitting(
                WindowLayout.boatStep(for: hullSize, overlap: CGFloat(overlaps.boats)),
                boat: hullSize, count: hulls.count, in: middleArea.insetBy(dx: gap, dy: gap))
            var star = WindowLayout.star(hull: WindowLayout.stackSize(of: hullSize, count: hulls.count, step: boatStep),
                                         satellite: satellite, count: others.count, in: middleArea,
                                         gap: gap, places: cycle, screen: screen, overlap: overlap,
                                         aroundShare: aroundShare, step: step)
            star = wholeScreen && used == 1
                ? placed(star, at: anchor, in: middleArea, gap: gap)
                : moved(star, towards: anchor, in: middleArea.insetBy(dx: gap, dy: gap))
            let bounds = star.satellites.map(\.frame).reduce(star.hull) { $0.union($1) }
            if middle >= 1, let first = firstHull, !hulls.isEmpty, group.contains(where: { entries[$0].app.isHull }) {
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
                    firstHull = (first.top + max(0, down), first.targets, first.bounds.offsetBy(dx: 0, dy: max(0, down)))
                }
            }
            let targetsStart = targets.count
            // A staircase: the first listed main app (T3 Code) is the primary hull, in front and in
            // full. With the first boat at the top (the owner's request, the default), each next
            // one is a step lower, behind it, so its bottom strip shows; at the bottom, each next
            // one is a step higher, behind it, so its top strip shows. Each step goes right too.
            let stack = WindowLayout.stack(count: hulls.count, in: star.hull, step: boatStep)
            let backFirst = hulls.sorted {
                let a = entries[$0].app.mainRank ?? .max, b = entries[$1].app.mainRank ?? .max
                return a != b ? a > b : entries[$0].depth > entries[$1].depth
            }
            // The last of the back-first stack is in front: main window 1. Stack slot 0 is the top.
            for (position, index) in backFirst.enumerated() {
                let slot = values.firstBoat == .top ? backFirst.count - 1 - position : position
                // The corner that shows: the front boat's top left; a boat behind shows its top
                // right when the first boat is at the top, so the tops of the boats step down
                // and to the right (the owner's report of 6 December 2026: System Settings, a
                // smaller boat against the bottom right, sat low, and the boat behind it showed
                // in its place at the top).
                let isFront = position == backFirst.count - 1
                let corner: WindowLayout.Corner = isFront || values.firstBoat == .bottom
                    ? .topLeft : .topRight
                // A smaller boat lies against the corner that shows, so a larger boat in front
                // does not hide all of it.
                targets.append(Placed(id: entries[index].id, frame: ownSize(sizes[index], in: stack[slot].frame, at: corner),
                                      corner: corner, zone: zone,
                                      role: .main, order: backFirst.count - 1 - position, middle: middle))
            }
            // Every app, Finder too, fills the places in their order (the user's choice).
            var slotFor: [Int: Int] = [:]
            let rest = Array(others.indices)
            let fillOrder = Array(star.satellites.indices.prefix(rest.count))
            let order = WindowLayout.order(ranks: rest.map { entries[others[$0]].app.rank },
                                           current: rest.map { entries[others[$0]].frame },
                                           // Each window's own size, so a window is matched to the place
                                           // where it would stand: with sizes that differ, the size of
                                           // the place matched a window to another place at each arrange.
                                           sizes: rest.map { sizes[others[$0]] },
                                           slots: star.satellites, fillOrder: fillOrder)
            for (offset, position) in rest.enumerated() { slotFor[position] = order[offset] }
            for (position, index) in others.enumerated() {
                guard let slotIndex = slotFor[position] else { continue }
                let place = star.satellites[slotIndex]
                let isSide = star.places.indices.contains(slotIndex) && [.left, .right].contains(star.places[slotIndex])
                // The place has the size of the largest window round the hull; a smaller window
                // keeps its own size, against the place's outer edge.
                let slot = WindowLayout.Slot(frame: ownSize(sizes[index], in: place.frame, at: place.freeCorner,
                                                            centredDown: isSide),
                                             freeCorner: place.freeCorner)
                // The middles share the other windows in turn, hull 1's first (`middleOrder`).
                let turn = middleOrder.firstIndex(of: middle) ?? 0
                let number = alternates ? slotIndex * used + turn : slotIndex
                targets.append(Placed(id: entries[index].id,
                                      frame: grown(slot, to: [entries[index].app.least, entries[index].keptSize],
                                                   side: isSide,
                                                   in: inner),
                                      corner: slot.freeCorner, zone: zone, role: .around, order: number, middle: middle,
                                      oar: (boat: 0, index: slotIndex + 1)))
            }
            if middle == 0 {
                firstHull = (star.hull.minY, targetsStart..<targets.count, bounds)
            }
            // The order front to back of the hulls stays as it was, in front of the others.
            raise += others.map { entries[$0] } + backFirst.map { entries[$0] }
        }
        // Main windows are counted across the middles: in `middleOrder` when every middle has a
        // hull (hull 1's middle first), else from the left.
        var offset = 0
        for middle in alternates ? middleOrder : Array(middles.indices) {
            let mains = targets.indices.filter { targets[$0].role == .main && targets[$0].middle == middle }
            for index in mains { targets[index].order += offset }
            offset += mains.count
        }
        // Each oar takes the number of its middle's first boat: Oar 1.1, 1.2 round Boat 1.
        for middle in middles.indices {
            let boat = targets.filter { $0.role == .main && $0.middle == middle }.map(\.order).min().map { $0 + 1 }
            for index in targets.indices where targets[index].role == .around && targets[index].middle == middle {
                targets[index].oar = boat.map { (boat: $0, index: targets[index].oar?.index ?? 1) }
            }
        }
        return (targets, raise)
    }

    /// Away from the middle, the main window moves to the middle of the part of the room at its
    /// place (`ZoneAnchor.starRoom`), so the zone shows at its place (the owner's report: a zone at
    /// a corner showed in the middle, since the star filled the screen and could not move). The
    /// star keeps its size: a window round the main window that goes past the room's edge comes
    /// back onto it, as on a small screen. Building the star in that part alone was tried: on a
    /// laptop the main window kept its size there and the windows round it covered it.
    private static func placed(_ star: WindowLayout.Star, at anchor: ZoneAnchor, in area: CGRect,
                               gap: CGFloat) -> WindowLayout.Star {
        guard anchor != .middle else { return star }
        let inner = area.insetBy(dx: gap, dy: gap)
        let target = anchor.starRoom(in: area)
        let dx = min(max(target.midX - star.hull.midX, inner.minX - star.hull.minX), inner.maxX - star.hull.maxX)
        let dy = min(max(target.midY - star.hull.midY, inner.minY - star.hull.minY), inner.maxY - star.hull.maxY)
        return WindowLayout.Star(
            hull: star.hull.offsetBy(dx: dx, dy: dy),
            satellites: star.satellites.map { slot in
                let frame = WindowLayout.keep(slot.frame.offsetBy(dx: dx, dy: dy), in: inner)
                return WindowLayout.Slot(frame: frame, freeCorner: slot.freeCorner)
            },
            places: star.places)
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
                              WindowLayout.Slot(frame: $0.frame.offsetBy(dx: dx, dy: dy), freeCorner: $0.freeCorner)
                          },
                          places: star.places)
    }

    /// A place round the hull, made larger for a window that must not be smaller (Finder's
    /// toolbar, or a smallest size the window kept): its outer corner stays, and it stays on
    /// `area`. Asked for less, Finder stayed at its smallest width, stuck out of the screen, was
    /// pulled back and placed again, and jumped between the two.
    /// A side place (`side`) grows the same amount up and down, so its middle stays level with
    /// the main window's middle (the owner's report: Finder, a side oar, grew down from its top).
    private static func grown(_ slot: WindowLayout.Slot, to least: [CGSize?], side: Bool = false,
                              in area: CGRect) -> CGRect {
        var size = slot.frame.size
        for case let least? in least {
            size = CGSize(width: max(size.width, least.width), height: max(size.height, least.height))
        }
        guard size != slot.frame.size else { return slot.frame }
        let left = slot.freeCorner == .topLeft || slot.freeCorner == .bottomLeft
        let top = slot.freeCorner == .topLeft || slot.freeCorner == .topRight
        let frame = CGRect(x: left ? slot.frame.minX : slot.frame.maxX - size.width,
                           y: side ? (slot.frame.midY - size.height / 2).rounded()
                               : top ? slot.frame.minY : slot.frame.maxY - size.height,
                           width: size.width, height: size.height)
        return WindowLayout.keep(frame, in: area)
    }
}

private extension Int {
    /// The hull's place in its zone's list of main apps, or after every listed one.
    func mainRankKey(_ entries: [PlanEntry]) -> Int { entries[self].app.mainRank ?? .max }
}
