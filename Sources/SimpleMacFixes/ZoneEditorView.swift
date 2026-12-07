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
    /// The display menu: nil is "All displays". With a kind of display, the Boats and Oars
    /// settings are that kind's own (`ZoneEditorModel.screenKind`).
    @State private var screenKind: ScreenKind?
    /// The chosen rows of the apps lists. Several can be chosen (Command-click, Shift-click; the
    /// owner's request): a size chosen on one of them goes to all, and − removes all.
    @State private var selectedApps: Set<String> = []
    /// The list whose + popover shows: a role's raw value, or "windows".
    @State private var addingList: String?
    @State private var confirmsRestore = false
    /// Whether the right column shows the All Apps table in place of a zone's page.
    @State private var showsAllApps = false
    /// The All Apps table: its search text, its chosen rows and its sort order.
    @State private var appSearch = ""
    @State private var allAppsSelection: Set<String> = []
    @State private var allAppsOrder = [KeyPathComparator(\AllAppsRow.name)]

    static let zoneKey = "zoneEditorZone"
    /// One fixed size: the width of every other tab (`SettingsView.columnWidth` × 2, the owner's
    /// request: one width for all tabs), and a height that fits the usable area of a 13-inch laptop
    /// (1470 × 956 points less the menu bar, the Dock and the Settings toolbar).
    nonisolated static let size = CGSize(width: 920, height: 740)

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
                if showsAllApps { allAppsPage } else { zonePage }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private var setupColumn: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ZoneMap(setup: model.setup, selected: showsAllApps ? nil : model.selectedID,
                            choose: choosePage, dropApps: dropApps)
                        .padding(.vertical, 4)
                } header: {
                    Text("Zones")
                } footer: {
                    Text("Click a zone to change it. Drag an app onto a zone to move it there.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section {
                    allAppsButton
                }
                Section {
                    // A small map of the zones, like the one above (the owner's request), not a menu.
                    LabeledContent("Go to") {
                        ZoneMap(setup: model.setup, selected: model.catchAllID, cellHeight: 16,
                                choose: { id in edit { $0.setCatchAll(id) } })
                            .frame(width: 96)
                    }
                    // The one size for other apps, in every zone (the owner's request).
                    Picker("Size", selection: Binding(get: { model.setup.sizeForOtherApps },
                                                      set: { size in edit { $0.setOtherAppsSize(size) } })) {
                        ForEach(ZoneWindowSize.steps, id: \.self) { Text($0.title).tag($0) }
                    }
                    // Boat or oar, when other apps go to a Boat and oars zone (the owner's request).
                    if otherAppsHaveRoles {
                        Picker("Boat or oar", selection: Binding(get: { model.setup.otherAppsRole },
                                                                 set: { role in edit { $0.setOtherAppsRole(role) } })) {
                            Text("Automatic").tag(AppRole?.none)
                            Text("Boat").tag(AppRole?.some(.main))
                            Text("Oar").tag(AppRole?.some(.around))
                        }
                    }
                } header: {
                    Text("Other apps")
                } footer: {
                    Text(otherAppsHaveRoles
                         ? "Where the windows of an app go when no zone lists it, their size, and what they are. Automatic makes large work apps boats and other apps oars."
                         : "Where the windows of an app go when no zone lists it, and their size.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("Restore Defaults…") { confirmsRestore = true }
                Spacer()
                Button("Arrange Now") { features.arrangeWindows(fromSettings: true) }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    /// Whether other apps go to a Boat and oars zone, so they are boats or oars.
    private var otherAppsHaveRoles: Bool {
        model.setup.zone(id: model.catchAllID)?.layout.kind == .mainAndAround
    }

    // MARK: All Apps

    /// The row under the map that opens the All Apps table, in the look of a chosen zone while
    /// the table shows.
    private var allAppsButton: some View {
        Button {
            showsAllApps = true
            features.refreshInstalledApps()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "list.bullet")
                    .frame(width: 18)
                Text("Apps")
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(showsAllApps ? Color.white.opacity(0.85) : Color.secondary)
            }
            .foregroundStyle(showsAllApps ? Color.white : Color.primary)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(showsAllApps ? Color.accentColor : Color.clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help("Show the apps with settings of their own")
        .accessibilityAddTraits(showsAllApps ? .isSelected : [])
    }

    /// One row of the All Apps table.
    fileprivate struct AllAppsRow: Identifiable {
        let id: String
        let name: String
        let isInstalled: Bool
        let info: AppInfo?
        let zone: Zone.ID
        let zoneName: String
        /// The zone's place in the setup's list, so the table sorts by zone in that order.
        let zoneOrder: Int
        let size: ZoneWindowSize
        let flipped: Bool
        /// Boat or oar, in a Boat and oars zone; nil in a Diagonal zone.
        let role: AppRole?
        /// For sorting by size and by role.
        var sizeOrder: Int { ZoneWindowSize.allCases.firstIndex(of: size) ?? 0 }
        var roleOrder: Int { role.map { $0 == .main ? 0 : 1 } ?? 2 }
    }

    /// Every installed app and every listed app that is not installed, with the zone that it goes
    /// to now, filtered by the search text.
    /// The apps that a zone lists, once each: the apps with settings of their own (the owner's
    /// request: every other app follows Other apps, so the table does not show it).
    private var listedApps: [String] {
        var seen = Set<String>()
        return model.setup.zones.flatMap(\.apps).map(\.bundleIdentifier).filter { seen.insert($0.lowercased()).inserted }
    }

    private var allAppsRows: [AllAppsRow] {
        let names = appNames
        let query = appSearch.trimmingCharacters(in: .whitespaces)
        let order = Dictionary(model.setup.zones.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return listedApps.compactMap { id -> AllAppsRow? in
            let shown = AppDisplay.name(for: id, installed: names)
            guard query.isEmpty || shown.name.localizedCaseInsensitiveContains(query) else { return nil }
            let info = names[id.lowercased()]?.info
            let zone = model.zoneID(of: id, info: info)
            let hasRoles = model.setup.zone(id: zone)?.layout.kind == .mainAndAround
            return AllAppsRow(id: id, name: shown.name, isInstalled: shown.isInstalled, info: info, zone: zone,
                              zoneName: model.setup.zone(id: zone)?.name ?? "", zoneOrder: order[zone] ?? 0,
                              size: model.shownSize(of: id, in: zone, info: info),
                              flipped: model.shownFlipped(of: id, in: zone, info: info),
                              role: hasRoles ? model.role(of: id, in: zone, info: info) : nil)
        }
        .sorted(using: allAppsOrder)
    }

    /// The All Apps table (the owner's request of 4 December 2026: "a more traditional table setup
    /// to pick the zone of an app"): each app with a menu of the nine zones (`setZone`). A
    /// double-click on a row, or its arrow, opens the page of the app's zone. A table of every app
    /// with a zone menu and a size menu on each row was tried before and was slow; this one is a
    /// native table, which makes only the rows that show, with one menu on each.
    private var allAppsPage: some View {
        let rows = allAppsRows
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Apps").font(.title2.weight(.semibold))
                Text("The apps with settings of their own. Every other app follows Other apps. To see the settings of an app's zone, double-click the app or click its arrow.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                .width(min: 140, ideal: 165)
                // The way to the zone's page, second (the owner's request).
                TableColumn("") { row in
                    Button { openZone(row.zone) } label: {
                        Image(systemName: "arrow.forward.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Show the settings of \(row.zoneName)")
                    .accessibilityLabel("Show the settings of \(row.zoneName)")
                }
                .width(22)
                TableColumn("Zone", value: \.zoneOrder) { row in
                    Picker("Zone", selection: Binding(get: { row.zone },
                                                      set: { id in edit { $0.setZone(id, for: row.id, info: row.info) } })) {
                        ForEach(model.setup.zones) { Text($0.name).tag($0.id) }
                    }
                    .tableMenu()
                    .accessibilityLabel("Zone of \(row.name)")
                }
                .width(min: 105, ideal: 110, max: 130)
                TableColumn("Size", value: \.sizeOrder) { row in
                    HStack(spacing: 4) {
                        Picker("Size", selection: Binding(get: { row.size }, set: { size in
                            edit { $0.chooseAppSize(size, for: row.id, in: row.zone, info: row.info) }
                        })) {
                            ForEach(ZoneWindowSize.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .tableMenu()
                        .accessibilityLabel("Size of \(row.name)")
                        FlipToggle(flipped: row.flipped, name: row.name) { flipped in
                            edit { $0.chooseAppFlipped(flipped, for: row.id, in: row.zone, info: row.info) }
                        }
                    }
                }
                .width(min: 125, ideal: 130, max: 150)
                TableColumn("Boat or oar", value: \.roleOrder) { row in
                    if let role = row.role {
                        Picker("Boat or oar", selection: Binding(get: { role }, set: { chosen in
                            edit(movedToOars: chosen == .around ? row.id : nil) { model in
                                guard model.role(of: row.id, in: row.zone, info: row.info) != chosen else { return }
                                model.setRole(chosen, for: row.id, in: row.zone)
                            }
                        })) {
                            Text("Boat").tag(AppRole.main)
                            Text("Oar").tag(AppRole.around)
                        }
                        .tableMenu()
                        .accessibilityLabel("Boat or oar for \(row.name)")
                    }
                }
                .width(min: 75, ideal: 80, max: 100)
            }
            .contextMenu(forSelectionType: String.self) { _ in
                EmptyView()
            } primaryAction: { ids in
                if let id = ids.first, let row = rows.first(where: { $0.id == id }) { openZone(row.zone) }
            }
            .onDeleteCommand(perform: removeChosenApps)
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
                Button(action: removeChosenApps) { Image(systemName: "minus") }
                    .help("Take away the settings of the chosen apps. They then follow Other apps.")
                    .accessibilityLabel("Remove app")
                    .disabled(!rows.contains { allAppsSelection.contains($0.id) })
                Spacer()
            }
            .buttonStyle(.borderless)
        }
        .padding(20)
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

    /// The − button and the Delete key of the Apps table: the chosen apps leave every list
    /// (`sortAutomatically`), so they follow Other apps and their kind again.
    private func removeChosenApps() {
        let chosen = listedApps.filter(allAppsSelection.contains)
        guard !chosen.isEmpty else { return }
        allAppsSelection = []
        edit { model in for id in chosen { model.sortAutomatically(id) } }
    }

    /// Opens the page of one zone from the All Apps table.
    private func openZone(_ id: Zone.ID) {
        allAppsSelection = []
        choosePage(id)
    }

    // MARK: The page of one zone

    private var zonePage: some View {
        let zone = zone
        return Form {
            Section {
                // No picture of the zone: the owner found the preview confusing (its order did
                // not match the arrange's), and removed it on 4 December 2026.
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zone.name).font(.title2.weight(.semibold))
                        Text(summary(of: zone)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    // The layout is the zone's type, at the top of its page (the owner's request:
                    // large tiles in the form, which then changed the whole page, looked messy).
                    Picker("Layout", selection: Binding(get: { zone.layout.kind },
                                                        set: { kind in edit { $0.setLayout(kind, for: zone.id) } })) {
                        ForEach(ZoneLayoutKind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("How the zone places its windows")
                }
                .padding(.vertical, 4)
            }
            if zone.layout.kind == .mainAndAround, let values = zone.values(on: screenKind) {
                displaysSection(zone)
                boatsSection(zone, values)
                oarsSection(zone, values)
            } else {
                windowsSection(zone)
            }
        }
        .formStyle(.grouped)
        // A new page for each zone, so each opens at its top.
        .id(zone.id)
    }

    /// "4 apps, Boat and oars": what the zone holds and how it places them.
    private func summary(of zone: Zone) -> String {
        let count = zone.apps.count
        let apps = count == 0 ? "No apps" : count == 1 ? "1 app" : "\(count) apps"
        let other = zone.id == model.catchAllID ? ", and every other app" : ""
        return "\(apps)\(other). \(zone.layout.kind.title)."
    }

    /// Which displays the Boats and Oars settings are for.
    private func displaysSection(_ zone: Zone) -> some View {
        Section {
            Picker(selection: Binding(get: { screenKind }, set: { kind in
                screenKind = kind
                model.screenKind = kind
            })) {
                Text("All displays").tag(ScreenKind?.none)
                Divider()
                ForEach(ScreenKind.allCases, id: \.self) { Text($0.title).tag(ScreenKind?.some($0)) }
            } label: {
                Text("Settings for")
                Text(displayNote(for: zone))
            }
            if let kind = screenKind, model.hasOwnValues(kind, in: zone.id) {
                HStack {
                    Spacer()
                    Button("Use the Settings of All Displays") {
                        edit { $0.useAllDisplaysValues(for: kind, in: zone.id) }
                    }
                }
            }
        }
    }

    /// The line under Settings for: which displays the Boats and Oars settings are for. The apps
    /// lists are the same on every display.
    private func displayNote(for zone: Zone) -> String {
        if let kind = screenKind {
            return model.hasOwnValues(kind, in: zone.id)
                ? "The Boats and Oars settings below are for \(kind.shortTitle) only. The apps are the same on every display."
                : "A change below is for \(kind.shortTitle) only. The apps are the same on every display."
        }
        let own = ScreenKind.allCases.filter { model.hasOwnValues($0, in: zone.id) }
        return own.isEmpty
            ? "The settings below are for every display."
            : "These are the settings of all displays. " + own.map(\.hasOwnSettings).joined(separator: " ")
    }

    private func boatsSection(_ zone: Zone, _ values: MainAndAround) -> some View {
        Section {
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
                    .accessibilityLabel("Number of boats")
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
                .frame(width: 140)
            }
            LabeledContent("First boat") {
                Picker("First boat", selection: Binding(get: { values.firstBoat },
                                                    set: { first in edit { $0.setFirstBoat(first, for: zone.id) } })) {
                    ForEach(FirstPlace.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            LabeledContent("Overlap") {
                StepMenu(label: "Boat overlap", steps: .cover, value: values.boatOverlap) { value in
                    edit { $0.setBoatOverlap(value, for: zone.id) }
                }
            }
        } header: {
            Text("Boats")
        } footer: {
            Text("The large windows in the middle, each a step down and to the right of the last. The first boat in the list is in front. Number is how many boats sit side by side, each with its own oars. Overlap is how much of the boat behind each boat it hides.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func oarsSection(_ zone: Zone, _ values: MainAndAround) -> some View {
        Section {
            appsList(.around, in: zone)
            LabeledContent("Oar 1 at") {
                StartGrid(selected: values.start) { start in edit { $0.setStart(start, for: zone.id) } }
            }
            Picker("Direction", selection: Binding(get: { values.direction },
                                                   set: { direction in edit { $0.setDirection(direction, for: zone.id) } })) {
                ForEach(AroundDirection.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            LabeledContent("Overlap") {
                StepMenu(label: "Oar overlap", steps: .cover, value: values.overlap) { value in
                    edit { $0.setCover(value, for: zone.id) }
                }
            }
        } header: {
            Text("Oars")
        } footer: {
            Text("The windows round the boats. Oar 1 goes first, and the others follow in this direction, in the list's order. Overlap is how much of each oar the boat hides.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func windowsSection(_ zone: Zone) -> some View {
        Section {
            appsList(nil, in: zone)
            // At a corner place, the steps go across the corner or out of it.
            if zone.anchor.corner != nil {
                LabeledContent("Steps") {
                    StepsTiles(across: zone.layout == .cornerSteps, anchor: zone.anchor,
                               firstPlace: zone.firstPlace) { across in
                        edit { $0.setStepsAcrossCorner(across, for: zone.id) }
                    }
                }
            }
            LabeledContent("First window") {
                Picker("First window", selection: Binding(get: { zone.firstPlace },
                                                      set: { first in edit { $0.setFirstPlace(first, for: zone.id) } })) {
                    ForEach(FirstPlace.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            LabeledContent("Overlap") {
                StepMenu(label: "Overlap", steps: .cover, value: zone.shownOverlap) { value in
                    edit { $0.setDiagonalOverlap(value, for: zone.id) }
                }
            }
        } header: {
            Text("Windows")
        } footer: {
            Text("The first app in the list is in front. Overlap is how much of the window behind each window it hides.")
                .font(.callout)
                .foregroundStyle(.secondary)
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
        showsAllApps = false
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
                    Text(role == .main ? "No boats. Drag an app here, or click +."
                         : role == .around ? "No oars. Drag an app here, or click +."
                         : "No apps. Drag an app here, or click +.")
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

private extension View {
    /// A menu in a row of the All Apps table: small, at its own width.
    func tableMenu() -> some View {
        pickerStyle(.menu).labelsHidden().controlSize(.small).fixedSize()
    }
}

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

/// A menu of steps for a stored `Double` (the owner's request: numbers in a picker, not a
/// slider). A value between two steps shows as the nearest step, and a choice stores the value of
/// that step (`NamedSteps`).
private struct StepMenu: View {
    let label: String
    let steps: NamedSteps
    let value: Double
    let change: (Double) -> Void

    var body: some View {
        Picker(label, selection: Binding(get: { steps.nearestIndex(to: value) },
                                         set: { change(steps.steps[$0].value) })) {
            ForEach(steps.steps.indices, id: \.self) { Text(steps.steps[$0].name).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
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

/// The Diagonal steps at a corner place as small tiles, like the zone's layout tiles: across the
/// corner or out of it, drawn in the chosen sort order.
private struct StepsTiles: View {
    let across: Bool
    let anchor: ZoneAnchor
    let firstPlace: FirstPlace
    let choose: (Bool) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach([true, false], id: \.self) { kind in
                let isSelected = kind == across
                let title = kind ? "Across the corner" : "Out of the corner"
                Button { choose(kind) } label: {
                    VStack(spacing: 3) {
                        LayoutGlyph(kind: .diagonal, across: kind, anchor: anchor, firstPlace: firstPlace,
                                    isSelected: isSelected)
                            .frame(width: 44, height: 32)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6)
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.35),
                                              lineWidth: isSelected ? 2 : 1))
                        Text(title)
                            .font(.caption2)
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(title)
                .accessibilityLabel(title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// A drawing of one layout: windows as small rectangles, back to front, in a unit square.
/// Diagonal at a corner place steps into that corner; elsewhere it goes down and to the right.
/// Main and around shows the main window over four windows on its corners, and at a larger size
/// also the two on its sides. Every edge sits on a whole point, so it stays sharp at any size
/// (the owner found the first drawing blurred and untidy in the small zone overview).
private struct LayoutGlyph: View {
    let kind: ZoneLayoutKind
    /// At a corner place: the steps run across the corner, else out of it.
    let across: Bool
    let anchor: ZoneAnchor
    /// Diagonal: the first window, in front, is the highest or the lowest (Window sort order).
    var firstPlace: FirstPlace = .bottom
    let isSelected: Bool

    /// The windows, back to front, as x, y, width and height in 0...1. The last is in front.
    private func windows(compact: Bool) -> [CGRect] {
        switch kind {
        case .diagonal:
            // Three windows in steps, in the same points as the planner (`WindowLayout`): a step
            // down and right each; at a corner, out of the corner along its diagonal, or across
            // it with each window touching the corner.
            let points: [(x: Int, y: Int)]
            switch anchor.corner {
            case nil: points = [(0, 0), (1, 1), (2, 2)]
            case let corner? where across:
                switch corner {
                case .topLeft: points = [(0, 2), (1, 1), (2, 0)]
                case .topRight, .bottomLeft: points = [(0, 0), (1, 1), (2, 2)]
                case .bottomRight: points = [(2, 0), (1, 1), (0, 2)]
                }
            case .topRight?, .bottomLeft?: points = [(2, 0), (1, 1), (0, 2)]
            default: points = [(0, 0), (1, 1), (2, 2)]
            }
            let frames = points.map { CGRect(x: CGFloat($0.x) * 0.2, y: CGFloat($0.y) * 0.2, width: 0.6, height: 0.6) }
            // As the planner: the first window is in front, the highest or the lowest.
            return firstPlace == .top ? frames.sorted { $0.minY > $1.minY } : frames.sorted { $0.minY < $1.minY }
        case .mainAndAround:
            let corners = [CGRect(x: 0.08, y: 0.0, width: 0.34, height: 0.36),
                           CGRect(x: 0.58, y: 0.0, width: 0.34, height: 0.36),
                           CGRect(x: 0.08, y: 0.64, width: 0.34, height: 0.36),
                           CGRect(x: 0.58, y: 0.64, width: 0.34, height: 0.36)]
            let sides = [CGRect(x: 0.0, y: 0.32, width: 0.3, height: 0.36),
                         CGRect(x: 0.7, y: 0.32, width: 0.3, height: 0.36)]
            let main = CGRect(x: 0.24, y: 0.18, width: 0.52, height: 0.64)
            return (compact ? [] : sides) + corners + [main]
        }
    }

    var body: some View {
        Canvas { context, size in
            let accent = isSelected ? Color.accentColor : Color.secondary
            let units = windows(compact: size.width < 40)
            let radius: CGFloat = size.width < 40 ? 1.5 : 2.5
            for (index, unit) in units.enumerated() {
                // Whole points, then half a point in, so a one-point line covers whole pixels.
                let minX = (unit.minX * (size.width - 1)).rounded(), minY = (unit.minY * (size.height - 1)).rounded()
                let maxX = (unit.maxX * (size.width - 1)).rounded(), maxY = (unit.maxY * (size.height - 1)).rounded()
                let rect = CGRect(x: minX + 0.5, y: minY + 0.5, width: maxX - minX, height: maxY - minY)
                let shape = Path(roundedRect: rect, cornerRadius: radius)
                let isFront = index == units.count - 1
                // An opaque fill, so a window hides the lines of the windows behind it.
                context.fill(shape, with: .color(Color(nsColor: .controlBackgroundColor)))
                context.fill(shape, with: .color(accent.opacity(isFront ? 0.45 : 0.18)))
                context.stroke(shape, with: .color(accent.opacity(isFront ? 1 : 0.7)), lineWidth: 1)
            }
        }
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
        .padding(3)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.15)) }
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

/// The switch that swaps the width and the height of an app's size, for a tall window (the
/// owner's request of 6 December 2026, in place of a Tall size). It shows the window's shape.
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
        .help("Flip width and height")
        .accessibilityLabel("Flip width and height of \(name)")
    }
}
