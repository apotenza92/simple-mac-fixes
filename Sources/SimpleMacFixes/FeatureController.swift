import AppKit
import ApplicationServices
import ArrangeWindowsFeature
import Combine
import DockExposeFeature
import MaximizeFeature
import SimpleMacFixesCore

/// Owns the on/off fixes and keeps each in step with its toggle and with
/// Accessibility access. Keyboard control lives in `AppModel`.
@MainActor
final class FeatureController: ObservableObject {
    private let defaults: UserDefaults
    private let finderCut = FinderCutFeature()
    private let mouseScrollReversal = MouseScrollReversalFeature()
    private let greenButtonMaximize = GreenButtonMaximizeFeature()
    private let dockPreviews = DockPreviewsFeature()
    private let dockFolderFinder = DockFolderFinderFeature()
    private let instantSpaces = InstantSpacesFeature()
    private let instantDock = InstantDockFeature()
    private let fitDock = FitDockFeature()
    private let windowArranger = WindowArranger()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var runningAppsObservation: NSKeyValueObservation?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        Self.migrateDefaults(in: defaults)
        defaults.register(defaults: Dictionary(uniqueKeysWithValues: Feature.allCases.map {
            ($0.defaultsKey, $0.enabledByDefault)
        }))
    }

    /// Someone who already had the app keeps the fixes and the Dock's smallest size as they
    /// were when the defaults for new installs change. Each step runs once.
    static func migrateDefaults(in defaults: UserDefaults) {
        migrateToDefaultsOff(in: defaults)
        migrateToOwnersDefaults(in: defaults)
    }

    /// The owner's own settings became the defaults on 22 December 2026: Instant Dock and instant
    /// spaces start on, and the Dock's smallest size is 32.
    private static func migrateToOwnersDefaults(in defaults: UserDefaults) {
        let done = "ownersDefaultsMigrated"
        guard !defaults.bool(forKey: done) else { return }
        defaults.set(true, forKey: done)
        // A new install, still before setup.
        guard defaults.bool(forKey: "hasCompletedSetup") else { return }
        for feature in Feature.formerlyOffByDefault where defaults.object(forKey: feature.defaultsKey) == nil {
            defaults.set(false, forKey: feature.defaultsKey)
        }
        if defaults.object(forKey: dockMinimumSizeKey) == nil {
            defaults.set(Double(FitDockFeature.formerMinimumTileSize), forKey: dockMinimumSizeKey)
        }
    }

    /// Before that, the same fixes had been changed from on to off for new installs.
    private static func migrateToDefaultsOff(in defaults: UserDefaults) {
        let done = "featureDefaultsMigrated"
        guard !defaults.bool(forKey: done) else { return }
        defaults.set(true, forKey: done)
        // A new install, still before setup.
        guard defaults.bool(forKey: "hasCompletedSetup") else { return }
        for feature in Feature.formerlyOffByDefault where defaults.object(forKey: feature.defaultsKey) == nil {
            defaults.set(true, forKey: feature.defaultsKey)
        }
    }

    /// The switch itself. Settings shows this one.
    func isEnabled(_ feature: Feature) -> Bool {
        defaults.bool(forKey: feature.defaultsKey)
    }

    func setEnabled(_ feature: Feature, _ enabled: Bool) {
        objectWillChange.send()
        defaults.set(enabled, forKey: feature.defaultsKey)
        if enabled { NSWorkspace.shared.runningApplications.forEach(quitIfReplaced) }
        apply()
    }

    /// The space a maximized window leaves to the edges of its screen.
    var maximizeGap: MaximizeGap {
        get { .resolve(saved: defaults.object(forKey: MaximizeGap.defaultsKey) as? Int) }
        set {
            objectWillChange.send()
            defaults.set(newValue.rawValue, forKey: MaximizeGap.defaultsKey)
            greenButtonMaximize.gap = CGFloat(newValue.rawValue)
        }
    }

    /// A new key: the old one held "Automatic" (16), a choice that is gone.
    private static let dockMinimumSizeKey = "fitDock.smallestSize"

    /// The smallest size Fit the Dock gives the Dock, in points; 16 is no minimum.
    var dockMinimumSize: CGFloat {
        get { (defaults.object(forKey: Self.dockMinimumSizeKey) as? Double).map { CGFloat($0) } ?? FitDockFeature.standardMinimumTileSize }
        set {
            objectWillChange.send()
            defaults.set(Double(newValue), forKey: Self.dockMinimumSizeKey)
            fitDock.minimumTileSize = newValue
        }
    }

    /// How many times the Dock's size an icon grows to under the pointer; 0 is off. The Dock's
    /// own setting, never a copy.
    var dockMagnification: Double {
        get { FitDockFeature.currentMagnification() }
        set {
            objectWillChange.send()
            FitDockFeature.setMagnification(newValue)
        }
    }

    /// A size chosen for an app in the menu bar menu: saved for the app in the zone that it goes
    /// to now, as a choice in its row of the Zones window does (`chooseAppSize`).
    func chooseSize(_ size: ZoneWindowSize, forApp identifier: String, info: AppInfo) {
        editZones { model in
            model.chooseAppSize(size, for: identifier, in: AppZones.zone(for: info, in: model.setup), info: info)
        }
    }

    /// The switch that swaps width and height, changed for an app in the menu bar menu.
    func chooseFlipped(_ flipped: Bool, forApp identifier: String, info: AppInfo) {
        editZones { model in
            model.chooseAppFlipped(flipped, for: identifier, in: AppZones.zone(for: info, in: model.setup), info: info)
        }
    }

    /// A zone chosen for an app in the menu bar menu: the app is listed there (`moveApp`).
    func moveApp(_ identifier: String, toZone zone: Zone.ID) {
        editZones { $0.moveApp(identifier, to: zone) }
    }

    /// Boat or oar, chosen for an app in the menu bar menu, in the Boat and oars zone that it
    /// goes to now: saved as a drag to that list of the Zones window is. The same as now changes
    /// nothing, so an app is not listed for no reason.
    func chooseRole(_ role: AppRole, forApp identifier: String, info: AppInfo) {
        editZones(movedToOars: role == .around ? identifier : nil) { model in
            let zone = AppZones.zone(for: info, in: model.setup)
            guard model.setup.zone(id: zone)?.layout.kind == .mainAndAround,
                  model.role(of: identifier, in: zone, info: info) != role else { return }
            model.setRole(role, for: identifier, in: zone)
        }
    }

    /// One change to the zones from outside the Zones window, saved when it changed something.
    /// `movedToOars` is an app that the change just made an oar (`ensureBoats`).
    private func editZones(movedToOars: String? = nil, _ change: (inout ZoneEditorModel) -> Void) {
        var model = ZoneEditorModel(setup: arrangeSetup, selectedID: nil)
        change(&model)
        model.ensureBoats(installed: [], except: movedToOars)
        if model.setup != arrangeSetup { arrangeSetup = model.setup }
    }

    /// The zones that Arrange Windows puts the windows in: the standard zones until the person
    /// changes them. Read once and kept, since each arrange reads it; changes are saved.
    var arrangeSetup: ArrangeSetup {
        get {
            if let cached = cachedArrangeSetup { return cached }
            let setup = ArrangeSetup.load(from: defaults)
            cachedArrangeSetup = setup
            return setup
        }
        set {
            objectWillChange.send()
            let setup = newValue.normalized()
            cachedArrangeSetup = setup
            setup.save(to: defaults)
        }
    }

    private var cachedArrangeSetup: ArrangeSetup?

    /// The apps on this Mac that have windows, for the lists in Settings.
    @Published private(set) var installedApps: [InstalledApp] = []

    /// Reads the app folders again, off the main thread, and the apps kept in the Dock.
    func refreshInstalledApps() {
        syncDockApps()
        scanInstalledApps()
    }

    private func scanInstalledApps() {
        let listed = arrangeSetup.listedBundleIdentifiers
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = InstalledApp.scan(including: listed)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.installedApps = apps }
            }
        }
    }

    /// Lists the apps kept in the Dock in the zones (`ArrangeSetup.withDockApps`; the owner's
    /// request): a new install lists only those, and an app added to the Dock later is listed
    /// too. Nothing is removed. Runs at start, when Settings or the Zones window opens and when
    /// the Dock's settings change. The Dock is read off the main thread. `startingAgain` forgets
    /// which Dock apps were listed before (Restore Defaults).
    func syncDockApps(startingAgain: Bool = false) {
        if startingAgain { defaults.removeObject(forKey: DockApps.seenKey) }
        DispatchQueue.global(qos: .utility).async {
            let dock = DockApps.kept()
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    // A Dock that cannot be read changes nothing.
                    guard let self, !dock.isEmpty else { return }
                    let seen = self.defaults.stringArray(forKey: DockApps.seenKey).map(Set.init)
                    let setup = self.arrangeSetup.withDockApps(dock, seen: seen)
                    if setup != self.arrangeSetup {
                        self.arrangeSetup = setup
                        // The names and icons of the new rows, for an app outside the app folders.
                        self.scanInstalledApps()
                    }
                    self.defaults.set(DockApps.seen(seen, adding: dock).sorted(), forKey: DockApps.seenKey)
                }
            }
        }
    }

    /// Puts the windows of every screen in their zones. On demand only: from the arrange link
    /// or the button in Settings.
    func arrangeWindows(fromSettings: Bool = false) {
        // The same space from the screen edges as a maximized window, at the user's request.
        windowArranger.arrange(setup: arrangeSetup, gap: CGFloat(maximizeGap.rawValue), fromThisApp: fromSettings)
    }

    /// Maximizes every window on every screen, each to its own screen, as the green button
    /// does. On demand only: from the menu or its link.
    func maximizeAllWindows() {
        greenButtonMaximize.gap = CGFloat(maximizeGap.rawValue)
        let maximize = greenButtonMaximize
        windowArranger.windowsOnScreens { windows in
            maximize.maximizeAll(windows)
        }
    }

    /// Every fix back to how a new install starts.
    func resetToDefaults() {
        objectWillChange.send()
        defaults.removeObject(forKey: MaximizeGap.defaultsKey)
        defaults.removeObject(forKey: Self.dockMinimumSizeKey)
        ArrangeSetup.reset(in: defaults)
        cachedArrangeSetup = nil
        syncDockApps()
        for feature in Feature.allCases { defaults.set(feature.enabledByDefault, forKey: feature.defaultsKey) }
        NSWorkspace.shared.runningApplications.forEach(quitIfReplaced)
        apply()
    }

    /// Another running utility doing the same job, which would double up or undo it.
    func conflicts(in area: ConflictingApp.Area) -> [ConflictingApp] {
        let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        return ConflictingApp.conflicts(in: area, runningBundleIdentifiers: running)
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.objectWillChange.send() }
            })
        }
        // The old apps would double up on every fix, including at login if they
        // launch after this one. Launch notifications skip menu-bar-only apps,
        // so watch the running list itself.
        // After a Dock change: an app added to the Dock is listed in its zone, and the windows
        // that the last arrange placed and nobody moved since fit the Dock's new room (the
        // user's request). The Maximize feature hears of each change (with the Dock's own
        // notice asked for at once: the block form of that observer held it back while another
        // app was in front, so this sync did not run then).
        greenButtonMaximize.dockDidChange = { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Settings shows the Dock's own magnification, which may have changed.
                self.objectWillChange.send()
                self.syncDockApps()
                self.windowArranger.followDock(setup: self.arrangeSetup, gap: CGFloat(self.maximizeGap.rawValue))
            }
        }
        syncDockApps()
        NSWorkspace.shared.runningApplications.forEach(quitIfReplaced)
        runningAppsObservation = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { [weak self] _, change in
            let launched = change.newValue ?? []
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    launched.forEach { self?.quitIfReplaced($0) }
                    self?.objectWillChange.send()
                }
            }
        }
        apply()
    }

    func stop() {
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        workspaceObservers.removeAll()
        runningAppsObservation = nil
        greenButtonMaximize.dockDidChange = nil
        finderCut.stop()
        mouseScrollReversal.stop()
        greenButtonMaximize.stop()
        dockPreviews.stop()
        dockFolderFinder.stop()
        instantSpaces.stop()
        // The Dock goes back to its own settings whenever this app isn't running.
        instantDock.restore()
        fitDock.stop()
    }

    private func quitIfReplaced(_ app: NSRunningApplication) {
        quitIfReplaced(app, attempt: 0)
    }

    /// The old apps always; other utilities only while the fix they overlap is on. A dev
    /// build also quits the installed release: both catch the same clicks, and the second
    /// found the window already moved, so a maximize showed no animation.
    private func shouldQuit(_ bundleIdentifier: String) -> Bool {
        if AppIdentity.isDevelopmentBuild, AppIdentity.releaseBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }
        guard let known = ConflictingApp.known.first(where: { $0.matches(bundleIdentifier) }) else { return false }
        return known.isReplaced || Feature.allCases.contains { $0.conflictArea == known.area && isEnabled($0) }
    }

    private func quitIfReplaced(_ app: NSRunningApplication, attempt: Int) {
        guard !app.isTerminated, let id = app.bundleIdentifier, shouldQuit(id) else { return }
        // An app that is still launching ignores the request, so keep asking for a while.
        app.terminate()
        guard attempt < 10 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.quitIfReplaced(app, attempt: attempt + 1)
        }
    }

    /// Re-evaluates every feature. `AppModel` calls this when Accessibility access changes.
    func apply() {
        objectWillChange.send()
        let trusted = AXIsProcessTrusted()
        // Each feature starts or stops independently; one failing never blocks another.
        sync(.finderCut, running: finderCut.isRunning, trusted: trusted,
             start: finderCut.start, stop: finderCut.stop)
        sync(.mouseScrollReversal, running: mouseScrollReversal.isRunning, trusted: trusted,
             start: mouseScrollReversal.start, stop: mouseScrollReversal.stop)
        greenButtonMaximize.gap = CGFloat(maximizeGap.rawValue)
        sync(.greenButtonMaximize, running: greenButtonMaximize.isRunning, trusted: trusted,
             start: greenButtonMaximize.start, stop: greenButtonMaximize.stop)
        // Choosing a window on another desktop jumps there instantly.
        dockPreviews.switchToSpace = { InstantSpacesFeature.switchInstantly(toSpace: $0) }
        // People who want an instant Dock get previews with no animations too.
        dockPreviews.instantDock = isEnabled(.instantDock)
        dockPreviews.pressGreenButton = { [greenButtonMaximize] window, optionPressed in
            greenButtonMaximize.pressGreenButton(of: window, optionPressed: optionPressed)
        }
        sync(.dockWindowPreviews, running: dockPreviews.isRunning, trusted: trusted,
             start: dockPreviews.start, stop: dockPreviews.stop)
        sync(.dockFolderFinder, running: dockFolderFinder.isRunning, trusted: trusted,
             start: dockFolderFinder.start, stop: dockFolderFinder.stop)
        sync(.instantSpaces, running: instantSpaces.isRunning, trusted: trusted,
             start: instantSpaces.start, stop: instantSpaces.stop)
        // Needs no permission. Also undoes a previous run's change after a crash.
        sync(.instantDock, running: instantDock.isApplied, trusted: true,
             start: { [instantDock] in instantDock.apply(); return true }, stop: instantDock.restore)
        // Needs no permission. Off, it also puts back the Dock after a crash while it was on.
        fitDock.minimumTileSize = dockMinimumSize
        sync(.fitDock, running: fitDock.isRunning, trusted: true, start: fitDock.start, stop: fitDock.stop)
        if !isEnabled(.fitDock) { fitDock.restore() }
    }

    private func sync(_ feature: Feature, running: Bool, trusted: Bool,
                      start: () -> Bool, stop: () -> Void) {
        let wanted = trusted && isEnabled(feature)
        if wanted, !running { _ = start() }
        if !wanted, running { stop() }
    }
}
