import AppKit
import ArrangeWindowsFeature
import Combine

/// Whether the menu bar icon is shown. With it hidden, opening the app again shows Settings.
@MainActor
final class MenuBarIconSetting: ObservableObject {
    private static let key = "showMenuBarIcon"
    private let defaults: UserDefaults

    @Published var isShown: Bool {
        didSet { defaults.set(isShown, forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.key: true])
        isShown = defaults.bool(forKey: Self.key)
    }
}

/// The menu holds Arrange Windows, Maximize All Windows, Settings and Quit, then the open apps;
/// every other setting is in the Settings window. Each open app has a submenu with its size and
/// its zone (the owner's request of 2 December 2026: a size for an app with no visit to the zone
/// editor), made each time the menu opens. The apps are by name, under the buttons (the owner's
/// request of 4 December 2026: the app in use first, above Settings and Quit, was hard to use).
@MainActor
final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let openSettings: () -> Void
    private let arrangeWindows: () -> Void
    private let maximizeAllWindows: () -> Void
    private var observation: AnyCancellable?
    private let features: FeatureController
    /// The items of the open apps, taken out and made again each time the menu opens.
    private var appItems: [NSMenuItem] = []
    /// Each app's facts, read from its bundle once, and the browsers, read every 5 minutes.
    private var infos: [String: AppInfo] = [:]
    private var browsers: (read: Date, ids: Set<String>)?

    init(icon: MenuBarIconSetting, features: FeatureController, openSettings: @escaping () -> Void, arrangeWindows: @escaping () -> Void,
         maximizeAllWindows: @escaping () -> Void) {
        self.openSettings = openSettings
        self.features = features
        self.arrangeWindows = arrangeWindows
        self.maximizeAllWindows = maximizeAllWindows
        super.init()
        let menu = NSMenu()
        let arrangeItem = action("Arrange Windows", #selector(arrange), key: "a")
        // Shows the shortcut that works in every app (`GlobalHotKey`).
        arrangeItem.keyEquivalentModifierMask = [.control, .option, .shift, .command]
        menu.addItem(arrangeItem)
        menu.addItem(action("Maximize All Windows", #selector(maximizeAll), key: ""))
        menu.addItem(.separator())
        menu.addItem(action("Settings…", #selector(showSettings), key: ","))
        menu.addItem(action("Quit \(AppIdentity.name)", #selector(quit), key: "q"))
        menu.delegate = self
        statusItem.menu = menu
        if let button = statusItem.button {
            button.image = AppIdentity.menuImage
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel(AppIdentity.name)
            button.toolTip = AppIdentity.name
        }
        observation = icon.$isShown.sink { [weak self] in self?.statusItem.isVisible = $0 }
    }

    private func action(_ title: String, _ selector: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    /// One choice in an app's submenu.
    private final class Choice: NSObject {
        let app: String
        let info: AppInfo
        var size: ZoneWindowSize?
        var zone: Zone.ID?
        var role: AppRole?

        init(app: String, info: AppInfo, size: ZoneWindowSize? = nil, zone: Zone.ID? = nil) {
            self.app = app
            self.info = info
            self.size = size
            self.zone = zone
        }
    }

    private func info(for app: OpenApp) -> AppInfo {
        if let known = infos[app.id] { return known }
        if browsers.map({ Date().timeIntervalSince($0.read) > 300 }) ?? true {
            browsers = (Date(), WindowArranger.browsers())
        }
        let info = AppInfo(bundleURL: app.url, bundleIdentifier: app.id, browsers: browsers?.ids ?? [])
        infos[app.id] = info
        return info
    }

    /// One open app.
    private struct OpenApp {
        let id: String
        let name: String
        let url: URL?
        let icon: NSImage?
    }

    /// The open apps that show in the Dock, once each, by name.
    private func openApps() -> [OpenApp] {
        let own = Bundle.main.bundleIdentifier
        var apps: [String: OpenApp] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isTerminated && app.bundleIdentifier != own {
            guard let id = app.bundleIdentifier, apps[id.lowercased()] == nil else { continue }
            apps[id.lowercased()] = OpenApp(id: id, name: Self.plain(app.localizedName ?? id), url: app.bundleURL, icon: app.icon)
        }
        return apps.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The name without invisible marks: WhatsApp's starts with a left-to-right mark, which
    /// sorted it last.
    private static func plain(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.filter { $0.properties.generalCategory != .format }))
    }

    private func appItem(_ app: OpenApp, setup: ArrangeSetup, model: ZoneEditorModel) -> NSMenuItem {
        let id = app.id
        let info = info(for: app)
        let zone = AppZones.zone(for: info, in: setup)
        let size = model.shownSize(of: id, in: zone, info: info)
        let item = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
        if let icon = app.icon?.copy() as? NSImage {
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
            // macOS 27 hides menu item images unless an item asks to show its own
            // (`preferredImageVisibility` = visible). Set by name, so older SDKs build it too.
            if item.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) {
                item.setValue(1, forKey: "preferredImageVisibility")
            }
        }
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Size"))
        for choice in ZoneWindowSize.allCases {
            let entry = action(choice.title, #selector(chooseSize(_:)), key: "")
            entry.representedObject = Choice(app: id, info: info, size: choice)
            entry.state = choice == size ? .on : .off
            menu.addItem(entry)
        }
        // Width and height swapped, for a tall window (the owner's request: in place of a Tall size).
        let flip = action("Flip Width and Height", #selector(chooseFlipped(_:)), key: "")
        flip.representedObject = Choice(app: id, info: info)
        flip.state = model.shownFlipped(of: id, in: zone, info: info) ? .on : .off
        menu.addItem(flip)
        menu.addItem(.sectionHeader(title: "Zone"))
        for choice in setup.zones {
            let entry = action(choice.name, #selector(chooseZone(_:)), key: "")
            entry.representedObject = Choice(app: id, info: info, zone: choice.id)
            entry.state = choice.id == zone ? .on : .off
            menu.addItem(entry)
        }
        // Boat or oar, where the app's zone has them (the owner's request).
        if setup.zone(id: zone)?.layout.kind == .mainAndAround {
            let current = model.role(of: id, in: zone, info: info)
            menu.addItem(.sectionHeader(title: "Boat or oar"))
            for (role, title) in [(AppRole.main, "Boat"), (AppRole.around, "Oar")] {
                let entry = action(title, #selector(chooseRole(_:)), key: "")
                let choice = Choice(app: id, info: info)
                choice.role = role
                entry.representedObject = choice
                entry.state = role == current ? .on : .off
                menu.addItem(entry)
            }
        }
        item.submenu = menu
        return item
    }

    @objc private func chooseSize(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, let size = choice.size else { return }
        features.chooseSize(size, forApp: choice.app, info: choice.info)
    }

    @objc private func chooseFlipped(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice else { return }
        features.chooseFlipped(sender.state != .on, forApp: choice.app, info: choice.info)
    }

    @objc private func chooseRole(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, let role = choice.role else { return }
        features.chooseRole(role, forApp: choice.app, info: choice.info)
    }

    @objc private func chooseZone(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, let zone = choice.zone else { return }
        features.moveApp(choice.app, toZone: zone)
    }

    @objc private func arrange() { arrangeWindows() }
    @objc private func maximizeAll() { maximizeAllWindows() }
    @objc private func showSettings() { openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}

extension MenuBarController: NSMenuDelegate {
    /// The open apps go at the end, under the buttons, each with its size and its zone as they are now.
    func menuNeedsUpdate(_ menu: NSMenu) {
        appItems.forEach(menu.removeItem)
        let setup = features.arrangeSetup
        let model = ZoneEditorModel(setup: setup, selectedID: nil)
        var items = openApps().map { appItem($0, setup: setup, model: model) }
        if !items.isEmpty {
            items.insert(.sectionHeader(title: "Open Apps"), at: 0)
            items.insert(.separator(), at: 0)
        }
        items.forEach(menu.addItem)
        appItems = items
    }
}
