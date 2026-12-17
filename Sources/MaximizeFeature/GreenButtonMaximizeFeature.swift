import AppKit
import SimpleMacFixesCore
import ApplicationServices
import Foundation

/// The green button and a title-bar double-click maximize the window instead
/// of entering full screen. Option-click keeps full screen available.
///
/// Ported from Macsimize; everything else in this module is internal.
public final class GreenButtonMaximizeFeature {
    private let diagnostics = DebugDiagnostics()
    private lazy var accessibility = AccessibilityService(diagnostics: diagnostics)
    private let gapBox = GapBox()
    private lazy var maximizeStrategy = MaximizeStrategy(
        frameStore: WindowFrameStore(defaults: .standard),
        diagnostics: diagnostics,
        gap: { [gapBox] in gapBox.value }
    )
    private lazy var actionEngine = WindowActionEngine(maximizeStrategy: maximizeStrategy, diagnostics: diagnostics)
    private lazy var service = EventTapService(
        accessibilityService: accessibility,
        actionEngine: actionEngine,
        maximizeStrategy: maximizeStrategy,
        diagnostics: diagnostics
    )
    private var started = false
    private let electronAccessibility = ElectronAccessibility()

    public init() {
        diagnostics.setEnabledProvider { false }
        followDock()
    }

    // MARK: Following the Dock

    private var dockObservers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var dockNotices: DockNotices?
    private var pendingRefit: DispatchWorkItem?
    private var pendingCheck: DispatchWorkItem?
    private let refitQueue = DispatchQueue(label: "SimpleMacFixes.MaximizeRefit", qos: .userInitiated)

    /// Called on the main thread just after this fitted its windows to a changed Dock, so
    /// other windows that this app placed can follow too (Arrange Windows).
    public var dockDidChange: (() -> Void)?

    /// Windows that this feature maximized follow the Dock (the user's request): its size, its
    /// edge and auto-hide, whether Fit the Dock or the person changed it. Always on, as Maximize
    /// All works with the green-button fix off. Two notices tell of a change: the screens' usable
    /// area changed (only when macOS takes the new Dock, see `DockRoom`), and the Dock's own
    /// `com.apple.dock.prefchanged`, which it posts for each change (measured). That one comes
    /// from another process, and AppKit holds such notices back while this app is not in front
    /// unless they are asked for at once: with the default, none came while another app was in
    /// front, and macOS's old room was never corrected.
    private func followDock() {
        let local = NotificationCenter.default
        dockObservers = [
            (local, local.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                      object: nil, queue: .main) { [weak self] _ in self?.dockChanged() }),
        ]
        dockNotices = DockNotices { [weak self] in self?.dockChanged() }
    }

    deinit {
        for observer in dockObservers { observer.center.removeObserver(observer.token) }
    }

    /// Two passes. The windows are fitted 0.1 s after the last notice: the Dock's frame takes
    /// its new size within 50 ms (measured), and a wait of 0.6 s for every change was felt as
    /// slow. macOS's room is checked 0.6 s after the last notice, as Fit the Dock sets each size
    /// in two steps 0.5 s apart, and a check between them set the Dock's size too.
    private func dockChanged() {
        // Lazy properties, made here on the main thread.
        let strategy = maximizeStrategy
        let accessibility = accessibility
        let queue = refitQueue
        pendingRefit?.cancel()
        let refit = DispatchWorkItem { [weak self] in
            queue.async {
                // A preview temporarily turns off auto-hide. The release notice will
                // pick up any real changes made while the Dock was held.
                guard !DockAutoHideHold.shared.isHeld else { return }
                Self.refitMaximizedWindows(strategy: strategy, accessibility: accessibility)
                DispatchQueue.main.async { self?.dockDidChange?() }
            }
        }
        pendingRefit = refit
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: refit)
        pendingCheck?.cancel()
        let check = DispatchWorkItem {
            // The two steps bring notices of their own, and the windows follow after them.
            queue.async { DockRoom.makeMacOSAgree() }
        }
        pendingCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: check)
    }

    private static func refitMaximizedWindows(strategy: MaximizeStrategy, accessibility: AccessibilityService) {
        DockRoom.forget()
        let byApp = strategy.maximizedWindowIdentifiers()
        guard !byApp.isEmpty else { return }
        // The windows are read on this thread, then each app's windows move at the same time
        // as the other apps', as in Maximize All.
        var groups: [[ClickedWindowContext]] = []
        for (pid, identifiers) in byApp {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            let windows = AXHelpers.value(of: kAXWindowsAttribute as String, on: app) as? [AXUIElement] ?? []
            let contexts = windows.compactMap { accessibility.context(forWindow: $0) }
                .filter { identifiers.contains($0.windowIdentifier) }
            if !contexts.isEmpty { groups.append(contexts) }
        }
        DispatchQueue.concurrentPerform(iterations: groups.count) { index in
            for context in groups[index] { strategy.refit(context) }
        }
    }

    public var isRunning: Bool { started }

    /// The space a maximized window leaves to the edges of its screen, in points.
    /// A window that is maximized already keeps its size until it is maximized again.
    public var gap: CGFloat {
        get { gapBox.value }
        set { gapBox.value = max(0, newValue) }
    }

    @discardableResult
    public func start() -> Bool {
        service.startIfPossible(selectedAction: .maximize, diagnosticsEnabled: false)
        started = service.hasEventTap
        if started {
            electronAccessibility.start()
        }
        return started
    }

    /// Does what clicking `window`'s green button does while this is on: maximize, or
    /// put back a window it maximized; Option asks for full screen instead, and a
    /// full-screen window leaves full screen. False when off, so the caller can fall
    /// back to the button's usual full screen. Call it off the main thread.
    public func pressGreenButton(of window: AXUIElement, optionPressed: Bool) -> Bool {
        guard started, let context = accessibility.context(forWindow: window) else { return false }
        if context.isFullScreen {
            return AXHelpers.set(boolAttribute: "AXFullScreen", value: false, on: window) == .success
        }
        return actionEngine.perform(mode: optionPressed ? .fullScreen : .maximize, context: context).handled
    }

    /// Maximizes every window given, as its green button does, so a title-bar drag or the green
    /// button puts each back. Windows maximized already, in full screen or that cannot be
    /// resized stay as they are. The windows move at once, with no animation. Works with the
    /// green-button fix off too: the user asked for Maximize All from the menu and a keyboard
    /// shortcut.
    /// Call it off the main thread.
    public func maximizeAll(_ windows: [AXUIElement]) {
        let contexts = windows.compactMap { accessibility.context(forWindow: $0) }
            .filter { !$0.isFullScreen && $0.isResizable && !maximizeStrategy.isCurrentlyManagedMaximized($0) }
        // Made here, on one thread: lazy properties are not safe to make from several threads,
        // and with the green-button fix off nothing made them before.
        let engine = actionEngine
        let strategy = maximizeStrategy
        // With no animation, as fast as possible (the user's request).
        strategy.animationsOff = true
        defer { strategy.animationsOff = false }
        // The apps at the same time, and the windows of one app one after another: each move
        // turns its app's enhanced interface off and on again, and two moves of one app at the
        // same time turned it on again while the other window still moved.
        let groups = Array(Dictionary(grouping: contexts, by: \.pid).values)
        DispatchQueue.concurrentPerform(iterations: groups.count) { index in
            for context in groups[index] { _ = engine.perform(mode: .maximize, context: context) }
        }
    }

    public func stop() {
        guard started else { return }
        service.stop(reason: nil)
        electronAccessibility.stop()
        started = false
    }
}

/// The Dock's `com.apple.dock.prefchanged`, delivered at once even while this app is not in
/// front (`suspensionBehavior: .deliverImmediately`, which the block form cannot ask for).
final class DockNotices: NSObject {
    private let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(changed), name: Self.name, object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    static let name = Notification.Name("com.apple.dock.prefchanged")

    @objc private func changed() { handler() }
}

/// Read where windows are maximized, off the main thread.
private final class GapBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: CGFloat = 0

    var value: CGFloat {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            stored = newValue
            lock.unlock()
        }
    }
}
