import AppKit
import ArrangeWindowsFeature
import KeyboardControlFeature
import SimpleMacFixesCore
import SwiftUI

/// The tabs along the top of Settings, as in the system's own apps. The toolbar sizes each
/// tab to its label, so every label is one short word and the tabs come out evenly spaced.
/// Each tab is wide, with two columns, so no tab gets tall (the user's request: the Windows
/// tab was too tall). Every fix is on the tab of the thing it changes; there is no tab of
/// general fixes (the user's request of 4 December 2026). Zones is the zone editor itself.
enum SettingsTab: String, CaseIterable {
    case general, windows, zones, dock, keyboard, mouse, shortcuts

    var title: String {
        switch self {
        case .general: "General"
        case .windows: "Windows"
        case .zones: "Zones"
        case .dock: "Dock"
        case .keyboard: "Keyboard"
        case .mouse: "Mouse"
        case .shortcuts: "Shortcuts"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .windows: "macwindow.on.rectangle"
        case .zones: "rectangle.3.group"
        case .dock: "dock.rectangle"
        case .keyboard: "keyboard"
        case .mouse: "computermouse"
        case .shortcuts: "command"
        }
    }

    /// Mouse has one column across the whole width; the zone editor has its own layout.
    var isSingleColumn: Bool { self == .mouse }

    /// The fixes on this tab, in the catalog's order.
    var features: [Feature] { Feature.allCases.filter { $0.settingsTab == self } }
}

/// A group of fixes with a name, shown as one section.
enum FixGroup: CaseIterable {
    case maximize, spaces, dockClicks, dockSize, finder, mouse, hyper

    var title: String {
        switch self {
        case .maximize: "Maximize"
        case .spaces: "Spaces"
        case .dockClicks: "Windows and folders"
        case .dockSize: "Size and speed"
        case .finder: "Finder"
        case .mouse: "Scroll wheel"
        case .hyper: "Hyper key"
        }
    }

    /// The line under the section's name.
    var detail: String {
        switch self {
        case .maximize: "How a window fills the screen from its green button or title bar."
        case .spaces: "Faster ways to move between your spaces."
        case .dockClicks: "What the Dock shows when you point at an app or click a folder."
        case .dockSize: "How big the Dock is and how fast it comes and goes."
        case .finder: "Moving files with the keyboard."
        case .mouse: "How a mouse wheel scrolls."
        case .hyper: "One key for your own shortcuts."
        }
    }

    var features: [Feature] { Feature.allCases.filter { $0.group == self } }
}

extension Feature {
    /// Every fix is in one group; a new fix does not build until it has one.
    var group: FixGroup {
        switch self {
        case .finderCut: .finder
        case .mouseScrollReversal: .mouse
        case .greenButtonMaximize: .maximize
        case .instantSpaces, .desktopShortcuts: .spaces
        case .dockWindowPreviews, .dockFolderFinder: .dockClicks
        case .fitDock, .instantDock: .dockSize
        case .hyperKey: .hyper
        }
    }

    var settingsTab: SettingsTab {
        switch group {
        case .maximize, .spaces: .windows
        case .dockClicks, .dockSize: .dock
        // Cut and paste is a key in Finder, so it is with the other keys.
        case .finder: .keyboard
        case .mouse: .mouse
        case .hyper: .shortcuts
        }
    }
}

/// One tab of Settings. Every setting lives in Settings; the menu bar icon only opens
/// this window or quits.
struct SettingsView: View {
    let tab: SettingsTab
    @ObservedObject var model: AppModel
    @ObservedObject var features: FeatureController
    @ObservedObject var menuBarIcon: MenuBarIconSetting
    @ObservedObject var launchAtLogin: LaunchAtLoginController
    @ObservedObject var updates: UpdateManager
    @ObservedObject var audio: AudioController
    @ObservedObject var brightness: DDCController
    @ObservedObject var displayConnections: DisplayConnectionController
    /// The tab that shows, so the zone editor reads the open windows only while it shows.
    @ObservedObject var selection: SettingsSelection
    @State private var confirmsReset = false

    /// The width of each of a tab's two columns.
    static let columnWidth: CGFloat = 460

    var body: some View {
        if tab == .zones {
            ZoneEditorView(features: features, isShown: selection.tab == .zones)
        } else {
            HStack(alignment: .top, spacing: 0) {
                if tab.isSingleColumn {
                    column(width: Self.columnWidth * 2) { left }
                } else {
                    column { left }
                    column { right }
                }
            }
            // Fills the window, which takes the tab's height; the content stays at the top while
            // the window grows or shrinks.
            .frame(width: Self.columnWidth * 2)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func column<Content: View>(width: CGFloat = SettingsView.columnWidth,
                                       @ViewBuilder _ content: () -> Content) -> some View {
        Form { content() }
            .formStyle(.grouped)
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var left: some View {
        switch tab {
        case .general: general
        case .windows: fixes(.maximize)
        case .zones: EmptyView()
        case .dock: fixes(.dockClicks)
        case .keyboard:
            volume
            fixes(.finder)
        case .mouse: fixes(.mouse)
        case .shortcuts:
            fixes(.hyper)
            hyperAppKeys
        }
    }

    @ViewBuilder
    private var right: some View {
        switch tab {
        case .general: permissions
        case .windows: fixes(.spaces)
        case .zones, .mouse: EmptyView()
        case .dock: fixes(.dockSize)
        case .keyboard: brightnessSection
        case .shortcuts: hyperTextKeys
        }
    }

    @ViewBuilder
    private func fixes(_ group: FixGroup) -> some View {
        Section {
            ForEach(group.features) { feature in
                Group {
                    Toggle(isOn: Binding(
                        get: { features.isEnabled(feature) },
                        set: { features.setEnabled(feature, $0) }
                    )) {
                        Text(feature.title)
                        // Inside the switch's own row, so the shortcuts stay with it.
                        if feature.shortcuts.isEmpty {
                            Text(feature.detail)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(feature.detail)
                                ShortcutList(shortcuts: feature.shortcuts)
                            }
                        }
                    }
                }
                // A fix that needs another sits under it, and waits while that's off.
                .padding(.leading, feature.parent == nil ? 0 : 20)
                .disabled(feature.parent.map { !features.isActive($0) } ?? false)
                if feature == .greenButtonMaximize {
                    Picker(selection: Binding(
                        get: { features.maximizeGap },
                        set: { features.maximizeGap = $0 }
                    )) {
                        ForEach(MaximizeGap.allCases, id: \.self) { gap in
                            Text(gap.title).tag(gap)
                        }
                    } label: {
                        Text("Gap around the window")
                        Text("Leaves space between a maximized window and the edges of the screen.")
                    }
                    .padding(.leading, 20)
                    .disabled(!features.isActive(.greenButtonMaximize))
                }
                if feature == .fitDock {
                    dockMinimumSizePicker
                    dockMagnificationPicker
                }
                if isLastInArea(feature, of: group) {
                    conflictNote(for: feature.conflictArea,
                                 active: Feature.allCases.contains { $0.conflictArea == feature.conflictArea && features.isActive($0) })
                }
            }
        } header: {
            heading(group.title, group.detail)
        }
    }

    /// The smallest size Fit the Dock gives the Dock: each size the Dock snaps to, 48 by default.
    private var dockMinimumSizePicker: some View {
        Picker(selection: Binding(
            get: { features.dockMinimumSize },
            set: { features.dockMinimumSize = $0 }
        )) {
            ForEach(FitDockFeature.tileSizes, id: \.self) { size in
                Text("\(Int(size))").tag(size)
            }
        } label: {
            Text("Smallest size")
            Text("The dock will not get smaller than this.")
        }
        .padding(.leading, 20)
        .disabled(!features.isActive(.fitDock))
    }

    /// 1 is Off; the largest choice depends on the Dock's size, since the Dock can grow an
    /// icon to 128 points at most.
    private var dockMagnificationPicker: some View {
        let choices = FitDockFeature.magnificationChoices(tileSize: FitDockFeature.currentTileSize() ?? 48)
        let shown = min(features.dockMagnification, choices.last ?? 1)
        return Picker(selection: Binding(
            get: { choices.min { abs($0 - shown) < abs($1 - shown) } ?? 1 },
            set: { features.dockMagnification = $0 }
        )) {
            ForEach(choices, id: \.self) { factor in
                Text(factor <= 1 ? "Off" : String(format: "%.1f×", factor)).tag(factor)
            }
        } label: {
            Text("Magnification")
            Text("How much the icon under the pointer grows, as a multiple of the Dock's size.")
        }
        .padding(.leading, 20)
        .disabled(!features.isActive(.fitDock))
    }

    @ViewBuilder
    private var volume: some View {
        Section {
            Toggle(isOn: $audio.isEnabled) {
                Text("Volume keys")
                Text("The volume keys also work with speakers and audio devices that usually ignore them.")
            }
            LabeledContent(audio.isEnabled ? (audio.deviceName ?? "Audio Output") : "Volume keys off") {
                levelSlider(value: audio.level.isMuted ? 0 : audio.level.percent,
                            leading: "speaker.fill", trailing: "speaker.wave.3.fill") { audio.setVolume($0) }
                    .disabled(!audio.isEnabled || !audio.canAdjustVolume)
            }
        } header: {
            heading("Volume", "How loud your Mac plays, from the volume keys or the slider.")
        }
    }

    @ViewBuilder
    private var brightnessSection: some View {
        Section {
            Toggle(isOn: $brightness.isEnabled) {
                Text("Brightness keys")
                Text("The brightness keys also work with external monitors.")
            }
            if brightness.displays.count > 1 {
                Toggle(isOn: $brightness.isLinked) {
                    Text("Link brightness")
                    Text("Change the brightness of all screens together.")
                }
                    .disabled(!brightness.isEnabled)
            }
            ForEach(displays, id: \.id) { display in
                let level = brightness.displays.first { $0.id == display.id }
                LabeledContent {
                    levelSlider(value: level?.percent ?? 100, leading: "sun.min.fill", trailing: "sun.max.fill") {
                        brightness.set($0, for: display.id)
                    }
                    .disabled(!display.isEnabled || !brightness.isEnabled || level?.canAdjust != true)
                } label: {
                    if displayConnections.showsCheckboxes && display.physical {
                        Toggle(display.name, isOn: Binding(
                            get: { display.isEnabled },
                            set: { displayConnections.setEnabled($0, for: display.key) }
                        ))
                        .disabled(!display.canToggle || displayConnections.isChanging)
                        .help("Enable or Disable this display.")
                    } else {
                        Text(display.name)
                    }
                }
            }
            if let error = displayConnections.errorMessage {
                Text("Couldn’t change display").foregroundStyle(.secondary).help(error)
            }
            conflictNote(for: .keyboardControl, active: audio.isEnabled || brightness.isEnabled)
        } header: {
            heading("Brightness", "How bright each screen is, from the brightness keys or the sliders.")
        }
    }

    /// A section's name with a line or two about it under it.
    /// The keys that move and delete text under Hyper (`HyperKey`), the user's Karabiner rules.
    private static let textKeys: [(keys: [String], action: String)] = [
        (["⇪", "H J K L"], "Arrow keys"),
        (["⇪", ";"], "Back one word"),
        (["⇪", "'"], "Forward one word"),
        (["⇪", "I"], "Start of the line"),
        (["⇪", "O"], "End of the line"),
        (["⇪", "U"], "Page up"),
        (["⇪", "P"], "Page down"),
        (["⇪", "M"], "Delete"),
        (["⇪", "N"], "Delete one word"),
        (["⇪", ","], "Delete forward"),
        (["⇪", "."], "Delete one word forward"),
        (["⇪", "Delete"], "Delete forward"),
        (["⇪", "Space"], "Return"),
    ]

    /// The keys that open apps under Hyper (`HyperKey.appKeys`), the user's Raycast hotkeys.
    private var hyperAppKeys: some View {
        Section {
            ShortcutList(shortcuts: HyperKey.appKeys.map { ($0.shift ? ["⇪", "⇧", $0.key] : ["⇪", $0.key], $0.app.name) },
                         keyNames: features.hyperKeyHidesAppInFront
                             ? "Brings the app forward, or opens it when it is not open. When the app is in front, the key hides it."
                             : "Brings the app forward, or opens it when it is not open.")
                .disabled(!features.isActive(.hyperKey))
            Toggle(isOn: Binding(get: { features.hyperKeyHidesAppInFront },
                                 set: { features.hyperKeyHidesAppInFront = $0 })) {
                Text("Hide the app when it is in front")
                Text("Press the key again to hide the app. Press it once more to show it.")
            }
            .disabled(!features.isActive(.hyperKey))
        } header: {
            heading("Opening apps", "Keys that work with Caps Lock held, in any app.")
        }
    }

    private var hyperTextKeys: some View {
        Section {
            ShortcutList(shortcuts: Self.textKeys, keyNames: "Hold Shift too with the keys that move, to select as you move.")
                .disabled(!features.isActive(.hyperKey))
        } header: {
            heading("Moving and deleting text", "Keys that work with Caps Lock held, in any app.")
        }
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.callout)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var general: some View {
        Section {
            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }
            ))
            if let error = launchAtLogin.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
            Toggle(isOn: $menuBarIcon.isShown) {
                Text("Show in menu bar")
                if !menuBarIcon.isShown {
                    Text("To return to Settings, open \(AppIdentity.name) again.")
                }
            }
        } header: {
            heading("General", "How \(AppIdentity.name) starts and where it shows.")
        }

        Section {
            if updates.isAvailable {
                Picker("Check for updates", selection: Binding(
                    get: { updates.schedule },
                    set: { updates.setSchedule($0) }
                )) {
                    ForEach(UpdateCheckSchedule.allCases, id: \.self) { schedule in
                        Text(schedule.title).tag(schedule)
                    }
                }
                Button("Check Now…") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
            } else {
                Text("Updates are available in release builds.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            heading("Updates", "\(AppIdentity.name) can look for a new version and install it for you.")
        }

        Section {
            Button("Reset Settings…") { confirmsReset = true }
        }
        .alert("Reset all settings?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive, action: resetSettings)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All switches go back to how they were when you first installed \(AppIdentity.name). "
                 + "Launch at login, your screens and permissions stay as they are.")
        }
    }

    @ViewBuilder
    private var permissions: some View {
        Section {
            PermissionsView(model: model)
                .padding(.vertical, 4)
        } header: {
            heading("Permissions", "What your Mac must allow for the fixes to work. Open Settings takes you to the place to allow it.")
        }
    }

    /// Back to how a new install starts. Launch at login is left alone: turning it off
    /// would stop the app from opening at the next login. Screens turned off or on, and
    /// permissions, are not settings of the app.
    private func resetSettings() {
        features.resetToDefaults()
        audio.isEnabled = true
        brightness.isEnabled = true
        brightness.isLinked = false
        menuBarIcon.isShown = true
        updates.resetSchedule()
    }

    private func isLastInArea(_ feature: Feature, of group: FixGroup) -> Bool {
        guard let index = group.features.firstIndex(of: feature) else { return false }
        return group.features.dropFirst(index + 1).first?.conflictArea != feature.conflictArea
    }

    @ViewBuilder
    private func conflictNote(for area: ConflictingApp.Area, active: Bool) -> some View {
        let names = features.conflicts(in: area).map(\.name).joined(separator: " and ")
        if active, !names.isEmpty {
            Label("\(names) is also running. Quit it or turn this off so the same thing isn’t done twice.",
                  systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
        }
    }

    /// The online brightness list loses disabled displays; the connection inventory keeps them.
    private var displays: [DisplayConnectionController.Display] {
        displayConnections.displays.isEmpty
            ? brightness.displays.map { .init(id: $0.id, key: "", name: $0.name,
                                              isEnabled: true, canToggle: false, physical: false) }
            : displayConnections.displays
    }

    private func levelSlider(value: Double, leading: String, trailing: String,
                             set: @escaping (Double) -> Void) -> some View {
        Slider(value: Binding(get: { value }, set: set), in: 0...100) {
            EmptyView()
        } minimumValueLabel: {
            Image(systemName: leading).foregroundStyle(.secondary)
        } maximumValueLabel: {
            Image(systemName: trailing).foregroundStyle(.secondary)
        }
        .frame(width: 220)
    }
}

extension SettingsTab {
    var size: CGSize {
        self == .zones ? ZoneEditorView.size : CGSize(width: SettingsView.columnWidth * 2, height: height)
    }

    /// Used only when the tab's content cannot be measured: the window takes the height of
    /// each tab's content as it changes tab (`SettingsTabsController.fittedSize`).
    var height: CGFloat {
        switch self {
        case .general: 420
        case .windows: 420
        case .zones: ZoneEditorView.size.height
        case .dock: 360
        case .keyboard: 360
        case .mouse: 160
        case .shortcuts: 420
        }
    }
}

@MainActor
final class SettingsWindowController {
    private static let tabKey = "settingsTab"
    private let model: AppModel
    private let features: FeatureController
    private let menuBarIcon: MenuBarIconSetting
    private let updates: UpdateManager
    private let selection = SettingsSelection()
    private var window: NSWindow?

    init(model: AppModel, features: FeatureController, menuBarIcon: MenuBarIconSetting, updates: UpdateManager) {
        self.model = model
        self.features = features
        self.menuBarIcon = menuBarIcon
        self.updates = updates
    }

    func show() {
        // Apps installed or removed since Settings last showed.
        features.refreshInstalledApps()
        if window == nil {
            // The system's toolbar tabs, the same control SwiftUI's own Settings window uses.
            let tabs = SettingsTabsController()
            tabs.tabStyle = .toolbar
            // The new tab shows at once, as in Apple's own Settings windows; only the window's
            // size animates. A crossfade waited for the resize and showed both tabs at once.
            tabs.transitionOptions = [.allowUserInteraction]
            for tab in SettingsTab.allCases {
                let view = SettingsView(tab: tab, model: model, features: features, menuBarIcon: menuBarIcon,
                                        launchAtLogin: model.launchAtLogin, updates: updates,
                                        audio: model.audio, brightness: model.brightness,
                                        displayConnections: model.displayConnections, selection: selection)
                let host = NSHostingController(rootView: view)
                // The window takes each tab's size itself (`SettingsTabsController`).
                host.sizingOptions = []
                // Loaded now, so a tab shows at once the first time it is picked.
                host.view.frame = CGRect(origin: .zero, size: tab.size)
                host.view.layoutSubtreeIfNeeded()
                // The window's title, as in the system's own Settings windows.
                host.title = tab.title
                let item = NSTabViewItem(viewController: host)
                item.label = tab.title
                item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
                item.identifier = tab.rawValue
                tabs.addTabViewItem(item)
            }
            let saved = UserDefaults.standard.string(forKey: Self.tabKey).flatMap(SettingsTab.init(rawValue:))
            tabs.selectedTabViewItemIndex = SettingsTab.allCases.firstIndex(of: saved ?? .general) ?? 0
            selection.tab = saved ?? .general
            tabs.selectionChanged = { [selection] tab in
                selection.tab = tab
                UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey)
            }
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            let first = saved ?? .general
            let firstItem = tabs.tabViewItems[SettingsTab.allCases.firstIndex(of: first) ?? 0]
            window.setContentSize(SettingsTabsController.fittedSize(of: firstItem, tab: first, in: window))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// The tab that shows now.
@MainActor
final class SettingsSelection: ObservableObject {
    @Published var tab: SettingsTab = .general
}

/// Grows or shrinks the window to each tab, and remembers the tab, so Settings opens
/// where it was left.
private final class SettingsTabsController: NSTabViewController {
    var selectionChanged: (SettingsTab) -> Void = { _ in }

    /// The tab control does not resize the window. As in Apple's own Settings windows, the
    /// new tab shows at once and the window grows or shrinks to it at the system's resize
    /// speed, keeping its top in place. `setFrame(_:display:animate:)` blocks until it ends,
    /// so the tab changed only after it; the animator runs alongside. None with Reduce Motion.
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let id = tabViewItem?.identifier as? String, let tab = SettingsTab(rawValue: id) else { return }
        selectionChanged(tab)
        guard let window = view.window, window.isVisible, let tabViewItem else { return }
        let size = Self.fittedSize(of: tabViewItem, tab: tab, in: window)
        let content = window.contentRect(forFrameRect: window.frame)
        let frame = window.frameRect(forContentRect: CGRect(x: content.minX, y: content.maxY - size.height,
                                                            width: size.width, height: size.height))
        guard frame != window.frame else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            window.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = window.animationResizeTime(frame)
            context.allowsImplicitAnimation = true
            window.animator().setFrame(frame, display: true)
        }
    }
}

extension SettingsTabsController {
    /// The tab's content height, so nothing scrolls, up to what fits on the window's screen.
    /// Measured each time, since a note can come or go. `tab.size` when it cannot be measured.
    static func fittedSize(of item: NSTabViewItem, tab: SettingsTab, in window: NSWindow?) -> CGSize {
        // Each column's form scrolls inside its own scroll view, so its fitting size is not its
        // content's height. The scroll view's content has that height; the taller column wins.
        // The zone editor has one fixed size, and lists that scroll inside it.
        guard tab != .zones, let view = item.viewController?.view else { return tab.size }
        view.layoutSubtreeIfNeeded()
        let fitting = Self.scrollViews(in: view).compactMap { scrollView -> CGFloat? in
            guard let document = scrollView.documentView else { return nil }
            return document.frame.height + scrollView.contentInsets.top + scrollView.contentInsets.bottom
                + (view.bounds.height - scrollView.frame.height)
        }.max() ?? 0
        guard fitting > 0 else { return tab.size }
        let toolbar = window.map { $0.frame.height - $0.contentLayoutRect.height } ?? 0
        let room = (window?.screen ?? NSScreen.main).map { $0.visibleFrame.height - toolbar } ?? .greatestFiniteMagnitude
        return CGSize(width: tab.size.width, height: min(fitting.rounded(.up), room))
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        if let scrollView = view as? NSScrollView { return [scrollView] }
        return view.subviews.flatMap { scrollViews(in: $0) }
    }
}

/// Keyboard shortcuts as keycaps beside what they do.
private struct ShortcutList: View {
    let shortcuts: [(keys: [String], action: String)]
    var keyNames = Feature.keyNames

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                ForEach(shortcuts.indices, id: \.self) { index in
                    GridRow {
                        HStack(spacing: 3) {
                            ForEach(shortcuts[index].keys, id: \.self) { key in
                                Text(key)
                                    .font(.callout)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                        }
                        Text(shortcuts[index].action)
                    }
                }
            }
            Text(keyNames)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
