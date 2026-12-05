import AppKit

/// A borderless, non-activating floating panel for the dictation bar.
///
/// Non-activating means the app the user is dictating into stays the active
/// app, while the panel still receives keyboard input. The panel intercepts
/// Return, Cmd-Shift-Return and Esc before the SwiftUI content sees them, so
/// the shortcuts work regardless of which control has focus.
final class BarPanel: NSPanel {
    enum Command {
        case enter, saveNote, escape
    }

    var onCommand: ((Command) -> Void)?
    /// Called when the panel gains (`true`) or loses (`false`) keyboard focus.
    var onKeyChange: ((Bool) -> Void)?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 120),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        setAccessibilityIdentifier("VerbaBar")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func becomeKey() {
        super.becomeKey()
        onKeyChange?(true)
    }

    override func resignKey() {
        super.resignKey()
        onKeyChange?(false)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let command = Self.command(for: event) {
            onCommand?(command)
            return
        }
        super.sendEvent(event)
    }

    static func command(for event: NSEvent) -> Command? {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch event.keyCode {
        case 53: // Esc
            return .escape
        case 36, 76: // Return, keypad Enter
            if modifiers.contains([.command, .shift]) { return .saveNote }
            if modifiers.isDisjoint(with: [.command, .shift, .option, .control]) { return .enter }
            return nil // e.g. Shift-Return inserts a line break in the editor
        default:
            return nil
        }
    }
}
