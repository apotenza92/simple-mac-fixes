import AppKit
import CoreGraphics
import Foundation
import IOKit
import IOKit.hid

/// Caps Lock becomes Hyper (Control-Option-Command), Escape when pressed alone. Under Hyper,
/// some keys move and delete text, and some open apps (`HyperKey`). Brought over from the user's Karabiner rules.
///
/// Caps Lock reports no release, so each keyboard sends F18 for it instead (`UserKeyMapping`,
/// set on each keyboard while this runs, kept for any other mapping that keyboard has, and
/// taken away when it stops, and at the next start after a crash). The keys are caught at the
/// HID level on a thread of their own, as the desktop shortcuts are, so a key press never waits
/// on the rest of the app. The tap must come before the desktop shortcuts' tap, so that it
/// sees Hyper's modifiers: `FeatureController` starts it last.
public final class HyperKeyFeature {
    /// How often the keyboards are checked for the mapping: a keyboard connected later, or one
    /// whose mapping System Settings set again, gets it back within this time.
    private static let mappingCheckInterval: CFTimeInterval = 3

    private let lock = NSLock()
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var port: CFMachPort?
    private var mappingTimer: CFRunLoopTimer?

    // Touched only on the tap thread.
    private var hyperHeld = false
    private var hyperPressedAt: CFAbsoluteTime = 0
    private var hyperUsed = false
    /// Keys pressed under Hyper, by their own code, with the key they became; their release
    /// becomes the same key, even when Hyper was let go first.
    private var changedKeys: [Int64: HyperKey.Output] = [:]
    /// Keys pressed under Hyper that kept their code; their release gets Hyper's modifiers too.
    private var hyperKeys = Set<Int64>()
    /// Presses this tap used up; their release is dropped too.
    private var swallowedKeys = Set<Int64>()

    public init() {}

    public var isRunning: Bool { lock.withLock { port != nil } }

    @discardableResult
    public func start() -> Bool {
        guard !isRunning else { return true }
        let ready = DispatchSemaphore(value: 0)
        var started = false
        let thread = Thread { [weak self] in
            guard let self else { ready.signal(); return }
            started = self.installTap()
            ready.signal()
            if started { CFRunLoopRun() }
        }
        thread.name = "Simple Mac Fixes Hyper key"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        if started { lock.withLock { self.thread = thread } }
        return started
    }

    public func stop() {
        let (port, runLoop, timer) = lock.withLock { () -> (CFMachPort?, CFRunLoop?, CFRunLoopTimer?) in
            defer { self.port = nil; self.runLoop = nil; self.mappingTimer = nil; self.thread = nil }
            return (self.port, self.runLoop, self.mappingTimer)
        }
        if let port { CGEvent.tapEnable(tap: port, enable: false); CFMachPortInvalidate(port) }
        if let timer { CFRunLoopTimerInvalidate(timer) }
        if let runLoop { CFRunLoopStop(runLoop) }
        Self.removeMapping()
    }

    /// Runs on the tap thread.
    private func installTap() -> Bool {
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp,
                                    .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | CGEventMask(1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let feature = Unmanaged<HyperKeyFeature>.fromOpaque(userInfo).takeUnretainedValue()
            return feature.handle(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        Self.applyMapping()
        let runLoop = CFRunLoopGetCurrent()!
        CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + Self.mappingCheckInterval,
                                                    Self.mappingCheckInterval, 0, 0) { _ in Self.applyMapping() }
        CFRunLoopAddTimer(runLoop, timer, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        lock.withLock {
            self.port = port
            self.runLoop = runLoop
            self.mappingTimer = timer
        }
        return true
    }

    /// Returns false to drop the event. Every event this does not need passes unchanged.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // Keys this feature posts itself (Escape, the paste) go through as they are.
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEvent { return true }
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // A release can be missed while the tap is off; Hyper must never stay held.
            hyperHeld = false
            if let port = lock.withLock({ port }) { CGEvent.tapEnable(tap: port, enable: true) }
            return true
        case .keyDown: return keyDown(event)
        case .keyUp: return keyUp(event)
        case .flagsChanged:
            if hyperHeld { event.flags = HyperKey.flags(adding: event.flags) }
            return true
        default:
            // A click with Hyper held is a Control-Option-Command click.
            if hyperHeld {
                hyperUsed = true
                event.flags = HyperKey.flags(adding: event.flags)
            }
            return true
        }
    }

    private func keyDown(_ event: CGEvent) -> Bool {
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if key == HyperKey.keyCode {
            if !repeated {
                hyperHeld = true
                hyperUsed = false
                hyperPressedAt = CFAbsoluteTimeGetCurrent()
            }
            return false
        }
        // The keyboard state cannot say whether Hyper is still held: it never reports F18 from a
        // keyboard (measured on the Air75), so a check there let Hyper go before every key. A
        // missed release ends at the next press of Caps Lock, or when the tap is turned on again.
        guard hyperHeld else { return true }
        hyperUsed = true
        if HyperKey.togglesCapsLock(key) {
            if !repeated { Self.toggleCapsLock() }
            swallowedKeys.insert(key)
            return false
        }
        if HyperKey.pastesPlainText(key, held: event.flags) {
            if !repeated { DispatchQueue.main.async { PlainTextPaste.paste() } }
            swallowedKeys.insert(key)
            return false
        }
        if let app = HyperKey.app(for: key, held: event.flags) {
            if !repeated { DispatchQueue.main.async { Self.open(app) } }
            swallowedKeys.insert(key)
            return false
        }
        if let output = HyperKey.output(for: key, held: event.flags) {
            event.setIntegerValueField(.keyboardEventKeycode, value: output.keyCode)
            event.flags = output.flags
            changedKeys[key] = output
            hyperKeys.remove(key)
        } else {
            event.flags = HyperKey.flags(adding: event.flags)
            hyperKeys.insert(key)
            changedKeys[key] = nil
        }
        return true
    }

    private func keyUp(_ event: CGEvent) -> Bool {
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if key == HyperKey.keyCode {
            let wasAlone = hyperHeld && !hyperUsed
                && CFAbsoluteTimeGetCurrent() - hyperPressedAt < HyperKey.aloneTimeout
            hyperHeld = false
            if wasAlone { Self.typeEscape(flags: event.flags) }
            return false
        }
        if swallowedKeys.remove(key) != nil { return false }
        if let output = changedKeys.removeValue(forKey: key) {
            event.setIntegerValueField(.keyboardEventKeycode, value: output.keyCode)
            event.flags = output.flags
        } else if hyperKeys.remove(key) != nil {
            event.flags = HyperKey.flags(adding: event.flags)
        }
        return true
    }

    /// Marks the keys this feature posts, so its own tap lets them through unchanged.
    static let ownEvent: Int64 = 0x48_59_50_52 // "HYPR"

    private static func typeEscape(flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(53), keyDown: down) else { return }
            event.flags = flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand])
            event.setIntegerValueField(.eventSourceUserData, value: ownEvent)
            event.post(tap: .cghidEventTap)
        }
    }

    /// Opens the app, or brings it forward with a window when it runs already, as a click on
    /// its Dock icon does. When the app is in front already, it hides it instead, unless the
    /// person turned that off (`HyperKey.hidesAppInFrontKey`). An app that is not on this Mac
    /// gives the alert sound.
    private static func open(_ app: HyperKey.App) {
        let workspace = NSWorkspace.shared
        let url: URL? = switch app {
        case .browser: URL(string: "https://example.com").flatMap { workspace.urlForApplication(toOpen: $0) }
        case .app(let bundleIdentifier, _): workspace.urlForApplication(withBundleIdentifier: bundleIdentifier)
        }
        guard let url else { NSSound.beep(); return }
        let hides = UserDefaults.standard.object(forKey: HyperKey.hidesAppInFrontKey) as? Bool ?? true
        if hides, let front = workspace.frontmostApplication, !front.isHidden,
           let identifier = front.bundleIdentifier, identifier == Bundle(url: url)?.bundleIdentifier {
            front.hide()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        workspace.openApplication(at: url, configuration: configuration)
    }

    private static func toggleCapsLock() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else { return }
        defer { IOServiceClose(connect) }
        var on = false
        guard IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &on) == KERN_SUCCESS else { return }
        IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), !on)
    }

    // MARK: Key mapping

    private static let mappingKey = "UserKeyMapping" as CFString

    /// Runs `body` for each keyboard. The keyboards belong to the client, so it must stay alive
    /// while they are used: released first, a keyboard's next call crashed the app.
    private static func forEachKeyboard(_ body: (IOHIDServiceClient) -> Void) {
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        withExtendedLifetime(client) {
            guard let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else { return }
            for service in services
            where IOHIDServiceClientConformsTo(service, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0 {
                body(service)
            }
        }
    }

    private static func mapping(of keyboard: IOHIDServiceClient) -> [[String: Any]]? {
        IOHIDServiceClientCopyProperty(keyboard, mappingKey) as? [[String: Any]]
    }

    /// Caps Lock sends F18 on every keyboard that does not yet.
    static func applyMapping() {
        forEachKeyboard { keyboard in
            let current = mapping(of: keyboard)
            guard !HyperKey.hasOwnEntry(current) else { return }
            IOHIDServiceClientSetProperty(keyboard, mappingKey, HyperKey.mapping(adding: current) as CFArray)
        }
    }

    /// Caps Lock is Caps Lock again on every keyboard. Safe to call at any time; at start it
    /// undoes a run that ended in a crash.
    public static func removeMapping() {
        forEachKeyboard { keyboard in
            let current = mapping(of: keyboard)
            guard HyperKey.hasOwnEntry(current) else { return }
            IOHIDServiceClientSetProperty(keyboard, mappingKey, HyperKey.mapping(removing: current) as CFArray)
        }
    }
}
