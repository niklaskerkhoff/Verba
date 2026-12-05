import AppKit
import Testing
@testable import Verba

@MainActor
struct BarPanelTests {
    func key(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        )!
    }

    @Test func returnIsEnter() {
        #expect(BarPanel.command(for: key(36)) == .enter)
        #expect(BarPanel.command(for: key(76)) == .enter)
    }

    @Test func commandShiftReturnSavesNote() {
        #expect(BarPanel.command(for: key(36, [.command, .shift])) == .saveNote)
    }

    @Test func shiftReturnIsLeftToTheEditor() {
        #expect(BarPanel.command(for: key(36, [.shift])) == nil)
        #expect(BarPanel.command(for: key(36, [.option])) == nil)
    }

    @Test func escapeCancels() {
        #expect(BarPanel.command(for: key(53)) == .escape)
    }

    @Test func otherKeysPassThrough() {
        #expect(BarPanel.command(for: key(0)) == nil) // "a"
    }
}
