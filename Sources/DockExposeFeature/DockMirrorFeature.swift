import AppKit
@preconcurrency import ApplicationServices

/// A copy of the Dock on every screen that does not have the real one, drawn natively and
/// kept in step with the real Dock: the same items in the same order, the same size and
/// place, running dots, badges, magnification and name labels.
///
/// The items come from the real Dock's accessibility tree, read off the main thread twice
/// a second and at once when an app starts, quits, hides or shows. A click on an app asks
/// the real Dock to press that item, so the app opens or comes forward exactly as from the
/// Dock. Menus, folder lists and drops are this app's own, since the Dock's would open on
/// the screen of the real Dock.
@MainActor
public final class DockMirrorFeature {
    public init() {}

    /// Lets the window previews open over the copies' icons too, as over the real Dock's.
    public func connect(previews: DockPreviewsFeature) {
        previews.copyIcon = { [weak self] point in self?.appIcon(at: point) }
        previews.shownChanged = { [weak self] bundle in
            guard let self, self.previewShown != bundle else { return }
            self.previewShown = bundle
            self.mirrors.values.forEach(self.draw)
        }
    }

    /// The app whose window preview shows; the copy's own name label hides under it, as the
    /// real Dock's does.
    private var previewShown: String?
    private var bundleIdentifiers: [URL: String] = [:]

    /// The app icon of a copy under `point`, with its frame as the Dock reports its own.
    func appIcon(at point: CGPoint) -> (bundleIdentifier: String, frame: CGRect)? {
        guard let snapshot else { return nil }
        for mirror in mirrors.values where mirror.revealed && mirror.layout.activeArea.contains(point) {
            guard let index = item(under: point, on: mirror), snapshot.items[index].kind == .app,
                  let url = snapshot.items[index].url else { return nil }
            let identifier = bundleIdentifiers[url] ?? Bundle(url: url)?.bundleIdentifier
            guard let identifier else { return nil }
            bundleIdentifiers[url] = identifier
            return (identifier, reportedFrame(of: mirror.layout.slots[index]))
        }
        return nil
    }

    /// An item's frame as the Dock reports its own: as long as the item and 12 points (16 from
    /// icon size 48) deeper than it is long, from the item's edge nearest the screen's edge.
    private func reportedFrame(of slot: DockMirrorLayout.Slot) -> CGRect {
        let extra = (geometry?.thickness ?? 46) - (geometry?.itemExtent ?? 34)
        switch snapshot?.settings.edge ?? "bottom" {
        case "left":
            return CGRect(x: slot.frame.minX, y: slot.frame.minY, width: slot.frame.height + extra, height: slot.frame.height)
        case "right":
            let long = slot.frame.height
            return CGRect(x: slot.frame.maxX - long - extra, y: slot.frame.minY, width: long + extra, height: long)
        default:
            let long = slot.frame.width
            return CGRect(x: slot.frame.minX, y: slot.frame.maxY - long - extra, width: long, height: long + extra)
        }
    }

    public var isRunning: Bool { pollTimer != nil }

    /// For measuring against the real Dock: a copy on the real Dock's screen too, always
    /// shown, so it can be compared with the real one on the same background (the real one
    /// hidden for the moment).
    static var comparesWithRealDock = false

    private var pollTimer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var monitors: [Any] = []
    private let readQueue = DispatchQueue(label: "com.apotenza.SimpleMacFixes.dockMirror.read", qos: .userInitiated)
    private let actionQueue = DispatchQueue(label: "com.apotenza.SimpleMacFixes.dockMirror.action", qos: .userInitiated)
    private var reading = false
    private var readAgain = false

    private var snapshot: DockMirrorSnapshot?
    /// The real Dock's sizes at rest, kept from the last read with no icon magnified.
    private var geometry: DockMirrorGeometry?
    private var images: [NSImage] = []
    private var iconCache: [String: NSImage] = [:]
    private var mirrors: [CGDirectDisplayID: Mirror] = [:]
    /// Apps starting now, by their bundle's path, so their icons bounce.
    private var launching: Set<String> = []
    private var menuOpen = false

    /// One Dock copy and what the pointer is doing on it.
    @MainActor
    private final class Mirror {
        let window = DockMirrorWindow()
        var screen: CGRect = .zero
        var layout = DockMirrorLayout(glass: .zero, slots: [], cornerRadius: 0)
        /// The pointer's place along the Dock while it is on the copy, for magnification.
        var pointer: CGFloat?
        var hovered: Int?
        var pressed: Int?
        var dropTarget: Int?
        /// 0 at rest to 1 fully magnified.
        var growth: CGFloat = 0
        var growthTarget: CGFloat = 0
        /// Shown, for a Dock that hides itself.
        var revealed = true
        var revealWork: DispatchWorkItem?
        var hideWork: DispatchWorkItem?
        var longPress: DispatchWorkItem?
        var bouncing: Set<Int> = []
        let ticker = DockMirrorTicker()
    }

    public func start() -> Bool {
        guard !isRunning else { return true }
        DockHitTest.start()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observe(workspace, name) { [weak self] _ in self?.refresh() }
        }
        observe(workspace, NSWorkspace.willLaunchApplicationNotification) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.startedLaunching(app)
        }
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in
            self?.refresh()
        }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.dock.prefchanged")) { [weak self] _ in
            self?.refresh()
        }
        // The pointer anywhere: the copies take the mouse only while it is on them, so clicks
        // everywhere else reach the windows under their clear strip.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }) { monitors.append(local) }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
        return true
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        for mirror in mirrors.values { mirror.window.orderOut(nil) }
        mirrors.removeAll()
        snapshot = nil
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor (Notification) -> Void) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { note in
            MainActor.assumeIsolated { handler(note) }
        }
        observers.append((center, observer))
    }

    // MARK: Reading the real Dock

    /// Reads the real Dock again off the main thread; a read asked for during one runs after it.
    private func refresh() {
        guard isRunning else { return }
        guard !reading else { readAgain = true; return }
        reading = true
        readQueue.async { [weak self] in
            let snapshot = DockMirrorReader.read()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.reading = false
                    if let snapshot { self.apply(snapshot) }
                    if self.readAgain {
                        self.readAgain = false
                        self.refresh()
                    }
                }
            }
        }
    }

    private func apply(_ new: DockMirrorSnapshot) {
        guard isRunning else { return }
        if let measured = DockMirrorGeometry.measure(new) {
            geometry = measured
        } else if geometry == nil || geometry?.iconSize != new.settings.tileSize {
            geometry = .fallback(for: new.settings)
        }
        let old = snapshot
        snapshot = new
        if old?.content != new.content || old?.settings != new.settings || old?.trashIsFull != new.trashIsFull {
            images = new.items.map { image(for: $0, in: new) }
        }
        placeMirrors()
    }

    /// One copy on every screen but the real Dock's, each covering its Dock's strip.
    private func placeMirrors() {
        guard let snapshot, let geometry else { return }
        let dockScreen = Self.screen(holding: snapshot.listFrame, edge: snapshot.settings.edge)
        var wanted: [CGDirectDisplayID: CGRect] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayID, id != dockScreen || Self.comparesWithRealDock else { continue }
            wanted[id] = DockMirrorCoordinates.topLeft(screen.frame)
        }
        for (id, mirror) in mirrors where wanted[id] == nil {
            mirror.window.orderOut(nil)
            mirrors[id] = nil
        }
        let settings = snapshot.settings
        let grows = settings.magnifies ? max(settings.largeSize - geometry.iconSize, 0) : 0
        let depth = geometry.edgeGap + geometry.thickness + grows + geometry.iconSize * 0.7 + 52
        for (id, screen) in wanted {
            let mirror = mirrors[id] ?? makeMirror(id)
            mirror.screen = screen
            mirror.window.place(on: screen, edge: settings.edge, depth: depth)
            if !settings.autoHides || Self.comparesWithRealDock { mirror.revealed = true }
            draw(mirror)
            if !mirror.window.isVisible { mirror.window.orderFrontRegardless() }
            mirror.window.alphaValue = mirror.revealed ? 1 : 0
        }
    }

    private func makeMirror(_ id: CGDirectDisplayID) -> Mirror {
        let mirror = Mirror()
        mirrors[id] = mirror
        let view = mirror.window.dockView
        view.mouseDown = { [weak self, weak mirror] event in
            guard let self, let mirror else { return }
            self.mouseDown(event, on: mirror)
        }
        view.mouseUp = { [weak self, weak mirror] event in
            guard let self, let mirror else { return }
            self.mouseUp(event, on: mirror)
        }
        view.rightMouseDown = { [weak self, weak mirror] _ in
            guard let self, let mirror, let index = self.item(under: Self.pointer, on: mirror) else { return }
            self.showMenu(for: index, on: mirror)
        }
        view.dragUpdated = { [weak self, weak mirror] info in
            guard let self, let mirror else { return [] }
            return self.dragUpdated(info, on: mirror)
        }
        view.dragEnded = { [weak self, weak mirror] in
            guard let self, let mirror, mirror.dropTarget != nil else { return }
            mirror.dropTarget = nil
            self.draw(mirror)
        }
        view.performDrop = { [weak self, weak mirror] info in
            guard let self, let mirror else { return false }
            return self.performDrop(info, on: mirror)
        }
        view.appearanceChanged = { [weak self, weak mirror] in
            guard let self, let mirror else { return }
            self.draw(mirror)
        }
        view.registerForDraggedTypes([.fileURL])
        return mirror
    }

    /// The screen that has the real Dock: the one whose edge the Dock's list is nearest.
    /// A hidden Dock's list lies past its screen's edge, so the nearest screen counts.
    private static func screen(holding list: CGRect, edge: String) -> CGDirectDisplayID? {
        let centre = CGPoint(x: list.midX, y: list.midY)
        return NSScreen.screens.min { a, b in
            distance(from: centre, to: DockMirrorCoordinates.topLeft(a.frame))
                < distance(from: centre, to: DockMirrorCoordinates.topLeft(b.frame))
        }?.displayID
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }

    // MARK: Drawing

    private func draw(_ mirror: Mirror) {
        guard frameStats.isOn else { return drawNow(mirror) }
        let start = CACurrentMediaTime()
        drawNow(mirror)
        frameStats.add(CACurrentMediaTime() - start)
    }

    /// With `dockMirror.logFrameStats` on, logs each second how often the copies drew and how
    /// long a draw took, for measuring.
    private let frameStats = DockMirrorFrameStats()

    private func drawNow(_ mirror: Mirror) {
        guard let snapshot, let geometry else { return }
        let settings = snapshot.settings
        let kinds = snapshot.items.map(\.kind)
        mirror.layout = DockMirrorLayout.make(kinds: kinds, geometry: geometry, edge: settings.edge, screen: mirror.screen,
                                              pointer: mirror.pointer,
                                              largeSize: settings.magnifies ? settings.largeSize : nil,
                                              easing: mirror.growth)
        let view = mirror.window.dockView
        view.show(items: snapshot.items, images: images, layout: mirror.layout,
                  largestIcon: settings.magnifies ? max(settings.largeSize, geometry.iconSize) : geometry.iconSize,
                  showsIndicators: settings.showsIndicators, pressed: mirror.pressed, dropTarget: mirror.dropTarget)
        for (index, item) in snapshot.items.enumerated() {
            let bounces = item.url.map { launching.contains($0.standardizedFileURL.path) } ?? false
            guard bounces != mirror.bouncing.contains(index) else { continue }
            if bounces { mirror.bouncing.insert(index) } else { mirror.bouncing.remove(index) }
            view.setBouncing(bounces, index: index, height: geometry.iconSize * 0.6, edge: settings.edge)
        }
        if let hovered = mirror.hovered, !menuOpen, previewShown == nil, snapshot.items.indices.contains(hovered),
           mirror.layout.slots.indices.contains(hovered) {
            // The arrow's tip is where the Dock puts its own label's, measured against the
            // item's frame as the Dock reports it (`DockPreviewPanel.labelEdge`): that frame is
            // as long as the item and 12 points (16 from icon size 48) deeper than it is long.
            let slot = mirror.layout.slots[hovered]
            let frame = reportedFrame(of: slot)
            let scale = mirror.window.backingScaleFactor
            let edge = DockPreviewPanel.labelEdge(beside: frame, edge: settings.edge, magnified: settings.magnifies, scale: scale)
            let tip = settings.edge == "bottom" ? CGPoint(x: slot.icon.midX, y: edge) : CGPoint(x: edge, y: slot.icon.midY)
            view.showLabel(snapshot.items[hovered].title, tip: tip, edge: settings.edge)
        } else {
            view.showLabel(nil, tip: .zero, edge: settings.edge)
        }
    }

    private func image(for item: DockMirrorItem, in snapshot: DockMirrorSnapshot) -> NSImage {
        let key: String
        switch item.kind {
        case .trash: key = snapshot.trashIsFull ? "trash.full" : "trash.empty"
        case .folder where snapshot.settings.folderShowsAsFolder[item.url?.standardizedFileURL ?? URL(fileURLWithPath: "/")] == false:
            // A stack shows its newest item on top, as the Dock's stack does.
            let url = item.url.flatMap { Self.folderContents($0, arrangement: 2).first }
            key = "stack:" + (url?.path ?? item.url?.path ?? "")
        default: key = item.url?.standardizedFileURL.path ?? item.title
        }
        // An app whose own Dock tile plug-in draws its icon (Calendar's date, Clock's face)
        // gets that drawing, new each time the plug-in draws again.
        if item.kind == .app, let url = item.url,
           let tile = DockMirrorIcons.tile(forApp: url, changed: { [weak self] in self?.tileChanged() }),
           let drawn = tile.render() {
            return drawn
        }
        if let cached = iconCache[key] { return cached }
        let image: NSImage
        switch item.kind {
        case .trash:
            let name = snapshot.trashIsFull ? "FullTrashIcon" : "TrashIcon"
            image = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/\(name).icns")
                ?? NSWorkspace.shared.icon(for: .folder)
        case .separator:
            image = NSImage()
        default:
            if key.hasPrefix("stack:") {
                image = NSWorkspace.shared.icon(forFile: String(key.dropFirst(6)))
            } else if let url = item.url, url.isFileURL {
                image = NSWorkspace.shared.icon(forFile: url.path)
            } else {
                image = NSWorkspace.shared.icon(for: .internetLocation)
            }
        }
        iconCache[key] = image
        return image
    }

    /// A Dock tile plug-in drew something new: every icon is looked up again and drawn.
    private func tileChanged() {
        guard let snapshot else { return }
        images = snapshot.items.map { image(for: $0, in: snapshot) }
        mirrors.values.forEach(draw)
    }

    // MARK: Pointer

    private static var pointer: CGPoint { testPointer ?? DockMirrorCoordinates.topLeft(NSEvent.mouseLocation) }

    /// For measuring against the real Dock: a pointer held at this place (top-left screen
    /// coordinates), with magnification at once, so a copy can be captured magnified while the
    /// real pointer is elsewhere.
    static var testPointer: CGPoint?

    /// Applies `testPointer` to every copy now.
    func applyTestPointer() {
        guard Self.testPointer != nil else { return }
        for mirror in mirrors.values { mirror.growth = 1; mirror.growthTarget = 1 }
        pointerMoved()
    }

    private func item(under point: CGPoint, on mirror: Mirror) -> Int? {
        guard let snapshot else { return nil }
        return mirror.layout.item(at: point, kinds: snapshot.items.map(\.kind))
    }

    private func pointerMoved() {
        guard let snapshot, !menuOpen else { return }
        let point = Self.pointer
        let settings = snapshot.settings
        for mirror in mirrors.values {
            if settings.autoHides, !Self.comparesWithRealDock { autoHide(mirror, point: point, settings: settings) }
            let inside = mirror.revealed && mirror.layout.activeArea.contains(point)
            mirror.window.ignoresMouseEvents = !inside
            let along = settings.edge == "bottom" ? point.x : point.y
            if inside {
                let hovered = item(under: point, on: mirror)
                let changed = hovered != mirror.hovered || (settings.magnifies && mirror.pointer != along)
                mirror.hovered = hovered
                mirror.pointer = along
                if settings.magnifies, mirror.growthTarget != 1, Self.testPointer == nil { animateGrowth(mirror, to: 1) }
                if changed { draw(mirror) }
            } else if mirror.hovered != nil || mirror.growthTarget != 0 || mirror.pointer != nil {
                mirror.hovered = nil
                mirror.pressed = nil
                mirror.longPress?.cancel()
                if settings.magnifies, mirror.growth > 0 {
                    animateGrowth(mirror, to: 0)
                } else {
                    mirror.pointer = nil
                    mirror.growthTarget = 0
                }
                draw(mirror)
            }
        }
    }

    /// Eases magnification in over 0.12 s and out over 0.2 s.
    private func animateGrowth(_ mirror: Mirror, to target: CGFloat) {
        mirror.growthTarget = target
        let duration: CGFloat = target > mirror.growth ? 0.12 : 0.2
        var last = CACurrentMediaTime()
        // Once a frame of the copy's own screen (120 a second on a ProMotion screen).
        mirror.ticker.start(on: mirror.window.dockView) { [weak self, weak mirror] now in
            guard let self, let mirror, mirror.growthTarget == target else { return false }
            let delta = CGFloat(now - last) / duration
            last = now
            mirror.growth = target > mirror.growth ? min(target, mirror.growth + delta) : max(target, mirror.growth - delta)
            let done = mirror.growth == target
            if done, target == 0 { mirror.pointer = nil }
            self.draw(mirror)
            return !done
        }
    }

    /// A Dock that hides itself shows when the pointer reaches the screen's edge in line with
    /// it, after the Dock's own delay, and hides once the pointer leaves it.
    private func autoHide(_ mirror: Mirror, point: CGPoint, settings: DockMirrorSettings) {
        let screen = mirror.screen
        let glass = mirror.layout.glass
        let atEdge: Bool = switch settings.edge {
        case "left": point.x <= screen.minX + 1 && point.y >= glass.minY && point.y <= glass.maxY
        case "right": point.x >= screen.maxX - 1 && point.y >= glass.minY && point.y <= glass.maxY
        default: point.y >= screen.maxY - 1 && point.x >= glass.minX && point.x <= glass.maxX
        }
        let duration = 0.25 * max(settings.autoHideTimeModifier, 0)
        if !mirror.revealed {
            mirror.hideWork?.cancel()
            guard atEdge, screen.contains(point) else { mirror.revealWork?.cancel(); mirror.revealWork = nil; return }
            guard mirror.revealWork == nil else { return }
            let work = DispatchWorkItem { [weak mirror] in
                guard let mirror else { return }
                mirror.revealWork = nil
                mirror.revealed = true
                Self.fade(mirror.window, to: 1, duration: duration)
            }
            mirror.revealWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(settings.autoHideDelay, 0), execute: work)
        } else if !mirror.layout.activeArea.insetBy(dx: -4, dy: -4).contains(point) {
            guard mirror.hideWork == nil else { return }
            let work = DispatchWorkItem { [weak mirror] in
                guard let mirror else { return }
                mirror.hideWork = nil
                mirror.revealed = false
                Self.fade(mirror.window, to: 0, duration: duration)
            }
            mirror.hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
        } else {
            mirror.hideWork?.cancel()
            mirror.hideWork = nil
        }
    }

    private static func fade(_ window: NSWindow, to alpha: CGFloat, duration: Double) {
        guard duration > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            window.alphaValue = alpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            window.animator().alphaValue = alpha
        }
    }

    // MARK: Clicks

    private func mouseDown(_ event: NSEvent, on mirror: Mirror) {
        guard let index = item(under: Self.pointer, on: mirror) else { return }
        if event.modifierFlags.contains(.control) {
            showMenu(for: index, on: mirror)
            return
        }
        mirror.pressed = index
        draw(mirror)
        // Holding the button down opens the item's menu, as on the Dock.
        let work = DispatchWorkItem { [weak self, weak mirror] in
            guard let self, let mirror, mirror.pressed == index else { return }
            mirror.pressed = nil
            self.showMenu(for: index, on: mirror)
        }
        mirror.longPress = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func mouseUp(_ event: NSEvent, on mirror: Mirror) {
        mirror.longPress?.cancel()
        guard let pressed = mirror.pressed else { return }
        mirror.pressed = nil
        draw(mirror)
        guard item(under: Self.pointer, on: mirror) == pressed, let snapshot, snapshot.items.indices.contains(pressed) else {
            return
        }
        click(snapshot.items[pressed], index: pressed, on: mirror, modifiers: event.modifierFlags)
    }

    private func click(_ item: DockMirrorItem, index: Int, on mirror: Mirror, modifiers: NSEvent.ModifierFlags) {
        let url = item.url
        switch item.kind {
        case .app:
            if modifiers.contains(.command), let url {
                NSWorkspace.shared.activateFileViewerSelecting([url])
                return
            }
            open(item)
        case .folder:
            guard let url else { return }
            if modifiers.contains(.option) || modifiers.contains(.command) {
                NSWorkspace.shared.open(url)
            } else {
                showFolder(url, index: index, on: mirror, snapshot: snapshot)
            }
        case .trash:
            pressRealItem(item) {
                NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
            }
        case .file, .other:
            if let url { NSWorkspace.shared.open(url) }
        case .separator:
            break
        }
    }

    /// Opens the app or brings it forward through the real Dock's own item.
    private func open(_ item: DockMirrorItem) {
        pressRealItem(item) {
            // No real item to press: open the app as the Dock would.
            guard let url = item.url else { return }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        }
    }

    /// Asks the real Dock to press its own copy of `item`, off the main thread, so the app
    /// opens, comes forward or brings back its minimized window exactly as from the Dock.
    private func pressRealItem(_ item: DockMirrorItem, otherwise fallback: @escaping @MainActor () -> Void) {
        // The element from the last read, checked to still be this item; else looked up again.
        let saved = DockMirrorUnchecked(snapshot.flatMap { snapshot in
            snapshot.items.firstIndex(of: item).flatMap { snapshot.element(at: $0) }
        })
        actionQueue.async {
            let pressed = (saved.value.flatMap { DockMirrorReader.isElement($0, for: item) ? $0 : nil } ?? DockMirrorReader.element(matching: item))
                .map { AXUIElementPerformAction($0, kAXPressAction as CFString) == .success } ?? false
            if !pressed { DispatchQueue.main.async { MainActor.assumeIsolated { fallback() } } }
        }
    }

    private func performRealAction(_ action: String, on item: DockMirrorItem) {
        actionQueue.async {
            guard let element = DockMirrorReader.element(matching: item) else { return }
            AXUIElementPerformAction(element, action as CFString)
        }
    }

    // MARK: Launching

    /// The Dock bounces an app's icon from the moment it starts launching until it has.
    private func startedLaunching(_ app: NSRunningApplication) {
        guard let path = app.bundleURL?.standardizedFileURL.path else { return }
        launching.insert(path)
        mirrors.values.forEach(draw)
        waitForLaunch(app, path: path, until: Date().addingTimeInterval(20))
    }

    private func waitForLaunch(_ app: NSRunningApplication, path: String, until deadline: Date) {
        if app.isFinishedLaunching || app.isTerminated || Date() > deadline {
            launching.remove(path)
            mirrors.values.forEach(draw)
            refresh()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.waitForLaunch(app, path: path, until: deadline)
        }
    }

    // MARK: Menus

    /// The item's menu above its icon: the app's windows and its commands, as on the Dock.
    private func showMenu(for index: Int, on mirror: Mirror) {
        guard let snapshot, snapshot.items.indices.contains(index) else { return }
        let item = snapshot.items[index]
        let app = item.url.flatMap { url in
            NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL == url.standardizedFileURL }
        }
        guard item.kind == .app, let app, let bundleIdentifier = app.bundleIdentifier else {
            present(menu(for: item, app: nil, windows: []), index: index, on: mirror)
            return
        }
        actionQueue.async {
            let windows = DockWindows.windows(bundleIdentifier: bundleIdentifier)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.present(self.menu(for: item, app: app, windows: windows), index: index, on: mirror)
                }
            }
        }
    }

    private func menu(for item: DockMirrorItem, app: NSRunningApplication?, windows: [DockWindow]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        switch item.kind {
        case .app:
            for window in windows where !window.title.isEmpty {
                menu.addItem(DockMirrorMenuItem(window.title) { [weak self] in self?.raise(window) })
            }
            if !windows.isEmpty { menu.addItem(.separator()) }
            let options = NSMenu()
            if let url = item.url {
                options.addItem(DockMirrorMenuItem("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) })
            }
            let optionsItem = NSMenuItem(title: "Options", action: nil, keyEquivalent: "")
            optionsItem.submenu = options
            menu.addItem(optionsItem)
            menu.addItem(.separator())
            if let app {
                menu.addItem(DockMirrorMenuItem("Show All Windows") { [weak self] in
                    self?.performRealAction("AXShowExpose", on: item)
                })
                menu.addItem(DockMirrorMenuItem(app.isHidden ? "Show" : "Hide") {
                    if app.isHidden { app.unhide() } else { app.hide() }
                })
                menu.addItem(DockMirrorMenuItem("Quit") { app.terminate() })
                let forceQuit = DockMirrorMenuItem("Force Quit") { app.forceTerminate() }
                forceQuit.isAlternate = true
                forceQuit.keyEquivalentModifierMask = .option
                menu.addItem(forceQuit)
            } else {
                menu.addItem(DockMirrorMenuItem("Open") { [weak self] in self?.open(item) })
            }
        case .folder, .file, .other:
            if let url = item.url {
                menu.addItem(DockMirrorMenuItem("Open “\(item.title)”") { NSWorkspace.shared.open(url) })
                if url.isFileURL {
                    menu.addItem(DockMirrorMenuItem("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) })
                }
            }
        case .trash:
            menu.addItem(DockMirrorMenuItem("Open") { [weak self] in
                self?.pressRealItem(item) {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                }
            })
        case .separator:
            break
        }
        return menu
    }

    /// A folder's items in a list above its icon, newest or by name as the folder is set
    /// in the Dock, with a way to open the folder itself.
    private func showFolder(_ url: URL, index: Int, on mirror: Mirror, snapshot: DockMirrorSnapshot?) {
        let arrangement = snapshot?.settings.folderArrangement[url.standardizedFileURL] ?? 1
        let menu = NSMenu()
        menu.autoenablesItems = false
        for file in Self.folderContents(url, arrangement: arrangement).prefix(200) {
            let entry = DockMirrorMenuItem(FileManager.default.displayName(atPath: file.path)) { NSWorkspace.shared.open(file) }
            let icon = NSWorkspace.shared.icon(forFile: file.path)
            icon.size = NSSize(width: 16, height: 16)
            entry.image = icon
            menu.addItem(entry)
        }
        if menu.items.isEmpty {
            let empty = NSMenuItem(title: "No items", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        menu.addItem(.separator())
        menu.addItem(DockMirrorMenuItem("Open in Finder") { NSWorkspace.shared.open(url) })
        present(menu, index: index, on: mirror)
    }

    /// A folder's visible items in the Dock's order for it: 1 name, 2 date added, 3 date
    /// modified, 4 date created, 5 kind.
    nonisolated static func folderContents(_ url: URL, arrangement: Int) -> [URL] {
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey, .creationDateKey,
                                      .localizedTypeDescriptionKey, .localizedNameKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys,
                                                                   options: [.skipsHiddenFiles])) ?? []
        func date(_ file: URL, _ key: URLResourceKey) -> Date {
            let values = try? file.resourceValues(forKeys: [key])
            let found: Date? = switch key {
            case .addedToDirectoryDateKey: values?.addedToDirectoryDate
            case .contentModificationDateKey: values?.contentModificationDate
            default: values?.creationDate
            }
            return found ?? .distantPast
        }
        func name(_ file: URL) -> String { file.lastPathComponent }
        switch arrangement {
        case 2: return files.sorted { date($0, .addedToDirectoryDateKey) > date($1, .addedToDirectoryDateKey) }
        case 3: return files.sorted { date($0, .contentModificationDateKey) > date($1, .contentModificationDateKey) }
        case 4: return files.sorted { date($0, .creationDateKey) > date($1, .creationDateKey) }
        case 5:
            func kind(_ file: URL) -> String { (try? file.resourceValues(forKeys: [.localizedTypeDescriptionKey]))?.localizedTypeDescription ?? "" }
            return files.sorted { (kind($0), name($0)) < (kind($1), name($1)) }
        default: return files.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
        }
    }

    /// Opens `menu` just past the item's icon, centred on it, as the Dock places its menus.
    private func present(_ menu: NSMenu, index: Int, on mirror: Mirror) {
        guard mirror.layout.slots.indices.contains(index), let snapshot else { return }
        menuOpen = true
        mirror.window.dockView.showLabel(nil, tip: .zero, edge: "")
        let icon = mirror.layout.slots[index].icon
        let size = menu.size
        let gap: CGFloat = 10
        let topLeft: CGPoint = switch snapshot.settings.edge {
        case "left": CGPoint(x: icon.maxX + gap, y: icon.midY - size.height / 2)
        case "right": CGPoint(x: icon.minX - gap - size.width, y: icon.midY - size.height / 2)
        default: CGPoint(x: icon.midX - size.width / 2, y: icon.minY - gap - size.height)
        }
        let view = mirror.window.dockView
        let local = NSPoint(x: topLeft.x - view.origin.x, y: topLeft.y - view.origin.y)
        menu.popUp(positioning: nil, at: local, in: view)
        // The menu runs its own loop until it closes.
        menuOpen = false
        mirror.pressed = nil
        pointerMoved()
        draw(mirror)
    }

    /// Shows the app if hidden, restores the window if minimized, and brings it to the front.
    private func raise(_ window: DockWindow) {
        guard let app = NSRunningApplication(processIdentifier: window.processIdentifier) else { return }
        if app.isHidden { app.unhide() }
        let target = DockMirrorUnchecked(window)
        actionQueue.async {
            if let element = DockWindows.element(for: target.value) {
                AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            }
            DispatchQueue.main.async { _ = app.activate() }
        }
    }

    // MARK: Drops

    private func dragUpdated(_ info: NSDraggingInfo, on mirror: Mirror) -> NSDragOperation {
        let target = item(under: Self.pointer, on: mirror)
        let operation = target.flatMap { dropOperation(onto: $0, info) } ?? []
        let shown = operation.isEmpty ? nil : target
        if shown != mirror.dropTarget {
            mirror.dropTarget = shown
            draw(mirror)
        }
        return operation
    }

    private func dropOperation(onto index: Int, _ info: NSDraggingInfo) -> NSDragOperation? {
        guard let snapshot, snapshot.items.indices.contains(index) else { return nil }
        switch snapshot.items[index].kind {
        case .app: return .generic
        case .trash: return .delete
        case .folder:
            return NSEvent.modifierFlags.contains(.option) ? .copy : .move
        default: return nil
        }
    }

    /// Files dropped on an app open in it, on the Trash go to the Trash, and on a folder move
    /// there (or copy, with Option or to another disk), as on the Dock.
    private func performDrop(_ info: NSDraggingInfo, on mirror: Mirror) -> Bool {
        defer { mirror.dropTarget = nil; draw(mirror) }
        guard let snapshot, let index = item(under: Self.pointer, on: mirror), snapshot.items.indices.contains(index),
              let files = info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                              options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !files.isEmpty else { return false }
        let target = snapshot.items[index]
        switch target.kind {
        case .app:
            guard let app = target.url else { return false }
            NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            return true
        case .trash:
            NSWorkspace.shared.recycle(files)
            return true
        case .folder:
            guard let folder = target.url else { return false }
            let copies = NSEvent.modifierFlags.contains(.option)
            actionQueue.async {
                for file in files {
                    let destination = folder.appendingPathComponent(file.lastPathComponent)
                    let sameVolume = (try? file.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
                        == (try? folder.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
                    if copies || !sameVolume {
                        try? FileManager.default.copyItem(at: file, to: destination)
                    } else {
                        try? FileManager.default.moveItem(at: file, to: destination)
                    }
                }
            }
            return true
        default:
            return false
        }
    }
}

/// A menu item that runs a closure.
final class DockMirrorMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// Calls back once a frame of a view's screen, from that screen's display link, until the
/// callback returns false.
@MainActor
final class DockMirrorTicker: NSObject {
    private var link: CADisplayLink?
    private var tick: (CFTimeInterval) -> Bool = { _ in false }

    func start(on view: NSView, _ tick: @escaping (CFTimeInterval) -> Bool) {
        self.tick = tick
        guard link == nil else { return }
        let link = view.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        if !tick(link.targetTimestamp) {
            link.invalidate()
            self.link = nil
        }
    }
}

/// Hands a value to a background queue that only reads it.
struct DockMirrorUnchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// Draws a second and their time, logged once a second while drawing goes on.
@MainActor
final class DockMirrorFrameStats {
    let isOn = UserDefaults.standard.bool(forKey: "dockMirror.logFrameStats")
    private var count = 0
    private var total: CFTimeInterval = 0
    private var longest: CFTimeInterval = 0
    private var since = CACurrentMediaTime()

    func add(_ duration: CFTimeInterval) {
        count += 1
        total += duration
        longest = max(longest, duration)
        let now = CACurrentMediaTime()
        guard now - since >= 1 else { return }
        Logger.log(String(format: "Dock copy: %d draws in %.2f s, mean %.2f ms, longest %.2f ms",
                          count, now - since, total / Double(count) * 1000, longest * 1000))
        count = 0
        total = 0
        longest = 0
        since = now
    }
}
