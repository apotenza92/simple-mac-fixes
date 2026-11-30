import AppKit
import ApplicationServices

/// The room the Dock takes on a screen, read from the Dock itself at each arrange, so the person's
/// own Dock settings count: its size, its edge, and auto-hide. AppKit's usable area
/// (`visibleFrame`) did not change when the Dock's auto-hide changed on the user's Mac, so the
/// windows kept clear of a Dock that was no longer there.
enum DockSpace {
    /// The usable part of `screen` (in Accessibility coordinates, y down), less the menu bar at
    /// `menuBarHeight` and the Dock when it shows on that screen.
    static func usableArea(of screen: CGRect, menuBarHeight: CGFloat) -> CGRect {
        var area = CGRect(x: screen.minX, y: screen.minY + menuBarHeight,
                          width: screen.width, height: screen.height - menuBarHeight)
        guard !autoHides(), let dock = dockFrame(), dock.intersects(screen) else { return area }
        // The Dock is against one edge. Keep the windows clear of that edge.
        let toBottom = screen.maxY - dock.minY
        let toLeft = dock.maxX - screen.minX
        let toRight = screen.maxX - dock.minX
        if dock.width >= dock.height {
            area.size.height -= max(0, toBottom)
        } else if dock.midX < screen.midX {
            area.origin.x += max(0, toLeft)
            area.size.width -= max(0, toLeft)
        } else {
            area.size.width -= max(0, toRight)
        }
        return area
    }

    private typealias GetBool = @convention(c) () -> Bool
    private static let handle = dlopen(
        "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)
    private static let getAutoHide = dlsym(handle, "CoreDockGetAutoHideEnabled").map { unsafeBitCast($0, to: GetBool.self) }

    static func autoHides() -> Bool { getAutoHide?() ?? false }

    /// The frame of the Dock's row of icons, in Accessibility coordinates.
    static func dockFrame() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &children) == .success,
              let elements = children as? [AXUIElement] else { return nil }
        for element in elements {
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
            guard (role as? String) == kAXListRole as String else { continue }
            var position: CFTypeRef?, size: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
                  AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
                  let position, let size else { continue }
            var point = CGPoint.zero, extent = CGSize.zero
            AXValueGetValue(position as! AXValue, .cgPoint, &point)
            AXValueGetValue(size as! AXValue, .cgSize, &extent)
            return CGRect(origin: point, size: extent)
        }
        return nil
    }
}
