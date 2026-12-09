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
        save(all)
    }

    /// Saves the entries; drops the oldest when there are more than `limit`.
    private func save(_ entries: [String: Entry]) {
        var all = entries
        if all.count > limit {
            // The oldest first; the key breaks a tie, so the result is always the same.
            let oldest = all.sorted { ($0.value.at, $0.key) < ($1.value.at, $1.key) }
                .prefix(all.count - limit)
            for (key, _) in oldest { all.removeValue(forKey: key) }
        }
        defaults.set(all.mapValues(\.plist), forKey: Self.defaultsKey)
    }

    /// A side that stays smaller than asked by this share or more, at its size from before the
    /// move, is a fixed side (`WindowArranger.followUp`). Finder's rounding is about 5%.
    public static let fixedSideShare: CGFloat = 0.15

    /// The sides that each app keeps at one length whatever is asked, by bundle identifier; a
    /// length of 0 is a side that is not fixed. A learnt side much smaller than asked comes only
    /// from a fixed side (a smallest size is larger), so it counts for every size that is asked
    /// (System Settings keeps a width of 740 at every size, the owner's report of 6 December
    /// 2026: learnt for each asked size alone, each new size placed the window for another width
    /// first, and it jumped). The newest entry gives the length.
    public func fixedSides() -> [String: CGSize] {
        lock.lock()
        defer { lock.unlock() }
        let oldest = clock().timeIntervalSinceReferenceDate - Self.maximumAge
        var found: [String: (width: (CGFloat, Double)?, height: (CGFloat, Double)?)] = [:]
        for (key, entry) in entries() where entry.at >= oldest {
            guard let bar = key.lastIndex(of: "|") else { continue }
            let app = String(key[..<bar])
            let asked = key[key.index(after: bar)...].split(separator: "x").compactMap { Double($0) }
            guard asked.count == 2 else { continue }
            var sides = found[app] ?? (nil, nil)
            if entry.width < asked[0] * (1 - Self.fixedSideShare), entry.at >= sides.width?.1 ?? -.infinity {
                sides.width = (CGFloat(entry.width), entry.at)
            }
            if entry.height < asked[1] * (1 - Self.fixedSideShare), entry.at >= sides.height?.1 ?? -.infinity {
                sides.height = (CGFloat(entry.height), entry.at)
            }
            if sides.width != nil || sides.height != nil { found[app] = sides }
        }
        return found.mapValues { CGSize(width: $0.width?.0 ?? 0, height: $0.height?.0 ?? 0) }
    }

    /// The least length of each side of each app's windows, by bundle identifier; 0 is a side
    /// with no known least length. A side is an app's least length when two entries for
    /// different asked lengths kept it at the same length, larger than asked (OpenClaw keeps a
    /// width of 922 and a height of 628 for 810 × 589 and 907 × 618). It then counts for every
    /// size asked: OpenClaw flipped to 589 × 810 kept 922 wide, more than half again as wide as
    /// asked, so the follow-up took it for an animation, did not learn it, and the window stuck
    /// out of the screen until it was pulled back (the owner's report of 9 December 2026). One
    /// entry is not enough: Terminal rounds to whole rows (768 for 761, 876 for 869) and Reeder
    /// keeps a height that its content needs (756 for 654, 921 for 869). The newest length gives it.
    public func leastSides() -> [String: CGSize] {
        lock.lock()
        defer { lock.unlock() }
        let oldest = clock().timeIntervalSinceReferenceDate - Self.maximumAge
        // For each app and side: (kept length, asked length, when), for every side kept larger.
        var grown: [String: (width: [(CGFloat, CGFloat, Double)], height: [(CGFloat, CGFloat, Double)])] = [:]
        for (key, entry) in entries() where entry.at >= oldest {
            guard let bar = key.lastIndex(of: "|") else { continue }
            let app = String(key[..<bar])
            let asked = key[key.index(after: bar)...].split(separator: "x").compactMap { Double($0) }
            guard asked.count == 2 else { continue }
            var sides = grown[app] ?? ([], [])
            if entry.width > asked[0] + 2 { sides.width.append((CGFloat(entry.width), CGFloat(asked[0]), entry.at)) }
            if entry.height > asked[1] + 2 { sides.height.append((CGFloat(entry.height), CGFloat(asked[1]), entry.at)) }
            grown[app] = sides
        }
        func least(_ sides: [(CGFloat, CGFloat, Double)]) -> CGFloat {
            var best: (length: CGFloat, at: Double)?
            for side in sides {
                let agrees = sides.contains { abs($0.0 - side.0) <= 2 && abs($0.1 - side.1) > 2 }
                if agrees, side.2 >= best?.at ?? -.infinity { best = (side.0, side.2) }
            }
            return best?.length ?? 0
        }
        var found: [String: CGSize] = [:]
        for (app, sides) in grown {
            let size = CGSize(width: least(sides.width), height: least(sides.height))
            if size.width > 0 || size.height > 0 { found[app] = size }
        }
        return found
    }

    /// The size to ask for: a learnt size for this request, else the asked size, with each side
    /// at least its least length and each fixed side at its fixed length. Nil when nothing was
    /// learnt.
    public static func kept(asked: CGSize, learnt: CGSize?, fixed: CGSize?, least: CGSize? = nil) -> CGSize? {
        guard learnt != nil || fixed != nil || least != nil else { return nil }
        var size = learnt ?? asked
        if let least {
            size.width = max(size.width, least.width)
            size.height = max(size.height, least.height)
        }
        if let fixed {
            if fixed.width > 0 { size.width = fixed.width }
            if fixed.height > 0 { size.height = fixed.height }
        }
        return size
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
