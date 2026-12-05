import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Opens the dictation bar. Default: Control-Option-Space.
    static let toggleDictation = Self("toggleDictation", default: .init(.space, modifiers: [.control, .option]))
}
