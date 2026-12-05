import Foundation

/// A snapshot of the Accessibility attributes of a focused UI element.
///
/// Reading these attributes needs the Accessibility permission. The snapshot is
/// a plain value so that the classification can be unit tested with mock data.
public struct FocusedElementInfo: Codable, Sendable, Equatable {
    public var role: String?
    public var subrole: String?
    /// Whether `AXValue` is settable.
    public var isValueSettable: Bool
    /// Whether the element has a string `AXValue`.
    public var hasStringValue: Bool
    /// Whether the element exposes `AXSelectedTextRange` (has an insertion point).
    public var hasSelectedTextRange: Bool
    /// `AXEnabled`, `nil` if the element does not report it.
    public var isEnabled: Bool?

    public init(
        role: String?,
        subrole: String? = nil,
        isValueSettable: Bool = false,
        hasStringValue: Bool = false,
        hasSelectedTextRange: Bool = false,
        isEnabled: Bool? = nil
    ) {
        self.role = role
        self.subrole = subrole
        self.isValueSettable = isValueSettable
        self.hasStringValue = hasStringValue
        self.hasSelectedTextRange = hasSelectedTextRange
        self.isEnabled = isEnabled
    }
}

/// Decides whether a focused element accepts typed or pasted text.
public enum TextFieldClassifier {
    /// Roles that are text inputs when they are editable.
    static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    /// Terminal emulators expose their content as a non-settable `AXTextArea`,
    /// but they accept pasted text.
    static let terminalBundleIdentifiers: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty",
        "io.alacritty",
    ]

    public static func isTextInput(_ element: FocusedElementInfo?, bundleIdentifier: String?) -> Bool {
        guard let element else { return false }
        if element.isEnabled == false { return false }

        let role = element.role ?? ""
        if textRoles.contains(role) || element.subrole == "AXSearchField" || element.subrole == "AXSecureTextField" {
            if element.isValueSettable { return true }
            if let bundleIdentifier, terminalBundleIdentifiers.contains(bundleIdentifier),
               role == "AXTextArea" {
                return true
            }
            return false
        }

        // Custom controls and web content (e.g. contenteditable) that report an
        // editable string value and an insertion point.
        return element.isValueSettable && element.hasStringValue && element.hasSelectedTextRange
    }
}
