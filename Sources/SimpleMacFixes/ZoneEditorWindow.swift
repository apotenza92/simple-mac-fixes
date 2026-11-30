import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window: where the person adds, edits and deletes zones and lists apps in them.
/// Opened from Edit Zones… in Settings only, made once and reused, like Settings. Changes save
/// at once, so it has no OK or Cancel. It opens on the page chosen last: All Apps or the last zone.
@MainActor
final class ZoneEditorWindowController {
    static let zoneKey = "zoneEditorZone"
    /// True when All Apps was the page chosen last. The last zone stays under `zoneKey`.
    static let allAppsKey = "zoneEditorShowsAllApps"
    static let defaultSize = CGSize(width: 1320, height: 850)
    static let leastSize = CGSize(width: 1120, height: 760)

    private let features: FeatureController
    private let defaults: UserDefaults
    private var window: NSWindow?

    init(features: FeatureController, defaults: UserDefaults = .standard) {
        self.features = features
        self.defaults = defaults
    }

    func show() {
        // Apps installed or removed since the last time.
        features.refreshInstalledApps()
        if window == nil {
            let view = ZoneEditorView(features: features, defaults: defaults)
            let host = NSHostingController(rootView: view)
            // The window's size is the person's, not the content's.
            host.sizingOptions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Zones"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.contentMinSize = Self.leastSize
            window.setContentSize(Self.defaultSize)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
