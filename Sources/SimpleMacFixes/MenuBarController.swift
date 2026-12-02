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

/// The menu holds Arrange Windows, Maximize All Windows, the open apps, Settings and Quit; every
/// other setting is in the Settings window. Each open app has a submenu with its size and its
/// zone (the owner's request of 2 December 2026: a size for the app in use with no visit to the
/// Zones window), made each time the menu opens, the app in use first.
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
        menu.addItem(action("Arrange Windows", #selector(arrange), key: ""))
        menu.addItem(action("Maximize All Windows", #selector(maximizeAll), key: ""))
        menu.addItem(.separator())
        menu.addItem(action("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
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

    private func info(for app: NSRunningApplication, id: String) -> AppInfo {
        if let known = infos[id] { return known }
        if browsers.map({ Date().timeIntervalSince($0.read) > 300 }) ?? true {
            browsers = (Date(), WindowArranger.browsers())
        }
        let info = AppInfo(bundleURL: app.bundleURL, bundleIdentifier: id, browsers: browsers?.ids ?? [])
        infos[id] = info
        return info
    }

    /// The open apps that show in the Dock, the app in use first, then by name.
    private func openApps() -> [NSRunningApplication] {
        let own = Bundle.main.bundleIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.bundleIdentifier != nil && $0.bundleIdentifier != own
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return apps.sorted { first, second in
            if (first.processIdentifier == front) != (second.processIdentifier == front) {
                return first.processIdentifier == front
            }
            return (first.localizedName ?? "").localizedCaseInsensitiveCompare(second.localizedName ?? "") == .orderedAscending
        }
    }

    private func appItem(_ app: NSRunningApplication, id: String, setup: ArrangeSetup, model: ZoneEditorModel) -> NSMenuItem {
        let info = info(for: app, id: id)
        let zone = AppZones.zone(for: info, in: setup)
        let size = model.shownSize(of: id, in: zone, info: info)
        let item = NSMenuItem(title: app.localizedName ?? id, action: nil, keyEquivalent: "")
        if let icon = app.icon?.copy() as? NSImage {
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
        }
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Size"))
        for choice in ZoneWindowSize.allCases {
            let entry = action(choice.title, #selector(chooseSize(_:)), key: "")
            entry.representedObject = Choice(app: id, info: info, size: choice)
            entry.state = choice == size ? .on : .off
            menu.addItem(entry)
        }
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
    /// The open apps go after the first separator, each with its size and its zone as they are now.
    func menuNeedsUpdate(_ menu: NSMenu) {
        appItems.forEach(menu.removeItem)
        let setup = features.arrangeSetup
        let model = ZoneEditorModel(setup: setup, selectedID: nil)
        var seen = Set<String>()
        var items: [NSMenuItem] = []
        for app in openApps() {
            guard let id = app.bundleIdentifier, seen.insert(id.lowercased()).inserted else { continue }
            items.append(appItem(app, id: id, setup: setup, model: model))
        }
        if !items.isEmpty {
            items.insert(.sectionHeader(title: "Open Apps"), at: 0)
            items.append(.separator())
        }
        let start = (menu.items.firstIndex { $0.isSeparatorItem } ?? menu.numberOfItems - 1) + 1
        for (offset, item) in items.enumerated() { menu.insertItem(item, at: start + offset) }
        appItems = items
    }
}
