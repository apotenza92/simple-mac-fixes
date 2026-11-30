import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window's content: the list of zones, the form for the chosen zone, a live preview
/// from the real planner and the zone's apps. Every change goes through `ZoneEditorModel` and is
/// saved at once (`FeatureController.arrangeSetup`). System controls and colours only, so it
/// reads in light and dark mode.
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

    init(features: FeatureController, defaults: UserDefaults = .standard) {
        self.features = features
        self.defaults = defaults
        _model = State(initialValue: ZoneEditorModel(
            setup: features.arrangeSetup,
            selectedID: defaults.string(forKey: ZoneEditorWindowController.zoneKey)))
    }

    private var zone: Zone { model.selectedZone }

    var body: some View {
        HStack(spacing: 0) {
            zoneList
                .frame(width: 190)
            Divider()
            zoneForm
                .frame(width: 340)
            Divider()
            rightColumn
                .frame(maxWidth: .infinity)
        }
        .frame(minWidth: ZoneEditorWindowController.leastSize.width,
               minHeight: ZoneEditorWindowController.leastSize.height)
        // A change from outside, such as Reset Settings, shows here too.
        .onReceive(features.objectWillChange) { _ in
            DispatchQueue.main.async { syncFromSettings() }
        }
        .onAppear { syncFromSettings() }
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

    private func syncFromSettings() {
        let current = features.arrangeSetup
        if current != model.setup { model.replace(with: current) }
    }

    // MARK: Zone list

    private var zoneList: some View {
        VStack(spacing: 0) {
            List(selection: Binding(get: { model.selectedID as String? },
                                    set: { id in if let id { edit { $0.select(id) } } })) {
                ForEach(model.setup.zones) { zone in
                    Label {
                        Text(zone.name).lineLimit(1)
                    } icon: {
                        PlaceGlyph(anchor: zone.anchor, room: zone.room)
                    }
                    .tag(zone.id)
                }
                .onMove { source, destination in edit { $0.moveZones(from: source, to: destination) } }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 2) {
                Button { edit { $0.addZone() } } label: { Image(systemName: "plus") }
                    .help("Add a zone")
                    .accessibilityLabel("Add zone")
                Button {
                    let id = model.selectedID
                    deletion = model.deletionNote(for: id).map { (id, $0) }
                } label: { Image(systemName: "minus") }
                    .help("Delete the chosen zone")
                    .accessibilityLabel("Delete zone")
                    .disabled(!model.canDeleteZone)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            Text("Zones lower in the list come in front.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
    }

    // MARK: The form

    private var zoneForm: some View {
        let zone = zone
        let form = VStack(alignment: .leading, spacing: 8) {
            FormRow("Name") {
                NameField(name: zone.name, zoneID: zone.id) { id, name in edit { $0.rename(id: id, to: name) } }
            }
            FormRow("Place", alignment: .top) {
                PlaceGrid(selected: zone.anchor) { anchor in edit { $0.setAnchor(anchor, for: zone.id) } }
            }
            FormRow("Room") {
                Picker("Room", selection: Binding(get: { zone.room },
                                                  set: { room in edit { $0.setRoom(room, for: zone.id) } })) {
                    ForEach(ZoneRoom.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
            }
            Divider().padding(.vertical, 2)
            FormRow("Layout", note: zone.layout.kind.detail) {
                Picker("Layout", selection: Binding(get: { zone.layout.kind },
                                                    set: { kind in edit { $0.setLayout(kind, for: zone.id) } })) {
                    ForEach(ZoneLayoutKind.allCases.filter { $0.isAvailable(at: zone.anchor) }, id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
                .labelsHidden()
            }
            if case .mainAndAround(let values) = zone.layout {
                FormRow("Cover", note: "How much the other windows cover the main ones") {
                    ShareSlider(value: values.overlap, range: MainAndAround.overlapRange) { value in
                        edit { $0.setCover(value, for: zone.id) }
                    }
                }
                FormRow("Size", note: "How large the other windows can be") {
                    ShareSlider(value: values.aroundShare, range: MainAndAround.aroundShareRange) { value in
                        edit { $0.setSize(value, for: zone.id) }
                    }
                }
            }
            FormRow("Spacing") {
                Picker("Spacing", selection: Binding(get: { zone.spacing },
                                                     set: { spacing in edit { $0.setSpacing(spacing, for: zone.id) } })) {
                    ForEach(ZoneSpacing.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
            }
            FormRow("Keep in reach",
                    note: "A part of these windows always shows, also when other zones are in front.") {
                Toggle("Keep in reach", isOn: Binding(get: { zone.keepsInReach },
                                                      set: { keeps in edit { $0.setKeepsInReach(keeps, for: zone.id) } }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            FormRow("Size for other apps") {
                Picker("Size for other apps", selection: Binding(get: { zone.otherAppsSize },
                                                                 set: { size in edit { $0.setOtherAppsSize(size, for: zone.id) } })) {
                    ForEach(ZoneWindowSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .help("The size of a window from an app that has no size of its own")
            }
        }
        .padding(16)
        // Only the zone with the most rows (Main and around) can be taller than the window.
        return ScrollView { form }
            .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Preview, apps and buttons

    private var thisScreenSize: CGSize? {
        NSScreen.screens.first?.visibleFrame.size
    }

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Preview").font(.headline)
                Spacer()
                Picker("Screen", selection: $screen) {
                    ForEach(ZonePreviewScreen.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            ZonePreview(setup: model.setup, screen: screen.area(thisScreen: thisScreenSize),
                        selected: model.selectedID) { id in edit { $0.select(id) } }
                .frame(maxHeight: 210)
            Text("Apps").font(.headline)
            appsTable
            HStack {
                Button("Restore Defaults…") { confirmsRestore = true }
                Spacer()
                Button("Arrange Now") { features.arrangeWindows(fromSettings: true) }
            }
        }
        .padding(16)
    }

    private var appNames: [String: InstalledApp] {
        Dictionary(features.installedApps.map { ($0.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var appsTable: some View {
        let zone = zone
        let names = appNames
        let automatic = model.automaticApps(in: zone.id, installed: features.installedApps)
        let others = model.setup.zones.filter { $0.id != zone.id }
        return VStack(spacing: 0) {
            List(selection: $selectedApp) {
            ForEach(zone.apps, id: \.bundleIdentifier) { app in
                    let display = AppDisplay.name(for: app.bundleIdentifier, installed: names)
                    ZoneAppRow(identifier: app.bundleIdentifier, name: display.name,
                               isInstalled: display.isInstalled, isListed: true,
                               role: app.role, shape: app.shape,
                               showsRole: zone.layout.kind == .mainAndAround, otherZones: others,
                               setRole: { role in edit { $0.setRole(role, for: app.bundleIdentifier, in: zone.id) } },
                               setShape: { shape in edit { $0.setShape(shape, for: app.bundleIdentifier, in: zone.id) } },
                               moveTo: { target in edit { $0.moveApp(app.bundleIdentifier, to: target) } },
                               sortAutomatically: { edit { $0.sortAutomatically(app.bundleIdentifier) } })
                        .tag(app.bundleIdentifier)
                }
                .onMove { source, destination in edit { $0.moveApps(in: zone.id, from: source, to: destination) } }
                // An automatic app dragged in between the listed apps is listed there.
                .onInsert(of: [.plainText]) { offset, providers in
                    guard let provider = providers.first else { return }
                    _ = provider.loadObject(ofClass: NSString.self) { item, _ in
                        guard let identifier = item as? String else { return }
                        DispatchQueue.main.async { edit { $0.addApp(identifier, to: zone.id, at: offset) } }
                    }
                }
                if zone.apps.isEmpty {
                    Text("No app is listed here. Drag one in from below, or use +.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if !automatic.isEmpty {
                    Text("Sorted here by themselves")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                    ForEach(automatic) { app in
                        ZoneAppRow(identifier: app.id, name: app.name, isInstalled: true, isListed: false,
                                   role: nil, shape: nil,
                                   showsRole: zone.layout.kind == .mainAndAround, otherZones: others,
                                   // A role or a size lists the app in this zone.
                                   setRole: { role in edit { $0.addApp(app.id, to: zone.id); $0.setRole(role, for: app.id, in: zone.id) } },
                                   setShape: { shape in edit { $0.addApp(app.id, to: zone.id); $0.setShape(shape, for: app.id, in: zone.id) } },
                                   moveTo: { target in edit { $0.moveApp(app.id, to: target) } },
                                   sortAutomatically: nil)
                            .onDrag { NSItemProvider(object: app.id as NSString) }
                    }
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            .frame(minHeight: 110)
            .onDeleteCommand(perform: sortSelectedApp)
            HStack(spacing: 2) {
                Button { showsAddApp = true } label: { Image(systemName: "plus") }
                    .help("List an app in this zone")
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
                    .accessibilityLabel("Sort app automatically")
                    .disabled(selectedApp == nil || !zone.apps.contains { $0.bundleIdentifier == selectedApp })
                Spacer()
                Text("Drag a listed app to change the order.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
        }
    }

    private func sortSelectedApp() {
        guard let id = selectedApp, zone.apps.contains(where: { $0.bundleIdentifier == id }) else { return }
        selectedApp = nil
        edit { $0.sortAutomatically(id) }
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

/// The nine places as a 3 × 3 grid of round buttons.
private struct PlaceGrid: View {
    let selected: ZoneAnchor
    let choose: (ZoneAnchor) -> Void

    var body: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let anchor = ZoneAnchor.gridOrder[row * 3 + column]
                        let isSelected = anchor == selected
                        Button { choose(anchor) } label: {
                            Circle()
                                .fill(isSelected ? Color.accentColor : Color.clear)
                                .overlay { Circle().strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.7), lineWidth: 1) }
                                .frame(width: 12, height: 12)
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(anchor.title)
                        .accessibilityLabel(anchor.title)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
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
    static var labelWidth: CGFloat { 104 }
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
            HStack(alignment: alignment, spacing: 10) {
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
                    .padding(.leading, Self.labelWidth + 10)
            }
        }
    }
}

/// A slider for a share, with its value as a percentage.
private struct ShareSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let change: (Double) -> Void

    var body: some View {
        HStack {
            Slider(value: Binding(get: { value }, set: change), in: range)
            Text("\(Int((value * 100).rounded())) %")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

/// One app of the zone: its icon and name, its role (Main and around only), its size and a menu.
/// A listed app has Sort Automatically. An app that sorts here by itself shows in secondary
/// text with "Automatic": a role or a size lists it here. Every row has Move to.
private struct ZoneAppRow: View {
    let identifier: String
    let name: String
    let isInstalled: Bool
    let isListed: Bool
    let role: AppRole?
    let shape: AppShape?
    let showsRole: Bool
    let otherZones: [Zone]
    let setRole: (AppRole?) -> Void
    let setShape: (AppShape?) -> Void
    let moveTo: (Zone.ID) -> Void
    let sortAutomatically: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppDisplay.icon(for: identifier)).resizable().frame(width: 20, height: 20)
                .opacity(isListed ? 1 : 0.75)
            Text(name)
                .lineLimit(1).truncationMode(.tail)
                .foregroundStyle(isListed ? .primary : .secondary)
            if !isInstalled {
                Text("Not installed").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if isListed {
                if showsRole {
                    Picker("Role", selection: Binding(get: { role }, set: setRole)) {
                        Text("Main").tag(AppRole?.some(.main))
                        Text("Around").tag(AppRole?.some(.around))
                        Divider()
                        Text("Automatic").tag(AppRole?.none)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                    .help("Main apps stack in the centre. Around apps sit on its corners and sides.")
                }
                Picker("Size", selection: Binding(get: { shape }, set: setShape)) {
                    Text("Automatic size").tag(AppShape?.none)
                    Divider()
                    ForEach(AppShape.allCases, id: \.self) { Text($0.title).tag(AppShape?.some($0)) }
                }
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .help("The size and shape of this app's windows")
            } else {
                Text("Automatic")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    .lineLimit(1)
                    .fixedSize()
                    .help("This app comes here by itself. Choose a role or a size from the menu to list it.")
            }
            Menu { actions } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Move this app to another zone")
                .accessibilityLabel("Actions for \(name)")
        }
        .contextMenu { actions }
    }

    @ViewBuilder
    private var actions: some View {
        Menu("Move to") {
            ForEach(otherZones) { zone in
                Button(zone.name) { moveTo(zone.id) }
            }
        }
        if let sortAutomatically {
            Divider()
            Button("Sort Automatically", action: sortAutomatically)
        } else {
            // An app that sorts here by itself: a role or a size lists it in this zone.
            Divider()
            if showsRole {
                Menu("Role") {
                    Button("Main") { setRole(.main) }
                    Button("Around") { setRole(.around) }
                }
            }
            Menu("Size") {
                ForEach(AppShape.allCases, id: \.self) { shape in
                    Button(shape.title) { setShape(shape) }
                }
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
