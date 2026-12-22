@testable import ArrangeWindowsFeature

extension ArrangeSetup {
    /// The built-in setup before the owner's own setup became the default (10 December 2026): the
    /// built-in lists with no sizes and no roles but T3 Code's, every first place at the bottom,
    /// Small for other apps and the oars' Overlap at 50%. Tests of how the zones and the editor
    /// behave use it, so they do not change when the defaults change.
    static let plain = ArrangeSetup(zones: [
        Zone(id: "topLeft", name: "Top left", anchor: .topLeft, layout: .cornerSteps,
             takes: [.browsers], otherAppsSize: .small),
        Zone(id: "topRight", name: "Top right", anchor: .topRight, layout: .cornerSteps,
             takes: [.reading], otherAppsSize: .small),
        Zone(id: "bottomLeft", name: "Bottom left", anchor: .bottomLeft, layout: .cornerSteps,
             takes: [.planning], otherAppsSize: .small,
             apps: ["com.apple.mail", "com.apple.iCal", "com.apple.Notes", "com.apple.reminders"]
                 .map { ZoneApp(bundleIdentifier: $0) }),
        Zone(id: "bottomRight", name: "Bottom right", anchor: .bottomRight, layout: .cornerSteps,
             takes: [.chat], otherAppsSize: .small,
             apps: ["com.apple.MobileSMS", "com.facebook.archon", "com.facebook.messenger.desktop",
                    "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"]
                 .map { ZoneApp(bundleIdentifier: $0) }),
        Zone(id: "top", name: "Top", anchor: .top, layout: .diagonal, otherAppsSize: .small),
        Zone(id: "left", name: "Left", anchor: .left, layout: .diagonal, otherAppsSize: .small),
        Zone(id: "right", name: "Right", anchor: .right, layout: .diagonal, otherAppsSize: .small),
        Zone(id: "bottom", name: "Bottom", anchor: .bottom, layout: .diagonal, otherAppsSize: .small),
        Zone(id: "middle", name: "Middle", anchor: .middle,
             layout: .mainAndAround(MainAndAround(overlap: 0.5)),
             takes: [.work, .other], otherAppsSize: .small,
             apps: [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main)]),
    ], otherAppsSize: .small, overlaps: Overlaps(boats: 0.9, oars: 0.5, diagonal: 0.9)).normalized()

    /// The standard setup from 10 to 22 December 2026 (the owner's first own setup, apps that no
    /// zone lists as oars, boats at 90%). The golden plans use it, so they do not change when the
    /// defaults change.
    static let ownersFirst = ArrangeSetup(zones: [
        Zone(id: "topLeft", name: "Top left", anchor: .topLeft, layout: .cornerSteps,
             takes: [.browsers], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.ardia.browser", size: .large)], firstPlace: .top),
        Zone(id: "topRight", name: "Top right", anchor: .topRight, layout: .cornerSteps,
             takes: [.reading], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.microsoft.teams2", size: .small)], firstPlace: .top),
        Zone(id: "bottomLeft", name: "Bottom left", anchor: .bottomLeft, layout: .cornerSteps,
             takes: [.planning], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.apple.mail", size: .medium),
                    ZoneApp(bundleIdentifier: "com.apple.iCal", size: .small),
                    ZoneApp(bundleIdentifier: "com.apple.Notes"),
                    ZoneApp(bundleIdentifier: "com.apple.reminders", size: .extraSmall)],
             firstPlace: .top),
        Zone(id: "bottomRight", name: "Bottom right", anchor: .bottomRight, layout: .cornerSteps,
             takes: [.chat], otherAppsSize: .usual,
             apps: ["com.apple.MobileSMS", "com.facebook.archon", "com.facebook.messenger.desktop",
                    "net.whatsapp.WhatsApp", "org.whispersystems.signal-desktop"]
                 .map { ZoneApp(bundleIdentifier: $0, size: .extraSmall) },
             firstPlace: .top),
        Zone(id: "top", name: "Top", anchor: .top, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "left", name: "Left", anchor: .left, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "right", name: "Right", anchor: .right, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "bottom", name: "Bottom", anchor: .bottom, layout: .diagonal, otherAppsSize: .usual, firstPlace: .top),
        Zone(id: "middle", name: "Middle", anchor: .middle, layout: .mainAndAround(MainAndAround()),
             takes: [.work, .other], otherAppsSize: .usual,
             apps: [ZoneApp(bundleIdentifier: "com.t3tools.t3code", role: .main, size: .medium),
                    ZoneApp(bundleIdentifier: "ai.openclaw.mac", size: .small, flipped: true),
                    ZoneApp(bundleIdentifier: "com.anthropic.claudefordesktop", role: .main, size: .large),
                    ZoneApp(bundleIdentifier: "com.microsoft.Outlook", role: .main, size: .large),
                    ZoneApp(bundleIdentifier: "com.apple.Music", size: .medium)]),
    ], otherAppsSize: .medium, overlaps: Overlaps(boats: 0.9, oars: 0.8, diagonal: 0.9)).normalized()
}
