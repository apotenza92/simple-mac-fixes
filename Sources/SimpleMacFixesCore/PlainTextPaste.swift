import AppKit
import Carbon.HIToolbox

/// Pastes the text on the clipboard with no formatting (Hyper and V). The clipboard holds only
/// the plain text for the paste, then gets its own contents back, so the next ⌘V pastes what
/// was copied, formatting and all.
enum PlainTextPaste {
    /// How long the app in front has to read the clipboard before its contents come back.
    static let restoreDelay: TimeInterval = 1

    /// Runs on the main thread.
    static func paste() {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string) else { NSSound.beep(); return }
        let saved = (pasteboard.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let ours = pasteboard.changeCount
        typeCommandV()
        DispatchQueue.main.asyncAfter(deadline: .now() + restoreDelay) {
            // Something new copied since then stays.
            guard pasteboard.changeCount == ours, !saved.isEmpty else { return }
            pasteboard.clearContents()
            pasteboard.writeObjects(saved)
        }
    }

    private static func typeCommandV() {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
            else { return }
            event.flags = .maskCommand
            event.setIntegerValueField(.eventSourceUserData, value: HyperKeyFeature.ownEvent)
            event.post(tap: .cghidEventTap)
        }
    }
}
