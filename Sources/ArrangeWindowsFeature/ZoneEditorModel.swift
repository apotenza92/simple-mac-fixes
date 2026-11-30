import Foundation

/// Every edit of the Zones window, on a plain value so a test can run them with no AppKit. The
/// view holds one, shows `setup`, and saves `setup` after each change. Each edit ends with
/// `ArrangeSetup.normalized()`, so the rules of a valid setup hold after every step: a kind in
/// one zone, an app in one list, exactly one zone for every other app.
public struct ZoneEditorModel: Equatable, Sendable {
    public private(set) var setup: ArrangeSetup
    /// The zone chosen in the list. Always the id of a zone in the setup.
    public private(set) var selectedID: Zone.ID

    public init(setup: ArrangeSetup, selectedID: Zone.ID? = nil) {
        let setup = setup.normalized()
        self.setup = setup
        self.selectedID = setup.zones.contains { $0.id == selectedID } ? selectedID! : setup.zones[0].id
    }

    public var selectedZone: Zone {
        setup.zone(id: selectedID) ?? setup.zones[0]
    }

    /// The places a new zone takes: corners first, then the edges, then the middle.
    static let placesForNewZones: [ZoneAnchor] = [
        .topLeft, .topRight, .bottomLeft, .bottomRight, .top, .bottom, .left, .right, .middle,
    ]

    public static let newZoneName = "New zone"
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

    /// Adds "New zone" at the first free place (a corner first), with Diamond, normal spacing,
    /// medium size and no kinds, just before the last zone, so the last zone (Middle in the
    /// standard setup) stays in front. Chooses it.
    @discardableResult
    public mutating func addZone() -> Zone.ID {
        let used = Set(setup.zones.map(\.anchor))
        let anchor = Self.placesForNewZones.first { !used.contains($0) } ?? .topLeft
        var number = 1
        while setup.zones.contains(where: { $0.id == "zone-\(number)" }) { number += 1 }
        let id = "zone-\(number)"
        let names = Set(setup.zones.map(\.name))
        var name = Self.newZoneName
        var copy = 2
        while names.contains(name) {
            name = "\(Self.newZoneName) \(copy)"
            copy += 1
        }
        setup.zones.insert(Zone(id: id, name: name, anchor: anchor, layout: .diamond, otherAppsSize: .medium),
                           at: max(setup.zones.count - 1, 0))
        commit()
        selectedID = id
        return id
    }

    /// The last zone cannot go: a setup always has a zone for every other app.
    public var canDeleteZone: Bool { setup.zones.count > 1 }

    /// What to ask before a zone goes (design 4.3): what happens to its apps and its kinds.
    public struct DeletionNote: Equatable, Sendable {
        public var title: String
        public var message: String
    }

    /// The question for deleting a zone, for example "Delete Top right?" and "Its 3 apps go back
    /// to sorting by themselves. Reading, music and video apps go to Middle." Nil when the zone
    /// cannot be deleted.
    public func deletionNote(for id: Zone.ID) -> DeletionNote? {
        guard canDeleteZone, let zone = setup.zone(id: id) else { return nil }
        let after = setup.deletingZone(id: id)
        var sentences: [String] = []
        switch zone.apps.count {
        case 0: break
        case 1: sentences.append("Its app goes back to sorting by itself.")
        default: sentences.append("Its \(zone.apps.count) apps go back to sorting by themselves.")
        }
        // The kinds go together to one zone, the one that takes every other app after the delete.
        let kinds = AppKind.allCases.filter { zone.takes.contains($0) }
        if let first = kinds.first, let target = after.zones.first(where: { $0.takes.contains(first) }) {
            let names = kinds.map(\.groupName)
            let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + " and " + names.last! : names[0]
            sentences.append("\(list) go to \(target.name).")
        }
        if sentences.isEmpty { sentences.append("Nothing else changes.") }
        return DeletionNote(title: "Delete \(zone.name)?", message: sentences.joined(separator: " "))
    }

    /// Deletes a zone through `ArrangeSetup.deletingZone(id:)`. Chooses the zone before it, or the
    /// first, when the chosen zone went.
    public mutating func deleteZone(id: Zone.ID) {
        guard canDeleteZone, let index = setup.zones.firstIndex(where: { $0.id == id }) else { return }
        setup = setup.deletingZone(id: id)
        if selectedID == id { selectedID = setup.zones[max(index - 1, 0)].id }
    }

    /// Moves zones in the list, as a drag in a list does: `source` offsets go before the zone at
    /// `destination` (an offset in the list as it is before the move).
    public mutating func moveZones(from source: IndexSet, to destination: Int) {
        setup.zones = Self.moved(setup.zones, from: source, to: destination)
        commit()
    }

    /// Moves one zone to a place in the list: 0 is the back, the count less one the front.
    public mutating func moveZone(id: Zone.ID, toIndex index: Int) {
        guard let from = setup.zones.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(index, 0), setup.zones.count - 1)
        guard from != target else { return }
        moveZones(from: [from], to: target > from ? target + 1 : target)
    }

    /// Renames a zone. A name with nothing in it is ignored, a long one is cut.
    public mutating func rename(id: Zone.ID, to name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestName))
        guard !trimmed.isEmpty else { return }
        edit(id) { $0.name = trimmed }
    }

    // MARK: A zone's place and layout

    /// Sets the place. A layout of Steps into the corner changes to Diamond on a place that is not a corner.
    public mutating func setAnchor(_ anchor: ZoneAnchor, for id: Zone.ID) {
        edit(id) { $0.anchor = anchor }
    }

    public mutating func setRoom(_ room: ZoneRoom, for id: Zone.ID) {
        edit(id) { $0.room = room }
    }

    /// Sets the layout. Steps into the corner is ignored on a place that is not a corner. Main
    /// and around keeps its values when the zone already has it.
    public mutating func setLayout(_ kind: ZoneLayoutKind, for id: Zone.ID) {
        edit(id) { zone in
            guard kind.isAvailable(at: zone.anchor) else { return }
            switch kind {
            case .cornerSteps: zone.layout = .cornerSteps
            case .diamond: zone.layout = .diamond
            case .diagonal: zone.layout = .diagonal
            case .mainAndAround:
                if !zone.isMainAndAround { zone.layout = .mainAndAround(MainAndAround()) }
            }
        }
    }

    public mutating func setSpacing(_ spacing: ZoneSpacing, for id: Zone.ID) {
        edit(id) { $0.spacing = spacing }
    }

    public mutating func setKeepsInReach(_ keeps: Bool, for id: Zone.ID) {
        edit(id) { $0.keepsInReach = keeps }
    }

    /// How much of each around window lies over the main windows. Only in Main and around; the
    /// value is held inside its range.
    public mutating func setCover(_ value: Double, for id: Zone.ID) {
        edit(id) { zone in
            guard case .mainAndAround(var values) = zone.layout else { return }
            values.overlap = value
            zone.layout = .mainAndAround(values)
        }
    }

    /// How large an around window can be, as a share of the main window. Only in Main and around.
    public mutating func setSize(_ value: Double, for id: Zone.ID) {
        edit(id) { zone in
            guard case .mainAndAround(var values) = zone.layout else { return }
            values.aroundShare = value
            zone.layout = .mainAndAround(values)
        }
    }

    public mutating func setOtherAppsSize(_ size: ZoneWindowSize, for id: Zone.ID) {
        edit(id) { $0.otherAppsSize = size }
    }

    // MARK: Kinds

    /// Checks or unchecks a kind for a zone. Checking moves the kind from the zone that had it.
    /// "Every other app" cannot be unchecked: check it in another zone to move it.
    public mutating func setTakes(_ kind: AppKind, _ takes: Bool, for id: Zone.ID) {
        guard setup.zone(id: id) != nil else { return }
        if takes {
            for index in setup.zones.indices { setup.zones[index].takes.remove(kind) }
            edit(id) { $0.takes.insert(kind) }
        } else if kind != .other {
            edit(id) { $0.takes.remove(kind) }
        }
    }

    /// The zone that takes a kind now, for the grey name beside its check box.
    public func zone(taking kind: AppKind) -> Zone? {
        setup.zones.first { $0.takes.contains(kind) }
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

    /// Takes an app out of a zone's list. It then goes where its kind goes.
    public mutating func removeApp(_ bundleIdentifier: String, from id: Zone.ID) {
        edit(id) { zone in zone.apps.removeAll { Self.same($0.bundleIdentifier, bundleIdentifier) } }
    }

    /// Moves apps in a zone's list, as a drag in a list does (see `moveZones`).
    public mutating func moveApps(in id: Zone.ID, from source: IndexSet, to destination: Int) {
        edit(id) { $0.apps = Self.moved($0.apps, from: source, to: destination) }
    }

    /// The role of a listed app: nil is automatic.
    public mutating func setRole(_ role: AppRole?, for bundleIdentifier: String, in id: Zone.ID) {
        editApp(bundleIdentifier, in: id) { $0.role = role }
    }

    /// The size of a listed app's windows: nil is automatic.
    public mutating func setShape(_ shape: AppShape?, for bundleIdentifier: String, in id: Zone.ID) {
        editApp(bundleIdentifier, in: id) { $0.shape = shape }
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

    /// "Also here because of their kind": the installed apps that this zone gets by sorting, that
    /// no list names. Keep Here lists one of them (`addApp`).
    public func appsHereByKind(in id: Zone.ID, installed: [InstalledApp]) -> [InstalledApp] {
        let zones = AppZones(setup: setup)
        return installed.filter { app in
            zones.listing(for: app.info) == nil && zones.zone(for: app.info) == id
        }
    }

    // MARK: Helpers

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
