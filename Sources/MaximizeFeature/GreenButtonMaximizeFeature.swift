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
