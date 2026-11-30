import AppKit

/// An app on this Mac that has windows, by its name in Finder.
public struct InstalledApp: Identifiable, Equatable, Sendable {
    public let name: String
    public let info: AppInfo
    public var id: String { info.bundleIdentifier ?? name }

    /// Every app with windows in the usual app folders. Read when Settings shows them, so an
    /// app installed or removed since shows up or goes with no list to keep.
    public static func scan() -> [InstalledApp] {
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        let browsers = WindowArranger.browsers()
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        for folder in folders {
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)) ?? []
            for url in urls where url.pathExtension == "app" {
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                      !seen.contains(id), hasWindows(bundle) else { continue }
                seen.insert(id)
                let name = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
                apps.append(InstalledApp(name: name, info: AppInfo(bundleURL: url, bundleIdentifier: id,
                                                                    browsers: browsers)))
            }
        }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Menu bar and background apps have no windows to arrange.
    private static func hasWindows(_ bundle: Bundle) -> Bool {
        func flag(_ key: String) -> Bool {
            let value = bundle.object(forInfoDictionaryKey: key)
            return (value as? Bool) ?? ((value as? String).map { $0 == "1" || $0.lowercased() == "yes" } ?? false)
        }
        return !flag("LSUIElement") && !flag("LSBackgroundOnly")
    }
}
