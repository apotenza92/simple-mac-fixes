import AppKit
import ArrangeWindowsFeature
import CoreGraphics

/// The windows that are open now, for the Zones window's live preview. Read from the window
/// server's list (`CGWindowListCopyWindowInfo`), front to back, with no Accessibility calls: the
/// read takes about a millisecond, so it is safe on the main thread. A window is one that Arrange
/// Now would move (`OpenWindow.isOrdinary`) on the main screen, of an app that shows in the Dock.
@MainActor
final class OpenWindowsSource: ObservableObject {
    @Published private(set) var windows: [OpenWindow] = []
    /// Each app's facts, read from its bundle once.
    private var infos: [String: AppInfo] = [:]
    private var browsers: (set: Set<String>, readAt: Date)?

    /// Reads the list again. The view changes only when the list did. While a mouse button is down
    /// (a drag of an app row) it reads nothing, so the rows do not move under the pointer: the
    /// next read after the release shows any change.
    func read() {
        guard NSEvent.pressedMouseButtons == 0 else { return }
        let fresh = readWindows()
        if fresh != windows { windows = fresh }
    }

    private func readWindows() -> [OpenWindow] {
        guard let main = NSScreen.screens.first,
              let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // The window server's coordinates: y down from the top of the main screen.
        let screen = CGRect(origin: .zero, size: main.frame.size)
        var result: [OpenWindow] = []
        var apps: [pid_t: NSRunningApplication?] = [:]
        for row in rows {
            guard let pid = (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != ownPID,
                  let layer = (row[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let alpha = (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue,
                  let boundsRow = row[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsRow),
                  OpenWindow.isOrdinary(layer: layer, alpha: alpha, bounds: bounds),
                  OpenWindow.belongs(bounds, to: screen) else { continue }
            if apps[pid] == nil { apps[pid] = .some(NSRunningApplication(processIdentifier: pid)) }
            guard let app = apps[pid] ?? nil, app.activationPolicy == .regular else { continue }
            result.append(OpenWindow(app: info(of: app), name: app.localizedName ?? app.bundleIdentifier ?? "App"))
        }
        return result
    }

    private func info(of app: NSRunningApplication) -> AppInfo {
        let key = app.bundleIdentifier ?? app.bundleURL?.path ?? "pid\(app.processIdentifier)"
        if let known = infos[key] { return known }
        let info = AppInfo(bundleURL: app.bundleURL, bundleIdentifier: app.bundleIdentifier, browsers: browserSet())
        infos[key] = info
        return info
    }

    /// The apps that can open web pages, read again after five minutes.
    private func browserSet() -> Set<String> {
        if let browsers, Date().timeIntervalSince(browsers.readAt) < 300 { return browsers.set }
        let set = WindowArranger.browsers()
        browsers = (set, Date())
        return set
    }
}
