import AppKit
import ObjectiveC

/// Icons that the Dock draws itself rather than taking from the app's file: Calendar's
/// date, Clock's face and the like come from a Dock tile plug-in in the app, which the Dock
/// loads and asks to draw. The copy loads the same plug-in and draws the view it gives.
@MainActor
enum DockMirrorIcons {
    private static var tiles: [String: DockMirrorTile] = [:]

    /// The app's own Dock tile, if it has a plug-in that draws one. Only Apple's apps, since a
    /// plug-in runs its code in this app.
    static func tile(forApp url: URL, changed: @escaping () -> Void) -> DockMirrorTile? {
        let path = url.standardizedFileURL.path
        if let tile = tiles[path] {
            tile.changed = changed
            return tile.contentView == nil ? nil : tile
        }
        guard path.hasPrefix("/System/"), let bundle = Bundle(url: url),
              let name = bundle.object(forInfoDictionaryKey: "NSDockTilePlugIn") as? String else { return nil }
        let candidates = [bundle.builtInPlugInsURL, bundle.resourceURL].compactMap { $0?.appendingPathComponent(name) }
        guard let pluginURL = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let plugin = Bundle(url: pluginURL), plugin.load(),
              let pluginClass = plugin.principalClass as? NSObject.Type else { return nil }
        let tile = DockMirrorTile()
        tile.changed = changed
        let instance = pluginClass.init()
        tile.plugin = instance
        tiles[path] = tile
        let setDockTile = NSSelectorFromString("setDockTile:")
        guard instance.responds(to: setDockTile) else { return nil }
        instance.perform(setDockTile, with: tile)
        return tile.contentView == nil ? nil : tile
    }
}

/// Stands in for the Dock's tile of one app, for its Dock tile plug-in. The plug-in puts a
/// view in it and asks it to display; the copy draws that view.
@MainActor
final class DockMirrorTile: NSObject {
    @objc var contentView: NSView?
    @objc var size = NSSize(width: 128, height: 128)
    @objc var showsApplicationBadge = true
    @objc var badgeLabel: String?
    @objc var usesIconServices = false
    var plugin: NSObject?
    var changed: () -> Void = {}
    private(set) var image: NSImage?

    /// The plug-in drew something new, such as the next day's date.
    @objc func display() {
        image = nil
        changed()
    }

    /// The plug-in's view drawn at each size the copy can need, as an app icon file holds them.
    func render() -> NSImage? {
        if let image { return image }
        guard let view = contentView else { return nil }
        let points = NSSize(width: 128, height: 128)
        view.frame = NSRect(origin: .zero, size: points)
        let image = NSImage(size: points)
        for pixels in [32, 64, 128, 256, 512] {
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = points
            view.cacheDisplay(in: view.bounds, to: rep)
            image.addRepresentation(rep)
        }
        self.image = image
        return image
    }

    /// A plug-in can call a method of the Dock's own tile that this one lacks. Rather than
    /// stop the app, such a call does nothing and returns nothing.
    override class func resolveInstanceMethod(_ selector: Selector!) -> Bool {
        if super.resolveInstanceMethod(selector) { return true }
        let nothing: @convention(block) (AnyObject) -> AnyObject? = { _ in nil }
        return class_addMethod(self, selector, imp_implementationWithBlock(nothing), "@@:")
    }
}
