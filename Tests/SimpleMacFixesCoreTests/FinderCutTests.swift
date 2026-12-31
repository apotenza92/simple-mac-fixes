import Testing
@testable import SimpleMacFixesCore

@Test func commandOnlyXAndVAreShortcuts() {
    #expect(FinderCutTracker.shortcut(characters: "x", commandOnly: true) == .cut)
    #expect(FinderCutTracker.shortcut(characters: "V", commandOnly: true) == .paste)
    #expect(FinderCutTracker.shortcut(characters: "c", commandOnly: true) == .other)
    #expect(FinderCutTracker.shortcut(characters: "x", commandOnly: false) == .other)
    #expect(FinderCutTracker.shortcut(characters: nil, commandOnly: true) == .other)
}

@Test func cutThenPasteMovesFiles() {
    var tracker = FinderCutTracker()
    #expect(tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4) == .copyInsteadOfCut)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 5)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .moveInsteadOfPaste)
    // The move consumes the cut, like Windows.
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .passThrough)
}

@Test func pasteBeforeCopyConfirmationStillMoves() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .moveInsteadOfPaste)
}

@Test func cutWithNothingSelectedIsForgotten() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 4)
    #expect(tracker.pending == .none)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4) == .passThrough)
}

@Test func copyingSomethingElseCancelsTheCut() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 5)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 6) == .passThrough)
}

@Test func textFieldsAndOtherAppsAreLeftAlone() {
    var tracker = FinderCutTracker()
    #expect(tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: true, pasteboardChangeCount: 4) == .passThrough)
    #expect(tracker.handle(.cut, finderIsFrontmost: false, textInputFocused: false, pasteboardChangeCount: 4) == .passThrough)
    #expect(tracker.pending == .none)
}

@Test func pastingIntoAnotherAppKeepsTheCut() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 5)
    #expect(tracker.handle(.paste, finderIsFrontmost: false, textInputFocused: false, pasteboardChangeCount: 5) == .passThrough)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .moveInsteadOfPaste)
}

@Test func manualCopyBeforeConfirmationCancelsEvenWithOneChange() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    let id = tracker.copyID
    #expect(tracker.observeCommand(characters: "C", isOwnEvent: false) == .other)
    #expect(tracker.pending == .none)
    tracker.copyFinished(id: id, pasteboardChangeCount: 5)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .passThrough)
}

@Test func generatedCopyPreservesCutButLaterRealCopyCancelsIt() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    #expect(tracker.observeCommand(characters: "c", isOwnEvent: true) == .other)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 5)
    #expect(tracker.pending == .ready(changeCount: 5))
    _ = tracker.observeCommand(characters: "c", isOwnEvent: false)
    #expect(tracker.pending == .none)
}

@Test(arguments: [3, 6, 7])
func ambiguousChangesNeverMoveFiles(count: Int) {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    var early = tracker
    #expect(early.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: count) == .passThrough)
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: count)
    #expect(tracker.pending == .none)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: count) == .passThrough)
}

@Test func staleConfirmationCannotFinishANewerCut() {
    var tracker = FinderCutTracker()
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    let old = tracker.copyID
    tracker.cancel()
    tracker.copyFinished(id: old, pasteboardChangeCount: 5)
    #expect(tracker.pending == .none)
    _ = tracker.handle(.cut, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 4)
    tracker.copyFinished(id: old, pasteboardChangeCount: 4)
    #expect(tracker.pending == .awaitingCopy(previousChangeCount: 4))
    tracker.copyFinished(id: tracker.copyID, pasteboardChangeCount: 5)
    #expect(tracker.handle(.paste, finderIsFrontmost: true, textInputFocused: false, pasteboardChangeCount: 5) == .moveInsteadOfPaste)
}
