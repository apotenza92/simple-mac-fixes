import AppKit

/// An app on this Mac that has windows, by its name in Finder.
public struct InstalledApp: Identifiable, Equatable, Sendable {
    public let name: String
    public let info: AppInfo
    public var id: String { info.bundleIdentifier ?? name }

    /// Every app with windows in the usual app folders and one folder down in them (Microsoft
    /// Office, Setapp), and the apps in `including` (apps the person added from another place).
    /// Read when Settings shows them, so an app installed or removed since shows up or goes
    /// with no list to keep.
    public static func scan(including identifiers: [String] = []) -> [InstalledApp] {
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        let browsers = WindowArranger.browsers()
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        func contents(_ folder: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        var candidates: [URL] = []
        for folder in folders {
            for url in contents(URL(fileURLWithPath: folder)) {
                if url.pathExtension == "app" {
                    candidates.append(url)
                } else if url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    candidates += contents(url).filter { $0.pathExtension == "app" }
                }
            }
        }
        candidates += identifiers.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        for url in candidates {
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                  !seen.contains(id), hasWindows(bundle) else { continue }
            seen.insert(id)
            let name = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
            apps.append(InstalledApp(name: name, info: AppInfo(bundleURL: url, bundleIdentifier: id,
                                                                browsers: browsers)))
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
