import AppKit
import CoreGraphics

/// Fits the Dock to the main display (the one with the menu bar), at the user's request: sized to
/// the display in the Dock's standard sizes. It does not hide the Dock: it did on a laptop or a
/// small main display, and the user chose to keep the Dock shown.
/// Uses the Dock's own switches, so the Dock changes at once with no restart. The person's own
/// Dock settings are saved first and put back when this stops, on quit, and on the next launch
/// after a crash.
public final class FitDockFeature {
    /// The standard sizes the Dock snaps to, in points, not values between them.
    public static let tileSizes: [CGFloat] = [32, 48, 64]
    /// The Dock's size slider runs from 16 to 128 points.
    static let tileRange: ClosedRange<CGFloat> = 16...128

    private static let savedKey = "fitDock.savedDockSettings"
    private let defaults: UserDefaults
    private var observer: NSObjectProtocol?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isRunning: Bool { observer != nil }

    @discardableResult
    public func start() -> Bool {
        guard observer == nil, Dock.available else { return false }
        if defaults.dictionary(forKey: Self.savedKey) == nil,
           let size = Dock.tileSize() {
            defaults.set(["tilesize": Double(size)], forKey: Self.savedKey)
        }
        // An earlier version hid the Dock on a laptop and saved the person's auto-hide setting:
        // it comes back once, and is then theirs alone, never saved or put back again.
        if var saved = defaults.dictionary(forKey: Self.savedKey), let autoHide = saved["autohide"] as? Bool {
            if Dock.autoHide() != autoHide { Dock.setAutoHide(autoHide) }
            saved["autohide"] = nil
            defaults.set(saved, forKey: Self.savedKey)
        }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.fit() }
        }
        // Started from the app's controller, on the main thread.
        MainActor.assumeIsolated { fit() }
        return true
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        restore()
    }

    /// Puts back the person's own Dock size, if this changed it. A size the person set since
    /// this last set one is theirs, and stays.
    public func restore() {
        guard let saved = defaults.dictionary(forKey: Self.savedKey) else { return }
        let changedByPerson = lastSet.flatMap { set in Dock.tileSize().map { abs($0 - set) > 0.5 } } ?? false
        if !changedByPerson, let size = saved["tilesize"] as? Double { Dock.setTileSize(CGFloat(size)) }
        if let autoHide = saved["autohide"] as? Bool, Dock.autoHide() != autoHide { Dock.setAutoHide(autoHide) }
        defaults.removeObject(forKey: Self.savedKey)
    }

    /// The size this last set, to tell a change the person made to the Dock from its own.
    private var lastSet: CGFloat?

    @MainActor private func fit() {
        // A Dock setting the person changed since this last set it becomes their own setting,
        // the one put back when this stops (the user's request: their own changes count).
        if let lastSet, let size = Dock.tileSize(), abs(size - lastSet) > 0.5,
           var saved = defaults.dictionary(forKey: Self.savedKey) {
            saved["tilesize"] = Double(size)
            defaults.set(saved, forKey: Self.savedKey)
        }
        guard let screen = NSScreen.screens.first else { return }
        let size = Self.tileSize(forScreenHeight: screen.frame.height)
        if let now = Dock.tileSize(), abs(now - size) > 0.5 { Dock.setTileSize(size) }
        lastSet = size
    }

    /// About a thirtieth of the display's height (48 on the user's 1440-high screen), snapped
    /// to the nearest standard size.
    public static func tileSize(forScreenHeight height: CGFloat) -> CGFloat {
        let wanted = height / 30
        return tileSizes.min { abs($0 - wanted) < abs($1 - wanted) } ?? 48
    }

    /// The Dock's own switches, in ApplicationServices.
    enum Dock {
        private typealias GetBool = @convention(c) () -> Bool
        private typealias SetBool = @convention(c) (Bool) -> Void
        private typealias GetFloat = @convention(c) () -> Float
        private typealias SetFloat = @convention(c) (Float) -> Void
        private static let handle = dlopen(
            "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)
        private static let getHide = dlsym(handle, "CoreDockGetAutoHideEnabled").map { unsafeBitCast($0, to: GetBool.self) }
        private static let setHide = dlsym(handle, "CoreDockSetAutoHideEnabled").map { unsafeBitCast($0, to: SetBool.self) }
        private static let getTile = dlsym(handle, "CoreDockGetTileSize").map { unsafeBitCast($0, to: GetFloat.self) }
        private static let setTile = dlsym(handle, "CoreDockSetTileSize").map { unsafeBitCast($0, to: SetFloat.self) }

        static var available: Bool { getHide != nil && setHide != nil && getTile != nil && setTile != nil }

        static func autoHide() -> Bool? { getHide?() }
        static func setAutoHide(_ hide: Bool) { setHide?(hide) }

        /// In points. The Dock's own value is a share of its size slider: 48 points read 0.2857.
        static func tileSize() -> CGFloat? {
            getTile.map { tileRange.lowerBound + CGFloat($0()) * (tileRange.upperBound - tileRange.lowerBound) }
        }

        static func setTileSize(_ points: CGFloat) {
            let share = (points - tileRange.lowerBound) / (tileRange.upperBound - tileRange.lowerBound)
            setTile?(Float(min(1, max(0, share))))
        }
    }
}
