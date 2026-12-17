import AppKit
import SimpleMacFixesCore
import ApplicationServices
import os

/// The room the Dock really takes. The usable area that macOS gives (`visibleFrame`) can keep
/// the room of an earlier Dock size: on the user's laptop, after the Dock grew from 32 to 48, it
/// still kept 52 points for a Dock that took 75, so a maximized window went over the Dock; after
/// a change from 48 to 32 it kept 72 for a Dock that needed 52. The Dock's own frame (its row of
/// icons, read through Accessibility) is the true answer, so it sets the Dock's edge of the area
/// both ways. `FitDockFeature` makes macOS take each of its size changes (see its
/// `setTileSize`), but a size set in another way can still leave macOS's value behind.
enum DockRoom {
    /// macOS keeps the Dock's row less this many points: measured on the user's laptop at
    /// sizes 16, 24, 32, 48, 64 and 80, after macOS took each size.
    static let systemOverlap: CGFloat = 4

    /// `visibleFrame` (AppKit coordinates, y up) with its Dock edge where the Dock is.
    /// `dock` is in AppKit coordinates too. Nil, or a Dock on another screen, changes nothing.
    static func usableFrame(screenFrame: CGRect, visibleFrame: CGRect, dock: CGRect?,
                            held: Bool = DockAutoHideHold.shared.isHeld) -> CGRect {
        if held {
            // AppKit can temporarily reserve the preview Dock's edge, even with a nil dock.
            return CGRect(x: screenFrame.minX, y: screenFrame.minY,
                          width: screenFrame.width, height: visibleFrame.maxY - screenFrame.minY)
        }
        guard let dock, dock.intersects(screenFrame) else { return visibleFrame }
        var area = visibleFrame
        if dock.width >= dock.height {
            // A bottom Dock.
            let top = min(max(dock.maxY - systemOverlap, screenFrame.minY), visibleFrame.maxY)
            area.origin.y = top
            area.size.height = visibleFrame.maxY - top
        } else if dock.midX < screenFrame.midX {
            let right = min(max(dock.maxX - systemOverlap, screenFrame.minX), visibleFrame.maxX)
            area.origin.x = right
            area.size.width = visibleFrame.maxX - right
        } else {
            let left = max(min(dock.minX + systemOverlap, screenFrame.maxX), visibleFrame.minX)
            area.size.width = left - visibleFrame.minX
        }
        guard area.width > 0, area.height > 0 else { return visibleFrame }
        return area
    }

    /// The Dock's frame in AppKit coordinates, or nil when it hides itself or cannot be read.
    /// Kept for half a second, since Maximize All asks once for each window at the same time.
    static func current(primaryHeight: CGFloat) -> CGRect? {
        guard !DockAutoHideHold.shared.isHeld else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        let ax: CGRect? = cache.withLock { cached in
            if let cached, now - cached.time < 0.5 { return cached.frame }
            let frame = DockAutoHideHold.shared.autoHides ? nil : readDockFrame()
            cached = (now, frame)
            return frame
        }
        guard let ax else { return nil }
        // Accessibility measures down from the top of the main display.
        return CGRect(x: ax.minX, y: primaryHeight - ax.maxY, width: ax.width, height: ax.height)
    }

    /// Makes macOS take the Dock's room when it keeps one more than 2 points from the Dock's
    /// real one (it reported 72 for 73 when right): sets the Dock's size again in two steps, 0.5
    /// points off and then its own size 0.5 s later (as `FitDockFeature.setTileSize` does;
    /// measured right in 27 of 27 changes). For a size set in one step by the person or another
    /// app: AppKit apps keep their windows inside macOS's room, so Finder, maximized, stopped 13
    /// points short of a Dock made smaller. At most 2 tries for one Dock frame until macOS
    /// agrees, so a Dock that macOS never agrees with is not set again and again (a limit of
    /// one try each 5 s missed a second change made 4.6 s after the first). It waits on the
    /// calling thread: call it off the main thread.
    static func makeMacOSAgree() {
        let screens = NSScreen.screens
        let primaryHeight = (screens.first { $0.frame.origin == .zero } ?? screens.first)?.frame.maxY ?? 0
        guard let dock = current(primaryHeight: primaryHeight),
              let screen = screens.first(where: { $0.frame.intersects(dock) }) else { return }
        let real = usableFrame(screenFrame: screen.frame, visibleFrame: screen.visibleFrame, dock: dock)
        let kept = screen.visibleFrame
        let agrees = abs(real.minX - kept.minX) <= 2 && abs(real.minY - kept.minY) <= 2
            && abs(real.maxX - kept.maxX) <= 2
        let allowed = tries.withLock { state -> Bool in
            if agrees {
                state = (nil, 0)
                return false
            }
            if state.frame == dock, state.count >= 2 { return false }
            state = (dock, state.frame == dock ? state.count + 1 : 1)
            return true
        }
        if allowed {
            log.info("macOS keeps \(NSStringFromRect(kept), privacy: .public) for the Dock at \(NSStringFromRect(dock), privacy: .public): setting its size again")
        }
        guard allowed, let getTile, let setTile else { return }
        let share = getTile()
        let step: Float = 0.5 / 112
        setTile(share + step <= 1 ? share + step : share - step)
        Thread.sleep(forTimeInterval: 0.5)
        setTile(share)
    }

    private static let log = Logger(subsystem: "com.apotenza.SimpleMacFixes", category: "DockRoom")

    private static let tries = OSAllocatedUnfairLock<(frame: CGRect?, count: Int)>(initialState: (nil, 0))

    private typealias GetFloat = @convention(c) () -> Float
    private typealias SetFloat = @convention(c) (Float) -> Void
    private static let getTile = dlsym(handle, "CoreDockGetTileSize").map { unsafeBitCast($0, to: GetFloat.self) }
    private static let setTile = dlsym(handle, "CoreDockSetTileSize").map { unsafeBitCast($0, to: SetFloat.self) }

    /// Reads the Dock again on the next call: it changed.
    static func forget() {
        cache.withLock { $0 = nil }
    }

    private static let cache = OSAllocatedUnfairLock<(time: TimeInterval, frame: CGRect?)?>(initialState: nil)

    private static let handle = dlopen(
        "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)

    /// The frame of the Dock's row of icons, in Accessibility coordinates (y down).
    private static func readDockFrame() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.1)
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
