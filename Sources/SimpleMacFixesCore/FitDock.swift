import AppKit
import CoreGraphics

/// Fits the Dock to the main display (the one with the menu bar), at the user's request: sized to
/// the display in the Dock's standard sizes. It does not hide the Dock: it did on a laptop or a
/// small main display, and the user chose to keep the Dock shown.
/// Uses the Dock's own switches, so the Dock changes at once with no restart. The person's own
/// Dock settings are saved first and put back when this stops, on quit, and on the next launch
/// after a crash.
public final class FitDockFeature {
    /// The sizes the Dock snaps to when the person holds Option and drags its divider, in
    /// points: every 16 from 16 to 128 (measured on the user's Mac). Never a value between them.
    public static let tileSizes: [CGFloat] = Array(stride(from: CGFloat(16), through: 128, by: 16))
    /// The Dock's size slider runs from 16 to 128 points.
    public static let tileRange: ClosedRange<CGFloat> = 16...128

    private static let savedKey = "fitDock.savedDockSettings"
    private let defaults: UserDefaults
    private var observer: NSObjectProtocol?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The default smallest size (the owner's own setting, the default since 22 December 2026;
    /// 48 before).
    public static let standardMinimumTileSize: CGFloat = 32
    /// The default before, which people who already had the app keep.
    public static let formerMinimumTileSize: CGFloat = 48

    /// The smallest size this gives the Dock, in points: one of `tileSizes` (the user's request
    /// of 6 December 2026: a laptop's 32 was too small). The Dock still fits the screen above it.
    public var minimumTileSize: CGFloat = FitDockFeature.standardMinimumTileSize {
        didSet {
            guard isRunning, minimumTileSize != oldValue else { return }
            MainActor.assumeIsolated { fit() }
        }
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
            MainActor.assumeIsolated { self?.fit(onlyForNewDisplays: true) }
        }
        // Started from the app's controller, on the main thread.
        MainActor.assumeIsolated { fit() }
        moveOldMagnification()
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
        // A magnification from before it was the Dock's own must not come back later.
        defaults.removeObject(forKey: Self.oldMagnificationKey)
        guard let saved = defaults.dictionary(forKey: Self.savedKey) else { return }
        let changedByPerson = sizedByPerson
            || (lastSet.flatMap { set in Dock.tileSize().map { abs($0 - set) > 0.5 } } ?? false)
        settling?.cancel()
        settling = nil
        if !changedByPerson, let size = saved["tilesize"] as? Double, Dock.tileSize().map({ abs($0 - size) > 0.5 }) ?? true {
            // It runs as the app quits, so it waits here for the second step.
            Dock.setTileSizeNear(CGFloat(size))
            Thread.sleep(forTimeInterval: Dock.settleTime)
            Dock.setTileSize(CGFloat(size))
        }
        Self.putBackOldMagnification(saved)
        if let autoHide = saved["autohide"] as? Bool, Dock.autoHide() != autoHide { Dock.setAutoHide(autoHide) }
        defaults.removeObject(forKey: Self.savedKey)
    }

    /// The size this last set, to tell a change the person made to the Dock from its own.
    private var lastSet: CGFloat?

    /// The person changed the Dock's size since this last set it. Each later size is theirs too,
    /// also a change back to the size that this set: with only the test against `lastSet`, a
    /// change from 48 to 96 and back to 48 kept 96 as their size, and a quit put 96 back.
    private var sizedByPerson = false

    /// The second step of a size change, while it waits (see `setTileSize(_:)`).
    private var settling: DispatchWorkItem?

    /// Sets the Dock's size so that macOS takes it too. With one `CoreDockSetTileSize`, the Dock
    /// draws the new size but macOS often keeps the room of the size before for the Dock (its
    /// usable area, which maximized windows and other apps use): on the user's laptop it kept 52
    /// points for a Dock that took 75, after the Dock went from 32 to 48. A size 0.5 points off,
    /// then the size itself 0.5 s later, gave the right room in 27 of 27 changes between 16 and
    /// 80 (0.3 s also worked in 9 of 9). A Dock restart is not needed.
    @MainActor private func setTileSize(_ size: CGFloat) {
        settling?.cancel()
        Dock.setTileSizeNear(size)
        let work = DispatchWorkItem { [weak self] in
            self?.settling = nil
            Dock.setTileSize(size)
        }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Dock.settleTime, execute: work)
    }

    /// The displays when this last fitted the Dock: their numbers and frames.
    private var lastDisplays: [String]?

    private static func displayID(of screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    @MainActor private func fit(onlyForNewDisplays: Bool = false) {
        // The first step of a size change also tells of a display change. It is not the
        // person's change, and the second step comes.
        guard settling == nil else { return }
        // A Dock setting the person changed since this last set it becomes their own setting,
        // the one put back when this stops (the user's request: their own changes count).
        if let lastSet, let size = Dock.tileSize(), sizedByPerson || abs(size - lastSet) > 0.5,
           var saved = defaults.dictionary(forKey: Self.savedKey) {
            sizedByPerson = true
            saved["tilesize"] = Double(size)
            defaults.set(saved, forKey: Self.savedKey)
        }
        // The same notice comes when only the screens' usable area changes, as it does for
        // each change to the Dock's own size, edge or auto-hide. Those are the person's (or
        // another app's), and they stay until the displays change (the user's request).
        let displays = NSScreen.screens.map { "\(Self.displayID(of: $0)) \(NSStringFromRect($0.frame))" }
        if onlyForNewDisplays, displays == lastDisplays { return }
        lastDisplays = displays
        guard let screen = NSScreen.screens.first else { return }
        let size = Self.tileSize(forScreenHeight: screen.frame.height, isLaptop: Self.isBuiltIn(screen),
                                 minimum: minimumTileSize)
        if let now = Dock.tileSize(), abs(now - size) > 0.5 { setTileSize(size) }
        lastSet = size
        sizedByPerson = false
    }

    // MARK: Magnification

    // The Dock's own setting, the same one as in System Settings (the owner's request of 22
    // December 2026: "match and respect the native system magnification setting"). This app keeps
    // no copy: Settings reads it from the Dock and writes it to the Dock, and only when the
    // person picks a value.

    /// How many times the Dock's size an icon grows to under the pointer; 0 is off.
    public static func currentMagnification() -> Double {
        guard let large = Dock.magnifiedSize(), let tile = Dock.tileSize() else { return 0 }
        return magnification(isOn: Dock.magnification() == true, tileSize: tile, magnifiedSize: large)
    }

    /// The multiple for the Dock's settings. On with a magnified size no larger than the Dock grows
    /// nothing, but it is on: 1, never off (the owner's report: turned on from the Dock's own menu,
    /// with both sizes 48, it stayed "Off" in Settings).
    static func magnification(isOn: Bool, tileSize: CGFloat, magnifiedSize: CGFloat) -> Double {
        guard isOn, tileSize > 0 else { return 0 }
        return max(1, Double(magnifiedSize / tileSize))
    }

    /// Sets the Dock's own magnification. 1 or less turns it off and keeps the Dock's magnified size.
    public static func setMagnification(_ factor: Double) {
        guard let tile = Dock.tileSize() else { return }
        setMagnification(factor, tileSize: tile)
    }

    private static func setMagnification(_ factor: Double, tileSize: CGFloat) {
        guard let size = magnifiedSize(tileSize: tileSize, factor: factor) else {
            Dock.setMagnification(false)
            return
        }
        // The size first, so the Dock never grows to the old size.
        Dock.setMagnifiedSize(size)
        Dock.setMagnification(true)
    }

    /// The app's own magnification setting of before, a multiple.
    private static let oldMagnificationKey = "fitDock.magnification"

    /// Once, after an update from a version that had its own magnification: a multiple that the
    /// person picked becomes the Dock's own setting. Without one, a run that ended in a crash
    /// gets the Dock's own setting back.
    private func moveOldMagnification() {
        var saved = defaults.dictionary(forKey: Self.savedKey) ?? [:]
        if let chosen = defaults.object(forKey: Self.oldMagnificationKey) as? Double {
            if let tile = lastSet ?? Dock.tileSize() { Self.setMagnification(chosen, tileSize: tile) }
            defaults.removeObject(forKey: Self.oldMagnificationKey)
        } else {
            Self.putBackOldMagnification(saved)
        }
        if saved["magnification"] != nil {
            saved["magnification"] = nil
            saved["largesize"] = nil
            defaults.set(saved, forKey: Self.savedKey)
        }
    }

    private static func putBackOldMagnification(_ saved: [String: Any]) {
        guard let on = saved["magnification"] as? Bool else { return }
        if let size = saved["largesize"] as? Double { Dock.setMagnifiedSize(CGFloat(size)) }
        if Dock.magnification() != on { Dock.setMagnification(on) }
    }

    /// The magnified size for a multiple of the Dock's size, in points: never more than the
    /// largest the Dock allows. Nil for 1 or less, which is off.
    public static func magnifiedSize(tileSize: CGFloat, factor: Double) -> CGFloat? {
        guard factor > 1.001 else { return nil }
        return min(tileRange.upperBound, (tileSize * CGFloat(factor)).rounded())
    }

    /// The choices for a Dock of this size: 0 (off), then every tenth from 1.1 up to the largest
    /// multiple that the Dock's largest magnified size (128 points) allows. A value between them,
    /// set in System Settings, is a choice of its own while the Dock has it (`current`), so the
    /// menu shows what the Dock has; so is 1, on with no growth.
    public static func magnificationChoices(tileSize: CGFloat, current: Double = 0) -> [Double] {
        let largest = max(11, Int((tileRange.upperBound * 10 / max(tileSize, 1)).rounded(.down)))
        let steps = [0] + (11...largest).map { Double($0) / 10 }
        let shown = shownMagnification(current)
        return steps.contains(shown) ? steps : (steps + [shown]).sorted()
    }

    /// A multiple as the menu shows it: in hundredths, and 0 only when it is off.
    public static func shownMagnification(_ current: Double) -> Double {
        (current * 100).rounded() / 100
    }

    /// "1.5×", or "1.47×" for a value between the steps.
    public static func magnificationTitle(_ factor: Double) -> String {
        let isStep = abs(factor * 10 - (factor * 10).rounded()) < 0.001
        return String(format: isStep ? "%.1f×" : "%.2f×", factor)
    }

    /// The Dock's size now, in points.
    public static func currentTileSize() -> CGFloat? { Dock.tileSize() }

    /// About a thirtieth of the display's height (48 on the user's 1440-high screen), snapped
    /// to the nearest standard size, and never less than `minimum`. A laptop's own screen gets
    /// the minimum itself (the user's request of 6 December 2026: a laptop goes down to 16 when
    /// the person picks 16), since a thirtieth of its height is 32.
    public static func tileSize(forScreenHeight height: CGFloat, isLaptop: Bool = false,
                                minimum: CGFloat = tileRange.lowerBound) -> CGFloat {
        if isLaptop { return min(max(minimum, tileRange.lowerBound), tileRange.upperBound) }
        let wanted = height / 30
        let fitted = tileSizes.min { abs($0 - wanted) < abs($1 - wanted) } ?? 48
        return min(max(fitted, minimum), tileRange.upperBound)
    }

    /// Whether this is a laptop's own screen.
    static func isBuiltIn(_ screen: NSScreen) -> Bool {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return false }
        return CGDisplayIsBuiltin(number.uint32Value) != 0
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
        private static let getMagnify = dlsym(handle, "CoreDockIsMagnificationEnabled").map { unsafeBitCast($0, to: GetBool.self) }
        private static let setMagnify = dlsym(handle, "CoreDockSetMagnificationEnabled").map { unsafeBitCast($0, to: SetBool.self) }
        private static let getLarge = dlsym(handle, "CoreDockGetMagnificationSize").map { unsafeBitCast($0, to: GetFloat.self) }
        private static let setLarge = dlsym(handle, "CoreDockSetMagnificationSize").map { unsafeBitCast($0, to: SetFloat.self) }

        static var available: Bool { getHide != nil && setHide != nil && getTile != nil && setTile != nil }

        static func autoHide() -> Bool? { getHide?() }
        static func setAutoHide(_ hide: Bool) { setHide?(hide) }

        /// In points. The Dock's own value is a share of its size slider: 48 points read 0.2857.
        static func tileSize() -> CGFloat? {
            getTile.map { points($0()) }
        }

        static func setTileSize(_ points: CGFloat) {
            setTile?(share(points))
        }

        /// The wait between the two steps of a size change (see `FitDockFeature.setTileSize`).
        static let settleTime: TimeInterval = 0.5

        /// The first step of a size change: 0.5 points from `points`, towards the middle of
        /// the slider, so it is a change at 128 too.
        static func setTileSizeNear(_ points: CGFloat) {
            setTileSize(points < tileRange.upperBound ? points + 0.5 : points - 0.5)
        }

        static func magnification() -> Bool? { getMagnify?() }
        static func setMagnification(_ on: Bool) { setMagnify?(on) }

        /// In points, on the same 16–128 scale as the size (measured: 0.5 reads 72).
        static func magnifiedSize() -> CGFloat? { getLarge.map { points($0()) } }
        static func setMagnifiedSize(_ points: CGFloat) { setLarge?(share(points)) }

        private static func points(_ share: Float) -> CGFloat {
            tileRange.lowerBound + CGFloat(share) * (tileRange.upperBound - tileRange.lowerBound)
        }

        private static func share(_ points: CGFloat) -> Float {
            Float(min(1, max(0, (points - tileRange.lowerBound) / (tileRange.upperBound - tileRange.lowerBound))))
        }
    }
}
