import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Moves and sizes the windows on the main screen into their regions. Runs on demand,
/// from the arrange link or the button in Settings, never by itself.
public final class WindowArranger: @unchecked Sendable {
    private let queue = DispatchQueue(label: "SimpleMacFixes.ArrangeWindows", qos: .userInitiated)

    /// The last app other than this one that came to the front. A link to this app can bring
    /// this app forward before the arrange starts. The app in use is then this one.
    private var lastOtherApp: NSRunningApplication?
    private var activationObserver: NSObjectProtocol?

    public init() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID {
            lastOtherApp = front
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != ownPID else { return }
            self?.lastOtherApp = app
        }
    }

    deinit {
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
    }

    /// The apps that can open web pages, as macOS knows them.
    public static func browsers() -> Set<String> {
        guard let page = URL(string: "https://example.com") else { return [] }
        return Set(NSWorkspace.shared.urlsForApplications(toOpen: page)
            .compactMap { Bundle(url: $0)?.bundleIdentifier })
    }

    /// The windows that an arrange moves: ordinary windows on this space of every app that
    /// shows in the Dock and is not hidden, on every screen (the user's request: each screen by
    /// itself). For Maximize All, which fills each window's own screen.
    /// Call it on the main thread. It reads the windows on a background queue, and `done` runs
    /// on that queue (Maximize All must run off the main thread).
    @MainActor
    public func windowsOnScreens(_ done: @escaping @Sendable ([AXUIElement]) -> Void) {
        guard AXIsProcessTrusted(), let main = NSScreen.screens.first else { return done([]) }
        // Screen coordinates with y down from the top of the main screen, as Accessibility uses.
        let screens = NSScreen.screens.map {
            CGRect(x: $0.frame.minX, y: main.frame.maxY - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height)
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let pids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden && $0.processIdentifier != ownPID }
            .map(\.processIdentifier)
        queue.async {
            let depths = Self.depths()
            // A window is on the screen that has its middle, so it is listed once.
            done(screens.flatMap { bounds in
                pids.flatMap { Self.windows(of: $0, on: bounds, depths: depths).map(\.element) }
            })
        }
    }

    /// Arranges the windows of every app that shows in the Dock and is not hidden, on each
    /// screen by itself (the user's request): each screen has its own corners and middle, and
    /// window sizes from its own size. Windows that are minimized or in full screen stay as they are.
    /// `gap` is the space between the windows and the edges of the screen, in points.
    /// `fromThisApp`: asked from this app's own window (Settings), which then stays in front.
    @MainActor
    public func arrange(regions: AppRegions, gap: CGFloat, fromThisApp: Bool = false) {
        let startedAt = Date()
        guard AXIsProcessTrusted(), let main = NSScreen.screens.first else { return }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let browsers = Self.browsers()
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden && $0.processIdentifier != ownPID }
            .map { ($0, AppInfo(bundleURL: $0.bundleURL, bundleIdentifier: $0.bundleIdentifier, browsers: browsers)) }
        let screens = NSScreen.screens.map { screen -> (bounds: CGRect, area: CGRect, apps: [RunningApp]) in
            // Screen coordinates with y down from the top of the main screen, as Accessibility uses.
            let bounds = CGRect(x: screen.frame.minX, y: main.frame.maxY - screen.frame.maxY,
                                width: screen.frame.width, height: screen.frame.height)
            // The menu bar from AppKit; the Dock read from the Dock itself, so the person's own
            // Dock settings (auto-hide, size, edge) count at once, on the screen that has it.
            let area = DockSpace.usableArea(of: bounds, menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY)
            let apps = running.map { app, info -> RunningApp in
                let region = regions.region(for: info)
                return RunningApp(pid: app.processIdentifier, region: region,
                                  size: AppProfiles.size(for: info, in: region, screen: area.size),
                                  rank: regions.rank(for: info), neverHull: AppProfiles.isNeverHull(info),
                                  least: AppProfiles.leastSize(for: info),
                                  isHull: AppProfiles.isHull(info), rightHull: AppProfiles.isRightHull(info))
            }
            return (bounds, area, apps)
        }
        // Electron apps raise a window a little later than they are asked.
        let electron = Set(NSWorkspace.shared.runningApplications.filter { app in
            app.bundleURL.map { FileManager.default.fileExists(
                atPath: $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) } ?? false
        }.map(\.processIdentifier))
        // Opened from a link, this app can be in front for a moment: the app in use is then the
        // last other app in front. Asked from Settings, Settings is the window in use.
        let front = fromThisApp ? NSRunningApplication.current
            : NSWorkspace.shared.frontmostApplication.flatMap { $0.processIdentifier == ownPID ? nil : $0 }
                ?? lastOtherApp
        // A newer arrange stops the last one's fix-ups (`followUp`) at once.
        let run = Self.generation.next()
        queue.async {
            // The window in use stays in use (the user's request): read before anything moves.
            let focused = front.flatMap { app -> AXUIElement? in
                var window: CFTypeRef?
                let element = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(element, 0.5)
                guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success
                else { return nil }
                return (window as! AXUIElement)
            }
            // The screens at the same time, each with its own layout and fix-ups.
            DispatchQueue.concurrentPerform(iterations: screens.count) { index in
                let screen = screens[index]
                Self.arrange(apps: screen.apps, area: screen.area, gap: gap, screenBounds: screen.bounds,
                             electron: electron, run: run, focus: Focus(app: front, window: focused),
                             startedAt: startedAt)
            }
        }
    }

    private struct RunningApp {
        let pid: pid_t
        let region: WindowRegion
        let size: CGSize
        let rank: Int?
        let neverHull: Bool
        let least: CGSize?
        let isHull: Bool
        let rightHull: Bool
    }

    private struct Window {
        let element: AXUIElement
        let pid: pid_t
        let frame: CGRect
        /// Its place front to back on the screen now: 0 is in front.
        let depth: Int
    }

    private struct Entry {
        let window: Window
        let size: CGSize
        let rank: Int?
        let neverHull: Bool
        let least: CGSize?
        let isHull: Bool
        let rightHull: Bool
    }

    /// The app and window in use when the arrange started.
    private struct Focus {
        let app: NSRunningApplication?
        let window: AXUIElement?

        /// Brings them back to the front: raising other windows can bring their apps forward,
        /// and put other windows of the same app in front of the one in use.
        func restore() {
            if let window {
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            let app = app
            DispatchQueue.main.async { app?.activate() }
        }
    }

    private static func arrange(apps: [RunningApp], area: CGRect, gap: CGFloat, screenBounds: CGRect,
                                electron: Set<pid_t>, run: Int, focus: Focus, again: Bool = true,
                                startedAt: Date = Date()) {
        let timing = Timing(start: startedAt)
        timing.mark("prepare")
        let depths = Self.depths()
        var byRegion: [WindowRegion: [Entry]] = [:]
        for app in apps {
            byRegion[app.region, default: []] += windows(of: app.pid, on: screenBounds, depths: depths)
                .map { Entry(window: $0, size: app.size, rank: app.rank, neverHull: app.neverHull, least: app.least, isHull: app.isHull,
                                  rightHull: app.rightHull) }
        }
        timing.mark("read windows")
        var targets: [(element: AXUIElement, frame: CGRect, corner: WindowLayout.Corner, region: WindowRegion)] = []
        var protected: [CGRect] = []
        // Back to front, per region, for raising at the end.
        var raiseOrder: [WindowRegion: [Window]] = [:]
        // Speed first, at the user's request: windows move at once to their app's size, or to
        // the size the window kept for that request before (`keptSizes`: WhatsApp keeps 800 × 600,
        // Reeder a height its content needs). Sizes are learnt after the move (`followUp`).
        let all = byRegion.values.flatMap { $0 }
        var kept: [ObjectIdentifier: CGSize] = [:]
        let now = Date()
        let known = Self.knownSizes(since: now.addingTimeInterval(-300))
        for entry in all {
            kept[ObjectIdentifier(entry.window.element)] = keptKey(entry).flatMap { known[$0] } ?? entry.size
        }

        for (region, entries) in byRegion {
            let sizes = entries.map { entry -> CGSize in
                kept[ObjectIdentifier(entry.window.element)] ?? entry.size
            }
            if region == .middle {
                // An ultrawide has room for two middles (the user's idea), each with its own star.
                // With two hulls or more, hull 1 goes to the right middle (the user's choice), so
                // both show in full: T3 Code's window in front, else the hull in front. The other
                // hulls stack in the left middle. The other middle apps go to the two middles in
                // turn, hull 1 first.
                // With one hull, the hull is on the left and the other middle apps on the right.
                let front = { (a: Int, b: Int) in entries[a].window.depth < entries[b].window.depth }
                let hullApps = entries.indices.filter { entries[$0].isHull }.sorted(by: front)
                let otherApps = entries.indices.filter { !entries[$0].isHull }.sorted(by: front)
                let middles: [(group: [Int], area: CGRect)]
                if WindowLayout.hasTwoMiddles(area), hullApps.count >= 2 {
                    let rightHull = hullApps.first { entries[$0].rightHull } ?? hullApps[0]
                    var left = hullApps.filter { $0 != rightHull }, right = [rightHull]
                    var toLeft = false
                    for index in otherApps {
                        if toLeft { left.append(index) } else { right.append(index) }
                        toLeft.toggle()
                    }
                    middles = [(left, WindowLayout.middleArea(0, of: area)),
                               (right, WindowLayout.middleArea(1, of: area))]
                } else if WindowLayout.hasTwoMiddles(area), !hullApps.isEmpty, !otherApps.isEmpty {
                    middles = [(hullApps, WindowLayout.middleArea(0, of: area)),
                               (otherApps, WindowLayout.middleArea(1, of: area))]
                } else {
                    middles = [(Array(entries.indices), area)]
                }
                // Two hulls side by side (an ultrawide) line up at the top (the user's choice).
                // When a star cannot move that far, the right hull is the higher one.
                var firstHull: (top: CGFloat, targets: Range<Int>, bounds: CGRect)?
                for (middle, (group, middleArea)) in middles.enumerated() {
                    // The large work apps (T3 Code, Butter Paper, Word…) are hulls, stacked from top to
                    // bottom in the centre; with none, the window in front is the hull. An app with
                    // a place of its own round the hull (Finder) is never the hull (the user's
                    // request). With only such apps, the star goes round an empty hull.
                    var hulls = group.filter { entries[$0].isHull }
                    if hulls.isEmpty, let front = group.filter({ !entries[$0].neverHull })
                        .min(by: { entries[$0].window.depth < entries[$1].window.depth }) {
                        hulls = [front]
                    }
                    let others = group.filter { !hulls.contains($0) }
                    let satellite = others.map { sizes[$0] }.reduce(CGSize.zero) {
                        CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
                    }
                    let hullSize = hulls.isEmpty
                        ? CGSize(width: satellite.width / WindowLayout.satelliteShare,
                                 height: satellite.height / WindowLayout.satelliteShare)
                        : hulls.map { sizes[$0] }.reduce(CGSize.zero) {
                            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
                        }
                    // The star keeps room only for the places that windows fill (room for empty
                    // places made the whole star smaller).
                    let cycle = WindowLayout.places(hulls: hulls.count)
                    var star = WindowLayout.star(hull: WindowLayout.stackSize(of: hullSize, count: hulls.count),
                                                 satellite: satellite, count: others.count, in: middleArea,
                                                 gap: gap, places: cycle, screen: area.size)
                    let inner = area.insetBy(dx: gap, dy: gap)
                    let bounds = star.satellites.map(\.frame).reduce(star.hull) { $0.union($1) }
                    if middle == 1, let first = firstHull, !hulls.isEmpty, group.contains(where: { entries[$0].isHull }) {
                        // Move this star up or down to the first hull's top, as far as the screen lets it.
                        let wanted = first.top - star.hull.minY
                        let dy = min(max(wanted, inner.minY - bounds.minY), inner.maxY - bounds.maxY)
                        star = WindowLayout.Star(hull: star.hull.offsetBy(dx: 0, dy: dy),
                                                 satellites: star.satellites.map {
                                                     WindowLayout.Slot(frame: $0.frame.offsetBy(dx: 0, dy: dy), freeCorner: $0.freeCorner,
                                                                       freeArea: $0.freeArea.offsetBy(dx: 0, dy: dy))
                                                 },
                                                 places: star.places)
                        // Still lower than the first hull: move the first star down to it, as far
                        // as it can go, so the right hull is not the lower one.
                        let lower = star.hull.minY - first.top
                        if lower > 0 {
                            let down = min(lower, inner.maxY - first.bounds.maxY)
                            for i in first.targets {
                                targets[i].frame = targets[i].frame.offsetBy(dx: 0, dy: max(0, down))
                            }
                        }
                    }
                    let targetsStart = targets.count
                    // A staircase of title bars: the hull at the back goes at the top, each one
                    // further in front a step lower, so every hull shows its top strip. T3 Code is
                    // the primary hull (the user's choice): lowest, in front, in full.
                    let stack = WindowLayout.stack(count: hulls.count, in: star.hull)
                    let backFirst = hulls.sorted {
                        entries[$0].rightHull != entries[$1].rightHull
                            ? entries[$1].rightHull
                            : entries[$0].window.depth > entries[$1].window.depth
                    }
                    for (position, index) in backFirst.enumerated() {
                        targets.append((entries[index].window.element, stack[position].frame, .topLeft, region))
                    }
                    // Every app, Finder too, fills the places in their order (the user's choice).
                    var slotFor: [Int: Int] = [:]
                    let rest = Array(others.indices)
                    let fillOrder = Array(star.satellites.indices.prefix(rest.count))
                    let order = WindowLayout.order(ranks: rest.map { entries[others[$0]].rank },
                                                   current: rest.map { entries[others[$0]].window.frame },
                                                   sizes: rest.map { _ in star.satellites.first?.frame.size ?? satellite },
                                                   slots: star.satellites, fillOrder: fillOrder)
                    for (offset, position) in rest.enumerated() { slotFor[position] = order[offset] }
                    for (position, index) in others.enumerated() {
                        guard let slotIndex = slotFor[position] else { continue }
                        let slot = star.satellites[slotIndex]
                        targets.append((entries[index].window.element,
                                        grown(slot, to: [entries[index].least, keptKey(entries[index]).flatMap { known[$0] }],
                                              in: area.insetBy(dx: gap, dy: gap)),
                                        slot.freeCorner, region))
                    }
                    if middle == 0 {
                        firstHull = (star.hull.minY, targetsStart..<targets.count, bounds)
                    }
                    // The order front to back of the hulls stays as it was, in front of the others.
                    raiseOrder[region, default: []] += others.map { entries[$0].window }
                        + backFirst.map { entries[$0].window }
                }
                continue
            }
            let largest = sizes.reduce(CGSize.zero) {
                CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
            }
            let slots = WindowLayout.slots(count: entries.count, size: largest, region: region, in: area, gap: gap)
            // The first app in the region's order goes lowest, each next one a step up.
            let lowestFirst = slots.indices.sorted { slots[$0].frame.maxY > slots[$1].frame.maxY }
            let assignment = WindowLayout.order(ranks: entries.map(\.rank), current: entries.map(\.window.frame),
                                                sizes: sizes, slots: slots, fillOrder: lowestFirst)
            for (index, entry) in entries.enumerated() {
                let slot = slots[assignment[index]]
                targets.append((entry.window.element, WindowLayout.frame(of: sizes[index], in: slot),
                                slot.freeCorner, region))
                if region.isPriority { protected.append(slot.freeArea) }
            }
            // Apps with no place first (at the back), then the last in the order, so the first
            // ends in front. With no order at all, the order front to back stays as it was.
            if entries.contains(where: { $0.rank != nil }) {
                raiseOrder[region] = entries.indices
                    .sorted { (entries[$0].rank ?? .max, entries[$0].window.depth) > (entries[$1].rank ?? .max, entries[$1].window.depth) }
                    .map { entries[$0].window }
            }
        }
        timing.mark("layout")
        var requested: [ObjectIdentifier: (entry: Entry, size: CGSize)] = [:]
        for entry in all { requested[ObjectIdentifier(entry.window.element)] = (entry, entry.size) }
        let plans = targets.map { target in
            (element: target.element, pid: pid(of: target.element),
             frame: target.region.isPriority ? target.frame : WindowLayout.trim(target.frame, avoiding: protected),
             corner: target.corner)
        }
        // A window already in place stays as it is. The windows of different apps are placed at
        // the same time, because each app answers on its own.
        perApp(plans, pid: \.pid) { plan in
            if frame(of: plan.element).map({ close($0, plan.frame) }) != true { place(plan.element, at: plan.frame) }
        }
        timing.mark("place")
        // Corners first, the middle last, so the window in use ends in front. A group already in
        // its order is not raised again (moving windows does not change the order front to back).
        var raisedAny = false
        for region in [WindowRegion.topLeft, .topRight, .bottomLeft, .bottomRight, .middle] {
            guard let windows = raiseOrder[region], !windows.isEmpty else { continue }
            let inOrder = zip(windows, windows.dropFirst()).allSatisfy { $0.depth > $1.depth }
            guard !inOrder || (region == .middle && raisedAny) else { continue }
            raisedAny = true
            for window in windows {
                AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
                // Electron apps raise a little later. Sent at once, Signal ended in front of the
                // chat apps ranked before it on the user's Mac.
                Thread.sleep(forTimeInterval: electron.contains(window.pid) ? 0.06 : 0.01)
            }
        }
        focus.restore()
        timing.save()
        followUp(plans.map { ($0.element, $0.pid, $0.frame) }, requested: requested, area: area, run: run, again: again,
                 redo: { arrange(apps: apps, area: area, gap: gap, screenBounds: screenBounds, electron: electron,
                                 run: run, focus: focus, again: false) })
    }

    /// The size each window kept for a requested size, and when, for this session. Read and
    /// written only under `keptLock`.
    nonisolated(unsafe) private static var keptSizes: [String: (size: CGSize, at: Date)] = [:]
    /// The screens are arranged at the same time, so the sizes are read and written under a lock.
    private static let keptLock = NSLock()

    /// The sizes learnt since `date`. Older sizes are removed.
    private static func knownSizes(since date: Date) -> [String: CGSize] {
        keptLock.lock()
        defer { keptLock.unlock() }
        keptSizes = keptSizes.filter { $0.value.at >= date }
        return keptSizes.mapValues(\.size)
    }

    private static func remember(_ size: CGSize, for key: String) {
        keptLock.lock()
        keptSizes[key] = (size, Date())
        keptLock.unlock()
    }
    private static let generation = Generation()

    /// None for a window with no window number: sizes learnt for one such window went to others.
    private static func keptKey(_ entry: Entry) -> String? {
        var number: CGWindowID = 0
        guard _AXUIElementGetWindow(entry.window.element, &number) == .success, number != 0 else { return nil }
        return "\(number):\(Int(entry.size.width))x\(Int(entry.size.height))"
    }

    /// After the move, in the background, up to 1 s: windows still on their way (apps that
    /// animate, Finder putting a window back) are placed again every 0.3 s; a window that stopped
    /// at another size than asked has that size remembered, and the arrange runs once more with
    /// it. A newer arrange stops this at once.
    private static func followUp(_ plans: [(element: AXUIElement, pid: pid_t, frame: CGRect)],
                                 requested: [ObjectIdentifier: (entry: Entry, size: CGSize)],
                                 area: CGRect, run: Int, again: Bool, redo: () -> Void) {
        var waiting = plans
        var previous: [ObjectIdentifier: (size: CGSize, reads: Int)] = [:]
        var learnt = false
        let deadline = Date().addingTimeInterval(1.0)
        var placedAt = Date()
        while !waiting.isEmpty, Date() < deadline, generation.isCurrent(run) {
            Thread.sleep(forTimeInterval: 0.05)
            waiting = waiting.filter { plan in
                let id = ObjectIdentifier(plan.element)
                guard let now = frame(of: plan.element) else { return false }
                if close(now, plan.frame) { return false }
                let reads = previous[id].map { close($0.size, now.size) ? $0.reads + 1 : 1 } ?? 1
                previous[id] = (now.size, reads)
                // Stopped at another size than asked, for three reads: remember it. An app keeps
                // a size near the one asked (a smallest size: WhatsApp 800 × 600 for 800 × 450 on
                // a laptop); one far larger is an animation on its way (Reeder stopped at 2216 ×
                // 1252 for 900 × 632 for a moment, and kept it once remembered), so it is placed
                // again instead.
                let wanted = plan.frame.size
                let near = now.width <= wanted.width * 1.5 && now.height <= wanted.height * 1.5
                // A window still at its size from before the move has not answered yet (Ardia, a
                // Chromium browser, kept 1280 × 853 for a moment and that was taken for its least
                // size): its size is not learnt, and it is placed again.
                if reads >= 3, near, !close(now.size, wanted), let asked = requested[id],
                   !close(now.size, asked.entry.window.frame.size),
                   Date().timeIntervalSince(placedAt) > 0.25 {
                    // Only a side that stayed larger than asked is learnt (a smallest size). A
                    // side that stayed smaller (Finder rounds its height down: 591 for 624) is
                    // not: learnt, it made the next layout smaller, and each arrange smaller again.
                    let grew = (width: now.width > wanted.width + 2, height: now.height > wanted.height + 2)
                    // A window larger than asked can stick out of the screen (WhatsApp did on the
                    // user's laptop): it moves back onto it at once.
                    pullIn(plan.element, from: now, into: area)
                    if grew.width || grew.height, let key = keptKey(asked.entry) {
                        let base = asked.entry.size
                        remember(CGSize(width: grew.width ? max(now.width, base.width) : base.width,
                                        height: grew.height ? max(now.height, base.height) : base.height),
                                 for: key)
                        learnt = true
                    }
                    return false
                }
                return true
            }
            if Date().timeIntervalSince(placedAt) >= 0.3 {
                perApp(waiting, pid: \.pid) { place($0.element, at: $0.frame) }
                placedAt = Date()
            }
        }
        // A window still not in place after the fix-ups at least stays on the screen.
        if generation.isCurrent(run) {
            for plan in waiting { if let now = frame(of: plan.element) { pullIn(plan.element, from: now, into: area) } }
        }
        if learnt, again, generation.isCurrent(run) { redo() }
    }

    /// A place round the hull, made larger for a window that must not be smaller (Finder's
    /// toolbar, or a smallest size the window kept): its outer corner stays, and it stays on
    /// `area`. Asked for less, Finder stayed at its smallest width, stuck out of the screen, was
    /// pulled back and placed again, and jumped between the two.
    private static func grown(_ slot: WindowLayout.Slot, to least: [CGSize?], in area: CGRect) -> CGRect {
        var size = slot.frame.size
        for case let least? in least {
            size = CGSize(width: max(size.width, least.width), height: max(size.height, least.height))
        }
        guard size != slot.frame.size else { return slot.frame }
        let left = slot.freeCorner == .topLeft || slot.freeCorner == .bottomLeft
        let top = slot.freeCorner == .topLeft || slot.freeCorner == .topRight
        let frame = CGRect(x: left ? slot.frame.minX : slot.frame.maxX - size.width,
                           y: top ? slot.frame.minY : slot.frame.maxY - size.height,
                           width: size.width, height: size.height)
        return WindowLayout.keep(frame, in: area)
    }

    /// Moves a window that sticks out of `area` back onto it, at its own size.
    private static func pullIn(_ element: AXUIElement, from frame: CGRect, into area: CGRect) {
        let x = max(area.minX, min(frame.minX, area.maxX - frame.width))
        let y = max(area.minY, min(frame.minY, area.maxY - frame.height))
        guard abs(x - frame.minX) > 1 || abs(y - frame.minY) > 1 else { return }
        set(kAXPositionAttribute, CGPoint(x: x, y: y), type: .cgPoint, on: element)
    }

    private static func close(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && close(a.size, b.size)
    }

    private static func pid(of element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    /// Runs `work` for every item, the items of one app in turn and different apps at once.
    private static func perApp<T>(_ items: [T], pid: (T) -> pid_t, _ work: (T) -> Void) {
        let groups = Array(Dictionary(grouping: items, by: pid).values)
        DispatchQueue.concurrentPerform(iterations: groups.count) { index in
            guard let first = groups[index].first else { return }
            withoutAnimation(pid: pid(first)) { groups[index].forEach(work) }
        }
    }

    /// Moves with no animation, as fast as possible (the user's request). An app with the
    /// enhanced interface on (turned on by VoiceOver and some window tools) animates each
    /// change of a window's frame. It is off for the move and on again after it.
    static func withoutAnimation(pid: pid_t, _ work: () -> Void) {
        let app = AXUIElementCreateApplication(pid)
        let key = "AXEnhancedUserInterface" as CFString
        var value: CFTypeRef?
        let enhanced = AXUIElementCopyAttributeValue(app, key, &value) == .success && (value as? Bool) == true
        if enhanced { AXUIElementSetAttributeValue(app, key, kCFBooleanFalse) }
        work()
        if enhanced { AXUIElementSetAttributeValue(app, key, kCFBooleanTrue) }
    }

    /// Each on-screen window's place front to back, by its window number.
    private static func depths() -> [CGWindowID: Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        var depths: [CGWindowID: Int] = [:]
        for (index, info) in list.enumerated() {
            if let number = info[kCGWindowNumber as String] as? Int { depths[CGWindowID(number)] = index }
        }
        return depths
    }

    /// The app's ordinary windows on this space whose middle is on the main screen.
    private static func windows(of pid: pid_t, on screenBounds: CGRect, depths: [CGWindowID: Int]) -> [Window] {
        let app = AXUIElementCreateApplication(pid)
        // A busy app must not hold up the others for long.
        AXUIElementSetMessagingTimeout(app, 1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return [] }
        return elements.compactMap { element in
            guard string(kAXSubroleAttribute, of: element) == kAXStandardWindowSubrole as String,
                  bool(kAXMinimizedAttribute, of: element) != true,
                  bool("AXFullScreen", of: element) != true,
                  let frame = frame(of: element),
                  screenBounds.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
            var number: CGWindowID = 0
            _ = _AXUIElementGetWindow(element, &number)
            return Window(element: element, pid: pid, frame: frame, depth: depths[number] ?? .max)
        }
    }

    /// Position, then size, then position again: a window that keeps another size
    /// still goes against its slot's free corner, so that corner stays free.
    /// Position, size, then position again (some apps move a window as it changes size). The
    /// target already has the size the window keeps (`keptSizes`), so the size is not read back
    /// here: read during an animation, Reeder's old size was taken for its new one.
    private static func place(_ window: AXUIElement, at target: CGRect) {
        set(kAXPositionAttribute, CGPoint(x: target.minX, y: target.minY), type: .cgPoint, on: window)
        set(kAXSizeAttribute, target.size, type: .cgSize, on: window)
        set(kAXPositionAttribute, CGPoint(x: target.minX, y: target.minY), type: .cgPoint, on: window)
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let origin: CGPoint = value(kAXPositionAttribute, of: element, type: .cgPoint),
              let size: CGSize = value(kAXSizeAttribute, of: element, type: .cgSize) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func string(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func bool(_ attribute: String, of element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? Bool
    }

    private static func value<T>(_ attribute: String, of element: AXUIElement, type: AXValueType) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let axValue = raw as! AXValue
        guard AXValueGetType(axValue) == type else { return nil }
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AXValueGetValue(axValue, type, pointer) else { return nil }
        return pointer.pointee
    }

    private static func set<T>(_ attribute: String, _ value: T, type: AXValueType, on element: AXUIElement) {
        var value = value
        guard let axValue = AXValueCreate(type, &value) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, axValue)
    }
}

/// How long each step of an arrange took, saved for measuring (`arrangeWindows.lastTiming`).
final class Timing {
    private let start: Date
    private var last: Date

    init(start: Date = Date()) {
        self.start = start
        last = start
    }
    private var steps: [String] = []

    func mark(_ step: String) {
        let now = Date()
        steps.append("\(step) \(Int(now.timeIntervalSince(last) * 1000)) ms")
        last = now
    }

    func save() {
        mark("raise")
        steps.append("total \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        UserDefaults.standard.set(steps.joined(separator: ", "), forKey: "arrangeWindows.lastTiming")
    }
}

/// A counter read from two threads: each arrange takes the next number, and an older one's
/// fix-ups stop when theirs is no longer the latest.
final class Generation: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        value += 1
        return value
    }

    func isCurrent(_ run: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return run == value
    }
}
