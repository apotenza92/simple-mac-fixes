import Carbon.HIToolbox
import CoreGraphics
import Foundation
import Testing
@testable import SimpleMacFixesCore

private func output(_ key: Int, _ held: CGEventFlags = []) -> HyperKey.Output? {
    HyperKey.output(for: Int64(key), held: held)
}

private func modifiers(_ output: HyperKey.Output?) -> CGEventFlags {
    (output?.flags ?? []).intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand])
}

@Test func hjklAreTheArrowKeys() {
    #expect(output(kVK_ANSI_H)?.keyCode == Int64(kVK_LeftArrow))
    #expect(output(kVK_ANSI_J)?.keyCode == Int64(kVK_DownArrow))
    #expect(output(kVK_ANSI_K)?.keyCode == Int64(kVK_UpArrow))
    #expect(output(kVK_ANSI_L)?.keyCode == Int64(kVK_RightArrow))
    #expect(modifiers(output(kVK_ANSI_J)).isEmpty)
    // An arrow from a real keyboard carries these flags.
    #expect(output(kVK_ANSI_J)?.flags.contains([.maskSecondaryFn, .maskNumericPad]) == true)
}

@Test func shiftSelectsAsTheKeysMove() {
    let down = output(kVK_ANSI_J, .maskShift)
    #expect(down?.keyCode == Int64(kVK_DownArrow))
    #expect(modifiers(down) == .maskShift)
    let wordBack = output(kVK_ANSI_Semicolon, .maskShift)
    #expect(wordBack?.keyCode == Int64(kVK_LeftArrow))
    #expect(modifiers(wordBack) == [.maskShift, .maskAlternate])
    let lineEnd = output(kVK_ANSI_O, .maskShift)
    #expect(modifiers(lineEnd) == [.maskShift, .maskCommand])
}

@Test func wordLineAndPageKeys() {
    #expect(output(kVK_ANSI_Semicolon) == HyperKey.Output(kVK_LeftArrow, .maskAlternate))
    #expect(output(kVK_ANSI_Quote) == HyperKey.Output(kVK_RightArrow, .maskAlternate))
    #expect(output(kVK_ANSI_I) == HyperKey.Output(kVK_LeftArrow, .maskCommand))
    #expect(output(kVK_ANSI_O) == HyperKey.Output(kVK_RightArrow, .maskCommand))
    #expect(output(kVK_ANSI_U)?.keyCode == Int64(kVK_PageUp))
    #expect(output(kVK_ANSI_P)?.keyCode == Int64(kVK_PageDown))
}

@Test func deleteAndTypingKeysWorkWithoutShiftOnly() {
    #expect(output(kVK_ANSI_M) == HyperKey.Output(kVK_Delete))
    #expect(output(kVK_ANSI_N) == HyperKey.Output(kVK_Delete, .maskAlternate))
    #expect(output(kVK_ANSI_Comma) == HyperKey.Output(kVK_ForwardDelete))
    #expect(output(kVK_ANSI_Period) == HyperKey.Output(kVK_ForwardDelete, .maskAlternate))
    #expect(output(kVK_Space) == HyperKey.Output(kVK_Return))
    #expect(output(kVK_Delete) == HyperKey.Output(kVK_ForwardDelete))
    // With Shift these stay Hyper shortcuts (⌃⌥⇧⌘M and so on).
    #expect(output(kVK_ANSI_M, .maskShift) == nil)
    #expect(output(kVK_Space, .maskShift) == nil)
}

@Test func otherKeysAndOtherModifiersKeepTheirOwnCode() {
    // Hyper+A is the person's own shortcut, and Hyper+1 a desktop shortcut.
    #expect(output(kVK_ANSI_A) == nil)
    #expect(output(kVK_ANSI_1) == nil)
    #expect(output(kVK_ANSI_J, .maskCommand) == nil)
    #expect(HyperKey.flags(adding: .maskShift) == [.maskShift, .maskControl, .maskAlternate, .maskCommand])
}

@Test func escapeTurnsCapsLockOnOrOff() {
    #expect(HyperKey.togglesCapsLock(Int64(kVK_Escape)))
    #expect(!HyperKey.togglesCapsLock(Int64(kVK_ANSI_A)))
}

@Test func theMappingKeepsAKeyboardsOtherEntries() {
    let swap: [String: Any] = [HyperKey.mappingSource: NSNumber(value: Int64(0x7_0000_00E2)),
                               HyperKey.mappingDestination: NSNumber(value: Int64(0x7_0000_00E3))]
    let capsToEscape: [String: Any] = [HyperKey.mappingSource: NSNumber(value: HyperKey.capsLockUsage),
                                       HyperKey.mappingDestination: NSNumber(value: Int64(0x7_0000_0029))]
    let added = HyperKey.mapping(adding: [swap, capsToEscape])
    #expect(added.count == 2)
    #expect(HyperKey.hasOwnEntry(added))
    #expect((added[0][HyperKey.mappingSource] as? NSNumber)?.int64Value == 0x7_0000_00E2)
    let removed = HyperKey.mapping(removing: added)
    #expect(removed.count == 1)
    #expect(!HyperKey.hasOwnEntry(removed))
    #expect(HyperKey.mapping(adding: nil).count == 1)
    #expect(HyperKey.mapping(removing: nil).isEmpty)
}

@Test func lettersOpenTheUsersApps() {
    #expect(HyperKey.app(for: Int64(kVK_ANSI_A), held: []) == .browser)
    #expect(HyperKey.app(for: Int64(kVK_ANSI_S), held: [])?.name == "T3 Code")
    #expect(HyperKey.app(for: Int64(kVK_ANSI_Q), held: [])?.name == "Messages")
    for key in [kVK_ANSI_A, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_R, kVK_ANSI_T] {
        #expect(HyperKey.app(for: Int64(key), held: []) != nil)
        // The app keys never change the text keys.
        #expect(output(key) == nil)
    }
    // Shift and S opens OpenClaw; with Shift on another key, or another modifier, the key
    // stays a plain Hyper shortcut.
    #expect(HyperKey.app(for: Int64(kVK_ANSI_S), held: .maskShift)?.name == "OpenClaw")
    #expect(HyperKey.app(for: Int64(kVK_ANSI_D), held: .maskShift) == nil)
    #expect(HyperKey.app(for: Int64(kVK_ANSI_S), held: [.maskShift, .maskCommand]) == nil)
    #expect(HyperKey.app(for: Int64(kVK_ANSI_S), held: .maskCommand) == nil)
    #expect(HyperKey.app(for: Int64(kVK_ANSI_J), held: []) == nil)
}

@Test func vPastesAsPlainText() {
    #expect(HyperKey.pastesPlainText(Int64(kVK_ANSI_V), held: []))
    #expect(!HyperKey.pastesPlainText(Int64(kVK_ANSI_V), held: .maskShift))
    #expect(!HyperKey.pastesPlainText(Int64(kVK_ANSI_V), held: [.maskShift, .maskCommand]))
    #expect(!HyperKey.pastesPlainText(Int64(kVK_ANSI_C), held: []))
}
