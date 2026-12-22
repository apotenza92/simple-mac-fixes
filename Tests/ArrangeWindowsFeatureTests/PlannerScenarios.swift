import CoreGraphics
import Foundation
@testable import ArrangeWindowsFeature

/// Fixed window sets for the golden plans. A scenario holds only what the arranger reads from
/// the system: the usable area, the gap, and each window's app, frame, depth and kept size.
/// The app facts (region, size, rank, hull) come from the same tables the arranger uses.
struct SampleWindow {
    let id: Int
    let app: AppInfo
    let frame: CGRect
    let depth: Int
    var kept: CGSize?
}

struct Scenario {
    let name: String
    let area: CGRect
    let gap: CGFloat
    var windows: [SampleWindow]
    /// The zones. The ultrawide scenarios were recorded when an ultrawide got two middles by
    /// itself; now they set Main slots to 2 (`Sample.twoMainSlots`) and give the same plans.
    var setup: ArrangeSetup = .ownersFirst
}

enum Sample {
    static func app(_ id: String, _ category: String? = nil, browser: Bool = false) -> AppInfo {
        AppInfo(bundleIdentifier: id, category: category, isBrowser: browser)
    }

    static let chrome = app("com.google.Chrome", browser: true)
    static let ardia = app("com.ardia.browser", browser: true)
    static let reeder = app("app.reeder", "public.app-category.news")
    static let music = app("com.apple.Music", "public.app-category.music")
    static let mail = app("com.apple.mail", "public.app-category.productivity")
    static let notes = app("com.apple.Notes")
    static let calendar = app("com.apple.iCal")
    static let reminders = app("com.apple.reminders")
    static let things = app("com.culturedcode.ThingsMac")
    static let messages = app("com.apple.MobileSMS", "public.app-category.social-networking")
    static let messenger = app("com.facebook.messenger.desktop.beta", "public.app-category.social-networking")
    static let archon = app("com.facebook.archon", "public.app-category.social-networking")
    static let messengerDesktop = app("com.facebook.messenger.desktop", "public.app-category.social-networking")
    static let whatsapp = app("net.whatsapp.WhatsApp", "public.app-category.social-networking")
    static let signal = app("org.whispersystems.signal-desktop", "public.app-category.social-networking")
    static let slack = app("com.tinyspeck.slackmacgap")
    static let t3 = app("com.t3tools.t3code", "public.app-category.developer-tools")
    static let butter = app("com.butterpaper.desktop")
    static let word = app("com.microsoft.Word", "public.app-category.productivity")
    static let excel = app("com.microsoft.Excel", "public.app-category.productivity")
    static let xcode = app("com.apple.dt.Xcode", "public.app-category.developer-tools")
    static let claude = app("com.anthropic.claudefordesktop")
    static let finder = app("com.apple.finder")
    static let unknown = app("com.example.unknown")
    static let other = app("com.example.other")

    /// One window for each app in the list: the window's id is its place in the list, the
    /// frame is spread over the screen, the depth is a fixed shuffle (no two the same). Every
    /// window is 900 × 650, so a test of a layout rule has windows of one size.
    static func windows(_ apps: [AppInfo], in area: CGRect, depths: [Int]? = nil,
                        kept: [Int: CGSize] = [:]) -> [SampleWindow] {
        apps.enumerated().map { index, app in
            SampleWindow(id: index, app: app,
                         frame: CGRect(x: area.minX + CGFloat((index * 131) % 600),
                                       y: area.minY + CGFloat((index * 77) % 400), width: 900, height: 650),
                         depth: depths?[index] ?? (index * 7 + 3) % 29, kept: kept[index])
        }
    }

    /// The usable areas of screens from a small laptop to a 6K screen, one on its side, and one
    /// that starts left of zero (the nine the layout tests use).
    static let screens: [(name: String, area: CGRect)] = [
        ("1280x775", CGRect(x: 0, y: 25, width: 1280, height: 775)),
        ("1470x923", CGRect(x: 0, y: 33, width: 1470, height: 923)),
        ("1512x944", CGRect(x: 0, y: 38, width: 1512, height: 944)),
        ("1920x1001", CGRect(x: 0, y: 25, width: 1920, height: 1001)),
        ("2560x1336", CGRect(x: 0, y: 30, width: 2560, height: 1336)),
        ("3008x1592", CGRect(x: 0, y: 25, width: 3008, height: 1592)),
        ("3840x2060", CGRect(x: 0, y: 25, width: 3840, height: 2060)),
        ("1080x1820", CGRect(x: 0, y: 25, width: 1080, height: 1820)),
        ("1920x1055 left of zero", CGRect(x: -1920, y: 25, width: 1920, height: 1055)),
    ]

    static let large = CGRect(x: 0, y: 30, width: 2560, height: 1336)
    static let ultrawide = CGRect(x: 0, y: 30, width: 3440, height: 1336)
    static let laptop = CGRect(x: 0, y: 33, width: 1470, height: 923)

    /// The standard zones with Middle set to `slots` main slots.
    /// The setup with Word, Excel, Butter Paper and Xcode listed as boats in the middle zone,
    /// after the apps listed there. Since 9 December 2026 an app that no zone lists is an oar,
    /// whatever its shape (the Automatic choice was removed), so a test of several boats lists them.
    static func withBoats(_ setup: ArrangeSetup = .ownersFirst) -> ArrangeSetup {
        var setup = setup
        guard let index = setup.zones.firstIndex(where: { $0.id == "middle" }) else { return setup }
        for app in [word, excel, butter, xcode] {
            guard let id = app.bundleIdentifier,
                  !setup.zones.contains(where: { $0.apps.contains { $0.bundleIdentifier == id } }) else { continue }
            setup.zones[index].apps.append(ZoneApp(bundleIdentifier: id, role: .main))
        }
        return setup
    }

    static func mainSlots(_ slots: Int, in setup: ArrangeSetup = .ownersFirst) -> ArrangeSetup {
        var setup = setup
        let index = setup.zones.firstIndex { $0.id == "middle" }!
        if case .mainAndAround(var values) = setup.zones[index].layout {
            values.mainSlots = slots
            setup.zones[index].layout = .mainAndAround(values)
        }
        return setup
    }

    /// The standard zones with two main slots in Middle: what an ultrawide got by itself before.
    static let twoMainSlots = mainSlots(2)

    /// Windows of every region at once, the middle with two hulls.
    static let everyRegion: [AppInfo] = [
        chrome, chrome, reeder, music, mail, notes, calendar, reminders, messages, whatsapp, signal,
        t3, finder, finder, claude, unknown, word,
    ]

    static var all: [Scenario] {
        var list: [Scenario] = []
        // Windows of every region on each of the nine screens.
        for screen in screens {
            list.append(Scenario(name: "every region \(screen.name)", area: screen.area, gap: 8,
                                 windows: windows(everyRegion, in: screen.area)))
        }
        for gap: CGFloat in [0, 32] {
            list.append(Scenario(name: "every region 2560x1336 gap \(Int(gap))", area: large, gap: gap,
                                 windows: windows(everyRegion, in: large)))
        }
        // The middle on the user's screen with 0, 1 and 2 hulls (and more, and only hulls).
        let middles: [(String, [AppInfo])] = [
            ("no hull", [finder, claude, unknown, other, unknown]),
            ("no hull, only Finder", [finder, finder]),
            ("no hull, one window", [unknown]),
            ("one hull", [t3, finder, claude, unknown, other, unknown]),
            ("one hull alone", [t3]),
            ("one hull, many round it", [t3, finder, finder, claude, unknown, other, unknown, other,
                                         claude, unknown]),
            ("two hulls", [t3, butter, finder, claude, unknown, other]),
            ("two hulls alone", [t3, word]),
            ("three hulls", [t3, word, excel, finder, claude, unknown]),
            ("developer tools are a hull", [xcode, finder, unknown]),
        ]
        for (name, apps) in middles {
            list.append(Scenario(name: "middle \(name) 2560x1336", area: large, gap: 8,
                                 windows: windows(apps, in: large)))
        }
        // The same on a laptop, where the hull keeps its size.
        for (name, apps) in middles where ["no hull", "one hull", "two hulls"].contains(name) {
            list.append(Scenario(name: "middle \(name) 1470x923", area: laptop, gap: 8,
                                 windows: windows(apps, in: laptop)))
        }
        // An ultrawide with two main slots: two middles.
        let wide: [(String, [AppInfo], [Int]?)] = [
            ("no hull", [finder, claude, unknown, other, unknown], nil),
            ("one hull", [t3, finder, claude, unknown, other, unknown], nil),
            ("one hull alone", [t3], nil),
            ("one hull and Finder", [butter, finder], nil),
            ("two hulls", [t3, word, finder, claude, unknown, other, unknown], nil),
            ("two hulls, Word in front", [t3, word, finder, claude, unknown, other, unknown],
             [9, 1, 5, 6, 7, 8, 4]),
            ("two hulls, none is T3", [butter, word, finder, claude, unknown, other, unknown], nil),
            ("two hulls alone", [word, t3], nil),
            ("three hulls", [t3, word, excel, finder, claude, unknown, other], nil),
        ]
        for (name, apps, depths) in wide {
            list.append(Scenario(name: "ultrawide \(name)", area: ultrawide, gap: 8,
                                 windows: windows(apps, in: ultrawide, depths: depths), setup: twoMainSlots))
        }
        list.append(Scenario(name: "ultrawide every region", area: ultrawide, gap: 8,
                             windows: windows(everyRegion, in: ultrawide), setup: twoMainSlots))
        // Chat and the apps with a place in their region's order.
        let chat: [(String, [AppInfo], [Int]?)] = [
            ("chat out of order", [signal, whatsapp, messenger, messages, slack], [0, 1, 2, 3, 4]),
            ("chat in order", [messages, messenger, whatsapp, signal], [0, 1, 2, 3]),
            ("chat reversed", [signal, whatsapp, messenger, messages], [0, 1, 2, 3]),
            ("chat some without a place", [slack, whatsapp, unknown, messages], nil),
            ("organise out of order", [reminders, notes, calendar, mail, things], [0, 1, 2, 3, 4]),
            ("organise in order", [mail, calendar, notes, reminders], [0, 1, 2, 3]),
            // Both Messenger builds open with Messages and WhatsApp (ranks 1 and 2 in the list).
            ("both Messenger builds in order", [messages, archon, messengerDesktop, whatsapp], [0, 1, 2, 3]),
            ("both Messenger builds out of order", [messages, archon, messengerDesktop, whatsapp], [3, 0, 2, 1]),
            // Corner windows and no middle window: Mail and Notes are out of order, chat is in order.
            ("corners only", [mail, notes, messages, whatsapp, chrome, reeder], [1, 0, 2, 3, 4, 5]),
        ]
        for (name, apps, depths) in chat {
            for screen in [large, laptop] {
                list.append(Scenario(name: "\(name) \(Int(screen.width))", area: screen, gap: 8,
                                     windows: windows(apps, in: screen, depths: depths)))
            }
        }
        // Chat with other regions: their windows are cut where they would cover the chat windows.
        list.append(Scenario(name: "chat in reach of the others 2560x1336", area: large, gap: 8,
                             windows: windows([messages, whatsapp, signal, chrome, chrome, music, mail, finder, t3, unknown],
                                              in: large)))
        // Finder in front is the hull like any other app (no special rule since 9 December 2026);
        // Finder keeps its least size.
        list.append(Scenario(name: "Finder in front 2560x1336", area: large, gap: 8,
                             windows: windows([finder, unknown, other], in: large,
                                              depths: [0, 5, 9])))
        list.append(Scenario(name: "Finder in front 1470x923", area: laptop, gap: 8,
                             windows: windows([finder, finder, claude], in: laptop, depths: [0, 1, 2])))
        // Sizes that the windows kept in the last 5 minutes.
        list.append(Scenario(name: "kept sizes 1470x923", area: laptop, gap: 8,
                             windows: windows([whatsapp, messages, reeder, chrome, finder, claude, t3, unknown], in: laptop,
                                              kept: [0: CGSize(width: 800, height: 600), 2: CGSize(width: 1000, height: 900),
                                                     4: CGSize(width: 1100, height: 760), 5: CGSize(width: 1200, height: 800),
                                                     6: CGSize(width: 1500, height: 1000)])))
        list.append(Scenario(name: "kept sizes 2560x1336", area: large, gap: 8,
                             windows: windows([whatsapp, messages, reeder, chrome, finder, claude, t3, unknown], in: large,
                                              kept: [0: CGSize(width: 800, height: 600), 2: CGSize(width: 1000, height: 900),
                                                     4: CGSize(width: 1100, height: 760), 5: CGSize(width: 1200, height: 800),
                                                     6: CGSize(width: 1500, height: 1000)])))
        list.append(Scenario(name: "kept sizes ultrawide", area: ultrawide, gap: 8,
                             windows: windows([t3, word, finder, claude, unknown, other], in: ultrawide,
                                              kept: [0: CGSize(width: 1500, height: 1000), 2: CGSize(width: 1100, height: 760),
                                                     3: CGSize(width: 1300, height: 900)]),
                             setup: twoMainSlots))
        list.append(Scenario(name: "nothing", area: large, gap: 8, windows: []))
        // Each window keeps its own size, so the windows of the golden plans have sizes that
        // differ (the owner's request of 9 December 2026).
        return list.map { $0.varied() }
    }
}

extension Scenario {
    /// The same windows with sizes that differ: 700 to 1799 wide and 480 to 1039 high, by the
    /// window's id. Some are larger than X Large on a small screen.
    func varied() -> Scenario {
        var copy = self
        copy.windows = windows.map { window in
            var frame = window.frame
            frame.size = CGSize(width: CGFloat(700 + (window.id * 211) % 1100),
                                height: CGFloat(480 + (window.id * 97) % 560))
            return SampleWindow(id: window.id, app: window.app, frame: frame, depth: window.depth, kept: window.kept)
        }
        return copy
    }
}
