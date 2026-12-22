import Foundation

/// The on/off fixes outside keyboard control. Volume and brightness keys keep
/// their own toggles from Simple Mac Keyboard Control.
public enum Feature: String, CaseIterable, Identifiable {
    case finderCut
    case mouseScrollReversal
    case greenButtonMaximize
    case dockWindowPreviews
    case dockFolderFinder
    case fitDock
    case instantDock
    case instantSpaces

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .finderCut: "Cut and paste files"
        case .mouseScrollReversal: "Classic mouse wheel scrolling"
        case .greenButtonMaximize: "Maximize windows"
        case .instantSpaces: "Instant space switching"
        case .instantDock: "Instant Dock"
        case .fitDock: "Fit the Dock to the screen"
        case .dockWindowPreviews: "Window previews in the Dock"
        case .dockFolderFinder: "Open Dock folders in Finder"
        }
    }

    /// Plain language: what the person sees happen, with no system jargon.
    public var detail: String {
        switch self {
        case .finderCut:
            "Press Command-X to cut a file, then Command-V to move it to another folder."
        case .mouseScrollReversal:
            "Mice scroll in the traditional direction. Trackpads aren’t affected."
        case .greenButtonMaximize:
            "The green button makes a window fill the screen while keeping the Dock and menu bar. "
                + "Double-clicking the title bar does the same. Hold Option when clicking for full screen."
        case .dockWindowPreviews:
            "Point at an app in the Dock with more than one window to see them all, even minimized and hidden ones. "
                + "Click one to go to it, or scroll on the app to bring each one forward."
        case .dockFolderFinder:
            "Hold Option and click a folder in the Dock to open it in a Finder window."
        case .instantSpaces:
            "Turns off the slide when you move between spaces with your keyboard shortcuts, so the next space shows at once."
        case .fitDock:
            "Sets the Dock's size to suit the main screen. "
                + "Your own Dock settings come back when you turn this off."
        case .instantDock:
            "Turns off the Dock’s animations. A hidden Dock shows as soon as you point at it, "
                + "and window previews open and close with no fade."
        }
    }

    /// Every fix starts on: the owner's own settings are the defaults (22 December 2026).
    public var enabledByDefault: Bool { true }

    /// Fixes that started on, then off, before every fix started on. Installs from before keep
    /// them as they were.
    public static let formerlyOffByDefault: [Feature] = [.instantDock, .instantSpaces]

    public var defaultsKey: String { "feature.\(rawValue).enabled" }

    public var conflictArea: ConflictingApp.Area {
        switch self {
        case .finderCut: .finderCut
        case .mouseScrollReversal: .mouseScrollReversal
        case .greenButtonMaximize: .greenButtonMaximize
        case .dockWindowPreviews, .dockFolderFinder: .dockClicks
        case .instantSpaces: .spaceSwitching
        case .instantDock, .fitDock: .dockHiding
        }
    }
}

/// Other utilities that would double up on a fix if both ran. They are quit
/// while the overlapping fix is on; Settings notes any that keep running.
public struct ConflictingApp: Equatable {
    public enum Area: Equatable {
        case finderCut, mouseScrollReversal, greenButtonMaximize, spaceSwitching, dockClicks, dockHiding, keyboardControl
    }

    public let name: String
    public let bundleIdentifier: String
    public let area: Area
    /// One of the apps Simple Mac Fixes replaces; it is quit whenever both run.
    public var isReplaced = false

    public static let known: [ConflictingApp] = [
        ConflictingApp(name: "LinearMouse", bundleIdentifier: "com.lujjjh.LinearMouse", area: .mouseScrollReversal),
        ConflictingApp(name: "Scroll Reverser", bundleIdentifier: "com.pilotmoon.scroll-reverser", area: .mouseScrollReversal),
        ConflictingApp(name: "Mos", bundleIdentifier: "com.caldis.Mos", area: .mouseScrollReversal),
        ConflictingApp(name: "UnnaturalScrollWheels", bundleIdentifier: "com.theron.UnnaturalScrollWheels", area: .mouseScrollReversal),
        ConflictingApp(name: "Command X", bundleIdentifier: "com.sindresorhus.Command-X", area: .finderCut),
        ConflictingApp(name: "Macsimize", bundleIdentifier: "pzc.Macsimize", area: .greenButtonMaximize, isReplaced: true),
        ConflictingApp(name: "Dockmint", bundleIdentifier: "pzc.Dockmint", area: .dockClicks, isReplaced: true),
        ConflictingApp(name: "Docktor", bundleIdentifier: "pzc.Docktor", area: .dockClicks, isReplaced: true),
        ConflictingApp(name: "DockDoor", bundleIdentifier: "com.ethanbills.DockDoor", area: .dockClicks),
        ConflictingApp(name: "InSpace", bundleIdentifier: "com.gameslayer999.inspace", area: .spaceSwitching),
        ConflictingApp(name: "Blink", bundleIdentifier: "com.thekoppe.Blink", area: .spaceSwitching),
        ConflictingApp(name: "Simple Mac Keyboard Control", bundleIdentifier: "com.apotenza.KeyControl", area: .keyboardControl, isReplaced: true),
    ]

    /// Matches beta and development builds of the same app too.
    public func matches(_ bundleIdentifier: String) -> Bool {
        bundleIdentifier.caseInsensitiveCompare(self.bundleIdentifier) == .orderedSame
            || bundleIdentifier.lowercased().hasPrefix(self.bundleIdentifier.lowercased() + ".")
    }

    public static func conflicts(in area: Area, runningBundleIdentifiers: [String]) -> [ConflictingApp] {
        known.filter { app in
            app.area == area && !app.isReplaced && runningBundleIdentifiers.contains(where: app.matches)
        }
    }

    /// The old apps this one replaces, which should be quit rather than warned about.
    public static func isReplaced(_ bundleIdentifier: String) -> Bool {
        known.contains { $0.isReplaced && $0.matches(bundleIdentifier) }
    }
}
