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
        // Four shapes are steps of the one scale of sizes (`ZoneWindowSize.rule`), so the size
        // that the size menu shows for an app is the size that the app gets.
        // A browser is Large: at Extra large the owner found Ardia too big (2 December 2026).
        case .browser: ZoneWindowSize.large.rule
        // Documents and code are Medium too (the owner's request of 2 December 2026: of his apps
        // only Ardia, a browser, is Large). They had their own rule before, 56% × 72%, always 3:2.
        case .threePanes, .player, .document: ZoneWindowSize.medium.rule
        case .chat: ZoneWindowSize.extraSmall.rule
        case .tallList:
            SizeRule(width: 0.23, height: 0.75, minWidth: 480, maxWidth: 700, minHeight: 600, maxHeight: 1100,
                     ratios: 0.5...0.8)
        }
    }

    /// The size on the user's 2560 × 1440 screen.
    public var size: CGSize { rule.size(on: AppProfiles.referenceArea) }
}

extension ZoneWindowSize {
    /// The template for a size (UI: Extra small to Extra large): a share of the screen between
    /// a least and a largest size, so one choice scales on every screen. The five are on one
    /// line (the owner's request of 2 December 2026: "equidistance from each other", squarer when
    /// small and wider when large; before, they came from separate app rules and the steps were
    /// uneven). From Extra small to Extra large, in four equal steps:
    /// - the width goes from 32% to 68% of the screen's width (9 points of share a step), at
    ///   least 660 to 1260 points (150 a step) and at most 1000 to 1800 (200 a step);
    /// - the height goes from 49% to 81.5% of the height of the owner's 2560 × 1440 screen
    ///   (about 109 points a step there), which gives each size one shape, width to height:
    ///   1.25, 1.38, 1.47, 1.54 and 1.6. Every screen uses those shapes.
    /// On that screen: 819 × 655, 1050 × 763, 1280 × 872, 1510 × 980, 1741 × 1089. Medium stays
    /// where the owner put it (50%), and the ends are close to the chat and browser rules that
    /// Extra small and Extra large were. A tall window takes one of the five with its width and
    /// height swapped (`ZoneApp.flipped`).
    public var rule: SizeRule {
        guard let step = Self.steps.firstIndex(of: self) else { return AppShape.tallList.rule }
        let t = CGFloat(step) / CGFloat(Self.steps.count - 1)
        let width = 0.32 + (0.68 - 0.32) * t
        let height = 0.49 + (0.815 - 0.49) * t
        let reference = AppProfiles.referenceArea
        let ratio = (width * reference.width) / (height * reference.height)
        let minWidth = 660 + (1260 - 660) * t
        let maxWidth = 1000 + (1800 - 1000) * t
        return SizeRule(width: width, height: height, minWidth: minWidth, maxWidth: maxWidth,
                        minHeight: (minWidth / ratio).rounded(), maxHeight: (maxWidth / ratio).rounded(),
                        ratios: ratio...ratio)
    }

    /// The five sizes that go up in step, Extra small to Extra large.
    public static let steps: [ZoneWindowSize] = allCases

    /// The size nearest to an app shape: the size that the menu of an app's row shows when the
    /// person chose no size for the app.
    public init(nearest shape: AppShape) {
        switch shape {
        case .chat: self = .extraSmall
        case .threePanes, .player, .document: self = .medium
        case .browser: self = .large
        case .tallList: self = .small
        }
    }

    /// The template nearest to an app shape that an earlier version saved (its raw value), so an
    /// old choice still gives about the same size. A tall list becomes Small (`ZoneApp` swaps its
    /// width and height). An unknown value is ignored and gives nil, the app's own size.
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

    /// The size that an app gets when the person chose none, as the size menu names it. Only
    /// the sizes that the owner asked for (2 December 2026: "default small for any apps I haven't
    /// specifically given a preference for"): the app's own (`knownSizes`) and Large for a
    /// browser (Ardia). Nil for every other app, also one with a shape (chat, three panes, player,
    /// document: Extra small and Medium before; a tall list had Tall): it takes the size for other
    /// apps, Small unless the person chose another.
    public static func usualSize(for app: AppInfo) -> ZoneWindowSize? {
        if let id = app.bundleIdentifier, let size = AppProfiles.match(id, in: knownSizes) { return size }
        return shape(for: app) == .browser ? .large : nil
    }

    /// A size on its side: the five sizes with the width and the height swapped. When the largest
    /// of them is higher than the screen, the five heights go up in equal steps from the smallest
    /// (or the screen's height) to the screen's height, so each size is still another height
    /// (the owner's report of 6 December 2026: on the laptop Medium, Large and Extra large were
    /// all as high as the screen, and the choice changed nothing). Each keeps its shape, so a
    /// lower window is also narrower. The app's least width is applied after this (`size`).
    public static func flippedSize(_ step: ZoneWindowSize, screen: CGSize) -> CGSize {
        let size = step.rule.size(on: screen)
        let steps = ZoneWindowSize.steps
        guard let index = steps.firstIndex(of: step), let first = steps.first, let last = steps.last,
              last.rule.size(on: screen).width > screen.height else {
            return CGSize(width: size.height, height: size.width)
        }
        let lowest = min(first.rule.size(on: screen).width, screen.height)
        let height = (lowest + (screen.height - lowest) * CGFloat(index) / CGFloat(steps.count - 1)).rounded()
        return CGSize(width: (size.height * height / size.width).rounded(), height: height)
    }

    /// Whether an app's size is tall when the person chose nothing: a tall list (Reminders, an
    /// earlier request; it had the Tall size before) takes its size with the width and the
    /// height swapped.
    public static func usualFlipped(for app: AppInfo) -> Bool {
        shape(for: app) == .tallList
    }

    /// Apps with a size that the owner chose: Mail Medium (Large for a short time before) and
    /// Finder Small, also when the size for other apps is another. Finder's least width for its
    /// toolbar still counts (`leastWidths`).
    static let knownSizes: [String: ZoneWindowSize] = ["com.apple.finder": .small, "com.apple.mail": .medium]

    /// The usable part of the user's 2560 × 1440 screen.
    public static let referenceArea = CGSize(width: 2560, height: 1336)
    /// The usable part of a 13-inch MacBook Air.
    public static let compactArea = CGSize(width: 1470, height: 890)

    /// The rule for an app: the template the person chose for it (`ZoneWindowSize.rule`), else
    /// its shape's, or the template of its zone's size for other apps; its least width raised to what
    /// shows its main panes (`compactWidths`, `leastWidths`).
    public static func rule(for app: AppInfo, otherAppsSize: ZoneWindowSize, size chosen: ZoneWindowSize? = nil) -> SizeRule {
        // An app with no shape gets the same template as an app with that size chosen, so
        // "Medium" in the size menu is one size (it was a share of a fixed size before).
        var rule = (chosen ?? usualSize(for: app) ?? otherAppsSize).rule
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
    /// With `flipped` (nil: the app's own, `usualFlipped`), see `flippedSize`.
    public static func size(for app: AppInfo, otherAppsSize: ZoneWindowSize, chosen: ZoneWindowSize? = nil,
                            flipped: Bool? = nil, screen: CGSize = referenceArea) -> CGSize {
        if flipped ?? usualFlipped(for: app) {
            let least = app.bundleIdentifier.map { id in
                [compactWidths, leastWidths].compactMap { AppProfiles.match(id, in: $0) }.max() ?? 0
            } ?? 0
            let size = flippedSize(chosen ?? usualSize(for: app) ?? otherAppsSize, screen: screen)
            return CGSize(width: min(max(size.width, least), screen.width), height: size.height)
        }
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
