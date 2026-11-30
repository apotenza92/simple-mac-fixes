import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window's content: All Apps and the list of zones down the left. All Apps shows one
/// table of every app with its zone and its size, and the zone that takes every other app. A zone
/// shows, to the right of the list, at the top, the live
/// preview of the chosen zone's open windows, placed by the real planner (`LivePreview`), as large
/// as its 45% of the height allows; under it the apps of the zone on the left (a Main and around
/// zone stacks its Main and Around lists, so each row is one line) and the form for the chosen
/// zone on the right; Restore Defaults and Arrange Now along the bottom. Every change goes
/// through `ZoneEditorModel` and is saved at once (`FeatureController.arrangeSetup`). System
/// controls and colours only, so it reads in light and dark mode.
@MainActor
struct ZoneEditorView: View {
    @ObservedObject var features: FeatureController
    let defaults: UserDefaults
    @State private var model: ZoneEditorModel
    @State private var screen: ZonePreviewScreen = .thisScreen
    @State private var selectedApp: String?
    @State private var showsAddApp = false
    @State private var deletion: (id: Zone.ID, note: ZoneEditorModel.DeletionNote)?
    @State private var confirmsRestore = false
    /// All Apps is chosen in the list, in place of a zone. The chosen zone stays in the model.
    @State private var showsAllApps: Bool
    @State private var allAppsQuery = ""
    @StateObject private var openWindows = OpenWindowsSource()
    @Environment(\.controlActiveState) private var activeState

    init(features: FeatureController, defaults: UserDefaults = .standard) {
        self.features = features
        self.defaults = defaults
        _model = State(initialValue: ZoneEditorModel(
            setup: features.arrangeSetup,
            selectedID: defaults.string(forKey: ZoneEditorWindowController.zoneKey)))
        _showsAllApps = State(initialValue: defaults.bool(forKey: ZoneEditorWindowController.allAppsKey))
    }

    /// The tag of All Apps in the list. No zone has this id.
    private static let allAppsTag = "zoneEditor.allApps"

    private var zone: Zone { model.selectedZone }

    /// The preview's share of the window's height, and the width of the form beside the apps.
    private static let previewShare: CGFloat = 0.45
    private static let formWidth: CGFloat = 580

    var body: some View {
        HStack(spacing: 0) {
            zoneList
                .frame(width: 170)
            Divider()
            if showsAllApps {
                allAppsPage
            } else {
                zonePage
            }
        }
        .frame(minWidth: ZoneEditorWindowController.leastSize.width,
               minHeight: ZoneEditorWindowController.leastSize.height)
        // A change from outside, such as Reset Settings, shows here too.
        .onReceive(features.objectWillChange) { _ in
            DispatchQueue.main.async { syncFromSettings() }
        }
        .onAppear { syncFromSettings(); openWindows.read() }
        // The open windows are read again when the window comes to the front, and every 2 s while it is.
        .onChange(of: activeState) { _, state in if state == .key { openWindows.read() } }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if activeState == .key { openWindows.read() }
        }
        .alert(deletion?.note.title ?? "", isPresented: Binding(get: { deletion != nil },
                                                                 set: { if !$0 { deletion = nil } })) {
            Button("Delete", role: .destructive) {
                if let id = deletion?.id { edit { $0.deleteZone(id: id) } }
                deletion = nil
            }
            Button("Cancel", role: .cancel) { deletion = nil }
        } message: {
            Text(deletion?.note.message ?? "")
        }
        .alert("Restore the zones?", isPresented: $confirmsRestore) {
            Button("Restore Defaults", role: .destructive) { edit { $0.restoreDefaults() } }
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
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    zoneForm
                        .padding(16)
                        .frame(width: Self.formWidth, alignment: .topLeading)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                Divider()
                buttonBar
            }
        }
    }

    // MARK: Editing

    /// Applies one change to the model and saves the zones when they changed.
    private func edit(_ change: (inout ZoneEditorModel) -> Void) {
        var updated = model
        change(&updated)
        guard updated != model else { return }
        model = updated
        if updated.setup != features.arrangeSetup { features.arrangeSetup = updated.setup }
        defaults.set(updated.selectedID, forKey: ZoneEditorWindowController.zoneKey)
    }

    /// A click in the list: All Apps or a zone. The choice is remembered for the next time.
    private func choosePage(_ id: String) {
        if id == Self.allAppsTag {
            showPage(allApps: true)
        } else {
            edit { $0.select(id) }
            showPage(allApps: false)
            defaults.set(model.selectedID, forKey: ZoneEditorWindowController.zoneKey)
        }
    }

    private func showPage(allApps: Bool) {
        showsAllApps = allApps
        defaults.set(allApps, forKey: ZoneEditorWindowController.allAppsKey)
    }

    /// Apps dropped on a zone in the list: each moves to that zone (`moveApp`). Only the app rows
    /// of this window give a drop: text from another place that is not an app here is ignored.
    private func dropApps(_ identifiers: [String], on id: Zone.ID) -> Bool {
        let known = Set(model.allAppIdentifiers(installed: features.installedApps).map { $0.lowercased() })
        let apps = identifiers.filter { known.contains($0.lowercased()) }
        guard !apps.isEmpty else { return false }
        edit { model in for app in apps { model.moveApp(app, to: id) } }
        selectedApp = nil
        return true
    }

    private func syncFromSettings() {
        let current = features.arrangeSetup
        if current != model.setup { model.replace(with: current) }
    }

    // MARK: Zone list

    private var zoneList: some View {
        VStack(spacing: 0) {
            List(selection: Binding(get: { showsAllApps ? Self.allAppsTag : model.selectedID as String? },
                                    set: { id in if let id { choosePage(id) } })) {
                Label("All Apps", systemImage: "square.grid.2x2")
                    .tag(Self.allAppsTag)
                // The header gives the gap between All Apps and the zones.
                Section("Zones") {
                    ForEach(model.setup.zones) { zone in
                        // A drop of an app row on a zone moves the app to that zone.
                        ZoneDropTarget(onDrop: { dropApps($0, on: zone.id) }) {
                            Label {
                                Text(zone.name).lineLimit(1)
                            } icon: {
                                PlaceGlyph(anchor: zone.anchor, room: zone.room)
                            }
                        }
                        .tag(zone.id)
                    }
                    .onMove { source, destination in edit { $0.moveZones(from: source, to: destination) } }
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 2) {
                Button { edit { $0.addZone() }; showPage(allApps: false) } label: { Image(systemName: "plus") }
                    .help("Add a zone")
                    .accessibilityLabel("Add zone")
                Button {
                    let id = model.selectedID
                    deletion = model.deletionNote(for: id).map { (id, $0) }
                } label: { Image(systemName: "minus") }
                    .help("Delete the chosen zone")
                    .accessibilityLabel("Delete zone")
                    .disabled(!model.canDeleteZone || showsAllApps)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            Text("The zone of the window you are using comes in front. Of the others, zones lower in the list come in front.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
    }

    // MARK: How the zone looks: the form and the preview

    private var thisScreenSize: CGSize? {
        NSScreen.screens.first?.visibleFrame.size
    }

    /// The preview with its screen menu above it. The picture keeps the screen's shape and is as
    /// large as the room allows, centred. The line that says what it shows sits beside the title.
    private var previewArea: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Preview").font(.headline)
                Text("This zone only: your open windows, placed as Arrange Now would place them. Faint windows show the places that are left.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help("This zone only: your open windows, placed as Arrange Now would place them. Faint windows show the places that are left.")
                Spacer(minLength: 0)
                Picker("Screen", selection: $screen) {
                    ForEach(ZonePreviewScreen.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            LivePreview(setup: model.setup, screen: previewScreen, windows: openWindows.windows,
                        selected: model.selectedID, icon: { $0.map { AppDisplay.icon(for: $0) } })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var previewScreen: CGRect { screen.area(thisScreen: thisScreenSize) }

    /// The settings in groups with headings, so it is clear what applies to what. Left: Zone (Name,
    /// Place, Layout, Spacing, Keep in reach). Right, for Main and around only: Main windows (Main
    /// slots) above Around windows (Start at, Direction, Cover, Size). Spacing, Cover and Size are
    /// sliders that snap to named steps, so no setting shows a percentage.
    private var zoneForm: some View {
        let zone = zone
        return HStack(alignment: .top, spacing: 16) {
            FormGroup("Zone") {
                FormRow("Name") {
                    NameField(name: zone.name, zoneID: zone.id) { id, name in edit { $0.rename(id: id, to: name) } }
                }
                FormRow("Place", alignment: .top) {
                    PlaceGrid(selected: zone.anchor) { anchor in edit { $0.setAnchor(anchor, for: zone.id) } }
                }
                FormRow("Layout", note: zone.layout.kind.detail) {
                    Picker("Layout", selection: Binding(get: { zone.layout.kind },
                                                        set: { kind in edit { $0.setLayout(kind, for: zone.id) } })) {
                        ForEach(ZoneLayoutKind.allCases.filter { $0.isAvailable(at: zone.anchor) }, id: \.self) {
                            Text($0.title).tag($0)
                        }
                    }
                    .labelsHidden()
                }
                FormRow("Spacing") {
                    let cases = ZoneSpacing.allCases
                    StepSlider(label: "Spacing", count: cases.count,
                               index: cases.firstIndex(of: zone.spacing) ?? 1,
                               title: { cases[$0].title }) { index in edit { $0.setSpacing(cases[index], for: zone.id) } }
                }
                FormRow("Keep in reach", note: "A part always shows, also when other zones are in front.") {
                    Toggle("Keep in reach", isOn: Binding(get: { zone.keepsInReach },
                                                          set: { keeps in edit { $0.setKeepsInReach(keeps, for: zone.id) } }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 14) {
                if case .mainAndAround(let values) = zone.layout {
                    FormGroup("Main windows") {
                        FormRow("Main slots", note: "How many sit side by side. Each has its own windows around it.") {
                            Picker("Main slots", selection: Binding(get: { values.mainSlots },
                                                                    set: { slots in edit { $0.setMainSlots(slots, for: zone.id) } })) {
                                ForEach(Array(MainAndAround.mainSlotsRange), id: \.self) { Text("\($0)").tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                    }
                    FormGroup("Around windows") {
                        FormRow("Start at", alignment: .top, note: "Where the first goes. The rest follow in the direction.") {
                            StartGrid(selected: values.start) { start in edit { $0.setStart(start, for: zone.id) } }
                        }
                        FormRow("Direction") {
                            Picker("Direction", selection: Binding(get: { values.direction },
                                                                   set: { direction in edit { $0.setDirection(direction, for: zone.id) } })) {
                                ForEach(AroundDirection.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                        }
                        FormRow("Cover", note: "How much of each lies over the main windows.") {
                            NamedStepSlider(label: "Cover", steps: .cover, value: values.overlap) { value in
                                edit { $0.setCover(value, for: zone.id) }
                            }
                        }
                        FormRow("Size", note: "How large each can be, next to the main windows.") {
                            NamedStepSlider(label: "Size", steps: .aroundSize, value: values.aroundShare) { value in
                                edit { $0.setSize(value, for: zone.id) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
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
            Button("Arrange Now") { features.arrangeWindows(fromSettings: true) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var appsTable: some View {
        let zone = zone
        let names = appNames
        // The apps with a window open now come after the placed ones, in the preview's order.
        let ranks = model.openRanks(in: zone.id, windows: openWindows.windows, screen: previewScreen)
        return VStack(spacing: 0) {
            if zone.layout.kind == .mainAndAround {
                // Two lists, one above the other: the order in each is the priority (Main: the
                // first is in front; Around: the first takes the first place round the main windows).
                let columns = model.columns(in: zone.id, installed: features.installedApps, openRanks: ranks)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([AppRole.main, AppRole.around], id: \.self) { role in
                        roleColumn(role, rows: columns.rows(role), names: names, ranks: ranks)
                    }
                }
            } else {
                plainList(names: names, ranks: ranks)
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
                    .help("Let the chosen app sort itself")
                    .accessibilityLabel("Let app sort itself")
                    .disabled(selectedApp == nil || !zone.apps.contains { $0.bundleIdentifier == selectedApp })
                Spacer()
                Text(zone.layout.kind == .mainAndAround
                     ? "Drag an app to change its order or its column, or onto a zone to move it."
                     : "Drag an app to change the order, or onto a zone to move it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                          setSize: { size in edit { $0.chooseAppSize(size, for: identifier, in: zone.id, info: info) } })
            .tag(identifier)
    }

    /// The one plain list of a zone with another layout: the listed apps in their order, then the
    /// apps with a window open now (in the preview's order), then the others by recent use. A row
    /// drags as its app's identifier, so it can also drop on a zone in the list on the left.
    private func plainList(names: [String: InstalledApp], ranks: [String: Int]) -> some View {
        let zone = zone
        let rows = model.appIdentifiers(in: zone.id, installed: features.installedApps, openRanks: ranks)
        // A drag lists the app in this zone, at the place among the listed apps above the drop point.
        func drop(_ items: [String], before destination: Int) -> Bool {
            guard let identifier = items.first,
                  let source = rows.firstIndex(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame })
            else { return false }
            edit { $0.moveAppRow(from: source, to: destination, in: zone.id, installed: features.installedApps,
                                 openRanks: ranks) }
            return true
        }
        return List(selection: $selectedApp) {
            ForEach(Array(rows.enumerated()), id: \.element) { position, identifier in
                DropRow(onDrop: { drop($0, before: position) }) {
                    appRow(identifier, names: names)
                        .draggable(identifier)
                }
                .tag(identifier)
            }
            if rows.isEmpty {
                Text("No app goes here yet. Use + to add one.")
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
    private func roleColumn(_ role: AppRole, rows: [String], names: [String: InstalledApp],
                            ranks: [String: Int]) -> some View {
        let zone = zone
        func drop(_ items: [String], before destination: Int) -> Bool {
            guard let identifier = items.first else { return false }
            edit { $0.moveAppToColumn(identifier, role: role, before: destination, in: zone.id,
                                      installed: features.installedApps, openRanks: ranks) }
            return true
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(role.title).font(.subheadline.weight(.semibold))
                Text(role.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            List(selection: $selectedApp) {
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
        guard let id = selectedApp, zone.apps.contains(where: { $0.bundleIdentifier == id }) else { return }
        selectedApp = nil
        edit { $0.sortAutomatically(id) }
    }

    // MARK: All Apps

    /// Every app in one table, with its zone and its size, opened most recently first; a search
    /// field over it, and the zone that takes every other app under it. No preview and no zone form.
    private var allAppsPage: some View {
        let names = appNames
        let zones = AppZones(setup: model.setup)
        let rows = model.allAppIdentifiers(installed: features.installedApps).compactMap { identifier in
            let display = AppDisplay.name(for: identifier, installed: names)
            return allAppsQuery.isEmpty || display.name.localizedCaseInsensitiveContains(allAppsQuery)
                ? (identifier, display) : nil
        }
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("All Apps").font(.headline)
                    Text("The zone and the size of each app, most recently used first.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    TextField("Search", text: $allAppsQuery)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }
                List {
                    ForEach(rows, id: \.0) { identifier, display in
                        let info = names[identifier.lowercased()]?.info
                        let zoneID = zones.zone(for: info ?? AppInfo(bundleIdentifier: identifier, category: nil,
                                                                     isBrowser: false))
                        ZoneAppRow(identifier: identifier, name: display.name, isInstalled: display.isInstalled,
                                   size: model.shownSize(of: identifier, in: zoneID, info: info),
                                   setSize: { size in edit { $0.chooseAppSize(size, for: identifier, in: zoneID, info: info) } },
                                   zone: (current: zoneID, all: model.setup.zones,
                                          choose: { target in edit { $0.setZone(target, for: identifier, info: info) } }))
                    }
                    if rows.isEmpty {
                        Text("No app found.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .frame(maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Everything else goes to:")
                        Picker("Everything else goes to", selection: Binding(get: { model.catchAllID },
                                                                             set: { id in edit { $0.setCatchAll(id) } })) {
                            ForEach(model.setup.zones) { Text($0.name).tag($0.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    Text("Apps that no zone takes go here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            Divider()
            buttonBar
        }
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

/// The nine places as a 3 × 3 grid of round buttons.
private struct PlaceGrid: View {
    let selected: ZoneAnchor
    let choose: (ZoneAnchor) -> Void

    var body: some View {
        DotGrid(items: ZoneAnchor.gridOrder.map { Optional($0) }, selected: selected, title: \.title, choose: choose)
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

/// A small screen with the zone's room and place, beside its name in the list.
private struct PlaceGlyph: View {
    let anchor: ZoneAnchor
    let room: ZoneRoom

    var body: some View {
        let size = CGSize(width: 18, height: 12)
        let rect: CGRect = {
            let whole = CGRect(origin: .zero, size: size)
            return room.rect(in: whole)
        }()
        let dot: CGFloat = 4
        let x: CGFloat = switch anchor {
        case .topLeft, .left, .bottomLeft: rect.minX + 1
        case .top, .middle, .bottom: rect.midX - dot / 2
        case .topRight, .right, .bottomRight: rect.maxX - dot - 1
        }
        let y: CGFloat = switch anchor {
        case .topLeft, .top, .topRight: rect.minY + 1
        case .left, .middle, .right: rect.midY - dot / 2
        case .bottomLeft, .bottom, .bottomRight: rect.maxY - dot - 1
        }
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2).strokeBorder(Color.secondary.opacity(0.7), lineWidth: 1)
            Rectangle().fill(Color.secondary.opacity(0.18)).frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
            RoundedRectangle(cornerRadius: 1).fill(Color.primary.opacity(0.75)).frame(width: dot, height: dot)
                .offset(x: x, y: y)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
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

/// A slider that snaps to named steps, with the name of the current step beside it in place of a
/// number. It works on the number of the step: the caller turns that into the stored value.
private struct StepSlider: View {
    static var nameWidth: CGFloat { 72 }
    let label: String
    let count: Int
    let index: Int
    let title: (Int) -> String
    let choose: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: Binding(get: { Double(index) },
                                  set: { value in
                                      let step = min(max(Int(value.rounded()), 0), count - 1)
                                      if step != index { choose(step) }
                                  }),
                   in: 0...Double(count - 1), step: 1)
                .labelsHidden()
                .accessibilityLabel(label)
                .accessibilityValue(title(index))
            Text(title(index))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: Self.nameWidth, alignment: .leading)
        }
    }
}

/// A `StepSlider` for a stored `Double`: a value between two steps shows as the nearest step, and
/// a move stores the value of the new step (`NamedSteps`).
private struct NamedStepSlider: View {
    let label: String
    let steps: NamedSteps
    let value: Double
    let change: (Double) -> Void

    var body: some View {
        StepSlider(label: label, count: steps.steps.count, index: steps.nearestIndex(to: value),
                   title: { steps.steps[$0].name }) { change(steps.steps[$0].value) }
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

/// A zone in the list on the left that takes a drop of app rows, with the accent colour behind it
/// while a drag is over it.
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
