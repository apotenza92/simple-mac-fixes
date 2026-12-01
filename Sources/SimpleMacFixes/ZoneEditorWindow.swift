import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window: where the person edits the zone at each place and lists apps in them.
/// Opened from Edit Zones… in Settings only, made once and reused, like Settings. Changes save
/// at once, so it has no OK or Cancel. It opens on the zone chosen last. One fixed size, small
/// enough for a laptop screen (the owner's request: not resizable and not massive).
@MainActor
final class ZoneEditorWindowController {
    static let zoneKey = "zoneEditorZone"
    /// Fits the usable area of a 13-inch laptop (1470 × 956 points less the menu bar and Dock).
    static let size = CGSize(width: 1080, height: 740)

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
            host.sizingOptions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Zones"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(Self.size)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
