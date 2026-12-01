import AppKit
import ApplicationServices

/// One item of the real Dock, as its accessibility tree shows it.
struct DockMirrorItem: Equatable {
    enum Kind: Equatable {
        case app
        case folder
        case file
        case trash
        case separator
        /// A web link or anything else the Dock can hold.
        case other
    }

    let kind: Kind
    let title: String
    let url: URL?
    let isRunning: Bool
    /// The badge the app shows on its icon (`AXStatusLabel`), such as an unread count.
    let badge: String?
    /// Top-left screen coordinates.
    let frame: CGRect

    /// The same item with no frame, to tell a change of content from a change of place.
    var content: DockMirrorItem {
        DockMirrorItem(kind: kind, title: title, url: url, isRunning: isRunning, badge: badge, frame: .zero)
    }
}

/// The Dock's own settings that change how it looks.
struct DockMirrorSettings: Equatable {
    var edge: String = "bottom"
    var tileSize: CGFloat = 48
    var largeSize: CGFloat = 48
    var magnifies = false
    var autoHides = false
    var autoHideDelay: Double = 0.5
    var autoHideTimeModifier: Double = 1
    var showsIndicators = true
    /// How each folder in the Dock shows: as its folder icon, or as a stack of its newest
    /// items. Keyed by the folder's standardized URL.
    var folderShowsAsFolder: [URL: Bool] = [:]
    /// The order of each folder's items in its list: 1 name, 2 date added, 3 date modified,
    /// 4 date created, 5 kind.
    var folderArrangement: [URL: Int] = [:]

    static func read() -> DockMirrorSettings {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        func value<T>(_ key: String) -> T? { CFPreferencesCopyAppValue(key as CFString, domain) as? T }
        var settings = DockMirrorSettings()
        settings.edge = value("orientation") ?? "bottom"
        settings.tileSize = CGFloat((value("tilesize") as NSNumber?)?.doubleValue ?? 48)
        settings.magnifies = (value("magnification") as NSNumber?)?.boolValue ?? false
        settings.largeSize = CGFloat((value("largesize") as NSNumber?)?.doubleValue ?? Double(settings.tileSize))
        settings.autoHides = (value("autohide") as NSNumber?)?.boolValue ?? false
        settings.autoHideDelay = (value("autohide-delay") as NSNumber?)?.doubleValue ?? 0.5
        settings.autoHideTimeModifier = (value("autohide-time-modifier") as NSNumber?)?.doubleValue ?? 1
        settings.showsIndicators = (value("show-process-indicators") as NSNumber?)?.boolValue ?? true
        for tile in (value("persistent-others") as [[String: Any]]?) ?? [] {
            guard let data = tile["tile-data"] as? [String: Any],
                  let file = data["file-data"] as? [String: Any],
                  let string = file["_CFURLString"] as? String,
                  let url = URL(string: string)?.standardizedFileURL else { continue }
            settings.folderShowsAsFolder[url] = (data["displayas"] as? NSNumber)?.intValue == 1
            settings.folderArrangement[url] = (data["arrangement"] as? NSNumber)?.intValue ?? 1
        }
        return settings
    }
}

/// What the real Dock shows now: its items, their places and the Dock's settings.
struct DockMirrorSnapshot: Equatable {
    var items: [DockMirrorItem]
    /// The frame of the Dock's list of items, which is the frame of its glass along the
    /// Dock. Top-left screen coordinates.
    var listFrame: CGRect
    var settings: DockMirrorSettings
    /// Whether the Trash has something in it.
    var trashIsFull: Bool

    /// The Dock's own element of each item, to press it at once; not part of what is compared.
    var elements: [AXUIElement] = []

    func element(at index: Int) -> AXUIElement? { elements.indices.contains(index) ? elements[index] : nil }

    static func == (a: DockMirrorSnapshot, b: DockMirrorSnapshot) -> Bool {
        a.items == b.items && a.listFrame == b.listFrame && a.settings == b.settings && a.trashIsFull == b.trashIsFull
    }

    /// The items without their frames: what to draw, apart from where.
    var content: [DockMirrorItem] { items.map(\.content) }
}

/// Reads the real Dock through accessibility. Safe off the main thread.
enum DockMirrorReader {
    static func read() -> DockMirrorSnapshot? {
        guard let dock = DockHitTest.dockProcessIdentifier() else { return nil }
        let application = AXUIElementCreateApplication(dock)
        AXUIElementSetMessagingTimeout(application, 0.25)
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXChildrenAttribute as CFString, &children) == .success,
              let lists = children as? [AXUIElement] else {
            // A Dock restarted since (Instant Dock restarts it) has a new process.
            DockHitTest.invalidateDockProcessCache()
            return nil
        }
        // The Dock's first list is its row of items; the others are open stacks and menus.
        guard let list = lists.first(where: { role(of: $0) == kAXListRole }),
              let listFrame = frame(of: list) else { return nil }
        var listChildren: CFTypeRef?
        AXUIElementCopyAttributeValue(list, kAXChildrenAttribute as CFString, &listChildren)
        var items: [DockMirrorItem] = []
        var elements: [AXUIElement] = []
        for element in (listChildren as? [AXUIElement]) ?? [] {
            guard let item = item(element) else { continue }
            items.append(item)
            elements.append(element)
        }
        var snapshot = DockMirrorSnapshot(items: items, listFrame: listFrame, settings: .read(), trashIsFull: trashIsFull())
        snapshot.elements = elements
        return snapshot
    }

    private static let attributes = [
        kAXSubroleAttribute, kAXTitleAttribute, kAXURLAttribute, "AXIsApplicationRunning", "AXStatusLabel",
        kAXPositionAttribute, kAXSizeAttribute,
    ] as CFArray

    private static func item(_ element: AXUIElement) -> DockMirrorItem? {
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes, [], &values) == .success,
              let values = values as? [Any], values.count == 7 else { return nil }
        func string(_ index: Int) -> String? { values[index] as? String }
        var origin = CGPoint.zero, size = CGSize.zero
        guard CFGetTypeID(values[5] as CFTypeRef) == AXValueGetTypeID(),
              CFGetTypeID(values[6] as CFTypeRef) == AXValueGetTypeID(),
              AXValueGetValue(values[5] as! AXValue, .cgPoint, &origin),
              AXValueGetValue(values[6] as! AXValue, .cgSize, &size) else { return nil }
        let url = values[2] as? URL
        let kind: DockMirrorItem.Kind = switch string(0) {
        case "AXApplicationDockItem": .app
        case "AXFolderDockItem": .folder
        case "AXDocumentDockItem", "AXFileDockItem": .file
        case "AXTrashDockItem": .trash
        case "AXSeparatorDockItem": .separator
        default: url?.isFileURL == true && url?.hasDirectoryPath == true ? .folder : .other
        }
        let badge = string(4).flatMap { $0.isEmpty ? nil : $0 }
        return DockMirrorItem(kind: kind, title: string(1) ?? "", url: url,
                              isRunning: (values[3] as? NSNumber)?.boolValue ?? false,
                              badge: badge, frame: CGRect(origin: origin, size: size))
    }

    /// The Dock shows a full Trash when it holds anything. The Trash folder can need Full
    /// Disk Access; without it the Dock's own record of it serves.
    private static func trashIsFull() -> Bool {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: trash.path) {
            return contents.contains { $0 != ".DS_Store" && $0 != ".localized" }
        }
        let domain = "com.apple.dock" as CFString
        return (CFPreferencesCopyAppValue("trash-full" as CFString, domain) as? NSNumber)?.boolValue ?? false
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value)
        return value as? String
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    /// Whether `element` is still the Dock's element for `item` (one read: its file).
    static func isElement(_ element: AXUIElement, for item: DockMirrorItem) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXURLAttribute as CFString, &value) == .success
                || item.url == nil else { return false }
        return (value as? URL) == item.url
    }

    /// The real Dock's item at the same place in its list as `item`, found again, since
    /// elements do not last across Dock changes. Matched by kind, file and name.
    static func element(matching item: DockMirrorItem) -> AXUIElement? {
        guard let dock = DockHitTest.dockProcessIdentifier() else { return nil }
        let application = AXUIElementCreateApplication(dock)
        AXUIElementSetMessagingTimeout(application, 0.25)
        var children: CFTypeRef?
        AXUIElementCopyAttributeValue(application, kAXChildrenAttribute as CFString, &children)
        guard let list = (children as? [AXUIElement])?.first(where: { role(of: $0) == kAXListRole }) else { return nil }
        var listChildren: CFTypeRef?
        AXUIElementCopyAttributeValue(list, kAXChildrenAttribute as CFString, &listChildren)
        for element in (listChildren as? [AXUIElement]) ?? [] {
            guard let found = self.item(element), found.kind == item.kind else { continue }
            if found.url == item.url, found.title == item.title { return element }
        }
        return nil
    }
}
