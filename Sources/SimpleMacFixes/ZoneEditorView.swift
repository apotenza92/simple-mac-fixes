import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones tab of Settings (the owner's request of 4 December 2026: a settings screen, rebuilt
/// from a window with four areas at one level). Two columns, in the grouped style of the other
/// tabs:
/// - On the left, the whole setup: a map of the screen with the nine zones (`ZoneMap`), which
///   selects a zone and takes apps dropped on it; the zone that takes every other app and their
///   size; Restore Defaults and Arrange Now.
/// - On the right, the page of one zone, from what to how: its name and what it holds, its
///   layout and the displays its settings are for, then a section for each role with its apps and
///   its settings together (Boats and Oars, or Windows for a Diagonal zone).
/// The right column scrolls when a zone has many apps; no other tab scrolls. Every change goes
/// through `ZoneEditorModel` and is saved at once (`FeatureController.arrangeSetup`). System
/// controls and colours only, so it reads in light and dark mode.
@MainActor
struct ZoneEditorView: View {
    @ObservedObject var features: FeatureController
    /// Whether the Zones tab shows: every tab of Settings is made when it opens.
    let isShown: Bool
    let defaults: UserDefaults
    @State private var model: ZoneEditorModel
    /// The chosen rows of the apps lists. Several can be chosen (Command-click, Shift-click; the
    /// owner's request): a size chosen on one of them goes to all, and − removes all.
    @State private var selectedApps: Set<String> = []
    /// The list whose + popover shows: a role's raw value, or "windows".
    @State private var addingList: String?
    @State private var confirmsRestore = false
    /// What the right column shows: a zone's page or one of the pages under the map.
    @State private var page = SetupPage.zone
    /// The displays on the Sizes page, with the room that windows have on each.
    @State private var displays: [DisplayRoom] = []
    /// The All Apps table: its search text, its chosen rows and its sort order.
    @State private var appSearch = ""
    @State private var allAppsSelection: Set<String> = []
    @State private var allAppsOrder = Self.appsByZone

    static let zoneKey = "zoneEditorZone"
    /// One fixed size: the width of every other tab (`SettingsView.columnWidth` × 2, the owner's
    /// request: one width for all tabs), and a height that fits the left column (the owner's request
    /// of 9 December 2026: the tab was too tall). A zone's page and the Apps table scroll.
    nonisolated static let size = CGSize(width: 920, height: 560)

    init(features: FeatureController, isShown: Bool, defaults: UserDefaults = .standard) {
        self.features = features
        self.isShown = isShown
        self.defaults = defaults
        _model = State(initialValue: ZoneEditorModel(
            setup: features.arrangeSetup,
            selectedID: defaults.string(forKey: Self.zoneKey)))
    }

    private var zone: Zone { model.selectedZone }

    /// The width of the left column: the map and the settings of the whole setup.
    private static let setupWidth: CGFloat = 280
    /// The height of one row of an apps list.
    private static let rowHeight: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            setupColumn
                .frame(width: Self.setupWidth)
            Divider()
            Group {
                switch page {
                case .zone: zonePage
                case .apps: allAppsPage
                case .sizes: sizesPage
                case .otherApps: otherAppsPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        // A change from outside, such as Reset Settings, shows here too.
        .onReceive(features.objectWillChange) { _ in
            DispatchQueue.main.async { syncFromSettings() }
        }
        // A saved Boat and oars zone with no boat gets one when the tab is made.
        .onAppear { syncFromSettings(); edit { _ in } }
        .onChange(of: isShown) { _, shown in if shown { syncFromSettings() } }
        .alert("Restore the zones?", isPresented: $confirmsRestore) {
            Button("Restore Defaults", role: .destructive) {
                edit { $0.restoreDefaults() }
                // The apps kept in the Dock are listed again, as on a new install.
                features.syncDockApps(startingAgain: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Put every zone back as it was when you installed the app?")
        }
    }

    // MARK: The whole setup

    /// The left column, on the window's own background with no grouped boxes (the owner's request
    /// of 9 December 2026: "do we need all the grey backgrounds on things?").
    private var setupColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Zones")
                .font(.headline)
                .padding(.bottom, 8)
            ZoneMap(setup: model.setup, selected: page == .zone ? model.selectedID : nil,
                    choose: choosePage, dropApps: dropApps)
            Text("Click a zone to change it. Drag an app onto a zone to move it there.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            VStack(spacing: 2) {
                pageButton(.apps)
                pageButton(.sizes)
                pageButton(.otherApps)
            }
            // The rows' text lines up with the map's edge.
            .padding(.horizontal, -6)
            .padding(.top, 20)
            Spacer(minLength: 16)
            HStack {
                Button("Restore Defaults…") { confirmsRestore = true }
                Spacer()
                Button("Arrange Now") { features.arrangeWindows(fromSettings: true) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }

    /// Whether other apps go to a Boat and oars zone, so they are boats or oars.
    private var otherAppsHaveRoles: Bool {
        model.setup.zone(id: model.catchAllID)?.layout.kind == .mainAndAround
    }

    /// A row under the map that opens a page, in the look of a chosen zone while its page shows.
    private func pageButton(_ target: SetupPage) -> some View {
        let isShown = page == target
        return Button {
            if target == .apps {
                // Each time the Apps page opens, it is in the order of the zones (the owner's request).
                if page != .apps { allAppsOrder = Self.appsByZone }
                features.refreshInstalledApps()
            }
            page = target
        } label: {
            HStack(spacing: 6) {
                Image(systemName: target.symbol)
                    .frame(width: 18)
                Text(target.title)
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isShown ? Color.white.opacity(0.85) : Color.secondary)
            }
            .foregroundStyle(isShown ? Color.white : Color.primary)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isShown ? Color.accentColor : Color.clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(target.help)
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    /// The title of a page in the right column, on the window's background and not in a box.
    private func pageHeader<Trailing: View>(_ title: String, _ text: String,
                                            @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            trailing()
        }
    }

    private func pageHeader(_ title: String, _ text: String) -> some View {
        pageHeader(title, text) { EmptyView() }
    }

    /// The line under a section: a note, and a button at the right.
    private func sectionFooter(_ text: String, button title: String, isDisabled: Bool,
                               action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(title, action: action)
                .disabled(isDisabled)
        }
    }

    // MARK: Apps

    /// One row of the Apps table.
    fileprivate struct AllAppsRow: Identifiable {
        let id: String
        let name: String
        let isInstalled: Bool
        let info: AppInfo?
        let zone: Zone.ID
        let zoneName: String
        /// The zone's place on the map, row by row, so the table sorts by zone in that order.
        let zoneOrder: Int
        let size: ZoneWindowSize
        let flipped: Bool
        /// Boat or oar, in a Boat and oars zone; nil in a Diagonal zone.
        let role: AppRole?
        /// For sorting by size and by role.
        var sizeOrder: Int { ZoneWindowSize.allCases.firstIndex(of: size) ?? 0 }
        var roleOrder: Int { role.map { $0 == .main ? 0 : 1 } ?? 2 }
        var orientationOrder: Int { flipped ? 1 : 0 }
    }

    /// The order of the Apps table when it opens: by zone, in the map's order, then by name.
    private static let appsByZone = [KeyPathComparator(\AllAppsRow.zoneOrder), KeyPathComparator(\AllAppsRow.name)]

    /// The zones in the map's order, row by row, for the Zone menus.
    private var zonesOnMap: [Zone] {
        ZoneAnchor.gridOrder.compactMap { anchor in model.setup.zones.first { $0.anchor == anchor } }
    }

    /// The apps that a zone lists, once each: the apps with settings of their own (the owner's
    /// request: every other app follows Other apps, so the table does not show it).
    private var listedApps: [String] {
        var seen = Set<String>()
        return model.setup.zones.flatMap(\.apps).map(\.bundleIdentifier).filter { seen.insert($0.lowercased()).inserted }
    }

    /// The listed apps with the zone, size and role that each has now, filtered by the search
    /// text. The sorting of apps into zones is built once for all rows.
    private var allAppsRows: [AllAppsRow] {
        let names = appNames
        let zones = AppZones(setup: model.setup)
        let query = appSearch.trimmingCharacters(in: .whitespaces)
        let places = Dictionary(ZoneAnchor.gridOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return listedApps.compactMap { id -> AllAppsRow? in
            let shown = AppDisplay.name(for: id, installed: names)
            guard query.isEmpty || shown.name.localizedCaseInsensitiveContains(query) else { return nil }
            let info = names[id.lowercased()]?.info
            let zone = model.zoneID(of: id, info: info, zones: zones)
            let setupZone = model.setup.zone(id: zone)
            let hasRoles = setupZone?.layout.kind == .mainAndAround
            return AllAppsRow(id: id, name: shown.name, isInstalled: shown.isInstalled, info: info, zone: zone,
                              zoneName: setupZone?.name ?? "", zoneOrder: setupZone.flatMap { places[$0.anchor] } ?? 0,
                              size: model.shownSize(of: id, in: zone, info: info),
                              flipped: model.shownFlipped(of: id, in: zone, info: info),
                              role: hasRoles ? model.role(of: id, in: zone, info: info, zones: zones) : nil)
        }
        .sorted(using: allAppsOrder)
    }

    /// The Apps table (the owner's request of 4 December 2026: "a more traditional table setup to
    /// pick the zone of an app"). The cells are plain text, and one set of menus under the table
    /// (and the right-click menu) changes the chosen apps: a menu in each cell made the page slow
    /// to open (the owner's report of 9 December 2026: measured 0.7 to 0.8 s of table layout).
    /// A double-click on a row, or its arrow, opens the page of the app's zone.
    private var allAppsPage: some View {
        let rows = allAppsRows
        let chosen = rows.filter { allAppsSelection.contains($0.id) }
        return VStack(alignment: .leading, spacing: 12) {
            pageHeader("Apps", "The apps with settings of their own. Every other app follows Other apps. Choose apps to change them below, or double-click an app to see its zone.")
            TextField("Search", text: $appSearch, prompt: Text("Search apps"))
                .textFieldStyle(.roundedBorder)
            Table(rows, selection: $allAppsSelection, sortOrder: $allAppsOrder) {
                TableColumn("App", value: \.name) { row in
                    HStack(spacing: 8) {
                        Image(nsImage: AppDisplay.icon(for: row.id)).resizable().frame(width: 18, height: 18)
                        Text(row.name).lineLimit(1).truncationMode(.tail)
                        if !row.isInstalled {
                            Text("Not installed").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                // The columns fit the page with no sideways scroll (the owner's request of
                // 10 December 2026): about 576 points inside the table, less about 17 points of
                // padding for each of the 6 columns, leaves 474 for the widths, and the ideals
                // add up to 468.
                .width(min: 120, ideal: 136)
                // The way to the zone's page, second (the owner's request). An image, not a
                // button: a control in every row makes the table slow to lay out.
                TableColumn("") { row in
                    Image(systemName: "arrow.forward.circle")
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                        .onTapGesture { openZone(row.zone) }
                        .help("Show the settings of \(row.zoneName)")
                        .accessibilityLabel("Show the settings of \(row.zoneName)")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { openZone(row.zone) }
                }
                .width(18)
                TableColumn("Zone", value: \.zoneOrder) { row in
                    Text(row.zoneName).lineLimit(1)
                }
                .width(min: 76, ideal: 82)
                TableColumn("Size", value: \.sizeOrder) { row in
                    Text(row.size.title).lineLimit(1)
                }
                .width(min: 52, ideal: 58)
                TableColumn("Orientation", value: \.orientationOrder) { row in
                    Text(Orientation.title(portrait: row.flipped)).lineLimit(1)
                }
                .width(min: 72, ideal: 74)
                TableColumn("Centre or around", value: \.roleOrder) { row in
                    Text(row.role.map { $0 == .main ? "Centre" : "Around" } ?? "")
                }
                .width(min: 60, ideal: 100)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                let picked = rows.filter { ids.contains($0.id) }
                if !picked.isEmpty {
                    if picked.count == 1 {
                        Button("Show Zone Settings") { openZone(picked[0].zone) }
                        Divider()
                    }
                    Menu("Zone") { zoneChoices(picked) }
                    Menu("Size") { sizeChoices(picked) }
                    Menu("Orientation") { orientationChoices(picked) }
                    if picked.contains(where: { $0.role != nil }) {
                        Menu("Centre or Around") { roleChoices(picked) }
                    }
                    Divider()
                    Button("Remove") { removeApps(Set(picked.map(\.id))) }
                }
            } primaryAction: { ids in
                if let id = ids.first, let row = rows.first(where: { $0.id == id }) { openZone(row.zone) }
            }
            .onDeleteCommand { removeApps(allAppsSelection) }
            .overlay {
                if rows.isEmpty {
                    Text(appSearch.isEmpty ? "No app has settings of its own. Click + to add one." : "No app found.")
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 2) {
                Button { addingList = "allApps" } label: { Image(systemName: "plus") }
                    .help("Give an app settings of its own")
                    .accessibilityLabel("Add app")
                    .popover(isPresented: Binding(get: { addingList == "allApps" }, set: { if !$0 { addingList = nil } }),
                             arrowEdge: .bottom) {
                        AddAppPopover(model: model, installed: features.installedApps,
                                      excluded: Set(listedApps.map { $0.lowercased() }),
                                      note: "Adds to the zone it goes to now") { id in
                            addToItsZone([id])
                        } chooseOther: {
                            addingList = nil
                            DispatchQueue.main.async { addOtherAppsToTheirZones() }
                        }
                    }
                Button { removeApps(allAppsSelection) } label: { Image(systemName: "minus") }
                    .help("Take away the settings of the chosen apps. They then follow Other apps.")
                    .accessibilityLabel("Remove app")
                    .disabled(chosen.isEmpty)
                Spacer(minLength: 12)
                if !chosen.isEmpty { editBar(chosen) }
            }
            .buttonStyle(.borderless)
        }
        .padding(20)
    }

    /// The menus under the Apps table, for the chosen apps. A menu shows "Several" when the chosen
    /// apps differ.
    private func editBar(_ chosen: [AllAppsRow]) -> some View {
        func shown<Value: Hashable>(_ value: (AllAppsRow) -> Value, _ title: (Value) -> String) -> String {
            let values = Set(chosen.map(value))
            return values.count == 1 ? title(values.first!) : "Several"
        }
        let withRoles = chosen.compactMap(\.role)
        return HStack(spacing: 6) {
            Text("Zone:").foregroundStyle(.secondary)
            Menu { zoneChoices(chosen) } label: { Text(shown(\.zone) { id in model.setup.zone(id: id)?.name ?? "" }) }
                .fixedSize()
                .accessibilityLabel("Zone of the chosen apps")
            Text("Size:").foregroundStyle(.secondary).padding(.leading, 8)
            Menu { sizeChoices(chosen) } label: { Text(shown(\.size) { $0.title }) }
                .fixedSize()
                .accessibilityLabel("Size of the chosen apps")
            Text("Orientation:").foregroundStyle(.secondary).padding(.leading, 8)
            Menu { orientationChoices(chosen) } label: { Text(shown(\.flipped) { Orientation.title(portrait: $0) }) }
                .fixedSize()
                .accessibilityLabel("Orientation of the chosen apps")
            if !withRoles.isEmpty {
                Menu { roleChoices(chosen) } label: {
                    Text(Set(withRoles).count == 1 ? (withRoles[0] == .main ? "Centre" : "Around") : "Several")
                }
                .fixedSize()
                .padding(.leading, 8)
                .accessibilityLabel("Centre or around for the chosen apps")
            }
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    /// The zones, in the map's order, with a tick on the zone of every chosen app.
    @ViewBuilder private func zoneChoices(_ rows: [AllAppsRow]) -> some View {
        ForEach(zonesOnMap) { zone in
            Toggle(zone.name, isOn: Binding(get: { rows.allSatisfy { $0.zone == zone.id } }, set: { _ in
                edit { model in for row in rows { model.setZone(zone.id, for: row.id, info: row.info) } }
            }))
        }
    }

    /// The five sizes, with a tick on the size of every chosen app.
    @ViewBuilder private func sizeChoices(_ rows: [AllAppsRow]) -> some View {
        ForEach(ZoneWindowSize.steps, id: \.self) { size in
            Toggle(size.title, isOn: Binding(get: { rows.allSatisfy { $0.size == size } }, set: { _ in
                edit { model in for row in rows { model.chooseAppSize(size, for: row.id, in: row.zone, info: row.info) } }
            }))
        }
    }

    /// Landscape and Portrait, with a tick on the orientation of every chosen app.
    @ViewBuilder private func orientationChoices(_ rows: [AllAppsRow]) -> some View {
        ForEach([false, true], id: \.self) { portrait in
            Toggle(Orientation.title(portrait: portrait), isOn: Binding(get: { rows.allSatisfy { $0.flipped == portrait } },
                                                                       set: { _ in setFlipped(portrait, for: rows) }))
        }
    }

    private func setFlipped(_ flipped: Bool, for rows: [AllAppsRow]) {
        edit { model in for row in rows { model.chooseAppFlipped(flipped, for: row.id, in: row.zone, info: row.info) } }
    }

    /// Boat and Oar, for the chosen apps in a Boat and oars zone.
    @ViewBuilder private func roleChoices(_ rows: [AllAppsRow]) -> some View {
        let rows = rows.filter { $0.role != nil }
        ForEach([AppRole.main, .around], id: \.self) { role in
            Toggle(role == .main ? "Centre" : "Around", isOn: Binding(get: { rows.allSatisfy { $0.role == role } }, set: { _ in
                edit(movedToOars: role == .around ? rows.first?.id : nil) { model in
                    for row in rows where model.role(of: row.id, in: row.zone, info: row.info) != role {
                        model.setRole(role, for: row.id, in: row.zone)
                    }
                }
            }))
        }
    }

    /// Lists apps in the zone that each goes to now, at the end of its list, so each has settings
    /// of its own that start as what it gets now.
    private func addToItsZone(_ identifiers: [String]) {
        let names = appNames
        edit { model in
            for id in identifiers {
                model.addApp(id, to: model.zoneID(of: id, info: names[id.lowercased()]?.info))
            }
        }
    }

    /// The Other App… panel of the Apps table: apps from anywhere on this Mac.
    private func addOtherAppsToTheirZones() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        addToItsZone(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
        features.refreshInstalledApps()
    }

    /// The − button, the Delete key and Remove in the right-click menu of the Apps table: the apps
    /// leave every list (`sortAutomatically`), so they follow Other apps and their kind again.
    private func removeApps(_ ids: Set<String>) {
        let chosen = listedApps.filter(ids.contains)
        guard !chosen.isEmpty else { return }
        allAppsSelection = []
        edit { model in for id in chosen { model.sortAutomatically(id) } }
    }

    /// Opens the page of one zone from the Apps table.
    private func openZone(_ id: Zone.ID) {
        allAppsSelection = []
        choosePage(id)
    }

    // MARK: Sizes and Overlap

    /// The Sizes and Overlap page: how large each of the five sizes is (the owner's request of
    /// 9 December 2026: "a 'Sizes' thing maybe under Apps button"), and the three Overlap
    /// settings, the same in every zone (the owner's request of 9 December 2026: global, and
    /// number fields in percent). The two were separate pages until the owner asked to merge them.
    private var sizesPage: some View {
        let sizes = model.setup.windowSizes
        let overlaps = model.setup.overlapsInUse
        func change(_ edit: @escaping (inout Overlaps, Double) -> Void) -> (Double) -> Void {
            { value in
                var changed = overlaps
                edit(&changed, value)
                self.edit { $0.setOverlaps(changed) }
            }
        }
        return VStack(alignment: .leading, spacing: 0) {
            pageHeader("Sizes and Overlap", "How large each size of window is, and how much of the window behind each window hides.")
                .padding([.horizontal, .top], 20)
            Form {
                Section {
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                        GridRow {
                            Text("Size")
                            Text("Share")
                                .help("The largest share of the screen's width")
                            Text("Largest size")
                            ForEach(displays) { display in
                                Text(display.name)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: 110, alignment: .leading)
                                    .help("The size on \(display.name) now")
                            }
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        Divider()
                        ForEach(ZoneWindowSize.steps, id: \.self) { size in
                            sizeRow(size, limit: sizes.limit(for: size), rule: sizes.rule(for: size))
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Sizes")
                } footer: {
                    sectionFooter("A window takes up to its share of the screen, but never more than its largest size. Each size keeps its shape.",
                                  button: "Restore Default Sizes", isDisabled: model.setup.sizes == nil) {
                        edit { $0.restoreDefaultSizes() }
                    }
                }
                Section {
                    // One column for each layout, each with a small drawing of it, and a line
                    // between them (the owner's request of 10 December 2026).
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            overlapHeading("Centre and around", icon: .centreAndAround)
                            overlapRow("Centre windows", "How much of the window behind each centre window hides.",
                                       accessibility: "Centre overlap", value: overlaps.boats, change: change { $0.boats = $1 })
                            overlapRow("Windows around", "How much of each window around the centre windows hide.",
                                       accessibility: "Around overlap", value: overlaps.oars, change: change { $0.oars = $1 })
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            overlapHeading("Diagonal", icon: .diagonal)
                            overlapRow("Windows", "How much of the window behind each window hides.",
                                       accessibility: "Diagonal overlap", value: overlaps.diagonal,
                                       change: change { $0.diagonal = $1 })
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Overlap")
                } footer: {
                    sectionFooter("At 100% a window hides all of the window behind it, and at 0% none of it.",
                                  button: "Restore Default Overlap", isDisabled: model.setup.overlaps == nil) {
                        edit { $0.setOverlaps(.standard) }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .onAppear { displays = DisplayRoom.current }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            displays = DisplayRoom.current
        }
    }

    /// The heading of one Overlap column: a small drawing of the layout and its name.
    private func overlapHeading(_ title: String, icon: LayoutIcon.Kind) -> some View {
        HStack(spacing: 8) {
            LayoutIcon(kind: icon)
            Text(title).font(.headline)
        }
    }

    /// One Overlap value: its name and what it does, then the percent field.
    private func overlapRow(_ title: String, _ detail: String, accessibility: String, value: Double,
                            change: @escaping (Double) -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            PercentField(label: accessibility, value: value, change: change)
        }
    }

    /// One size: a menu of shares (20% to 100%, every 5%), the largest width with its height, and
    /// the size on each display.
    private func sizeRow(_ size: ZoneWindowSize, limit: SizeLimit, rule: SizeRule) -> some View {
        let share = Binding(get: { Int((limit.share * 100).rounded()) }, set: { percent in
            edit { $0.setLimit(SizeLimit(share: Double(percent) / 100, largestWidth: limit.largestWidth), for: size) }
        })
        let width = Binding(get: { Int(limit.largestWidth.rounded()) }, set: { points in
            edit { $0.setLimit(SizeLimit(share: limit.share, largestWidth: Double(points)), for: size) }
        })
        let range = Int(SizeLimit.widthRange.lowerBound)...Int(SizeLimit.widthRange.upperBound)
        var shares = Set(stride(from: 20, through: 100, by: 5))
        shares.insert(Int((size.standardLimit.share * 100).rounded()))
        shares.insert(share.wrappedValue)
        return GridRow {
            Text(size.title)
                .fixedSize()
            Picker("Share of the screen", selection: share) {
                ForEach(shares.sorted(), id: \.self) { Text("\($0)%").tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("Share of the screen for \(size.title)")
            HStack(spacing: 4) {
                TextField("Largest width", value: width, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                    .accessibilityLabel("Largest width for \(size.title)")
                // A fixed width, so the steppers of all rows line up.
                Text(verbatim: "× \(Int((limit.largestWidth / size.shape).rounded()))")
                    .monospacedDigit()
                    .frame(width: 48, alignment: .leading)
                Stepper("Largest width", value: width, in: range, step: 50)
                    .labelsHidden()
                    .accessibilityLabel("Largest width for \(size.title)")
            }
            ForEach(displays) { display in
                let made = rule.size(on: display.size)
                Text(verbatim: "\(Int(made.width)) × \(Int(made.height))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Other apps

    /// The Other apps page: where an app goes when no zone lists it, its size and, in a Boat and
    /// oars zone, whether it is a boat or an oar (Oar unless the person chooses Boat; an
    /// Automatic choice was removed at the owner's request of 9 December 2026: "it gets confusing").
    private var otherAppsPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader("Other apps", "Where the windows of an app go when no zone lists it, and their size.")
                .padding([.horizontal, .top], 20)
            Form {
                Section {
                    // A small map of the zones, like the one on the left (the owner's request), not a menu.
                    LabeledContent("Go to") {
                        ZoneMap(setup: model.setup, selected: model.catchAllID, cellHeight: 22,
                                choose: { id in edit { $0.setCatchAll(id) } })
                            .frame(width: 132)
                    }
                    // The one size for other apps, in every zone (the owner's request).
                    Picker("Size", selection: Binding(get: { model.setup.sizeForOtherApps },
                                                      set: { size in edit { $0.setOtherAppsSize(size) } })) {
                        ForEach(ZoneWindowSize.steps, id: \.self) { Text($0.title).tag($0) }
                    }
                    if otherAppsHaveRoles {
                        Picker("Centre or around", selection: Binding(get: { model.setup.roleForOtherApps },
                                                                 set: { role in edit { $0.setOtherAppsRole(role) } })) {
                            Text("Centre").tag(AppRole.main)
                            Text("Around").tag(AppRole.around)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    // MARK: The page of one zone

    private var zonePage: some View {
        let zone = zone
        return VStack(alignment: .leading, spacing: 0) {
            // No title: the map shows which zone this is (the owner's request of 9 December
            // 2026). One drawing of the zone's windows, from the planner itself, and the zone's
            // own choices beside it, on the window's background.
            HStack(alignment: .center, spacing: 24) {
                ZonePreview(zone: zone, setup: model.setup)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Layout")
                        // The layout is the zone's type (the owner's request: large tiles in
                        // the form, which then changed the whole page, looked messy).
                        Picker("Layout", selection: Binding(get: { zone.layout.kind },
                                                            set: { kind in edit { $0.setLayout(kind, for: zone.id) } })) {
                            ForEach(ZoneLayoutKind.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    if zone.layout.kind == .diagonal {
                        diagonalRows(zone)
                    }
                }
            }
            .padding([.horizontal, .top], 20)
            Form {
                if zone.layout.kind == .mainAndAround, let values = zone.values {
                    // Boats and oars side by side, each list at the top of its column (the owner's
                    // request of 9 December 2026), with a line between them.
                    Section {
                        HStack(alignment: .top, spacing: 16) {
                            boatsColumn(zone, values)
                            Divider()
                            oarsColumn(zone, values)
                        }
                        .padding(.vertical, 6)
                    }
                } else {
                    windowsSection(zone)
                }
            }
            .formStyle(.grouped)
        }
        // A new page for each zone, so each opens at its top.
        .id(zone.id)
    }

    /// The Boats column of a Boat and oars zone: the list, then its settings.
    private func boatsColumn(_ zone: Zone, _ values: MainAndAround) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AppRole.main.title).font(.headline)
            appsList(.main, in: zone)
            LabeledContent("Number") {
                // A slider of 1, 2, 3 (the owner's request), with the numbers under it.
                VStack(spacing: 0) {
                    Slider(value: Binding(get: { Double(values.mainSlots) },
                                          set: { value in
                                              let slots = Int(value.rounded())
                                              guard slots != values.mainSlots else { return }
                                              edit { $0.setMainSlots(slots, for: zone.id) }
                                          }),
                           in: Double(MainAndAround.mainSlotsRange.lowerBound)...Double(MainAndAround.mainSlotsRange.upperBound),
                           step: 1)
                    .labelsHidden()
                    .accessibilityLabel("Number of centre windows")
                    HStack(spacing: 0) {
                        ForEach(Array(MainAndAround.mainSlotsRange), id: \.self) { number in
                            if number != MainAndAround.mainSlotsRange.lowerBound { Spacer(minLength: 0) }
                            Text("\(number)")
                                .font(.caption)
                                .foregroundStyle(number == values.mainSlots ? Color.primary : Color.secondary)
                        }
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: 120)
            }
            Divider()
            LabeledContent("First window") {
                Picker("First window", selection: Binding(get: { values.firstBoat },
                                                    set: { first in edit { $0.setFirstBoat(first, for: zone.id) } })) {
                    ForEach(FirstPlace.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            Text("The large windows in the middle, each a step down and to the right of the last. The first in the list is in front. Number is how many sit side by side, each with its own windows around it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The Oars column of a Boat and oars zone: the list, then its settings.
    private func oarsColumn(_ zone: Zone, _ values: MainAndAround) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AppRole.around.title).font(.headline)
            appsList(.around, in: zone)
            LabeledContent("Start at") {
                StartGrid(selected: values.start) { start in edit { $0.setStart(start, for: zone.id) } }
            }
            Divider()
            LabeledContent("Direction") {
                Picker("Direction", selection: Binding(get: { values.direction },
                                                       set: { direction in edit { $0.setDirection(direction, for: zone.id) } })) {
                    ForEach(AroundDirection.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            Text("The windows around the centre windows. The first in the list goes at the start, and the others follow in this direction, in the list's order.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func windowsSection(_ zone: Zone) -> some View {
        // Only the list: its settings are at the top of the page, outside the box (the owner's
        // request of 9 December 2026).
        Section {
            appsList(nil, in: zone)
        }
    }

    /// The choices of a Diagonal zone, as text (the owner's request of 9 December 2026: drawings
    /// of the steps took too much room; the drawing of the zone shows the choice).
    @ViewBuilder
    private func diagonalRows(_ zone: Zone) -> some View {
        // At a corner place, the steps go across the corner or out of it.
        if zone.anchor.corner != nil {
            GridRow {
                Text("Steps")
                Picker("Steps", selection: Binding(get: { zone.layout == .cornerSteps },
                                                   set: { across in edit { $0.setStepsAcrossCorner(across, for: zone.id) } })) {
                    Text("Across the corner").tag(true)
                    Text("Out of the corner").tag(false)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        GridRow {
            Text("First window")
            Picker("First window", selection: Binding(get: { zone.firstPlace },
                                                  set: { first in edit { $0.setFirstPlace(first, for: zone.id) } })) {
                ForEach(FirstPlace.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
    }

    // MARK: Editing

    /// Applies one change to the model and saves the zones when they changed. Every Boat and oars
    /// zone then has a boat (`ensureBoats`); `movedToOars` is an app the change just sent to Oars.
    private func edit(movedToOars: String? = nil, _ change: (inout ZoneEditorModel) -> Void) {
        var updated = model
        change(&updated)
        updated.ensureBoats(installed: Self.rowApps, except: movedToOars)
        guard updated != model else { return }
        model = updated
        if updated.setup != features.arrangeSetup { features.arrangeSetup = updated.setup }
        defaults.set(updated.selectedID, forKey: Self.zoneKey)
    }

    /// A click on a zone in the list. The choice is remembered for the next time.
    private func choosePage(_ id: String) {
        page = .zone
        edit { $0.select(id) }
        defaults.set(model.selectedID, forKey: Self.zoneKey)
    }

    /// Apps dropped on a zone in the overview: each moves to that zone (`moveApp`). Only the apps
    /// of this window give a drop: text from another place that is not an app here is ignored.
    private func dropApps(_ identifiers: [String], on id: Zone.ID) -> Bool {
        let known = Set(model.allAppIdentifiers(installed: features.installedApps).map { $0.lowercased() })
        let apps = identifiers.filter { known.contains($0.lowercased()) }
        guard !apps.isEmpty else { return false }
        edit { model in for app in apps { model.moveApp(app, to: id) } }
        selectedApps = []
        return true
    }

    /// The apps that get a row with no list naming them: none (the owner's request). A zone shows
    /// only its listed apps, which start as the apps kept in the Dock (`DockApps`); every other
    /// app still goes to its zone by itself, and + lists it. Before, every installed app had a row.
    private static let rowApps: [InstalledApp] = []

    private func syncFromSettings() {
        let current = features.arrangeSetup
        if current != model.setup { model.replace(with: current) }
    }

    // MARK: Apps

    private var appNames: [String: InstalledApp] {
        Dictionary(features.installedApps.map { ($0.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The apps of one role (nil: a Diagonal zone's one list), in their order, with + and − under
    /// them. A row drags as its app's identifier: within the list, to the other role's list, or
    /// onto a zone of the map. The list does not scroll: it is as tall as its rows.
    private func appsList(_ role: AppRole?, in zone: Zone) -> some View {
        let names = appNames
        let rows = role.map { model.columns(in: zone.id, installed: Self.rowApps).rows($0) }
            ?? model.appIdentifiers(in: zone.id, installed: Self.rowApps)
        func drop(_ items: [String], before destination: Int) -> Bool {
            guard let identifier = items.first else { return false }
            if let role {
                edit(movedToOars: role == .around ? identifier : nil) {
                    $0.moveAppToColumn(identifier, role: role, before: destination, in: zone.id, installed: Self.rowApps)
                }
                return true
            }
            if let source = rows.firstIndex(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame }) {
                edit { $0.moveAppRow(from: source, to: destination, in: zone.id, installed: Self.rowApps) }
            } else {
                edit { $0.moveApp(identifier, to: zone.id) }
            }
            return true
        }
        let key = role?.rawValue ?? "windows"
        return VStack(alignment: .leading, spacing: 6) {
            List(selection: $selectedApps) {
                ForEach(Array(rows.enumerated()), id: \.element) { position, identifier in
                    DropRow(onDrop: { drop($0, before: position) }) {
                        appRow(identifier, names: names)
                            .draggable(identifier)
                    }
                    .tag(identifier)
                }
                if rows.isEmpty {
                    Text("No apps. Drag an app here, or click +.")
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            .scrollDisabled(true)
            .frame(height: CGFloat(max(rows.count, 1)) * Self.rowHeight + 2)
            // Over the empty part of the list: the end of the list.
            .dropDestination(for: String.self) { items, _ in drop(items, before: rows.count) }
            .onDeleteCommand(perform: sortSelectedApp)
            HStack(spacing: 2) {
                Button { addingList = key } label: { Image(systemName: "plus") }
                    .help("Add an app to this list")
                    .accessibilityLabel("Add app")
                    .popover(isPresented: Binding(get: { addingList == key }, set: { if !$0 { addingList = nil } }),
                             arrowEdge: .bottom) {
                        AddAppPopover(model: model, installed: features.installedApps) { id in
                            edit { model in
                                model.addApp(id, to: zone.id)
                                if let role { model.setRole(role, for: id, in: zone.id) }
                            }
                        } chooseOther: {
                            addingList = nil
                            DispatchQueue.main.async { addOtherApps(to: zone.id, role: role) }
                        }
                    }
                Button(action: sortSelectedApp) { Image(systemName: "minus") }
                    .help("Take the chosen apps out of this list. Each still goes to a zone by itself.")
                    .accessibilityLabel("Remove app")
                    .disabled(!rows.contains { selectedApps.contains($0) })
                Spacer()
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    /// One row of an app: its icon, its name and its size. The size menu shows the size that the
    /// app gets (`shownSize`), never "the app's own".
    private func appRow(_ identifier: String, names: [String: InstalledApp]) -> some View {
        let zone = zone
        let display = AppDisplay.name(for: identifier, installed: names)
        let info = names[identifier.lowercased()]?.info
        return ZoneAppRow(identifier: identifier, name: display.name, isInstalled: display.isInstalled,
                          size: model.shownSize(of: identifier, in: zone.id, info: info),
                          flipped: model.shownFlipped(of: identifier, in: zone.id, info: info),
                          // Another size lists an app that is not listed yet (the model does).
                          // A size chosen on one of several chosen rows goes to all of them.
                          setSize: { size in
                              let apps = selectedApps.contains(identifier) && selectedApps.count > 1
                                  ? zone.apps.map(\.bundleIdentifier).filter(selectedApps.contains) : [identifier]
                              edit { $0.chooseAppSize(size, for: apps, in: zone.id) { names[$0.lowercased()]?.info } }
                          },
                          setFlipped: { flipped in
                              let apps = selectedApps.contains(identifier) && selectedApps.count > 1
                                  ? zone.apps.map(\.bundleIdentifier).filter(selectedApps.contains) : [identifier]
                              edit { $0.chooseAppFlipped(flipped, for: apps, in: zone.id) { names[$0.lowercased()]?.info } }
                          })
            .tag(identifier)
    }

    private func sortSelectedApp() {
        let chosen = zone.apps.map(\.bundleIdentifier).filter(selectedApps.contains)
        guard !chosen.isEmpty else { return }
        selectedApps = []
        edit { model in for id in chosen { model.sortAutomatically(id) } }
    }

    /// The old Add App… panel: apps from anywhere on this Mac.
    private func addOtherApps(to zoneID: Zone.ID, role: AppRole?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        let identifiers = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        edit { model in
            for id in identifiers {
                model.addApp(id, to: zoneID)
                if let role { model.setRole(role, for: id, in: zoneID) }
            }
        }
        features.refreshInstalledApps()
    }
}

// MARK: - Small views

/// Round buttons in a 3 × 3 grid, row by row; a `nil` item leaves its cell empty.
private struct DotGrid<Item: Equatable>: View {
    let items: [Item?]
    let selected: Item
    let title: (Item) -> String
    let choose: (Item) -> Void

    var body: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        if let item = items[row * 3 + column] {
                            let isSelected = item == selected
                            Button { choose(item) } label: {
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color.clear)
                                    .overlay { Circle().strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.7), lineWidth: 1) }
                                    .frame(width: 12, height: 12)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(title(item))
                            .accessibilityLabel(title(item))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        } else {
                            Color.clear.frame(width: 20, height: 20)
                        }
                    }
                }
            }
        }
    }
}

/// The 8 starts of the round of around windows: the places of the grid without the middle.
private struct StartGrid: View {
    let selected: AroundStart
    let choose: (AroundStart) -> Void

    private static let order: [AroundStart?] = [
        .topLeft, .top, .topRight,
        .left, nil, .right,
        .bottomLeft, .bottom, .bottomRight,
    ]

    var body: some View {
        DotGrid(items: Self.order, selected: selected, title: \.title, choose: choose)
    }
}

/// A share as a whole percent, 0% to 100%: a number field and a stepper of 5% (the owner's
/// request of 9 December 2026: number fields, not menus of steps).
private struct PercentField: View {
    let label: String
    let value: Double
    let change: (Double) -> Void

    var body: some View {
        let percent = Binding(get: { Int((value * 100).rounded()) },
                              set: { change(Double(min(max($0, 0), 100)) / 100) })
        HStack(spacing: 4) {
            TextField(label, value: percent, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 44)
            Text(verbatim: "%")
                .foregroundStyle(.secondary)
            Stepper(label, value: percent, in: 0...100, step: 5)
                .labelsHidden()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A small drawing of a layout, in the colours of the zone's drawing (`ZonePreview`): centre
/// windows in the accent colour, windows around them in orange.
private struct LayoutIcon: View {
    enum Kind { case centreAndAround, diagonal }

    let kind: Kind

    /// The windows, back to front, as shares of the icon's screen, and whether each goes around.
    private var windows: [(CGRect, Bool)] {
        switch kind {
        case .centreAndAround:
            let centre = CGRect(x: 0.3, y: 0.28, width: 0.4, height: 0.44)
            return [(CGRect(x: 0.1, y: 0.1, width: 0.28, height: 0.3), true),
                    (CGRect(x: 0.62, y: 0.1, width: 0.28, height: 0.3), true),
                    (CGRect(x: 0.1, y: 0.6, width: 0.28, height: 0.3), true),
                    (CGRect(x: 0.62, y: 0.6, width: 0.28, height: 0.3), true),
                    (centre, false)]
        case .diagonal:
            return (0..<3).map { step in
                (CGRect(x: 0.12 + 0.14 * CGFloat(step), y: 0.12 + 0.16 * CGFloat(step), width: 0.48, height: 0.46), false)
            }
        }
    }

    var body: some View {
        Canvas { context, size in
            let screen = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            context.fill(Path(roundedRect: screen, cornerRadius: 3), with: .color(Color(nsColor: .controlBackgroundColor)))
            context.stroke(Path(roundedRect: screen, cornerRadius: 3), with: .color(.secondary.opacity(0.5)), lineWidth: 1)
            for (share, isAround) in windows {
                let rect = CGRect(x: (share.minX * size.width).rounded() + 0.5, y: (share.minY * size.height).rounded() + 0.5,
                                  width: (share.width * size.width).rounded(), height: (share.height * size.height).rounded())
                let shape = Path(roundedRect: rect, cornerRadius: 1.5)
                let colour = isAround ? Color.orange : Color.accentColor
                context.fill(shape, with: .color(Color(nsColor: .controlBackgroundColor)))
                context.fill(shape, with: .color(colour.opacity(0.3)))
                context.stroke(shape, with: .color(colour), lineWidth: 1)
            }
        }
        .frame(width: 34, height: 24)
        .accessibilityHidden(true)
    }
}

/// A row that takes a drop before it and shows where the drop will go with a line on top.
private struct DropRow<Content: View>: View {
    let onDrop: ([String]) -> Bool
    @ViewBuilder let content: Content
    @State private var isTargeted = false

    var body: some View {
        content
            .overlay(alignment: .top) {
                if isTargeted { Rectangle().fill(Color.accentColor).frame(height: 2) }
            }
            .dropDestination(for: String.self) { items, _ in onDrop(items) } isTargeted: { isTargeted = $0 }
    }
}

/// A zone in the overview that takes a drop of apps, with the accent colour behind it while a
/// drag is over it.
private struct ZoneDropTarget<Content: View>: View {
    let onDrop: ([String]) -> Bool
    @ViewBuilder let content: Content
    @State private var isTargeted = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.accentColor.opacity(0.25))
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: 1.5) }
                        .padding(-3)
                }
            }
            .dropDestination(for: String.self) { items, _ in onDrop(items) } isTargeted: { isTargeted = $0 }
    }
}

/// One app: its icon and name, then the size menu. The size menu always shows a real size (`ZoneEditorModel.shownSize`).
/// It is always one line: the name takes the room that is left and is cut short only when it must be.
private struct ZoneAppRow: View {
    let identifier: String
    let name: String
    let isInstalled: Bool
    let size: ZoneWindowSize
    let flipped: Bool
    let setSize: (ZoneWindowSize) -> Void
    let setFlipped: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppDisplay.icon(for: identifier)).resizable().frame(width: 20, height: 20)
            nameLine
            Spacer(minLength: 4)
            Picker("Size", selection: Binding(get: { size }, set: setSize)) {
                ForEach(ZoneWindowSize.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .controlSize(.small)
            // Each menu at its own width, against one right edge, so the menus of every row end in line.
            .fixedSize()
            .frame(width: 104, alignment: .trailing)
            .help("The size of this app's windows")
            .accessibilityLabel("Size of \(name)")
            FlipToggle(flipped: flipped, name: name, set: setFlipped)
        }
    }

    private var nameLine: some View {
        HStack(spacing: 6) {
            Text(name).lineLimit(1).truncationMode(.tail)
            if !isInstalled {
                Text("Not installed").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .fixedSize().layoutPriority(1)
            }
        }
    }
}

/// The popover behind +: a search field over the installed apps, each with the zone it goes to
/// now, and Other App… for one that is not in the list.
private struct AddAppPopover: View {
    let model: ZoneEditorModel
    let installed: [InstalledApp]
    /// The apps not to offer, lowercased: by default the apps listed in the chosen zone.
    var excluded: Set<String>? = nil
    /// The line at the bottom: by default the zone that the app goes to.
    var note: String? = nil
    let add: (String) -> Void
    let chooseOther: () -> Void
    @State private var query = ""

    var body: some View {
        let zone = model.selectedZone
        let zones = AppZones(setup: model.setup)
        let listedHere = excluded ?? Set(zone.apps.map { $0.bundleIdentifier.lowercased() })
        let shown = installed.filter { app in
            !listedHere.contains(app.id.lowercased())
                && (query.isEmpty || app.name.localizedCaseInsensitiveContains(query))
        }
        return VStack(spacing: 0) {
            TextField("Search", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(10)
            Divider()
            if shown.isEmpty {
                Text(query.isEmpty ? "Every app is listed already." : "No app found.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(shown) { app in
                    Button { add(app.id) } label: {
                        HStack(spacing: 8) {
                            Image(nsImage: AppDisplay.icon(for: app.id)).resizable().frame(width: 20, height: 20)
                            Text(app.name).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(model.setup.zone(id: zones.zone(for: app.info))?.name ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
            Divider()
            HStack {
                Button("Other App…", action: chooseOther)
                Spacer()
                Text(note ?? "Adds to \(zone.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(10)
        }
        .frame(width: 340, height: 400)
    }
}

/// The name and the icon of a listed app, which may not be installed any more.
@MainActor
private enum AppDisplay {
    private static var icons: [String: NSImage] = [:]

    /// The name of an app, and whether it is on this Mac. An app that is not installed keeps its
    /// place in the list, so the zone still has it when the app comes back.
    static func name(for identifier: String, installed: [String: InstalledApp]) -> (name: String, isInstalled: Bool) {
        if let app = installed[identifier.lowercased()] { return (app.name, true) }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) {
            return ((FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension, true)
        }
        if let known = knownNames[identifier.lowercased()] { return (known, false) }
        let last = identifier.split(separator: ".").last.map(String.init) ?? identifier
        return (last.prefix(1).uppercased() + last.dropFirst(), false)
    }

    /// The names of the apps in the standard zones, for a Mac that does not have them.
    private static let knownNames: [String: String] = [
        "com.facebook.archon": "Messenger", "com.facebook.messenger.desktop": "Messenger",
        "net.whatsapp.whatsapp": "WhatsApp", "org.whispersystems.signal-desktop": "Signal",
        "com.t3tools.t3code": "T3 Code",
    ]

    static func icon(for identifier: String) -> NSImage {
        if let icon = icons[identifier] { return icon }
        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .applicationBundle)
        icons[identifier] = icon
        return icon
    }
}

/// One drawing of a zone on the main screen (the owner's request of 9 December 2026: one picture
/// that shows the choices). The frames come from the planner itself (`ArrangePlanner.plan`), with
/// sample windows and no app names, so it shows the zone's place, layout, steps, first window,
/// number of boats, Oar 1 at, direction and the global overlap and sizes exactly as an arrange
/// places them. The drawing before (removed on 4 December 2026) named apps, and its order did not
/// match the arrange's. Diagonal: three Small windows. Boat and oars: one boat more than Number
/// (so a stack shows) at Medium, and six oars at Small. Boats are in the accent colour, oars in
/// orange; the window in front is the strongest.
private struct ZonePreview: View {
    let zone: Zone
    let setup: ArrangeSetup

    static let width: CGFloat = 220

    private struct Window {
        let frame: CGRect
        let isOar: Bool
    }

    /// The usable area of the main screen, from its top left, as the planner counts.
    @MainActor private static var area: CGRect {
        let size = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1512, height: 945)
        return CGRect(origin: .zero, size: size)
    }

    @MainActor private var windows: [Window] {
        let area = Self.area
        let sizes = setup.windowSizes
        let small = sizes.rule(for: .small).size(on: area.size)
        var apps: [PlanApp] = []
        if let values = zone.values {
            let medium = sizes.rule(for: .medium).size(on: area.size)
            for index in 0...values.mainSlots {
                apps.append(PlanApp(zone: zone.id, size: medium, rank: index, isHull: true, mainRank: index))
            }
            let boats = apps.count
            for index in 0..<6 {
                apps.append(PlanApp(zone: zone.id, size: small, rank: boats + index, neverHull: true))
            }
        } else {
            for index in 0..<3 { apps.append(PlanApp(zone: zone.id, size: small, rank: index)) }
        }
        // Each sample starts in the middle of the screen, last in front.
        let middle = CGRect(x: area.midX - small.width / 2, y: area.midY - small.height / 2,
                            width: small.width, height: small.height)
        let entries = apps.enumerated().map {
            PlanEntry(id: $0.offset, frame: middle, depth: apps.count - 1 - $0.offset, app: $0.element)
        }
        let plan = ArrangePlanner.plan(entries: entries, area: area, gap: 8, setup: setup)
        let targets = Dictionary(plan.targets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let order = plan.stacks.first { $0.zone == zone.id }?.ids ?? plan.targets.map(\.id)
        return order.compactMap { id in
            targets[id].map { Window(frame: $0.frame, isOar: $0.role == .around) }
        }
    }

    var body: some View {
        let area = Self.area
        let height = (Self.width * area.height / max(area.width, 1)).rounded()
        let windows = windows
        Canvas { context, size in
            let scale = size.width / max(area.width, 1)
            let screen = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            context.fill(Path(roundedRect: screen, cornerRadius: 6), with: .color(Color(nsColor: .controlBackgroundColor)))
            context.stroke(Path(roundedRect: screen, cornerRadius: 6), with: .color(.secondary.opacity(0.5)), lineWidth: 1)
            context.clip(to: Path(roundedRect: screen, cornerRadius: 6))
            for (index, window) in windows.enumerated() {
                // Whole points, then half a point in, so a one-point line covers whole pixels.
                let minX = (window.frame.minX * scale).rounded(), minY = (window.frame.minY * scale).rounded()
                let maxX = (window.frame.maxX * scale).rounded(), maxY = (window.frame.maxY * scale).rounded()
                let rect = CGRect(x: minX + 0.5, y: minY + 0.5, width: maxX - minX, height: maxY - minY)
                let shape = Path(roundedRect: rect, cornerRadius: 2.5)
                let colour = window.isOar ? Color.orange : Color.accentColor
                let isFront = index == windows.count - 1
                // An opaque fill, so a window hides the lines of the windows behind it.
                context.fill(shape, with: .color(Color(nsColor: .controlBackgroundColor)))
                context.fill(shape, with: .color(colour.opacity(isFront ? 0.45 : 0.2)))
                context.stroke(shape, with: .color(colour.opacity(isFront ? 1 : 0.75)), lineWidth: 1)
            }
        }
        .frame(width: Self.width, height: height)
        .accessibilityHidden(true)
    }
}

/// The nine zones at their places on a screen of the chosen shape: the list of zones, as a map.
/// Each zone shows its name, how many apps it lists and the icons of the first of them. A click
/// selects the zone; an app dropped on it moves there. The selected zone has the accent colour.
private struct ZoneMap: View {
    let setup: ArrangeSetup
    /// The zone whose page shows; nil while the All Apps table shows.
    let selected: Zone.ID?
    /// The height of each zone's button: 40 for the large map, so it has about the shape of a
    /// screen; less for the small one under Other apps.
    var cellHeight: CGFloat = 40
    let choose: (Zone.ID) -> Void
    /// Apps dropped on a zone; nil when the map takes no drops.
    var dropApps: (([String], Zone.ID) -> Bool)? = nil

    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let anchor = ZoneAnchor.gridOrder[row * 3 + column]
                        if let zone = setup.zones.first(where: { $0.anchor == anchor }) {
                            cell(zone)
                        } else {
                            Color.clear
                        }
                    }
                }
            }
        }
    }

    /// A plain button at the zone's place, with no name and no app icons (the owner's request:
    /// the place on the map says which zone it is). The name shows as a tooltip and to VoiceOver.
    private func cell(_ zone: Zone) -> some View {
        let isSelected = zone.id == selected
        return ZoneDropTarget(onDrop: { dropApps?($0, zone.id) ?? false }) {
            RoundedRectangle(cornerRadius: cellHeight < 30 ? 3 : 5, style: .continuous)
                .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: cellHeight < 30 ? 3 : 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.12))
                }
                .frame(maxWidth: .infinity)
                .frame(height: cellHeight)
                .help(zone.name)
                .contentShape(Rectangle())
                .onTapGesture { choose(zone.id) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zone.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(zone.id) }
    }
}

/// The words for an app's width and height as given (Landscape) or swapped (Portrait), the
/// owner's request of 9 December 2026, in place of "Flip width and height".
enum Orientation {
    static func title(portrait: Bool) -> String { portrait ? "Portrait" : "Landscape" }
}

/// The switch between Landscape and Portrait for one app, for a tall window (the owner's request
/// of 6 December 2026, in place of a Tall size). It shows the window's shape.
private struct FlipToggle: View {
    let flipped: Bool
    let name: String
    let set: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { flipped }, set: set)) {
            Image(systemName: flipped ? "rectangle.portrait" : "rectangle")
                .frame(width: 14)
        }
        .toggleStyle(.button)
        .controlSize(.small)
        .help("Orientation: \(Orientation.title(portrait: flipped)). Click for \(Orientation.title(portrait: !flipped)).")
        .accessibilityLabel("Orientation of \(name)")
        .accessibilityValue(Orientation.title(portrait: flipped))
    }
}

/// What the right column of the Zones tab shows.
private enum SetupPage {
    case zone, apps, sizes, otherApps

    var title: String {
        switch self {
        case .zone: "Zone"
        case .apps: "Apps"
        case .sizes: "Sizes and Overlap"
        case .otherApps: "Other Apps"
        }
    }

    var symbol: String {
        switch self {
        case .zone: "square.grid.3x3"
        case .apps: "list.bullet"
        case .sizes: "arrow.up.left.and.arrow.down.right"
        case .otherApps: "square.grid.2x2"
        }
    }

    var help: String {
        switch self {
        case .zone: "Show the settings of a zone"
        case .apps: "Show the apps with settings of their own"
        case .sizes: "Change how large each size is and how much windows cover each other"
        case .otherApps: "Change where the apps that no zone lists go"
        }
    }
}

/// A display on the Sizes page: its name and the room that windows have on it.
private struct DisplayRoom: Identifiable, Equatable {
    let id: Int
    let name: String
    let size: CGSize

    @MainActor static var current: [DisplayRoom] {
        NSScreen.screens.enumerated().map {
            DisplayRoom(id: $0.offset, name: $0.element.localizedName, size: $0.element.visibleFrame.size)
        }
    }
}
