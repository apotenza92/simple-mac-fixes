import CoreGraphics
import Foundation

/// The five regions that Arrange Windows had before zones. Kept only to read the choices that
/// were saved then (`ArrangeSetup.load` moves them to the zones of the same names).
public enum LegacyRegion: String, CaseIterable, Codable, Sendable {
    case topLeft, topRight, middle, bottomLeft, bottomRight

    /// Where the old choices were saved: bundle identifier to the raw value of a region.
    public static let defaultsKey = "arrangeWindows.chosenRegions"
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

extension ZoneWindowSize {
    /// The template for a size that the person chooses for one app (UI: Extra small to Extra
    /// large). Each is a share of the screen between a least and a largest size, as the rules
    /// of the app shapes are, so one choice scales on every screen. The five go up in step: on
    /// any screen a larger choice is never smaller, across or down (`ZoneEditorModelTests`).
    /// Extra small, medium and extra large are the chat, three-panes and browser rules; large is
    /// the document rule's share of the screen with caps below extra large's; small is between
    /// extra small and medium. No app's name is tied to any of them. Tall is not a step of the
    /// five: it is the tall list's own rule, thin and tall, for Reminders and to-do apps.
    public var rule: SizeRule {
        switch self {
        case .extraSmall: AppShape.chat.rule
        case .small:
            SizeRule(width: 0.38, height: 0.52, minWidth: 800, maxWidth: 1200, minHeight: 540, maxHeight: 900,
                     ratios: 1.33...1.5)
        case .medium: AppShape.threePanes.rule
        case .large:
            SizeRule(width: 0.56, height: 0.72, minWidth: 1200, maxWidth: 1700, minHeight: 760, maxHeight: 1200,
                     ratios: 1.4...1.6)
        case .extraLarge: AppShape.browser.rule
        case .tall: AppShape.tallList.rule
        }
    }

    /// The five sizes that go up in step, Extra small to Extra large (all but Tall).
    public static let steps: [ZoneWindowSize] = [.extraSmall, .small, .medium, .large, .extraLarge]

    /// The size nearest to an app shape: the size that the menu of an app's row shows when the
    /// person chose no size for the app.
    public init(nearest shape: AppShape) {
        switch shape {
        case .chat: self = .extraSmall
        case .threePanes, .player: self = .medium
        case .document: self = .large
        case .browser: self = .extraLarge
        case .tallList: self = .tall
        }
    }

    /// The template nearest to an app shape that an earlier version saved (its raw value), so an
    /// old choice still gives about the same size. A tall list becomes Tall. An unknown value is
    /// ignored and gives nil, the app's own size.
    init?(legacyShape raw: String) {
        guard let shape = AppShape(rawValue: raw) else { return nil }
        self.init(nearest: shape)
    }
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

/// The shape and size each app's windows take.
public enum AppProfiles {
    /// The value for the listed identifier that matches best: the longest one, so a beta can
    /// differ. A listing also covers beta and development builds: `com.example.app.beta`
    /// matches `com.example.app`.
    static func match<Value>(_ bundleIdentifier: String, in list: [String: Value]) -> Value? {
        list.filter { matches(listed: $0.key, bundleIdentifier) }.max { $0.key.count < $1.key.count }?.value
    }

    static func matches(listed: String, _ bundleIdentifier: String) -> Bool {
        bundleIdentifier.caseInsensitiveCompare(listed) == .orderedSame
            || bundleIdentifier.lowercased().hasPrefix(listed.lowercased() + ".")
    }

    public static func shape(for app: AppInfo) -> AppShape? {
        if let id = app.bundleIdentifier, let shape = AppProfiles.match(id, in: knownShapes) { return shape }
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

    /// The rule for an app: the template the person chose for it (`ZoneWindowSize.rule`), else
    /// its shape's, or one from its zone's size for other apps; its least width raised to what
    /// shows its main panes (`compactWidths`, `leastWidths`).
    public static func rule(for app: AppInfo, otherAppsSize: ZoneWindowSize, size chosen: ZoneWindowSize? = nil) -> SizeRule {
        var rule = chosen?.rule ?? shape(for: app)?.rule ?? {
            let size = otherAppsSize.size
            return SizeRule(width: size.width / referenceArea.width, height: size.height / referenceArea.height,
                            minWidth: size.width * 0.65, maxWidth: size.width * 1.5,
                            minHeight: size.height * 0.65, maxHeight: size.height * 1.5, ratios: 1.2...1.78)
        }()
        if let id = app.bundleIdentifier {
            for list in [compactWidths, leastWidths] {
                if let least = AppProfiles.match(id, in: list) {
                    rule.minWidth = max(rule.minWidth, least)
                    rule.maxWidth = max(rule.maxWidth, least)
                }
            }
        }
        return rule
    }

    /// The window size for an app in a zone on a screen (`SizeRule`). An app with a measured
    /// width for every pane (`paneWidths`) takes that width when its size comes near it, so a
    /// side panel shows rather than hides just below it.
    public static func size(for app: AppInfo, otherAppsSize: ZoneWindowSize, chosen: ZoneWindowSize? = nil,
                            screen: CGSize = referenceArea) -> CGSize {
        let rule = rule(for: app, otherAppsSize: otherAppsSize, size: chosen)
        var size = rule.size(on: screen)
        if let id = app.bundleIdentifier, let pane = AppProfiles.match(id, in: paneWidths),
           size.width < pane, size.width >= pane * 0.95, pane <= rule.maxWidth, pane <= screen.width {
            let ratio = size.width / size.height
            size = CGSize(width: pane, height: min((pane / ratio).rounded(), screen.height))
        }
        return size
    }

    /// The least size of an app's windows anywhere, also round the hull, where windows are
    /// otherwise made smaller to fit: Finder shows all its toolbar buttons, the four view
    /// buttons apart, from 900 wide (measured; at 611 most hid behind a "»" button).
    public static func leastSize(for app: AppInfo) -> CGSize? {
        app.bundleIdentifier.flatMap { AppProfiles.match($0, in: leastWidths) }
            .map { CGSize(width: $0, height: ($0 / 1.5).rounded()) }
    }

    static let leastWidths: [String: CGFloat] = ["com.apple.finder": 900]

    /// A large work app: its windows keep their size in the middle and stack from top to
    /// bottom in the centre, rather than going round the hull small (the user's request for
    /// Butter Paper). Documents and code: T3 Code, Butter Paper, Word, Excel, developer tools.
    public static func isHull(_ app: AppInfo) -> Bool {
        shape(for: app) == .document
    }

    /// An app whose windows always go round the hull, and never become the hull when no hull
    /// app is open (the user's request for Finder).
    public static func isNeverHull(_ app: AppInfo) -> Bool {
        app.bundleIdentifier.flatMap { AppProfiles.match($0, in: neverHulls) } ?? false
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
        "com.microsoft.Word": .document, "com.microsoft.Excel": .document, "com.butterpaper.desktop": .document,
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
