import Testing
@testable import VerbaCore

struct TextFieldClassifierTests {
    @Test func nothingFocusedIsNoTextField() {
        #expect(!TextFieldClassifier.isTextInput(nil, bundleIdentifier: nil))
    }

    @Test(arguments: ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"])
    func editableTextRolesAreTextFields(role: String) {
        let info = FocusedElementInfo(role: role, isValueSettable: true, hasStringValue: true)
        #expect(TextFieldClassifier.isTextInput(info, bundleIdentifier: "com.apple.TextEdit"))
    }

    @Test func readOnlyTextAreaIsNoTextField() {
        let info = FocusedElementInfo(role: "AXTextArea", isValueSettable: false, hasStringValue: true, hasSelectedTextRange: true)
        #expect(!TextFieldClassifier.isTextInput(info, bundleIdentifier: "com.apple.Preview"))
    }

    @Test func disabledTextFieldIsNoTextField() {
        let info = FocusedElementInfo(role: "AXTextField", isValueSettable: true, isEnabled: false)
        #expect(!TextFieldClassifier.isTextInput(info, bundleIdentifier: nil))
    }

    @Test func secureTextFieldCounts() {
        let info = FocusedElementInfo(role: "AXTextField", subrole: "AXSecureTextField", isValueSettable: true)
        #expect(TextFieldClassifier.isTextInput(info, bundleIdentifier: nil))
    }

    @Test func terminalTextAreaAcceptsPasteEvenIfNotSettable() {
        let info = FocusedElementInfo(role: "AXTextArea", isValueSettable: false, hasStringValue: true)
        #expect(TextFieldClassifier.isTextInput(info, bundleIdentifier: "com.apple.Terminal"))
        #expect(!TextFieldClassifier.isTextInput(info, bundleIdentifier: "com.apple.Notes.Viewer"))
    }

    @Test(arguments: ["AXButton", "AXWindow", "AXList", "AXWebArea", "AXStaticText"])
    func nonTextRolesAreNoTextFields(role: String) {
        let info = FocusedElementInfo(role: role, isValueSettable: false, hasStringValue: role == "AXStaticText")
        #expect(!TextFieldClassifier.isTextInput(info, bundleIdentifier: nil))
    }

    @Test func customEditableElementWithInsertionPointCounts() {
        // e.g. a contenteditable element exposed as AXGroup.
        let info = FocusedElementInfo(role: "AXGroup", isValueSettable: true, hasStringValue: true, hasSelectedTextRange: true)
        #expect(TextFieldClassifier.isTextInput(info, bundleIdentifier: "com.google.Chrome"))
    }

    @Test func settableNonTextValueIsNoTextField() {
        // A slider has a settable (numeric) value but no insertion point.
        let info = FocusedElementInfo(role: "AXSlider", isValueSettable: true, hasStringValue: false)
        #expect(!TextFieldClassifier.isTextInput(info, bundleIdentifier: nil))
    }

    @Test func targetUsesClassifier() {
        let app = TargetApp(bundleIdentifier: "com.apple.TextEdit", name: "TextEdit", processIdentifier: 1)
        let field = DictationTarget(app: app, focusedElement: FocusedElementInfo(role: "AXTextArea", isValueSettable: true), accessibilityTrusted: true)
        #expect(field.isTextField)
        let none = DictationTarget(app: app, focusedElement: nil, accessibilityTrusted: false)
        #expect(!none.isTextField)
    }
}
