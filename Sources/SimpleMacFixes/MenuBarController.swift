import AppKit
import ArrangeWindowsFeature
import Combine
import IOKit.pwr_mgt

/// Keeps the Mac and its display awake while on, as `caffeinate -dims` does: no display sleep,
/// no idle sleep, no disk sleep and no system sleep on power. It uses the same power assertions
/// as that tool, held by this app, so macOS lets them go when the app quits. It is not saved, so
/// each launch starts with it off.
@MainActor
final class Caffeinate {
    private static let types = [
        kIOPMAssertionTypePreventUserIdleDisplaySleep,
        kIOPMAssertionTypePreventUserIdleSystemSleep,
        kIOPMAssertPreventDiskIdle,
        kIOPMAssertionTypePreventSystemSleep,
    ]
    private var assertions: [IOPMAssertionID] = []

    var isOn: Bool { !assertions.isEmpty }

    func toggle() { isOn ? stop() : start() }

    private func start() {
        for type in Self.types {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "\(AppIdentity.name): Caffeinate" as CFString, &id)
            if result == kIOReturnSuccess { assertions.append(id) }
        }
    }

    private func stop() {
        assertions.forEach { IOPMAssertionRelease($0) }
        assertions.removeAll()
    }
}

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

/// The menu holds Arrange Windows, Maximize All Windows, Caffeinate, Settings and Quit, then the open apps;
/// every other setting is in the Settings window. Each open app has a submenu with its size and
/// its zone (the owner's request of 2 December 2026: a size for an app with no visit to the zone
/// editor), made each time the menu opens. The apps are the 8 used most recently, the app in use at the top, under the buttons (the owner's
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
    /// The apps that came to the front since this app started, by process id, most recent first.
    private var recentApps: [pid_t] = []
    private var activationObserver: NSObjectProtocol?
    /// The most open apps that the menu lists (the owner's request of 9 December 2026: the list of
    /// every open app was too long).
    private static let mostOpenApps = 8
    private let caffeinate = Caffeinate()

    init(icon: MenuBarIconSetting, features: FeatureController, openSettings: @escaping () -> Void, arrangeWindows: @escaping () -> Void,
         maximizeAllWindows: @escaping () -> Void) {
        self.openSettings = openSettings
        self.features = features
        self.arrangeWindows = arrangeWindows
        self.maximizeAllWindows = maximizeAllWindows
        super.init()
        if let front = NSWorkspace.shared.frontmostApplication { recentApps = [front.processIdentifier] }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { self?.cameToFront(app.processIdentifier) }
        }
        let menu = NSMenu()
        let arrangeItem = action("Arrange Windows", #selector(arrange), key: "a")
        // Shows the shortcut that works in every app (`GlobalHotKey`).
        arrangeItem.keyEquivalentModifierMask = [.control, .option, .shift, .command]
        menu.addItem(arrangeItem)
        menu.addItem(action("Maximize All Windows", #selector(maximizeAll), key: ""))
        menu.addItem(.separator())
        menu.addItem(action("Caffeinate", #selector(toggleCaffeinate), key: ""))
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

    /// An item that opens the choices of one setting, its title the setting and the value
    /// that the app has now ("Size: Medium").
    private static func group(_ name: String, value: String, items: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: value.isEmpty ? name : "\(name): \(value)", action: nil, keyEquivalent: "")
        item.submenu = items
        return item
    }

    /// One choice in an app's submenu.
    private final class Choice: NSObject {
        let app: String
        let info: AppInfo
        var size: ZoneWindowSize?
        var zone: Zone.ID?
        var role: AppRole?
        /// Orientation: Portrait is the app's width and height swapped.
        var portrait: Bool?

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

    private func cameToFront(_ pid: pid_t) {
        recentApps.removeAll { $0 == pid }
        recentApps.insert(pid, at: 0)
        if recentApps.count > 64 { recentApps.removeLast(recentApps.count - 64) }
    }

    /// The open apps that show in the Dock, once each, used most recently first, at most
    /// `mostOpenApps` (the owner's requests of 9 December 2026: by use, the app in use at the top;
    /// by name before). The order: the app in use, then the order in which apps came to the front
    /// since this app started, then the front-to-back order of the windows on the screen (so the
    /// order is right also just after a restart), then the newest launch.
    private func openApps() -> [OpenApp] {
        let own = Bundle.main.bundleIdentifier
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var order: [pid_t] = []
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID {
            order.append(front.processIdentifier)
        }
        order += recentApps
        order += Self.windowOrder()
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.bundleIdentifier != nil && $0.bundleIdentifier != own }
            .sorted { a, b in
                switch (rank[a.processIdentifier], rank[b.processIdentifier]) {
                case let (x?, y?): return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                case (nil, nil): return (a.launchDate ?? .distantPast) > (b.launchDate ?? .distantPast)
                }
            }
        var seen = Set<String>()
        var apps: [OpenApp] = []
        for app in running {
            guard let id = app.bundleIdentifier, seen.insert(id.lowercased()).inserted else { continue }
            apps.append(OpenApp(id: id, name: Self.plain(app.localizedName ?? id), url: app.bundleURL, icon: app.icon))
            if apps.count == Self.mostOpenApps { break }
        }
        return apps
    }

    /// The process of each normal window on the screen, front to back, once each. The window
    /// server gives the owner of a window with no Screen Recording permission.
    private static func windowOrder() -> [pid_t] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        var seen = Set<pid_t>()
        var pids: [pid_t] = []
        for window in list {
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  seen.insert(pid).inserted else { continue }
            pids.append(pid)
        }
        return pids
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
        // One short line for each choice, with the app's value in its title, and the choices
        // in a submenu of their own (the owner's request of 9 December 2026: one flat list of
        // 20 sizes, orientations, zones and roles was too long to read).
        let menu = NSMenu()
        let sizes = NSMenu()
        for choice in ZoneWindowSize.allCases {
            let entry = action(choice.title, #selector(chooseSize(_:)), key: "")
            entry.representedObject = Choice(app: id, info: info, size: choice)
            entry.state = choice == size ? .on : .off
            sizes.addItem(entry)
        }
        menu.addItem(Self.group("Size", value: size.title, items: sizes))
        // Width and height swapped, for a tall window (the owner's request: in place of a Tall
        // size), as its own choice: Orientation, Landscape or Portrait (the owner's request of
        // 9 December 2026, in place of "Flip Width and Height" under Size).
        let portrait = model.shownFlipped(of: id, in: zone, info: info)
        let orientations = NSMenu()
        for (isPortrait, title) in [(false, "Landscape"), (true, "Portrait")] {
            let entry = action(title, #selector(chooseOrientation(_:)), key: "")
            let choice = Choice(app: id, info: info)
            choice.portrait = isPortrait
            entry.representedObject = choice
            entry.state = isPortrait == portrait ? .on : .off
            orientations.addItem(entry)
        }
        menu.addItem(Self.group("Orientation", value: portrait ? "Portrait" : "Landscape", items: orientations))
        let zones = NSMenu()
        for choice in setup.zones {
            let entry = action(choice.name, #selector(chooseZone(_:)), key: "")
            entry.representedObject = Choice(app: id, info: info, zone: choice.id)
            entry.state = choice.id == zone ? .on : .off
            zones.addItem(entry)
        }
        menu.addItem(Self.group("Zone", value: setup.zone(id: zone)?.name ?? "", items: zones))
        // Centre or Around, where the app's zone has them (the owner's request).
        if setup.zone(id: zone)?.layout.kind == .mainAndAround {
            let current = model.role(of: id, in: zone, info: info)
            let roles = NSMenu()
            for (role, title) in [(AppRole.main, "Centre"), (AppRole.around, "Around")] {
                let entry = action(title, #selector(chooseRole(_:)), key: "")
                let choice = Choice(app: id, info: info)
                choice.role = role
                entry.representedObject = choice
                entry.state = role == current ? .on : .off
                roles.addItem(entry)
            }
            menu.addItem(Self.group("Centre or Around", value: current == .main ? "Centre" : "Around", items: roles))
        }
        item.submenu = menu
        return item
    }

    @objc private func chooseSize(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, let size = choice.size else { return }
        features.chooseSize(size, forApp: choice.app, info: choice.info)
    }

    @objc private func chooseOrientation(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice, let portrait = choice.portrait else { return }
        features.chooseFlipped(portrait, forApp: choice.app, info: choice.info)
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
    @objc private func toggleCaffeinate(_ item: NSMenuItem) {
        caffeinate.toggle()
        item.state = caffeinate.isOn ? .on : .off
    }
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
            items.insert(.sectionHeader(title: "Recent Apps"), at: 0)
            items.insert(.separator(), at: 0)
        }
        items.forEach(menu.addItem)
        appItems = items
    }
}
