import CoreGraphics
import Foundation

/// The five places on the screen where a kind of app keeps its windows: the four
/// corners and the middle, after John Siracusa's way of laying out a large screen.
public enum WindowRegion: String, CaseIterable, Codable, Sendable {
    case topLeft, topRight, middle, bottomLeft, bottomRight

    public var title: String {
        switch self {
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .middle: "Middle"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        }
    }

    /// The kind of app that starts there.
    public var kind: String {
        switch self {
        case .topLeft: "Browsers"
        case .topRight: "Reading, music and video"
        case .middle: "Work, and every app not sorted elsewhere"
        case .bottomLeft: "Mail, notes, files and plans"
        case .bottomRight: "Chat and calls"
        }
    }

    /// The screen corner the region keeps its windows in. None for the middle.
    public var corner: WindowLayout.Corner? {
        switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        case .middle: nil
        }
    }

    /// Every window of this region keeps a part in view whichever window of any region is in
    /// front: at the user's request, chat is always in reach.
    public var isPriority: Bool { self == .bottomRight }

    /// The size of a window with no shape of its own, at the user's request their Raycast
    /// sizes xSmall to xLarge.
    var windowSize: CGSize {
        switch self {
        case .bottomRight: CGSize(width: 768, height: 576)
        case .topRight: CGSize(width: 960, height: 680)
        case .bottomLeft: CGSize(width: 1152, height: 768)
        case .topLeft: CGSize(width: 1280, height: 800)
        case .middle: CGSize(width: 1440, height: 860)
        }
    }
}

/// The shape a kind of app needs, so that its sidebars and lists stay in view: the list of
/// chats in a chat app, the mailboxes in a mail app, all three panes in a reader.
public enum AppShape: String, CaseIterable, Sendable {
    /// One list with a sidebar: thin and tall (Reminders, to-do apps).
    case tallList
    /// Sidebar, list and content side by side (Mail, Notes, Reeder).
    case threePanes
    /// A list of chats beside the open chat (Messages, WhatsApp).
    case chat
    /// A sidebar beside a library (Music, Spotify, TV).
    case player
    case browser
    /// Documents and code.
    case document

    /// How every app of this kind is sized on any screen (`SizeRule`).
    public var rule: SizeRule {
        switch self {
        case .browser:
            SizeRule(width: 0.68, height: 0.85, minWidth: 1250, maxWidth: 1800, minHeight: 760, maxHeight: 1400,
                     ratios: 1.4...1.6)
        case .threePanes:
            SizeRule(width: 0.45, height: 0.6, minWidth: 960, maxWidth: 1500, minHeight: 600, maxHeight: 1000,
                     ratios: 1.33...1.6)
        case .chat:
            SizeRule(width: 0.3, height: 0.45, minWidth: 660, maxWidth: 1000, minHeight: 500, maxHeight: 800,
                     ratios: 1.2...1.5)
        case .player:
            SizeRule(width: 0.45, height: 0.58, minWidth: 980, maxWidth: 1500, minHeight: 600, maxHeight: 1000,
                     ratios: 1.4...1.6)
        case .tallList:
            SizeRule(width: 0.23, height: 0.75, minWidth: 480, maxWidth: 700, minHeight: 600, maxHeight: 1100,
                     ratios: 0.5...0.8)
        case .document:
            // A hull (T3 Code, Butter Paper) is always 3:2 (the user's request: taller than 16:9).
            SizeRule(width: 0.56, height: 0.72, minWidth: 1200, maxWidth: 2200, minHeight: 800, maxHeight: 1460,
                     ratios: 1.5...1.5)
        }
    }

    /// The size on the user's 2560 × 1440 screen.
    public var size: CGSize { rule.size(on: AppProfiles.referenceArea) }
}

/// How an app's windows are sized on a screen, at the user's request: a share of the screen's
/// width and of its height, kept between a least and a largest size in points, and between a
/// narrowest and a widest shape. So a larger screen never gives a smaller window: one rule
/// gave 1440 for a browser on 1080p and 1280 on 2560.
public struct SizeRule: Sendable, Equatable {
    /// Shares of the screen's usable width and height.
    public var width: CGFloat
    public var height: CGFloat
    public var minWidth: CGFloat
    public var maxWidth: CGFloat
    public var minHeight: CGFloat
    public var maxHeight: CGFloat
    /// Width to height.
    public var ratios: ClosedRange<CGFloat>

    public func size(on screen: CGSize) -> CGSize {
        // An ultrawide's extra width is room, not size: its width counts as far as a 16:9-ish
        // screen of its height (`shapeWidth`).
        var w = min(max(width * WindowLayout.shapeWidth(of: screen), minWidth), maxWidth)
        var h = min(max(height * screen.height, minHeight), maxHeight)
        if w / h > ratios.upperBound {
            // Too wide: taller first, then narrower.
            h = min(w / ratios.upperBound, maxHeight)
            if w / h > ratios.upperBound { w = max(h * ratios.upperBound, minWidth) }
        } else if w / h < ratios.lowerBound {
            h = w / ratios.lowerBound
        }
        return CGSize(width: min(w, screen.width).rounded(), height: min(h, screen.height).rounded())
    }
}

/// What the app knows about an app, from its bundle, for sorting it.
public struct AppInfo: Sendable, Equatable {
    public let bundleIdentifier: String?
    /// The app's own category, as on the App Store: `public.app-category.music`.
    public let category: String?
    /// The app can open web pages.
    public let isBrowser: Bool

    public init(bundleIdentifier: String?, category: String?, isBrowser: Bool) {
        self.bundleIdentifier = bundleIdentifier
        self.category = category
        self.isBrowser = isBrowser
    }

    /// Reads the app's bundle. `browsers` is the list of apps that can open web pages.
    public init(bundleURL: URL?, bundleIdentifier: String?, browsers: Set<String>) {
        self.bundleIdentifier = bundleIdentifier
        category = bundleURL.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String }
        isBrowser = bundleIdentifier.map { browsers.contains($0) } ?? false
    }
}

/// Which region each app's windows go to and what shape they take. In order: the person's
/// own choice in Settings, a fixed list of well-known apps, the app's own category, whether
/// it is a browser, and last the middle. It is worked out each time, so an app that is
/// installed or removed is sorted with no list to keep up to date.
public struct AppRegions: Equatable, Sendable {
    /// The person's own choices, saved.
    public private(set) var chosen: [String: WindowRegion]

    public static let defaultsKey = "arrangeWindows.chosenRegions"

    public init(chosen: [String: WindowRegion] = [:]) {
        self.chosen = chosen
    }

    public static func load(from defaults: UserDefaults) -> AppRegions {
        let saved = defaults.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
        return AppRegions(chosen: saved.compactMapValues(WindowRegion.init(rawValue:)))
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(chosen.mapValues(\.rawValue), forKey: Self.defaultsKey)
    }

    public func region(for app: AppInfo) -> WindowRegion {
        if let id = app.bundleIdentifier {
            if let region = Self.match(id, in: chosen) ?? Self.match(id, in: Self.known) { return region }
        }
        if let category = app.category, let region = Self.categoryRegions[category] { return region }
        return app.isBrowser ? .topLeft : .middle
    }

    /// Whether the person chose the region, rather than the app sorting it.
    public func isChosen(_ bundleIdentifier: String) -> Bool {
        chosen[bundleIdentifier] != nil
    }

    public mutating func choose(_ region: WindowRegion, for bundleIdentifier: String) {
        chosen[bundleIdentifier] = region
    }

    /// Back to the app's own sorting.
    public mutating func clearChoice(for bundleIdentifier: String) {
        chosen[bundleIdentifier] = nil
    }

    /// The listed identifier that matches best: the longest one, so a beta can differ.
    /// A listing also covers beta and development builds: `com.example.app.beta`
    /// matches `com.example.app`.
    static func match<Value>(_ bundleIdentifier: String, in list: [String: Value]) -> Value? {
        list.filter { matches(listed: $0.key, bundleIdentifier) }.max { $0.key.count < $1.key.count }?.value
    }

    static func matches(listed: String, _ bundleIdentifier: String) -> Bool {
        bundleIdentifier.caseInsensitiveCompare(listed) == .orderedSame
            || bundleIdentifier.lowercased().hasPrefix(listed.lowercased() + ".")
    }

    /// Apps whose category does not say where they belong. "Productivity" holds Mail and
    /// Calendar but also Word and Excel, so it sorts nothing by itself.
    static let known: [String: WindowRegion] = {
        var known: [String: WindowRegion] = [:]
        let lists: [WindowRegion: [String]] = [
            .topLeft: ["com.ardia.browser"],
            .topRight: ["io.raindrop.macapp", "com.apple.podcasts", "com.ranchero.NetNewsWire-Evergreen"],
            // Finder is a work app at the user's request.
            .middle: ["com.t3tools.t3code", "com.anthropic.claudefordesktop", "com.microsoft.Word",
                      "com.butterpaper.desktop", "com.apple.finder"],
            .bottomLeft: [
                "com.apple.mail", "com.apple.Notes", "com.apple.reminders", "com.apple.iCal",
                "com.apple.AddressBook", "com.microsoft.Outlook", "com.microsoft.onenote.mac", "md.obsidian",
                "com.flexibits.fantastical2.mac", "com.culturedcode.ThingsMac", "com.todoist.mac.Todoist",
                "com.omnigroup.OmniFocus4", "com.mimestream.Mimestream", "com.readdle.SparkDesktop",
            ],
            .bottomRight: ["com.apple.mobilephone", "com.tinyspeck.slackmacgap", "com.microsoft.teams2",
                           "us.zoom.xos", "ru.keepcoder.Telegram"],
        ]
        for (region, ids) in lists {
            for id in ids { known[id] = region }
        }
        return known
    }()

    /// Where an app comes in its region, at the user's request: first is in front and lowest in
    /// the cascade, each next one a step further up behind it. Apps with no place come after.
    public func rank(for app: AppInfo) -> Int? {
        app.bundleIdentifier.flatMap { Self.match($0, in: Self.order) }
    }

    static let order: [String: Int] = [
        // Chat.
        "com.apple.MobileSMS": 0, "com.facebook.archon": 1, "com.facebook.messenger.desktop": 1,
        "net.whatsapp.WhatsApp": 2, "org.whispersystems.signal-desktop": 3,
        // Mail, notes and plans.
        "com.apple.mail": 0, "com.apple.iCal": 1, "com.apple.Notes": 2, "com.apple.reminders": 3,
    ]

    static let categoryRegions: [String: WindowRegion] = [
        "public.app-category.social-networking": .bottomRight,
        "public.app-category.music": .topRight,
        "public.app-category.news": .topRight,
        "public.app-category.books": .topRight,
        "public.app-category.video": .topRight,
        "public.app-category.entertainment": .topRight,
    ]
}

/// The shape and size each app's windows take.
public enum AppProfiles {
    public static func shape(for app: AppInfo) -> AppShape? {
        if let id = app.bundleIdentifier, let shape = AppRegions.match(id, in: knownShapes) { return shape }
        switch app.category {
        case "public.app-category.social-networking": return .chat
        case "public.app-category.music", "public.app-category.video": return .player
        case "public.app-category.news": return .threePanes
        case "public.app-category.developer-tools": return .document
        default: return app.isBrowser ? .browser : nil
        }
    }

    /// The usable part of the user's 2560 × 1440 screen.
    public static let referenceArea = CGSize(width: 2560, height: 1336)
    /// The usable part of a 13-inch MacBook Air.
    public static let compactArea = CGSize(width: 1470, height: 890)

    /// The rule for an app: its kind's, or one from its region's size for an app of no known
    /// kind; its least width raised to what shows its main panes (`compactWidths`, `leastWidths`).
    public static func rule(for app: AppInfo, in region: WindowRegion) -> SizeRule {
        var rule = shape(for: app)?.rule ?? {
            let size = region.windowSize
            return SizeRule(width: size.width / referenceArea.width, height: size.height / referenceArea.height,
                            minWidth: size.width * 0.65, maxWidth: size.width * 1.5,
                            minHeight: size.height * 0.65, maxHeight: size.height * 1.5, ratios: 1.2...1.78)
        }()
        if let id = app.bundleIdentifier {
            for list in [compactWidths, leastWidths] {
                if let least = AppRegions.match(id, in: list) {
                    rule.minWidth = max(rule.minWidth, least)
                    rule.maxWidth = max(rule.maxWidth, least)
                }
            }
        }
        return rule
    }

    /// The window size for an app in a region on a screen (`SizeRule`). An app with a measured
    /// width for every pane (`paneWidths`) takes that width when its size comes near it, so a
    /// side panel shows rather than hides just below it.
    public static func size(for app: AppInfo, in region: WindowRegion,
                            screen: CGSize = referenceArea) -> CGSize {
        let rule = rule(for: app, in: region)
        var size = rule.size(on: screen)
        if let id = app.bundleIdentifier, let pane = AppRegions.match(id, in: paneWidths),
           size.width < pane, size.width >= pane * 0.95, pane <= rule.maxWidth, pane <= screen.width {
            let ratio = size.width / size.height
            size = CGSize(width: pane, height: min((pane / ratio).rounded(), screen.height))
        }
        return size
    }

    /// On an ultrawide with two hulls or more, this app's hull goes to the right middle (the
    /// user's choice for T3 Code).
    public static func isRightHull(_ app: AppInfo) -> Bool {
        app.bundleIdentifier.flatMap { AppRegions.match($0, in: rightHulls) } ?? false
    }

    static let rightHulls: [String: Bool] = ["com.t3tools.t3code": true]

    /// The least size of an app's windows anywhere, also round the hull, where windows are
    /// otherwise made smaller to fit: Finder shows all its toolbar buttons, the four view
    /// buttons apart, from 900 wide (measured; at 611 most hid behind a "»" button).
    public static func leastSize(for app: AppInfo) -> CGSize? {
        app.bundleIdentifier.flatMap { AppRegions.match($0, in: leastWidths) }
            .map { CGSize(width: $0, height: ($0 / 1.5).rounded()) }
    }

    static let leastWidths: [String: CGFloat] = ["com.apple.finder": 900]

    /// A large work app: its windows keep their size in the middle and stack from top to
    /// bottom in the centre, rather than going round the hull small (the user's request for
    /// Butter Paper). Documents and code: T3 Code, Butter Paper, Word, developer tools.
    public static func isHull(_ app: AppInfo) -> Bool {
        shape(for: app) == .document
    }

    /// An app whose windows always go round the hull, and never become the hull when no hull
    /// app is open (the user's request for Finder).
    public static func isNeverHull(_ app: AppInfo) -> Bool {
        app.bundleIdentifier.flatMap { AppRegions.match($0, in: neverHulls) } ?? false
    }

    static let neverHulls: [String: Bool] = ["com.apple.finder": true]

    static let knownShapes: [String: AppShape] = [
        "com.apple.reminders": .tallList, "com.culturedcode.ThingsMac": .tallList,
        "com.todoist.mac.Todoist": .tallList, "com.omnigroup.OmniFocus4": .tallList,
        "com.apple.mail": .threePanes, "com.apple.Notes": .threePanes, "com.microsoft.Outlook": .threePanes,
        "com.mimestream.Mimestream": .threePanes, "com.readdle.SparkDesktop": .threePanes,
        "md.obsidian": .threePanes, "com.microsoft.onenote.mac": .threePanes,
        "app.reeder": .threePanes, "io.raindrop.macapp": .threePanes,
        "com.ranchero.NetNewsWire-Evergreen": .threePanes,
        "com.apple.mobilephone": .chat, "com.tinyspeck.slackmacgap": .chat, "com.microsoft.teams2": .threePanes, // chat and calendar side by side, larger than a chat app (the user's request)
        "ru.keepcoder.Telegram": .chat,
        "com.apple.podcasts": .player,
        "com.ardia.browser": .browser,
        // Claude shows its sidebar and chat down to 700 (measured), so it needs no hull's size.
        "com.t3tools.t3code": .document, "com.anthropic.claudefordesktop": .threePanes,
        "com.microsoft.Word": .document, "com.butterpaper.desktop": .document,
    ]

    /// The least width of an app's main level: its main panes (lists and sidebars), from the
    /// same measurements. A side panel may hide (Reeder's sidebar does below 1200; its list and
    /// article showed down to 900).
    static let compactWidths: [String: CGFloat] = [
        "com.t3tools.t3code": 1050,          // sidebar and chat; the right panel hides
        "org.whispersystems.signal-desktop": 800,
        "net.whatsapp.WhatsApp": 800,        // its own smallest size
        "com.facebook.messenger.desktop": 725,
        "com.apple.MobileSMS": 660,
        "com.apple.mail": 914,
        "com.apple.Notes": 700,
        "com.apple.reminders": 570,
        "com.apple.Music": 980,
    ]

    /// The least width at which an app shows every pane. Measured on the user's Mac on
    /// 28 November 2026, from screenshots of each window made narrower in steps. Apps that show
    /// every pane down to their own smallest size are not listed: Messages (660), Messenger
    /// (725), WhatsApp (800), Mail (914), Notes (700), Raindrop.io (800 and less),
    /// Reminders (570), Music (980). Calendar showed no sidebar, so it sets no width.
    static let paneWidths: [String: CGFloat] = [
        // The sidebar, chat and right panel show at 1350; the right panel hides at 1200.
        "com.t3tools.t3code": 1350,
        // A browser's side column (YouTube's, measured) hides below 1100.
        "com.ardia.browser": 1100,
        // The sidebar hides at 1160 and shows at 1200.
        "app.reeder": 1200,
        // At 700 the open chat is cut off on the right.
        "org.whispersystems.signal-desktop": 800,
    ]
}
