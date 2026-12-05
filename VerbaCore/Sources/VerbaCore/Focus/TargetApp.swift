import Foundation

/// The application that was frontmost when the dictation bar opened.
public struct TargetApp: Codable, Sendable, Equatable, Hashable {
    public var bundleIdentifier: String?
    public var name: String?
    public var processIdentifier: Int32

    public init(bundleIdentifier: String?, name: String?, processIdentifier: Int32) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.processIdentifier = processIdentifier
    }
}

/// Where the dictated text should go.
public struct DictationTarget: Sendable, Equatable {
    public var app: TargetApp?
    /// Attributes of the focused UI element, `nil` if there is none or it could not be read.
    public var focusedElement: FocusedElementInfo?
    /// Whether Verba is allowed to read the focused element (Accessibility permission).
    public var accessibilityTrusted: Bool

    public init(app: TargetApp?, focusedElement: FocusedElementInfo?, accessibilityTrusted: Bool) {
        self.app = app
        self.focusedElement = focusedElement
        self.accessibilityTrusted = accessibilityTrusted
    }

    /// True if the focused element accepts text input.
    public var isTextField: Bool {
        TextFieldClassifier.isTextInput(focusedElement, bundleIdentifier: app?.bundleIdentifier)
    }
}
