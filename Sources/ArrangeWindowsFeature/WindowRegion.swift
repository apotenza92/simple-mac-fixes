import CoreGraphics
import Foundation

/// The five regions that Arrange Windows had before zones. Kept only to read the choices that
/// were saved then (`ArrangeSetup.load` moves them to the zones of the same names).
public enum LegacyRegion: String, CaseIterable, Codable, Sendable {
    case topLeft, topRight, middle, bottomLeft, bottomRight

    /// Where the old choices were saved: bundle identifier to the raw value of a region.
    public static let defaultsKey = "arrangeWindows.chosenRegions"
}

/// A shape of window. No app gets a shape now (the owner's request of 9 December 2026: "Remove
/// all special cases"). The shapes stay only to read the old saved `shape` key
/// (`ZoneWindowSize.init(legacyShape:)`) and for the sizes of the preview's placeholders.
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
    /// Use the top five steps of the original seven-step scale. The old Large is
    /// now Medium. The old lower endpoint remains only as a calculation reference.
    private var fraction: CGFloat {
        CGFloat(Self.steps.firstIndex(of: self)! + 2) / 6
    }

    fileprivate static let lowerAnchor = SizeRule(width: 0.30, height: 0.53, minWidth: 0,
        maxWidth: 589, minHeight: 0, maxHeight: 546, ratios: (589.0 / 546)...(589.0 / 546))

    public var shape: CGFloat {
        switch self {
        case .extraSmall: 1050.0 / 763
        case .small: 1280.0 / 872
        case .medium: 1510.0 / 980
        case .large: 1741.0 / 1089
        case .extraLarge: 1971.0 / 1197
        }
    }

    /// Interpolate the two endpoint areas, then recover the sides from this preset's shape.
    func scaled(from small: CGSize, to large: CGSize, portrait: Bool = false) -> CGSize {
        if self == .extraLarge { return large }
        let area = small.width * small.height
        guard area > 0 else { return .zero }
        let target = area * pow(large.width * large.height / area, fraction)
        let ratio = portrait ? 1 / shape : shape
        return CGSize(width: sqrt(target * ratio), height: sqrt(target / ratio))
    }

    public var standardLimit: SizeLimit {
        let shares = scaled(from: CGSize(width: 0.30, height: 0.30 / Self.lowerAnchor.ratios.lowerBound),
                            to: CGSize(width: 0.90, height: 0.90 / Self.extraLarge.shape))
        let cap = scaled(from: CGSize(width: 589, height: 546), to: CGSize(width: 1971, height: 1197))
        return SizeLimit(share: shares.width, largestWidth: cap.width.rounded())
    }

    public var rule: SizeRule { rule(standardLimit) }

    public func rule(_ limit: SizeLimit) -> SizeRule {
        let ratio = shape
        let largest = CGFloat(limit.largestWidth)
        // A screen can constrain one endpoint by width and the other by height.
        // Interpolate after fitting both. Custom limits remain independent.
        let preset = self != .extraLarge && limit == standardLimit ? self : nil
        return SizeRule(width: limit.share, height: limit.heightShare, minWidth: 0,
                        maxWidth: largest, minHeight: 0, maxHeight: (largest / ratio).rounded(),
                        ratios: ratio...ratio, preset: preset)
    }

    /// The five choices in menu order.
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

/// The person's limits for one of the five sizes (the Sizes page; the owner's request of
/// 9 December 2026). The window is the largest of the size's shape inside both.
public struct SizeLimit: Codable, Equatable, Sendable {
    /// The largest share of the screen's width, from 20% to 100%.
    public var share: Double
    /// The largest width in points; the largest height follows from the size's shape.
    public var largestWidth: Double

    public static let shareRange: ClosedRange<Double> = 0.2...1
    public static let widthRange: ClosedRange<Double> = 400...4000

    public init(share: Double, largestWidth: Double) {
        self.share = share
        self.largestWidth = largestWidth
    }

    /// The largest share of the screen's height, from the share of its width: 60% for 40% up to
    /// 88% for 80%, as the built-in sizes have, and never more than the whole height.
    public var heightShare: Double { min(0.32 + 0.7 * share, 1) }

    /// Inside the ranges, the share in whole percents and the width in whole points.
    func clamped() -> SizeLimit {
        let share = share.isFinite ? (min(max(share, Self.shareRange.lowerBound), Self.shareRange.upperBound) * 100).rounded() / 100 : 0.5
        let width = largestWidth.isFinite ? min(max(largestWidth, Self.widthRange.lowerBound), Self.widthRange.upperBound).rounded() : 1280
        return SizeLimit(share: share, largestWidth: width)
    }
}

/// The limits of the five sizes: the person's own, else the built-in ones (`standardLimit`).
/// Saved with the zones (`ArrangeSetup.sizes`), by the size's raw value.
public struct WindowSizes: Codable, Equatable, Sendable {
    /// Only the sizes that the person changed.
    public var limits: [String: SizeLimit]

    public init(limits: [String: SizeLimit] = [:]) {
        self.limits = limits
    }

    public static let standard = WindowSizes()

    public func limit(for size: ZoneWindowSize) -> SizeLimit {
        limits[size.rawValue] ?? size.standardLimit
    }

    public func rule(for size: ZoneWindowSize) -> SizeRule {
        size.rule(limit(for: size))
    }

    /// Sets one size's limits; the built-in ones are saved as no choice.
    public mutating func set(_ limit: SizeLimit, for size: ZoneWindowSize) {
        let fit = limit.clamped()
        limits[size.rawValue] = fit == size.standardLimit.clamped() ? nil : fit
    }

    /// Only known sizes, inside their ranges, and none equal to the built-in limits.
    func normalized() -> WindowSizes {
        var result = WindowSizes()
        for size in ZoneWindowSize.steps {
            // Prefer a current choice when both old and new endpoint limits exist.
            let legacy: SizeLimit? = switch size {
            case .extraSmall: limits["xxSmall"]
            case .extraLarge: limits["xxLarge"]
            default: nil
            }
            if let limit = limits[size.rawValue] ?? legacy { result.set(limit, for: size) }
        }
        return result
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

    var preset: ZoneWindowSize? = nil

    public func size(on screen: CGSize) -> CGSize {
        if let preset {
            let size = preset.scaled(from: ZoneWindowSize.lowerAnchor.size(on: screen),
                                     to: ZoneWindowSize.extraLarge.rule.size(on: screen))
            return CGSize(width: size.width.rounded(), height: size.height.rounded())
        }
        // An ultrawide's extra width is room, not size: its width counts as far as a 16:9-ish
        // screen of its height (`shapeWidth`).
        var w = min(width * WindowLayout.shapeWidth(of: screen), maxWidth)
        var h = min(height * screen.height, maxHeight)
        // The largest window of the shape inside the shares and the largest size: a box too wide
        // gets narrower, one too tall gets shorter.
        if w / h > ratios.upperBound {
            w = h * ratios.upperBound
        } else if w / h < ratios.lowerBound {
            h = w / ratios.lowerBound
        }
        // Then the least size (an app's least width, a tall list's least size): a window made
        // wider for it gets taller too, as far as its largest height, to keep its shape.
        if h < minHeight { h = minHeight }
        if w < minWidth {
            w = minWidth
            if w / h > ratios.upperBound { h = min(w / ratios.upperBound, max(maxHeight, h)) }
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

/// The size each app's windows take. Every app follows the same rules.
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

    /// Portrait, as shares of the same size in Landscape (the owner's request of 22 December 2026:
    /// "can we set portrait to be some % of the landscape in width and height"): narrower and
    /// taller, with 91% of its area, so a size looks about as large either way.
    public static let portraitWidth: CGFloat = 0.7
    public static let portraitHeight: CGFloat = 1.3

    /// A size in Portrait, cut only at the screen's height. Before, a screen too short for X Large
    /// turned on its side made every Portrait size much smaller, also those that fit.
    public static func flippedSize(_ step: ZoneWindowSize, screen: CGSize, sizes: WindowSizes = .standard) -> CGSize {
        let wide = sizes.rule(for: step).size(on: screen)
        return CGSize(width: (wide.width * portraitWidth).rounded(),
                      height: min((wide.height * portraitHeight).rounded(), screen.height))
    }

    /// The usable part of the user's 2560 × 1440 screen.
    public static let referenceArea = CGSize(width: 2560, height: 1336)
    /// The usable part of a 13-inch MacBook Air.
    public static let compactArea = CGSize(width: 1470, height: 890)

    /// The rule for an app: the template the person chose for it (`ZoneWindowSize.rule`), else
    /// the template of the size for other apps. No app has a rule of its own: every app with no
    /// chosen size gets the same size (the owner's request of 9 December 2026: "Remove all
    /// special cases"). A learning system will replace the rules that were here before.
    public static func rule(for app: AppInfo, otherAppsSize: ZoneWindowSize, size chosen: ZoneWindowSize? = nil,
                            sizes: WindowSizes = .standard) -> SizeRule {
        sizes.rule(for: chosen ?? otherAppsSize)
    }

    /// The window size for an app in a zone on a screen (`SizeRule`). With `flipped` (nil: not
    /// flipped), the size is in Portrait, see `flippedSize`.
    public static func size(for app: AppInfo, otherAppsSize: ZoneWindowSize, chosen: ZoneWindowSize? = nil,
                            flipped: Bool? = nil, screen: CGSize = referenceArea,
                            sizes: WindowSizes = .standard) -> CGSize {
        if flipped ?? false {
            let size = flippedSize(chosen ?? otherAppsSize, screen: screen, sizes: sizes)
            return CGSize(width: min(size.width, screen.width), height: size.height)
        }
        return rule(for: app, otherAppsSize: otherAppsSize, size: chosen, sizes: sizes).size(on: screen)
    }
}
