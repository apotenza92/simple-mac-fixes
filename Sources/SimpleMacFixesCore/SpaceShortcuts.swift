import CoreGraphics
import Foundation

/// A keyboard shortcut that moves between desktops.
public struct SpaceShortcut: Equatable {
    public enum Action: Equatable {
        case left, right
    }

    public let keyCode: Int64
    public let modifiers: CGEventFlags
    public let action: Action

    public static func == (lhs: SpaceShortcut, rhs: SpaceShortcut) -> Bool {
        lhs.keyCode == rhs.keyCode && lhs.modifiers == rhs.modifiers && lhs.action == rhs.action
    }
}

/// The system's own "Move left/right a space" shortcuts, read live so the same
/// keys switch instantly. No shortcuts are added.
public enum SpaceShortcuts {
    public static let modifierMask: CGEventFlags = [.maskControl, .maskShift, .maskAlternate, .maskCommand]
    private static let leftIDs = [79, 80], rightIDs = [81, 82]
    private static let noKey: Int64 = 65535

    /// The system's own defaults when a shortcut has never been changed: ⌃← and ⌃→.
    private static let defaults: [Int: (keyCode: Int64, modifiers: CGEventFlags)] = [
        79: (123, .maskControl), 81: (124, .maskControl),
    ]

    public static func current() -> [SpaceShortcut] {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        return parse(CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any])
    }

    public static func parse(_ hotKeys: [String: Any]?) -> [SpaceShortcut] {
        var shortcuts: [SpaceShortcut] = []
        for id in leftIDs + rightIDs {
            let action: SpaceShortcut.Action = leftIDs.contains(id) ? .left : .right
            guard let entry = hotKeys?[String(id)] as? [String: Any] else {
                if let fallback = defaults[id] {
                    shortcuts.append(SpaceShortcut(keyCode: fallback.keyCode, modifiers: fallback.modifiers, action: action))
                }
                continue
            }
            guard (entry["enabled"] as? NSNumber)?.boolValue == true,
                  let value = entry["value"] as? [String: Any],
                  let parameters = value["parameters"] as? [NSNumber], parameters.count == 3 else { continue }
            let keyCode = parameters[1].int64Value
            guard keyCode != noKey else { continue }
            // The saved modifier bits match CGEventFlags; anything else (such as the
            // arrow keys' function-key bit) is ignored.
            let modifiers = CGEventFlags(rawValue: parameters[2].uint64Value).intersection(modifierMask)
            shortcuts.append(SpaceShortcut(keyCode: keyCode, modifiers: modifiers, action: action))
        }
        return shortcuts
    }

    public static func match(keyCode: Int64, flags: CGEventFlags, in shortcuts: [SpaceShortcut]) -> SpaceShortcut? {
        let modifiers = flags.intersection(modifierMask)
        return shortcuts.first { $0.keyCode == keyCode && $0.modifiers == modifiers }
    }
}
