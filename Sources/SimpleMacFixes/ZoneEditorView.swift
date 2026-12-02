import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window's content. At the top, on the left, every zone at its place on a screen
/// (`ZoneOverview`, the owner's request in place of a sidebar): each shows its layout's small
/// drawing and the icons of its apps; a click opens that zone, and an app icon dragged onto
/// another zone moves the app there. Beside it, the live preview of the chosen zone's open
/// windows, placed by the real planner (`LivePreview`). Under them the apps of the chosen zone
/// on the left (a Main and around zone stacks its Main and Around lists, so each row is one
/// line) and its form on the right; Restore Defaults and Arrange Now along the bottom. Every change goes
/// through `ZoneEditorModel` and is saved at once (`FeatureController.arrangeSetup`). System
/// controls and colours only, so it reads in light and dark mode.
@MainActor
struct ZoneEditorView: View {
    @ObservedObject var features: FeatureController
    let defaults: UserDefaults
    @State private var model: ZoneEditorModel
    /// The display menu: nil is "All displays". A kind of display shows in the preview, and the
    /// Boats and Oars settings are then that kind's own (`ZoneEditorModel.screenKind`).
    @State private var screenKind: ScreenKind?
    /// The chosen rows of the apps lists. Several can be chosen (Command-click, Shift-click; the
    /// owner's request): a size chosen on one of them goes to all, and − removes all.
    @State private var selectedApps: Set<String> = []
    @State private var showsAddApp = false
    @State private var confirmsRestore = false
    @StateObject private var openWindows = OpenWindowsSource()
    @Environment(\.controlActiveState) private var activeState

    init(features: FeatureController, defaults: UserDefaults = .standard) {
        self.features = features
        self.defaults = defaults
        _model = State(initialValue: ZoneEditorModel(
            setup: features.arrangeSetup,
            selectedID: defaults.string(forKey: ZoneEditorWindowController.zoneKey)))
    }

    private var zone: Zone { model.selectedZone }

    /// The preview's share of the window's height, and the width of the apps beside the form
    /// (the owner's request: the apps need no more; the form takes the rest).
    private static let previewShare: CGFloat = 0.45
    private static let appsWidth: CGFloat = 420

    var body: some View {
        zonePage
        .frame(width: ZoneEditorWindowController.size.width, height: ZoneEditorWindowController.size.height)
        // A change from outside, such as Reset Settings, shows here too.
        .onReceive(features.objectWillChange) { _ in
            DispatchQueue.main.async { syncFromSettings() }
        }
        // A saved Boat and oars zone with no boat gets one when the window opens.
        .onAppear { syncFromSettings(); edit { _ in }; openWindows.read() }
        // The open windows are read again when the window comes to the front, and every 2 s while it is.
        .onChange(of: activeState) { _, state in if state == .key { openWindows.read() } }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if activeState == .key { openWindows.read() }
        }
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

    /// A zone's page: the preview at the top, the apps and the form under it, the buttons along the bottom.
    private var zonePage: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                previewArea
                    .frame(height: (proxy.size.height * Self.previewShare).rounded())
                Divider()
                HStack(alignment: .top, spacing: 0) {
                    appsArea
                        .frame(width: Self.appsWidth)
                        .frame(maxHeight: .infinity)
                    Divider()
                    zoneForm
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                Divider()
                buttonBar
            }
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
        defaults.set(updated.selectedID, forKey: ZoneEditorWindowController.zoneKey)
    }

    /// A click on a zone in the list. The choice is remembered for the next time.
    private func choosePage(_ id: String) {
        edit { $0.select(id) }
        defaults.set(model.selectedID, forKey: ZoneEditorWindowController.zoneKey)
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

    // MARK: How the zone looks: the form and the preview

    private var thisScreenSize: CGSize? {
        NSScreen.screens.first?.visibleFrame.size
    }

    /// Every zone on the left, the chosen zone's preview on the right, each in the shape of the
    /// screen chosen in the menu, as large as the room allows.
    private var previewArea: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("Zones").font(.headline)
                    Spacer(minLength: 0)
                }
                ZoneOverview(setup: model.setup, screen: previewScreen, selected: model.selectedID,
                             catchAll: model.catchAllID,
                             apps: { model.overviewApps(in: $0, installed: Self.rowApps) },
                             appName: { [names = appNames] in AppDisplay.name(for: $0, installed: names).name },
                             choose: choosePage,
                             dropApps: dropApps,
                             takeEveryOtherApp: { id in edit { $0.setCatchAll(id) } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("Preview").font(.headline)
                    Spacer(minLength: 0)
                    Picker("Display", selection: Binding(get: { screenKind }, set: { kind in
                        screenKind = kind
                        model.screenKind = kind
                    })) {
                        Text("All displays").tag(ScreenKind?.none)
                        Divider()
                        ForEach(ScreenKind.allCases, id: \.self) { Text($0.title).tag(ScreenKind?.some($0)) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("All displays: the settings of every display. A kind of display: the Boats and Oars settings of that kind only, and the preview shows such a display.")
                }
                LivePreview(setup: model.setup, screen: previewScreen, windows: openWindows.windows,
                            selected: model.selectedID, icon: { $0.map { AppDisplay.icon(for: $0) } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var previewScreen: CGRect {
        (screenKind?.previewScreen ?? .thisScreen).area(thisScreen: thisScreenSize)
    }

    /// The settings in groups with headings, so it is clear what applies to what (the owner's
    /// layout): Zone (Name and Layout) across the top; for Boat and oars only, Boats (Number of boats, Boat layout as
    /// tiles, Boat sort order) under it on the left and Oars (Start at, Direction, Overlap, Size) on the right. Overlap and Size are menus of
    /// percentages in steps of 5%. Spacing is internal (see AGENTS.md).
    private var zoneForm: some View {
        let zone = zone
        return VStack(alignment: .leading, spacing: 14) {
            // The zone across the top (the owner's request), the boats and the oars under it.
            // The zone across the top (the owner's sketch): its name on the heading's line, and
            // the Layout tiles under it.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text("Zone").font(.headline)
                    Text("Name")
                    NameField(name: zone.name, zoneID: zone.id) { id, name in edit { $0.rename(id: id, to: name) } }
                        .frame(width: 250)
                }
                FormRow("Layout", alignment: .top) {
                    LayoutTiles(layout: zone.layout, anchor: zone.anchor, firstPlace: zone.firstPlace) { kind in
                        edit { $0.setLayout(kind, for: zone.id) }
                    }
                }
            }
            if zone.layout.kind == .diagonal {
                // The Diagonal zone's own settings, like the Boats group (the owner's request).
                FormGroup("Windows") {
                    // At a corner place, the steps go across the corner or out of it.
                    if zone.anchor.corner != nil {
                        FormRow("Window layout", alignment: .top) {
                            StepsTiles(across: zone.layout == .cornerSteps, anchor: zone.anchor,
                                       firstPlace: zone.firstPlace) { across in
                                edit { $0.setStepsAcrossCorner(across, for: zone.id) }
                            }
                        }
                        .help("Each window touches the corner, or the windows step out of the corner towards the middle.")
                    }
                    FormRow("Window sort order") {
                        Picker("Window sort order", selection: Binding(get: { zone.firstPlace },
                                                                       set: { first in edit { $0.setFirstPlace(first, for: zone.id) } })) {
                            ForEach(FirstPlace.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                    .help("The first app in the list is in front, at the top or at the bottom. The others go behind it in the list's order.")
                    FormRow("Diagonal overlap") {
                        StepMenu(label: "Diagonal overlap", steps: .cover, value: zone.shownOverlap) { value in
                            edit { $0.setDiagonalOverlap(value, for: zone.id) }
                        }
                    }
                    .help("How much of each window lies over the window before it. At 95%, 5% of each window shows.")
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            if let values = zone.values(on: screenKind) {
                displayNote(for: zone)
                HStack(alignment: .top, spacing: 16) {
                    FormGroup("Boats") {
                        FormRow("Number") {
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
                        .help("How many boats this zone has, side by side, each with its own oars. More boat apps stack on the last boat.")
                        FormRow("Boat layout", alignment: .top) {
                            StackTiles(stack: values.stack, firstBoat: values.firstBoat) { stack in
                                edit { $0.setStack(stack, for: zone.id) }
                            }
                        }
                        .help("How the boats stack: in a straight line, or each one a step to the side. Boat sort order sets which end is first.")
                        FormRow("Boat sort order") {
                            Picker("Boat sort order", selection: Binding(get: { values.firstBoat },
                                                                         set: { first in edit { $0.setFirstBoat(first, for: zone.id) } })) {
                                ForEach(FirstPlace.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        .help("The first boat in the Boat list is in front, at the top or at the bottom. The others go behind it in the list's order.")
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    FormGroup("Oars") {
                        FormRow("Start at", alignment: .top, note: "Where Oar 1 goes.") {
                            StartGrid(selected: values.start) { start in edit { $0.setStart(start, for: zone.id) } }
                        }
                        FormRow("Direction") {
                            Picker("Direction", selection: Binding(get: { values.direction },
                                                                   set: { direction in edit { $0.setDirection(direction, for: zone.id) } })) {
                                ForEach(AroundDirection.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                        }
                        FormRow("Overlap") {
                            StepMenu(label: "Overlap", steps: .cover, value: values.overlap) { value in
                                edit { $0.setCover(value, for: zone.id) }
                            }
                        }
                        .help("How much of each oar lies over the boat.")
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// One line over the Boats and Oars groups that says which displays they are for.
    @ViewBuilder
    private func displayNote(for zone: Zone) -> some View {
        if let kind = screenKind {
            HStack(spacing: 8) {
                if model.hasOwnValues(kind, in: zone.id) {
                    Text("Boats and Oars here are for \(kind.shortTitle) only.")
                    Button("Use the Settings of All Displays") {
                        edit { $0.useAllDisplaysValues(for: kind, in: zone.id) }
                    }
                    .controlSize(.small)
                } else {
                    Text("Boats and Oars are the same on all displays. A change here is for \(kind.shortTitle) only.")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        } else {
            let own = ScreenKind.allCases.filter { model.hasOwnValues($0, in: zone.id) }
            if !own.isEmpty {
                Text("Has its own Boats and Oars settings: " + own.map(\.shortTitle).joined(separator: ", ") + ".")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Apps and buttons

    private var appNames: [String: InstalledApp] {
        Dictionary(features.installedApps.map { ($0.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var appsArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Apps").font(.headline)
            appsTable
        }
        .padding(16)
    }

    private var buttonBar: some View {
        HStack {
            Button("Restore Defaults…") { confirmsRestore = true }
            Spacer()
            // The one size for other apps, in every zone (the owner's request).
            Picker("Size of other apps:", selection: Binding(get: { model.setup.sizeForOtherApps },
                                                             set: { size in edit { $0.setOtherAppsSize(size) } })) {
                ForEach(ZoneWindowSize.steps, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()
            .help("The window size of each app that has no size of its own, in every zone. An app's row shows the size that the app gets.")
            .padding(.trailing, 12)
            Button("Arrange Now") { features.arrangeWindows(fromSettings: true) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var appsTable: some View {
        let zone = zone
        let names = appNames
        return VStack(spacing: 0) {
            if zone.layout.kind == .mainAndAround {
                // Two lists, one above the other: the order in each is the priority (Main: the
                // first is in front; Around: the first takes the first place round the main windows).
                let columns = model.columns(in: zone.id, installed: Self.rowApps)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([AppRole.main, AppRole.around], id: \.self) { role in
                        roleColumn(role, rows: columns.rows(role), names: names)
                    }
                }
            } else {
                plainList(names: names)
            }
            HStack(spacing: 2) {
                Button { showsAddApp = true } label: { Image(systemName: "plus") }
                    .help("Add an app to this zone")
                    .accessibilityLabel("Add app")
                    .popover(isPresented: $showsAddApp, arrowEdge: .bottom) {
                        AddAppPopover(model: model, installed: features.installedApps) { id in
                            edit { $0.addApp(id, to: zone.id) }
                        } chooseOther: {
                            showsAddApp = false
                            DispatchQueue.main.async { addOtherApps(to: zone.id) }
                        }
                    }
                Button(action: sortSelectedApp) { Image(systemName: "minus") }
                    .help("Remove the chosen apps from this list. Each still goes to a zone by itself.")
                    .accessibilityLabel("Remove app")
                    .disabled(!zone.apps.contains { selectedApps.contains($0.bundleIdentifier) })
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
        }
    }

    /// One row of an app, for either kind of list: its icon, its name and its size. The size menu
    /// shows the size that the app gets (`shownSize`), never "the app's own".
    private func appRow(_ identifier: String, names: [String: InstalledApp]) -> some View {
        let zone = zone
        let display = AppDisplay.name(for: identifier, installed: names)
        let info = names[identifier.lowercased()]?.info
        return ZoneAppRow(identifier: identifier, name: display.name, isInstalled: display.isInstalled,
                          size: model.shownSize(of: identifier, in: zone.id, info: info),
                          // Another size lists an app that is not listed yet (the model does).
                          // A size chosen on one of several chosen rows goes to all of them.
                          setSize: { size in
                              let apps = selectedApps.contains(identifier) && selectedApps.count > 1
                                  ? zone.apps.map(\.bundleIdentifier).filter(selectedApps.contains) : [identifier]
                              edit { $0.chooseAppSize(size, for: apps, in: zone.id) { names[$0.lowercased()]?.info } }
                          })
            .tag(identifier)
    }

    /// The one plain list of a zone with another layout: the listed apps in their order. A row
    /// drags as its app's identifier, so it can also drop on a zone in the list on the left.
    private func plainList(names: [String: InstalledApp]) -> some View {
        let zone = zone
        let rows = model.appIdentifiers(in: zone.id, installed: Self.rowApps)
        // A drag lists the app in this zone, at the place among the listed apps above the drop point.
        func drop(_ items: [String], before destination: Int) -> Bool {
            guard let identifier = items.first,
                  let source = rows.firstIndex(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame })
            else { return false }
            edit { $0.moveAppRow(from: source, to: destination, in: zone.id, installed: Self.rowApps) }
            return true
        }
        return List(selection: $selectedApps) {
            ForEach(Array(rows.enumerated()), id: \.element) { position, identifier in
                DropRow(onDrop: { drop($0, before: position) }) {
                    appRow(identifier, names: names)
                        .draggable(identifier)
                }
                .tag(identifier)
            }
            if rows.isEmpty {
                Text("No apps here yet. Use + to add one.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: true))
        .frame(minHeight: 60, maxHeight: .infinity)
        // Over the empty part of the list: the end of the list.
        .dropDestination(for: String.self) { items, _ in drop(items, before: rows.count) }
        .onDeleteCommand(perform: sortSelectedApp)
    }

    /// A column of a Main and around zone. A drag from either column drops here, before the row it
    /// is over, or at the end when it is over the empty part.
    private func roleColumn(_ role: AppRole, rows: [String], names: [String: InstalledApp]) -> some View {
        let zone = zone
        func drop(_ items: [String], before destination: Int) -> Bool {
            guard let identifier = items.first else { return false }
            edit(movedToOars: role == .around ? identifier : nil) {
                $0.moveAppToColumn(identifier, role: role, before: destination, in: zone.id,
                                   installed: Self.rowApps)
            }
            return true
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(role.title).font(.subheadline.weight(.semibold))
            }
            List(selection: $selectedApps) {
                ForEach(Array(rows.enumerated()), id: \.element) { position, identifier in
                    DropRow(onDrop: { drop($0, before: position) }) {
                        appRow(identifier, names: names)
                            .draggable(identifier)
                    }
                    .tag(identifier)
                }
                if rows.isEmpty {
                    Text("Drag an app here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            .frame(minHeight: 60, maxHeight: .infinity)
            // Over the empty part of the list: the end of the column.
            .dropDestination(for: String.self) { items, _ in drop(items, before: rows.count) }
            .onDeleteCommand(perform: sortSelectedApp)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sortSelectedApp() {
        let chosen = zone.apps.map(\.bundleIdentifier).filter(selectedApps.contains)
        guard !chosen.isEmpty else { return }
        selectedApps = []
        edit { model in for id in chosen { model.sortAutomatically(id) } }
    }

    /// The old Add App… panel: apps from anywhere on this Mac.
    private func addOtherApps(to zoneID: Zone.ID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        let identifiers = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        edit { model in for id in identifiers { model.addApp(id, to: zoneID) } }
        features.refreshInstalledApps()
    }
}

// MARK: - Small views

/// The zone name, edited as a draft and saved when the person presses Return or leaves the field,
/// so an empty field never renames the zone. The draft knows its own zone, so a name typed and
/// then followed by a click on another zone goes to the zone it was typed for.
private struct NameField: View {
    let name: String
    let zoneID: Zone.ID
    let commit: (Zone.ID, String) -> Void
    @State private var draft = ""
    /// The zone that the draft belongs to, and the name that the draft started from.
    @State private var draftZone = ""
    @State private var started = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $draft)
            .focused($focused)
            .onAppear { load() }
            .onChange(of: zoneID) { _, _ in
                // The old zone first: save what was typed for it, then show the new zone's name.
                finish()
                load()
            }
            .onChange(of: name) { _, new in if !focused { draft = new; started = new } }
            .onSubmit { finish() }
            .onChange(of: focused) { _, isFocused in if !isFocused { finish() } }
    }

    private func load() {
        draft = name
        draftZone = zoneID
        started = name
    }

    /// Saves the draft to the zone it was typed for, when it changed and is not empty.
    private func finish() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if draftZone == zoneID { draft = name }
        } else if draft != started {
            commit(draftZone, draft)
            started = draft
        }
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

/// A row of the form: its name beside the control and, when it has one, a line under the control
/// that says what it does.
private struct FormRow<Content: View>: View {
    static var labelWidth: CGFloat { 84 }
    let label: String
    let alignment: VerticalAlignment
    let note: String?
    let content: Content

    init(_ label: String, alignment: VerticalAlignment = .center, note: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.label = label
        self.alignment = alignment
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: alignment, spacing: 8) {
                Text(label)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.trailing)
                    .frame(width: Self.labelWidth, alignment: .trailing)
                    .padding(.top, alignment == .top ? 3 : 0)
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Self.labelWidth + 8)
            }
        }
    }
}

/// A group of form rows under a heading, in the style of the other headings of the window.
private struct FormGroup<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content
        }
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

/// One app: its icon and name, then, on the All Apps page, "Zone:" and a menu of the zones, and
/// "Size:" and the size menu. The size menu always shows a real size (`ZoneEditorModel.shownSize`).
/// It is always one line: the name takes the room that is left and is cut short only when it must be.
private struct ZoneAppRow: View {
    let identifier: String
    let name: String
    let isInstalled: Bool
    let size: ZoneWindowSize
    let setSize: (ZoneWindowSize) -> Void
    /// The zone menu of the All Apps page: the zone the app goes to now, every zone, and the choice.
    var zone: (current: Zone.ID, all: [Zone], choose: (Zone.ID) -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppDisplay.icon(for: identifier)).resizable().frame(width: 20, height: 20)
            nameLine
            Spacer(minLength: 4)
            if let zone {
                labelled("Zone:") {
                    Picker("Zone", selection: Binding(get: { zone.current }, set: zone.choose)) {
                        ForEach(zone.all) { Text($0.name).tag($0.id) }
                    }
                    .help("The zone of this app's windows")
                    .accessibilityLabel("Zone of \(name)")
                }
                .padding(.trailing, 6)
            }
            labelled("Size:") {
                Picker("Size", selection: Binding(get: { size }, set: setSize)) {
                    ForEach(ZoneWindowSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .help("The size of this app's windows")
                .accessibilityLabel("Size of \(name)")
            }
        }
    }

    private func labelled<Menu: View>(_ label: String, @ViewBuilder menu: () -> Menu) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary).accessibilityHidden(true)
            menu()
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
        }
        .fixedSize()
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
    let add: (String) -> Void
    let chooseOther: () -> Void
    @State private var query = ""

    var body: some View {
        let zone = model.selectedZone
        let zones = AppZones(setup: model.setup)
        let listedHere = Set(zone.apps.map { $0.bundleIdentifier.lowercased() })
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
                Text(query.isEmpty ? "Every app is listed in this zone." : "No app found.")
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
                Text("Adds to \(zone.name)")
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

/// The layouts as small tiles, each drawn in an ideal case (the owner's request: "show small
/// icons for the layout selection"). Steps into the corner shows only at a corner place.
private struct LayoutTiles: View {
    let layout: ZoneLayout
    let anchor: ZoneAnchor
    let firstPlace: FirstPlace
    private var selected: ZoneLayoutKind { layout.kind }
    let choose: (ZoneLayoutKind) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(ZoneLayoutKind.allCases, id: \.self) { kind in
                Button { choose(kind) } label: {
                    VStack(spacing: 3) {
                        LayoutGlyph(kind: kind, across: layout == .cornerSteps, anchor: anchor, firstPlace: firstPlace,
                                    isSelected: kind == selected)
                            .frame(width: 54, height: 38)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6)
                                .fill(kind == selected ? Color.accentColor.opacity(0.18) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(kind == selected ? Color.accentColor : Color.secondary.opacity(0.35),
                                              lineWidth: kind == selected ? 2 : 1))
                        Text(kind.shortTitle)
                            .font(.caption2)
                            .foregroundStyle(kind == selected ? Color.primary : Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 60)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(kind.title)
                .accessibilityLabel(kind.title)
                .accessibilityAddTraits(kind == selected ? .isSelected : [])
            }
        }
    }
}

/// The boat layouts as small tiles, like the zone's Layout tiles (the owner's request: icons):
/// three boats in a straight line, or each a step to the side, drawn in the chosen sort order (the first
/// boat in front, at the top or at the bottom).
private struct StackTiles: View {
    let stack: BoatStack
    let firstBoat: FirstPlace
    let choose: (BoatStack) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(BoatStack.allCases, id: \.self) { kind in
                let isSelected = kind == stack
                Button { choose(kind) } label: {
                    VStack(spacing: 3) {
                        StackGlyph(stack: kind, firstBoat: firstBoat, isSelected: isSelected)
                            .frame(width: 44, height: 32)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6)
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.35),
                                              lineWidth: isSelected ? 2 : 1))
                        Text(kind.title)
                            .font(.caption2)
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(kind.title)
                .accessibilityLabel(kind.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// The Diagonal steps at a corner place as small tiles, like the Boat layout tiles: across the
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

/// Three boats in one stack, on whole points like `LayoutGlyph`: the first in front.
private struct StackGlyph: View {
    let stack: BoatStack
    let firstBoat: FirstPlace
    let isSelected: Bool

    var body: some View {
        Canvas { context, size in
            let accent = isSelected ? Color.accentColor : Color.secondary
            let count = 3
            let stepX: CGFloat = stack == .diagonal ? 0.14 : 0
            let stepY: CGFloat = 0.16
            let width = 1 - stepX * CGFloat(count - 1), height = 1 - stepY * CGFloat(count - 1)
            // Slot 0 is the top. The first boat is in front: drawn last.
            let slots = (0..<count).map { k in
                CGRect(x: CGFloat(k) * stepX, y: CGFloat(k) * stepY, width: width, height: height)
            }
            let backToFront = firstBoat == .top ? Array(slots.reversed()) : slots
            for (index, unit) in backToFront.enumerated() {
                let minX = (unit.minX * (size.width - 1)).rounded(), minY = (unit.minY * (size.height - 1)).rounded()
                let maxX = (unit.maxX * (size.width - 1)).rounded(), maxY = (unit.maxY * (size.height - 1)).rounded()
                let rect = CGRect(x: minX + 0.5, y: minY + 0.5, width: maxX - minX, height: maxY - minY)
                let shape = Path(roundedRect: rect, cornerRadius: 2)
                let isFront = index == backToFront.count - 1
                context.fill(shape, with: .color(Color(nsColor: .controlBackgroundColor)))
                context.fill(shape, with: .color(accent.opacity(isFront ? 0.45 : 0.18)))
                context.stroke(shape, with: .color(accent.opacity(isFront ? 1 : 0.7)), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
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

/// Every zone at its place on a screen of the chosen shape, in a 3 × 3 grid (the owner's request,
/// in place of a list of zones): each shows its name, a small drawing of its layout, the icons of
/// its apps, which scroll when there are many, and at its top right the Every other app switch
/// (the owner's request, in place of a switch in the form and an icon). Exactly one zone has it
/// on: turning it on in a zone moves it there, and turning it off does nothing. A click opens a
/// zone. An app icon, or a row of the apps list, dragged onto a zone moves the app there. Every
/// icon and the switch have a tooltip.
private struct ZoneOverview: View {
    let setup: ArrangeSetup
    let screen: CGRect
    let selected: Zone.ID
    let catchAll: Zone.ID
    let apps: (Zone.ID) -> [String]
    let appName: (String) -> String
    let choose: (Zone.ID) -> Void
    let dropApps: ([String], Zone.ID) -> Bool
    let takeEveryOtherApp: (Zone.ID) -> Void

    var body: some View {
        Color.clear
            .aspectRatio(screen.width / max(screen.height, 1), contentMode: .fit)
            .overlay {
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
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
                .padding(4)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15))
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cell(_ zone: Zone) -> some View {
        let isSelected = zone.id == selected
        let icons = apps(zone.id)
        return ZoneDropTarget(onDrop: { dropApps($0, zone.id) }) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    LayoutGlyph(kind: zone.layout.kind, across: zone.layout == .cornerSteps, anchor: zone.anchor,
                                firstPlace: zone.firstPlace,
                                isSelected: isSelected)
                        .frame(width: 24, height: 17)
                    Text(zone.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    let tip = zone.id == catchAll
                        ? "Every other app goes here: the apps that no zone takes. Turn it on in another zone to move them there."
                        : "Turn on to add every other app here: the apps that no zone takes. Only one zone has this on."
                    Toggle("Every other app", isOn: Binding(get: { zone.id == catchAll },
                                                            set: { on in if on { takeEveryOtherApp(zone.id) } }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .help(tip)
                        .overlay { ToolTip(text: tip) }
                }
                ScrollView(.vertical) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 22), spacing: 4)],
                              alignment: .leading, spacing: 4) {
                        ForEach(icons, id: \.self) { identifier in
                            Image(nsImage: AppDisplay.icon(for: identifier))
                                .resizable()
                                .frame(width: 22, height: 22)
                                .help(appName(identifier))
                                .draggable(identifier)
                        }
                    }
                    // Room for the scroll bar, so it never covers an icon.
                    .padding(.trailing, 12)
                }
                .scrollIndicators(.automatic)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor).opacity(0.6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                                          lineWidth: isSelected ? 2 : 1)
                    }
            }
            .contentShape(Rectangle())
            .onTapGesture { choose(zone.id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(zone.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(zone.id) }
    }
}

/// A tooltip that AppKit always shows, over a control whose SwiftUI tooltip did not show for the
/// owner (the Every other app switch). It takes no clicks: they go to the control under it.
/// (AppKit's own switch was tried: on this macOS it is 54 × 24 points at every control size, too
/// large for a zone's header.)
private struct ToolTip: NSViewRepresentable {
    let text: String

    final class View: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> View { View() }

    func updateNSView(_ view: View, context: Context) {
        view.toolTip = text
    }
}
