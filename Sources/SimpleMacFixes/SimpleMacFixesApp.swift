import AppKit
import ApplicationServices
import KeyboardControlFeature

@main
@MainActor
final class SimpleMacFixesApp: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var features: FeatureController?
    private var updates: UpdateManager?
    private var settings: SettingsWindowController?
    private var menuBar: MenuBarController?
    private var menuBarIcon: MenuBarIconSetting?
    private var launchedAtLogin = false

    static func main() {
        // Helper modes used by display switching; they never show UI.
        if DisplayRecoveryProcess.runIfRequested() { return }
        if DisplayConnectionPrototype.runIfRequested() { return }
        let application = NSApplication.shared
        let delegate = SimpleMacFixesApp()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    /// `simplemacfixes://arrange-windows` and `simplemacfixes://maximize-windows`
    /// (`simplemacfixes-dev://` for the dev build), for
    /// Raycast, Shortcuts or a keyboard tool. A link that opens the app first waits until
    /// the app has started.
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: text), ["arrange-windows", "maximize-windows"].contains(url.host) else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                if url.host == "maximize-windows" { self?.maximizeAllWindows() } else { self?.arrangeWindows() }
            }
        }
    }

    /// A window of this app that the person uses (Settings), not the menu bar icon's own
    /// window, which is always visible.
    private var showsWindow: Bool {
        NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
    }

    private func maximizeAllWindows() {
        guard let features else { return }
        if NSApp.isActive, !showsWindow { NSApp.hide(nil) }
        if AXIsProcessTrusted() { features.maximizeAllWindows() } else { settings?.show() }
    }

    private func arrangeWindows() {
        guard let features else { return }
        // Opening a link brings this app forward. Give the person back the app they
        // were in, unless Settings is open.
        if NSApp.isActive, !showsWindow { NSApp.hide(nil) }
        if AXIsProcessTrusted() {
            features.arrangeWindows()
        } else {
            settings?.show()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Several fixes ask the app under the pointer about a click while the click
        // waits. The system default of 6 seconds lets one busy app freeze every
        // click; set on the system-wide element, this limit applies to every query.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.3)
        let model = AppModel()
        let features = FeatureController()
        let updates = UpdateManager()
        let menuBarIcon = MenuBarIconSetting()
        let settings = SettingsWindowController(model: model, features: features, menuBarIcon: menuBarIcon, updates: updates)
        self.menuBarIcon = menuBarIcon
        self.model = model
        self.features = features
        self.updates = updates
        self.settings = settings
        guard UpdateTestSession.current == nil else { return }
        // Accessibility changes reach every feature through the model's permission refresh.
        model.onAccessibilityChange = { [weak features] in features?.apply() }
        menuBar = MenuBarController(icon: menuBarIcon, features: features,
                                    openSettings: { [weak settings] in settings?.show() },
                                    arrangeWindows: { [weak self] in self?.arrangeWindows() },
                                    maximizeAllWindows: { [weak self] in self?.maximizeAllWindows() })
        features.start()
        model.start()
        // Without the icon, Settings is the only way in. The setup guide covers first launch.
        if !menuBarIcon.isShown, !launchedAtLogin, model.hasCompletedSetup { settings.show() }
    }

    /// Opening the app again while it runs, from Finder, Spotlight or the Dock.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings?.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        features?.stop()
        model?.stop()
    }
}
