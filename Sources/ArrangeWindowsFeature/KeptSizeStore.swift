import CoreGraphics
import Foundation

/// The smallest size that an app keeps for a window, learnt by the follow-up of an arrange
/// (`WindowArranger.followUp`) and saved in the app's defaults, so it stays after a restart.
/// WhatsApp keeps 800 × 600 when asked for 800 × 533: the next arrange asks for 800 × 600 at once,
/// and the window does not grow out of its place in the cascade.
///
/// The key is the app (its bundle identifier) and the size that was asked (`key(app:asked:)`),
/// since the asked size changes with the screen and the zone, and a smallest size is a fact about
/// the app at that request. The value is the size the window kept. At most `limit` entries are
/// saved, and the oldest go first, so the store cannot grow without end.
public final class KeptSizeStore: @unchecked Sendable {
    /// The store the app uses: the app's own defaults.
    public static let shared = KeptSizeStore(defaults: .standard)

    public static let defaultsKey = "arrangeWindows.keptSizes"
    /// The most entries that are saved.
    public static let defaultLimit = 200

    private let defaults: UserDefaults
    private let limit: Int
    private let clock: @Sendable () -> Date
    /// The screens are arranged at the same time, so a write (read, change, save) is one step.
    private let lock = NSLock()

    public init(defaults: UserDefaults, limit: Int = KeptSizeStore.defaultLimit,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults
        self.limit = max(1, limit)
        self.clock = clock
    }

    /// The key for an app and the size asked for its windows. None for an app with no name.
    public static func key(app: String?, asked: CGSize) -> String? {
        guard let app, !app.isEmpty else { return nil }
        return "\(app)|\(Int(asked.width.rounded()))x\(Int(asked.height.rounded()))"
    }

    /// How long a learnt size counts. A size learnt by mistake (an app that held a wrong size
    /// for a moment) goes after this time; an app's real smallest size is learnt again at once.
    public static let maximumAge: TimeInterval = 30 * 24 * 60 * 60

    /// Every size kept, by key, learnt in the last `maximumAge`. Read once for each arrange, not
    /// once for each window.
    public func sizes() -> [String: CGSize] {
        lock.lock()
        defer { lock.unlock() }
        let oldest = clock().timeIntervalSinceReferenceDate - Self.maximumAge
        return entries().filter { $0.value.at >= oldest }.compactMapValues { $0.size }
    }

    /// Saves the size that an app kept for a size that was asked. Drops the oldest entries when
    /// there are more than `limit`.
    public func remember(_ size: CGSize, app: String?, asked: CGSize) {
        guard let key = Self.key(app: app, asked: asked), size.width > 0, size.height > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        var all = entries()
        all[key] = Entry(width: size.width, height: size.height, at: clock().timeIntervalSinceReferenceDate)
        if all.count > limit {
            // The oldest first; the key breaks a tie, so the result is always the same.
            let oldest = all.sorted { ($0.value.at, $0.key) < ($1.value.at, $1.key) }
                .prefix(all.count - limit)
            for (key, _) in oldest { all.removeValue(forKey: key) }
        }
        defaults.set(all.mapValues(\.plist), forKey: Self.defaultsKey)
    }

    /// Removes every size that was learnt.
    public func clear() {
        Self.clear(in: defaults)
    }

    /// Reset Settings: the next arrange asks every app for its own size again.
    public static func clear(in defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey)
    }

    // MARK: Saved form

    /// One entry as it is saved: a property list of numbers.
    private struct Entry {
        var width: Double
        var height: Double
        /// When it was learnt, in seconds since the reference date.
        var at: Double

        var size: CGSize? { width > 0 && height > 0 ? CGSize(width: width, height: height) : nil }
        var plist: [String: Double] { ["w": width, "h": height, "t": at] }

        init(width: Double, height: Double, at: Double) {
            self.width = width
            self.height = height
            self.at = at
        }

        init?(_ plist: Any) {
            guard let values = plist as? [String: Any],
                  let width = (values["w"] as? NSNumber)?.doubleValue,
                  let height = (values["h"] as? NSNumber)?.doubleValue else { return nil }
            self.init(width: width, height: height, at: (values["t"] as? NSNumber)?.doubleValue ?? 0)
        }
    }

    /// The saved entries. A value that is not a dictionary of entries gives none, and an entry
    /// that does not read is left out, so a damaged value never stops an arrange.
    private func entries() -> [String: Entry] {
        guard let saved = defaults.dictionary(forKey: Self.defaultsKey) else { return [:] }
        return saved.compactMapValues { Entry($0) }
    }
}
