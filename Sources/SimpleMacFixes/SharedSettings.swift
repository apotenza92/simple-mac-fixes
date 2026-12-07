import AppKit

/// The dev build shares its settings with the installed app (the user's request), so a switch or
/// a zone set in one is set in the other. The two never run at once (each quits the other), so
/// the dev build takes the installed app's settings as it starts, and writes its own back as
/// they change. A setting that one build removes (Restore Defaults) is removed in the other too.
///
/// Only while the installed app is on this Mac: without it, there is nothing to share, and an
/// empty or old record of its settings must not replace this build's own.
///
/// Not shared: the updater's own state, window places, diagnostics, and each build's record of
/// what it changed and must put back after a crash (the Dock's settings, maximized windows).
@MainActor
final class SharedSettings {
    private static let releaseDomain = "com.apotenza.SimpleMacFixes"

    private static let ownPrefixes = ["SU", "NSWindow Frame", "NSStatusItem", "NSSplitView", "runtime", "didRequest"]
    private static let ownKeys: Set<String> = [
        "arrangeWindows.lastTiming",
        "fitDock.savedDockSettings",
        "instantDock.savedDockSettings",
        "maximize.windowFrames",
        "dockPreviews.heldAutoHide",
    ]

    private static var releaseIsInstalled: Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: releaseDomain) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func isShared(_ key: String) -> Bool {
        !ownKeys.contains(key) && !ownPrefixes.contains { key.hasPrefix($0) }
    }

    private let release: UserDefaults
    private let own: UserDefaults
    private var observer: NSObjectProtocol?
    private var pending: DispatchWorkItem?

    /// Nil unless this is the dev build and the installed app is on this Mac.
    init?(own: UserDefaults = .standard) {
        guard AppIdentity.isDevelopmentBuild, Self.releaseIsInstalled,
              let release = UserDefaults(suiteName: Self.releaseDomain) else { return nil }
        self.release = release
        self.own = own
    }

    /// Takes the installed app's settings. Runs before any feature reads its settings.
    func pull() {
        Self.mirror(from: release, fromDomain: Self.releaseDomain, to: own, toDomain: Bundle.main.bundleIdentifier)
    }

    /// Writes this build's settings back after each change, a second after the last one.
    func startPushing() {
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: own,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.schedulePush() }
        }
    }

    func push() {
        pending?.cancel()
        pending = nil
        Self.mirror(from: own, fromDomain: Bundle.main.bundleIdentifier, to: release, toDomain: Self.releaseDomain)
    }

    private func schedulePush() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.push() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// Makes the shared settings of `target` the same as those of `source`. Only each domain's own
    /// values count, not the registered defaults or the global domain.
    private static func mirror(from source: UserDefaults, fromDomain: String?, to target: UserDefaults, toDomain: String?) {
        guard let fromDomain, let toDomain else { return }
        let wanted = (source.persistentDomain(forName: fromDomain) ?? [:]).filter { isShared($0.key) }
        let current = (target.persistentDomain(forName: toDomain) ?? [:]).filter { isShared($0.key) }
        for (key, value) in wanted where !isEqual(current[key], value) {
            target.set(value, forKey: key)
        }
        for key in current.keys where wanted[key] == nil {
            target.removeObject(forKey: key)
        }
    }

    private static func isEqual(_ lhs: Any?, _ rhs: Any) -> Bool {
        guard let lhs else { return false }
        return (lhs as AnyObject).isEqual(rhs)
    }
}
