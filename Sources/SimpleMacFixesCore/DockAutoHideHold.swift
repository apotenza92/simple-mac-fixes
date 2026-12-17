import Foundation
import os

/// Keeps an auto-hiding Dock up while a preview is open, so pointing at the
/// preview doesn't drop the Dock out from under it.
///
/// Uses the Dock's own auto-hide switch, turned off while the preview shows and
/// back on when it closes. A crash mid-preview is undone on the next start.
package final class DockAutoHideHold {
    private typealias Get = @convention(c) () -> Bool
    private typealias Set = @convention(c) (Bool) -> Void
    private static let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)
    private static let read = dlsym(handle, "CoreDockGetAutoHideEnabled").map { unsafeBitCast($0, to: Get.self) }
    private static let write = dlsym(handle, "CoreDockSetAutoHideEnabled").map { unsafeBitCast($0, to: Set.self) }
    package static let shared = DockAutoHideHold(
        get: read.map { read in { read() } },
        set: write.map { write in { write($0) } },
        defaults: .standard
    )

    private let get: (() -> Bool)?
    private let set: ((Bool) -> Void)?
    private let defaults: UserDefaults

    init(get: (() -> Bool)?, set: ((Bool) -> Void)?, defaults: UserDefaults) {
        self.get = get
        self.set = set
        self.defaults = defaults
    }

    private let heldKey = "dockPreviews.heldAutoHide"

    // Background window refits can run between the switch and its change notice.
    private let holding = OSAllocatedUnfairLock(initialState: false)
    package var isHeld: Bool { holding.withLock { $0 } }

    package var autoHides: Bool { isHeld || (get?() ?? false) }

    @MainActor package func hold() {
        guard !isHeld, let get, let set, get() else { return }
        defaults.set(true, forKey: heldKey)
        holding.withLock { $0 = true }
        set(false)
    }

    @MainActor package func release() {
        guard isHeld else { return }
        set?(true)
        holding.withLock { $0 = false }
        defaults.removeObject(forKey: heldKey)
    }

    /// Puts auto-hide back if a previous run stopped while holding the Dock up.
    @MainActor package func recover() {
        guard defaults.bool(forKey: heldKey) else { return }
        set?(true)
        defaults.removeObject(forKey: heldKey)
    }
}
