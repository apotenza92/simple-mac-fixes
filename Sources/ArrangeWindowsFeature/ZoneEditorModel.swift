import Foundation

/// Every edit of the Zones window, on a plain value so a test can run them with no AppKit. The
/// view holds one, shows `setup`, and saves `setup` after each change. Each edit ends with
/// `ArrangeSetup.normalized()`, so the rules of a valid setup hold after every step: a kind in
/// one zone, an app in one list, exactly one zone for every other app.
public struct ZoneEditorModel: Equatable, Sendable {
    public private(set) var setup: ArrangeSetup
    /// The zone chosen in the overview. Always the id of a zone in the setup.
    public private(set) var selectedID: Zone.ID
    /// The kind of display whose Boat and oars settings the edits change (the Zones window's
    /// display menu): nil is "All displays", the zone's own settings. A kind's first edit starts
    /// from the settings that it has now.
    public var screenKind: ScreenKind?

    /// The Boat and oars settings that the form shows for a zone: the chosen kind's, else the zone's.
    public func shownValues(in id: Zone.ID) -> MainAndAround? {
        setup.zone(id: id)?.values(on: screenKind)
    }

    /// Whether a kind of display has its own Boat and oars settings in a zone.
    public func hasOwnValues(_ kind: ScreenKind, in id: Zone.ID) -> Bool {
        setup.zone(id: id)?.screens[kind.rawValue] != nil
    }

    /// Takes a kind's own settings away, so it has the zone's again.
    public mutating func useAllDisplaysValues(for kind: ScreenKind, in id: Zone.ID) {
        edit(id) { $0.screens[kind.rawValue] = nil }
    }

    /// One change to the Boat and oars settings of a zone: the chosen kind's, else the zone's own.
    private mutating func editValues(_ id: Zone.ID, _ change: (inout MainAndAround) -> Void) {
        let kind = screenKind
        edit(id) { zone in
            guard var values = zone.values(on: kind) else { return }
            change(&values)
            if let kind { zone.screens[kind.rawValue] = values } else { zone.layout = .mainAndAround(values) }
        }
    }

    public init(setup: ArrangeSetup, selectedID: Zone.ID? = nil) {
        let setup = setup.normalized()
        self.setup = setup
        self.selectedID = setup.zones.contains { $0.id == selectedID } ? selectedID! : setup.zones[0].id
    }

    public var selectedZone: Zone {
        setup.zone(id: selectedID) ?? setup.zones[0]
    }

    public static let longestName = 40

    // MARK: Choosing

    public mutating func select(_ id: Zone.ID) {
        if setup.zones.contains(where: { $0.id == id }) { selectedID = id }
    }

    /// Replaces the whole setup (Restore Defaults, or a change made elsewhere). Keeps the chosen
    /// zone when it is still there.
    public mutating func replace(with setup: ArrangeSetup) {
        let setup = setup.normalized()
        self.setup = setup
        if !setup.zones.contains(where: { $0.id == selectedID }) { selectedID = setup.zones[0].id }
    }

    /// Every zone back as it was on a new install.
    public mutating func restoreDefaults() {
        replace(with: .standard)
    }

    // MARK: Zones

    /// Renames a zone. A name with nothing in it is ignored, a long one is cut.
    public mutating func rename(id: Zone.ID, to name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestName))
        guard !trimmed.isEmpty else { return }
        edit(id) { $0.name = trimmed }
    }

    // MARK: A zone's place and layout

    /// How a Diagonal zone at a corner place steps: across the corner (`.cornerSteps`) or out of
    /// it along its diagonal (`.diagonal`). Nothing changes at a place that is not a corner, or
    /// for another layout.
    public mutating func setStepsAcrossCorner(_ across: Bool, for id: Zone.ID) {
        edit(id) { zone in
            guard zone.anchor.corner != nil, zone.layout.kind == .diagonal else { return }
            zone.layout = across ? .cornerSteps : .diagonal
        }
    }

    /// Sets the layout. Diagonal at a corner place starts across the corner (`.cornerSteps`) and
    /// keeps the way it steps when the zone already has Diagonal. Main and around keeps its
    /// values when the zone already has it.
    public mutating func setLayout(_ kind: ZoneLayoutKind, for id: Zone.ID) {
        edit(id) { zone in
            switch kind {
            case .diagonal:
                guard zone.layout.kind != .diagonal else { return }
                zone.layout = zone.anchor.corner == nil ? .diagonal : .cornerSteps
            case .mainAndAround:
                if !zone.isMainAndAround { zone.layout = .mainAndAround(MainAndAround()) }
            }
        }
    }

    public mutating func setSpacing(_ spacing: ZoneSpacing, for id: Zone.ID) {
        edit(id) { $0.spacing = spacing }
    }


    /// Overlap: how much of each around window lies over the main windows (the chosen kind of
    /// display's, else the zone's). Only in Main and around: a Diagonal zone has its own
    /// (`setDiagonalOverlap`). The value is held inside its range.
    public mutating func setCover(_ value: Double, for id: Zone.ID) {
        guard setup.zone(id: id)?.isMainAndAround == true else { return }
        editValues(id) { $0.overlap = value }
    }

    /// Boat overlap: how much of each main window lies over the one before it in the stack (the
    /// chosen kind of display's, else the zone's). Only in Main and around.
    public mutating func setBoatOverlap(_ value: Double, for id: Zone.ID) {
        guard setup.zone(id: id)?.isMainAndAround == true else { return }
        editValues(id) { $0.boatOverlap = value }
    }

    /// Diagonal overlap: how much of each window of a Diagonal zone lies over the last one. Only
    /// in a Diagonal zone, and not the Overlap of Boat and oars. Held inside its range.
    public mutating func setDiagonalOverlap(_ value: Double, for id: Zone.ID) {
        guard setup.zone(id: id)?.isMainAndAround == false else { return }
        edit(id) { $0.overlap = value }
    }

    /// How large an around window can be, as a share of the main window. Only in Main and around.
    public mutating func setSize(_ value: Double, for id: Zone.ID) {
        editValues(id) { $0.aroundShare = value }
    }

    /// How many main slots (middles) the zone has, side by side. Only in Main and around.
    public mutating func setMainSlots(_ value: Int, for id: Zone.ID) {
        editValues(id) { $0.mainSlots = value }
    }

    /// The corner where the first around window goes. Only in Main and around.
    public mutating func setStart(_ value: AroundStart, for id: Zone.ID) {
        editValues(id) { $0.start = value }
    }

    /// Where the first main window of the stack goes: at the top or at the bottom. Only in Main and around.
    public mutating func setFirstBoat(_ value: FirstPlace, for id: Zone.ID) {
        editValues(id) { $0.firstBoat = value }
    }

    /// Where the first window of a Diagonal zone goes: at the bottom or at the top.
    public mutating func setFirstPlace(_ value: FirstPlace, for id: Zone.ID) {
        edit(id) { $0.firstPlace = value }
    }

    /// The way the around windows follow the first one. Only in Main and around.
    public mutating func setDirection(_ value: AroundDirection, for id: Zone.ID) {
        editValues(id) { $0.direction = value }
    }

    // MARK: Listed apps

    /// Lists an app in a zone, at `index` or at the end. An app is listed in one zone only, so it
    /// leaves any other list (and moves inside this one when it is listed here). It keeps the
    /// role and the size it had.
    public mutating func addApp(_ bundleIdentifier: String, to id: Zone.ID, at index: Int? = nil) {
        guard let target = setup.zones.firstIndex(where: { $0.id == id }), !bundleIdentifier.isEmpty else { return }
        var entry = ZoneApp(bundleIdentifier: bundleIdentifier)
        for zone in setup.zones.indices {
            if let found = setup.zones[zone].apps.first(where: { Self.same($0.bundleIdentifier, bundleIdentifier) }) {
                entry = found
            }
            setup.zones[zone].apps.removeAll { Self.same($0.bundleIdentifier, bundleIdentifier) }
        }
        let place = min(max(index ?? setup.zones[target].apps.count, 0), setup.zones[target].apps.count)
        setup.zones[target].apps.insert(entry, at: place)
        commit()
    }

    /// Moves an app to another zone: lists it at the end of that zone's list and takes it out of
    /// any other list. It keeps the role and the size it had. An app that is listed in that zone
    /// already stays where it is; one that sorts there by itself is listed there.
    public mutating func moveApp(_ bundleIdentifier: String, to id: Zone.ID) {
        guard let target = setup.zone(id: id) else { return }
        if target.apps.contains(where: { Self.same($0.bundleIdentifier, bundleIdentifier) }) { return }
        addApp(bundleIdentifier, to: id)
    }

    /// Takes an app out of every list, so it goes back to sorting by itself (by its kind, or to
    /// the zone that takes every other app).
    public mutating func sortAutomatically(_ bundleIdentifier: String) {
        for index in setup.zones.indices {
            setup.zones[index].apps.removeAll { Self.same($0.bundleIdentifier, bundleIdentifier) }
        }
        commit()
    }

    /// Moves apps in a zone's list, as a drag in a list does (see `moveZones`).
    public mutating func moveApps(in id: Zone.ID, from source: IndexSet, to destination: Int) {
        edit(id) { $0.apps = Self.moved($0.apps, from: source, to: destination) }
    }

    /// The role of an app: nil is the usual one. An app that is not listed in the zone is listed
    /// at the end first, unless the role is nil, which there is nothing to change.
    public mutating func setRole(_ role: AppRole?, for bundleIdentifier: String, in id: Zone.ID) {
        guard listsForChange(bundleIdentifier, in: id, isUsual: role == nil) else { return }
        editApp(bundleIdentifier, in: id) { $0.role = role }
    }

    /// The size of an app's windows: nil is the app's usual size. An app that is not listed in the
    /// zone is listed at the end first, unless the size is nil.
    public mutating func setAppSize(_ size: ZoneWindowSize?, for bundleIdentifier: String, in id: Zone.ID) {
        guard listsForChange(bundleIdentifier, in: id, isUsual: size == nil) else { return }
        editApp(bundleIdentifier, in: id) { $0.size = size }
    }

    /// The size that the size menu of an app's row shows: never "the app's own", always a real
    /// size. In order: the size the person chose for the app in this zone; else the size nearest
    /// to the app's shape (`ZoneWindowSize.init(nearest:)`: chat Extra small, three panes and
    /// player Medium, document Large, browser Extra large, tall list Small); else, for an app with
    /// no shape, the zone's size for other apps, which is the size that the app gets.
    /// `info` is the installed app, when there is one.
    public func shownSize(of bundleIdentifier: String, in id: Zone.ID, info: AppInfo?) -> ZoneWindowSize {
        let zone = setup.zone(id: id)
        if let size = zone?.apps.first(where: { Self.same($0.bundleIdentifier, bundleIdentifier) })?.size { return size }
        if let size = AppProfiles.usualSize(for: info ?? Self.info(for: bundleIdentifier)) { return size }
        return zone?.otherAppsSize ?? .usual
    }

    /// The size for other apps, chosen in the Zones window: the size of every app with no shape
    /// and no size of its own, in every zone.
    /// The choice of Boat or oar for other apps: nil is automatic (`ArrangeSetup.otherAppsRole`).
    public mutating func setOtherAppsRole(_ role: AppRole?) {
        guard role != setup.otherAppsRole else { return }
        setup.otherAppsRole = role
        commit()
    }

    public mutating func setOtherAppsSize(_ size: ZoneWindowSize) {
        guard ZoneWindowSize.steps.contains(size), size != setup.sizeForOtherApps else { return }
        setup.otherAppsSize = size
        commit()
    }

    /// A choice in the size menu of one row while several rows are chosen: every chosen app of
    /// the zone gets the size (`chooseAppSize` for each).
    public mutating func chooseAppSize(_ size: ZoneWindowSize, for bundleIdentifiers: [String], in id: Zone.ID,
                                       info: (String) -> AppInfo?) {
        for identifier in bundleIdentifiers { chooseAppSize(size, for: identifier, in: id, info: info(identifier)) }
    }

    /// A choice in the size menu of an app's row. The size that the menu shows already
    /// (`shownSize`) changes nothing, so an app that no list names is not listed for no reason.
    /// Another size is saved as `setAppSize` saves it, and lists the app when it is not listed.
    public mutating func chooseAppSize(_ size: ZoneWindowSize, for bundleIdentifier: String, in id: Zone.ID,
                                       info: AppInfo?) {
        guard size != shownSize(of: bundleIdentifier, in: id, info: info) else { return }
        setAppSize(size, for: bundleIdentifier, in: id)
    }

    /// Whether the size of an app's windows has its width and height swapped, as the switch of its
    /// row shows it: the choice for the app in this zone, else the app's own (`usualFlipped`).
    public func shownFlipped(of bundleIdentifier: String, in id: Zone.ID, info: AppInfo?) -> Bool {
        if let flipped = setup.zone(id: id)?.apps.first(where: { Self.same($0.bundleIdentifier, bundleIdentifier) })?.flipped {
            return flipped
        }
        return AppProfiles.usualFlipped(for: info ?? Self.info(for: bundleIdentifier))
    }

    /// A change of the switch that swaps width and height, for every chosen app of the zone.
    public mutating func chooseAppFlipped(_ flipped: Bool, for bundleIdentifiers: [String], in id: Zone.ID,
                                          info: (String) -> AppInfo?) {
        for identifier in bundleIdentifiers { chooseAppFlipped(flipped, for: identifier, in: id, info: info(identifier)) }
    }

    /// A change of the switch that swaps width and height. The value that it shows already
    /// changes nothing; the app's own value is saved as no choice. Another value lists the app
    /// when it is not listed, as a size does.
    public mutating func chooseAppFlipped(_ flipped: Bool, for bundleIdentifier: String, in id: Zone.ID,
                                          info: AppInfo?) {
        guard flipped != shownFlipped(of: bundleIdentifier, in: id, info: info) else { return }
        let usual = AppProfiles.usualFlipped(for: info ?? Self.info(for: bundleIdentifier))
        guard listsForChange(bundleIdentifier, in: id, isUsual: flipped == usual) else { return }
        editApp(bundleIdentifier, in: id) { $0.flipped = flipped == usual ? nil : flipped }
    }

    /// Whether the app is listed in the zone now, listing it first when it is not and the change is
    /// not a return to the usual value. False when the zone is not there, or when there is nothing
    /// to change.
    private mutating func listsForChange(_ bundleIdentifier: String, in id: Zone.ID, isUsual: Bool) -> Bool {
        guard let zone = setup.zone(id: id) else { return false }
        if zone.apps.contains(where: { Self.same($0.bundleIdentifier, bundleIdentifier) }) { return true }
        guard !isUsual else { return false }
        addApp(bundleIdentifier, to: id)
        return true
    }

    // MARK: What sorting gives

    /// The id of the zone an installed app goes to now, listed or not.
    public func zoneID(for app: InstalledApp) -> Zone.ID {
        AppZones(setup: setup).zone(for: app.info)
    }

    /// The name of the zone an installed app goes to now.
    public func zoneName(for app: InstalledApp) -> String {
        setup.zone(id: zoneID(for: app))?.name ?? ""
    }

    /// The installed apps that this zone gets by sorting, because no list names them. Their rows
    /// follow the listed apps in one plain list (`appIdentifiers`). The apps with a window open now
    /// come first, in the order of the live preview (`openRanks`, `ordered`), then the others, opened most recently first (`InstalledApp.byRecentUse`).
    public func automaticApps(in id: Zone.ID, installed: [InstalledApp],
                              openRanks: [String: Int] = [:]) -> [InstalledApp] {
        let zones = AppZones(setup: setup)
        let byUse = installed
            .filter { app in zones.listing(for: app.info) == nil && zones.zone(for: app.info) == id }
            .sorted(by: InstalledApp.byRecentUse)
        return Self.ordered(byUse, openRanks: openRanks)
    }

    /// The apps that the overview of every zone shows in a zone, as icons: the listed apps in
    /// their order, then the installed apps of a kind that this zone takes (browsers in Top left),
    /// opened most recently first. The apps that go to the zone for every other app are not
    /// listed one by one: that zone shows one "Every other app" icon (`catchAllID`).
    public func overviewApps(in id: Zone.ID, installed: [InstalledApp]) -> [String] {
        guard let zone = setup.zone(id: id) else { return [] }
        let zones = AppZones(setup: setup)
        let kinds = zone.takes.subtracting([.other])
        let byKind = installed
            .filter { app in
                zones.listing(for: app.info) == nil && kinds.contains(AppZones.kind(for: app.info))
            }
            .sorted(by: InstalledApp.byRecentUse)
        return zone.apps.map(\.bundleIdentifier) + byKind.map(\.id)
    }

    /// The open apps of a zone and their place in the live preview's order for it: the number of
    /// the app's first window in the plan (Main 1, Around 2, or 1, 2, 3 in the other layouts), read
    /// from the same plan as the preview (`LiveSample`, with its placeholders) on the same screen. Keys are lowercased
    /// bundle identifiers. An app with no window in the zone has no rank.
    public func openRanks(in id: Zone.ID, windows: [OpenWindow], screen: CGRect) -> [String: Int] {
        guard !windows.isEmpty else { return [:] }
        let sample = LiveSample.make(setup: setup, screen: screen, windows: windows, zone: id)
        var ranks: [String: Int] = [:]
        for item in sample.blocks.first(where: { $0.zone.id == id })?.items ?? [] where !item.isPlaceholder {
            guard let bundle = item.bundleIdentifier?.lowercased() else { continue }
            ranks[bundle] = min(ranks[bundle] ?? .max, item.label.number)
        }
        return ranks
    }

    /// Apps given in their usual order, with the ones that have a rank first, by rank, and the rest after them
    /// in the order they came in (by recent use). Two apps with one rank keep their order.
    public static func ordered(_ apps: [InstalledApp], openRanks: [String: Int]) -> [InstalledApp] {
        guard !openRanks.isEmpty else { return apps }
        let ranked = apps.enumerated().compactMap { index, app in
            openRanks[app.id.lowercased()].map { (rank: $0, index: index, app: app) }
        }
        .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
        return ranked.map(\.app) + apps.filter { openRanks[$0.id.lowercased()] == nil }
    }

    // MARK: All Apps

    /// The rows of the All Apps page: every installed app, opened most recently first
    /// (`InstalledApp.byRecentUse`), then the listed apps that are not installed, in the order of
    /// the zones and their lists.
    public func allAppIdentifiers(installed: [InstalledApp]) -> [String] {
        let apps = installed.sorted(by: InstalledApp.byRecentUse)
        var seen = Set(apps.map { $0.id.lowercased() })
        var missing: [String] = []
        for zone in setup.zones {
            for app in zone.apps where seen.insert(app.bundleIdentifier.lowercased()).inserted {
                missing.append(app.bundleIdentifier)
            }
        }
        return apps.map(\.id) + missing
    }

    /// The id of the zone that an app goes to now, listed or not. `info` is the installed app,
    /// when there is one.
    public func zoneID(of bundleIdentifier: String, info: AppInfo?) -> Zone.ID {
        AppZones(setup: setup).zone(for: info ?? Self.info(for: bundleIdentifier))
    }

    /// A choice in the Zone menu of the All Apps page. The zone that the app goes to now changes
    /// nothing, so an app that no list names is not listed for no reason. Another zone lists the
    /// app at the end of its list and takes it out of any other list (`moveApp`).
    public mutating func setZone(_ id: Zone.ID, for bundleIdentifier: String, info: AppInfo?) {
        guard setup.zone(id: id) != nil, zoneID(of: bundleIdentifier, info: info) != id else { return }
        moveApp(bundleIdentifier, to: id)
    }

    /// The zone that takes every other app: the apps that no list names and whose kind no other
    /// zone takes ("Everything else goes to").
    public var catchAllID: Zone.ID {
        (setup.zones.first { $0.takes.contains(.other) } ?? setup.zones[setup.zones.count - 1]).id
    }

    /// Makes a zone the one that takes every other app: the `.other` kind moves to it from the
    /// zone that had it. Exactly one zone takes `.other` after the change. The kinds of the other
    /// zones and every list stay as they are.
    public mutating func setCatchAll(_ id: Zone.ID) {
        guard let target = setup.zones.firstIndex(where: { $0.id == id }), catchAllID != id else { return }
        for index in setup.zones.indices { setup.zones[index].takes.remove(.other) }
        setup.zones[target].takes.insert(.other)
        commit()
    }

    // MARK: The list of apps

    /// Every app of a zone, as the one list of the Zones window shows them, in three groups with
    /// no headings: the placed (listed) apps in their order, then the apps with a window open now
    /// in the preview's order (`openRanks`), then all the others by recent use. A placed app that is
    /// open stays in the first group only.
    public func appIdentifiers(in id: Zone.ID, installed: [InstalledApp],
                               openRanks: [String: Int] = [:]) -> [String] {
        (setup.zone(id: id)?.apps.map(\.bundleIdentifier) ?? [])
            + automaticApps(in: id, installed: installed, openRanks: openRanks).map(\.id)
    }

    /// A drag in that list: the row at `source` goes before the row at `destination` (a row
    /// number in the list as it is before the move, as `moveZones` has it). The app is listed in
    /// this zone, at the place that counts only the listed apps above the drop point. A drop that
    /// leaves the row where it is changes nothing, so a plain click and drag never lists an app.
    public mutating func moveAppRow(from source: Int, to destination: Int, in id: Zone.ID, installed: [InstalledApp],
                                    openRanks: [String: Int] = [:]) {
        let rows = appIdentifiers(in: id, installed: installed, openRanks: openRanks)
        guard let zone = setup.zone(id: id), rows.indices.contains(source),
              destination != source, destination != source + 1 else { return }
        let listed = zone.apps.count
        let above = (0..<min(max(destination, 0), rows.count)).filter { $0 != source && $0 < listed }.count
        addApp(rows[source], to: id, at: above)
    }

    /// The role that an app has in a zone now, listed or not: the listed role, else the role
    /// chosen for other apps when no zone lists the app (`ArrangeSetup.otherAppsRole`), else main
    /// for an app of the large kind (the document shape, listed or its own) and around for the
    /// rest. `info` is the installed app, when there is one.
    public func role(of bundleIdentifier: String, in id: Zone.ID, info: AppInfo?) -> AppRole {
        let listed = setup.zone(id: id)?.apps.first { Self.same($0.bundleIdentifier, bundleIdentifier) }
        if let role = listed?.role { return role }
        // The same test as the planner's (`PlanApp`), so the menus show what the arrange does.
        if let role = setup.otherAppsRole,
           AppZones(setup: setup).listing(for: info ?? Self.info(for: bundleIdentifier)) == nil { return role }
        guard let info else { return .around }
        return AppProfiles.shape(for: info) == .document && !AppProfiles.isNeverHull(info) ? .main : .around
    }

    // MARK: The two columns of a Main and around zone

    /// The apps of a Main and around zone in its two columns. Each column lists the placed apps
    /// first, in their order (the order is the priority), then the apps that go there by themselves
    /// and were never placed, by recent use. `placedMain` and `placedAround` count the placed rows.
    public struct Columns: Equatable, Sendable {
        public var main: [String]
        public var around: [String]
        public var placedMain: Int
        public var placedAround: Int

        public func rows(_ role: AppRole) -> [String] { role == .main ? main : around }
        public func placed(_ role: AppRole) -> Int { role == .main ? placedMain : placedAround }
    }

    /// The columns of a zone. A listed app is placed, in the column of its role (`role(of:)`), in
    /// the order of the zone's list. The apps that sort to the zone by themselves follow, in the
    /// column of the role that they have now: first those with a window open now, in the preview's
    /// order (`openRanks`), then the others by recent use.
    public func columns(in id: Zone.ID, installed: [InstalledApp], openRanks: [String: Int] = [:]) -> Columns {
        let info = Dictionary(installed.map { ($0.id.lowercased(), $0.info) }, uniquingKeysWith: { first, _ in first })
        var result = Columns(main: [], around: [], placedMain: 0, placedAround: 0)
        for app in setup.zone(id: id)?.apps ?? [] {
            switch role(of: app.bundleIdentifier, in: id, info: info[app.bundleIdentifier.lowercased()]) {
            case .main: result.main.append(app.bundleIdentifier); result.placedMain += 1
            case .around: result.around.append(app.bundleIdentifier); result.placedAround += 1
            }
        }
        for app in automaticApps(in: id, installed: installed, openRanks: openRanks) {
            switch role(of: app.id, in: id, info: app.info) {
            case .main: result.main.append(app.id)
            case .around: result.around.append(app.id)
            }
        }
        return result
    }

    /// Every Boat and oars zone has at least one boat (the owner's request): a zone whose Boat
    /// list is empty gets the first app of its Oars list as its boat, listed first with the boat
    /// role. `except` is an app that the person just moved to Oars, so it is not sent straight
    /// back; it is the boat only when no other app is there. A zone with no apps at all stays as
    /// it is (the arrange then takes the window in front as the boat).
    public mutating func ensureBoats(installed: [InstalledApp], except: String? = nil) {
        for zone in setup.zones where zone.layout.kind == .mainAndAround {
            let columns = columns(in: zone.id, installed: installed)
            guard columns.main.isEmpty else { continue }
            let candidates = columns.around.filter { except == nil || !Self.same($0, except!) }
            guard let first = candidates.first ?? columns.around.first else { continue }
            moveAppToColumn(first, role: .main, before: 0, in: zone.id, installed: installed)
        }
    }

    /// A drag in the columns: the app goes into the column of `role`, before the row at
    /// `destination` (a row number in that column as it is before the move, as `moveAppRow` has
    /// it; the count of rows puts it at the end). It is placed, with that role: it is listed in
    /// this zone, and the list keeps the order of each column, so its place is after the placed
    /// apps of the column that are above the drop point. Only placed rows count: a drop among the
    /// apps that were never placed puts it after the last placed one. A drop that leaves the
    /// row where it is, in its own column, changes nothing, so a click and drag never places an app.
    public mutating func moveAppToColumn(_ bundleIdentifier: String, role: AppRole, before destination: Int,
                                         in id: Zone.ID, installed: [InstalledApp], openRanks: [String: Int] = [:]) {
        let before = columns(in: id, installed: installed, openRanks: openRanks)
        let rows = before.rows(role)
        if let source = rows.firstIndex(where: { Self.same($0, bundleIdentifier) }),
           destination == source || destination == source + 1 { return }
        guard setup.zone(id: id) != nil, !bundleIdentifier.isEmpty else { return }
        // The placed apps of the column that stay above the drop point, by their place in the list.
        let placed = Array(rows.prefix(before.placed(role)))
        let above = placed.enumerated().filter { $0.offset < destination && !Self.same($0.element, bundleIdentifier) }
            .map(\.element)
        let others = placed.filter { !Self.same($0, bundleIdentifier) }
        // Take the app out of every list (it keeps its size), then list it again.
        var entry = ZoneApp(bundleIdentifier: bundleIdentifier)
        for zone in setup.zones.indices {
            if let found = setup.zones[zone].apps.first(where: { Self.same($0.bundleIdentifier, bundleIdentifier) }) { entry = found }
            setup.zones[zone].apps.removeAll { Self.same($0.bundleIdentifier, bundleIdentifier) }
        }
        entry.role = role
        edit(id) { zone in
            let index: Int
            if let last = above.last, let at = zone.apps.firstIndex(where: { Self.same($0.bundleIdentifier, last) }) {
                index = at + 1
            } else if above.isEmpty, let first = others.first,
                      let at = zone.apps.firstIndex(where: { Self.same($0.bundleIdentifier, first) }) {
                index = at
            } else {
                index = zone.apps.count
            }
            zone.apps.insert(entry, at: index)
        }
    }

    // MARK: Helpers

    /// What sorting knows of an app that is not installed: its identifier only.
    static func info(for bundleIdentifier: String) -> AppInfo {
        AppInfo(bundleIdentifier: bundleIdentifier, category: nil, isBrowser: false)
    }

    /// Case does not matter in an identifier.
    private static func same(_ a: String, _ b: String) -> Bool {
        a.caseInsensitiveCompare(b) == .orderedSame
    }

    private mutating func edit(_ id: Zone.ID, _ change: (inout Zone) -> Void) {
        guard let index = setup.zones.firstIndex(where: { $0.id == id }) else { return }
        change(&setup.zones[index])
        commit()
    }

    private mutating func editApp(_ bundleIdentifier: String, in id: Zone.ID, _ change: (inout ZoneApp) -> Void) {
        edit(id) { zone in
            guard let index = zone.apps.firstIndex(where: { Self.same($0.bundleIdentifier, bundleIdentifier) }) else { return }
            change(&zone.apps[index])
        }
    }

    private mutating func commit() {
        setup = setup.normalized()
        if !setup.zones.contains(where: { $0.id == selectedID }) { selectedID = setup.zones[0].id }
    }

    /// The drag of a list: the elements at `source` go before the element at `destination`.
    static func moved<Element>(_ elements: [Element], from source: IndexSet, to destination: Int) -> [Element] {
        let valid = source.filter { elements.indices.contains($0) }
        let moving = valid.map { elements[$0] }
        var rest: [Element] = []
        var insertion = 0
        for (index, element) in elements.enumerated() where !valid.contains(index) {
            if index < destination { insertion += 1 }
            rest.append(element)
        }
        rest.insert(contentsOf: moving, at: min(insertion, rest.count))
        return rest
    }
}
