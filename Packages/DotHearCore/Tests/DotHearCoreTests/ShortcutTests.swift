import Testing

@testable import DotHearCore

private func keys(_ code: Int, _ modifiers: Shortcut.Modifiers, _ name: String) -> Shortcut {
    .keys(Shortcut.Keys(code: code, modifiers: modifiers, name: name))
}

private let own: [(shortcut: Shortcut, does: String)] = [
    (keys(46, [.control, .option], "M"), "starts a meeting"),
    (keys(40, [.control, .option], "K"), "marks a moment"),
]

@Suite struct ShortcutTests {
    @Test func labelsReadLikeTheKeys() {
        #expect(Shortcut.dictation.label == "⌃⌥Space")
        #expect(keys(2, [.command, .shift, .option, .control], "D").label == "⌃⌥⇧⌘D")
        #expect(Shortcut.alone(.rightOption).label == "Right ⌥")
        #expect(Shortcut.alone(.rightCommand).label == "Right ⌘")
        #expect(Shortcut.dictation.spoken == "Control Option Space")
        #expect(Shortcut.alone(.rightCommand).spoken == "Right Command")
    }

    @Test func savedChoiceComesBackTheSame() {
        for shortcut in [
            Shortcut.dictation, .alone(.rightOption), .alone(.rightCommand),
            keys(43, [.control, .command], ","),
        ] {
            #expect(Shortcut(saved: shortcut.saved) == shortcut)
        }
        #expect(Shortcut(saved: "") == nil)
        #expect(Shortcut(saved: "leftShift") == nil)
        #expect(Shortcut(saved: "49,3") == nil)
    }

    @Test func aKeyThatTypesIsRefused() {
        let plain = keys(2, [], "D").refusal()
        #expect(plain?.reason == "D by itself would start a dictation every time you type it.")
        #expect(plain?.advice == "Add ⌃, ⌥ or ⌘.")
        #expect(keys(2, [.shift], "D").refusal() != nil)
        #expect(keys(49, [], "Space").refusal() != nil)
        #expect(keys(96, [], "F5").refusal() == nil)
        #expect(keys(2, [.control, .option], "D").refusal() == nil)
    }

    @Test func dotHearsOwnShortcutsAreRefused() {
        let meeting = keys(46, [.control, .option], "M").refusal(own: own)
        #expect(meeting?.reason == "⌃⌥M already starts a meeting.")
        #expect(meeting?.advice == "Press other keys.")
        #expect(
            keys(40, [.control, .option], "K").refusal(own: own)?.reason
                == "⌃⌥K already marks a moment.")
        #expect(keys(46, [.control, .option, .shift], "M").refusal(own: own) == nil)
    }

    @Test func whatEveryAppUsesIsRefused() {
        #expect(
            keys(49, [.command], "Space").refusal()?.reason
                == "⌘Space is already used by macOS or another app.")
        #expect(keys(9, [.command], "V").refusal() != nil)
        #expect(keys(6, [.command, .shift], "Z").refusal() != nil)
        #expect(keys(2, [.command, .option], "V").refusal() == nil)
        #expect(Shortcut.alone(.rightOption).refusal(own: own) == nil)
    }

    @Test func onlyASingleKeyHasANote() {
        #expect(Shortcut.dictation.note == nil)
        #expect(
            Shortcut.alone(.rightOption).note
                == "Dictation starts when you press right ⌥ by itself. With another key it types as usual."
        )
    }
}

@Suite struct LoneKeyWatchTests {
    private let rightOption: UInt = 0x40
    private let leftShift: UInt = 0x02
    /// Bits macOS sets beside the modifiers themselves.
    private let noise: UInt = 0x80100

    @Test func pressedAloneThenReleased() {
        var watch = LoneKeyWatch(.rightOption)
        #expect(watch.modifiersChanged(to: rightOption | noise) == .pressed)
        #expect(watch.modifiersChanged(to: noise) == .released)
        #expect(watch.modifiersChanged(to: noise) == nil)
    }

    @Test func anotherKeyMeansTyping() {
        var watch = LoneKeyWatch(.rightOption)
        #expect(watch.modifiersChanged(to: rightOption) == .pressed)
        #expect(watch.keyPressed() == .abandoned)
        // Letting go afterwards ends nothing: the dictation is already dropped.
        #expect(watch.modifiersChanged(to: 0) == nil)
        #expect(watch.keyPressed() == nil)
    }

    @Test func anotherModifierMeansTyping() {
        var watch = LoneKeyWatch(.rightOption)
        #expect(watch.modifiersChanged(to: rightOption) == .pressed)
        #expect(watch.modifiersChanged(to: rightOption | leftShift) == .abandoned)
        // Still held when the other one is let go: not a new press.
        #expect(watch.modifiersChanged(to: rightOption) == nil)
        #expect(watch.modifiersChanged(to: 0) == nil)
        #expect(watch.modifiersChanged(to: rightOption) == .pressed)
    }

    @Test func joiningAHeldModifierStartsNothing() {
        var watch = LoneKeyWatch(.rightOption)
        #expect(watch.modifiersChanged(to: leftShift) == nil)
        #expect(watch.modifiersChanged(to: leftShift | rightOption) == nil)
        #expect(watch.modifiersChanged(to: 0) == nil)
    }

    @Test func theOtherSideIsADifferentKey() {
        var watch = LoneKeyWatch(.rightCommand)
        #expect(watch.modifiersChanged(to: 0x08) == nil)  // left ⌘
        #expect(watch.modifiersChanged(to: 0) == nil)
        #expect(watch.modifiersChanged(to: 0x10) == .pressed)
    }
}
