import AppKit
import ApplicationServices

/// Reads the focused UI element of an application via the Accessibility API.
public enum FocusReader {
    public static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that asks for the Accessibility permission.
    /// Only call this in response to a user action.
    @discardableResult
    public static func requestTrust() -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Captures the frontmost application and its focused element.
    @MainActor
    public static func captureTarget(excluding ownPID: pid_t = ProcessInfo.processInfo.processIdentifier) -> DictationTarget {
        let trusted = isTrusted
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ownPID else {
            return DictationTarget(app: nil, focusedElement: nil, accessibilityTrusted: trusted)
        }
        let target = TargetApp(
            bundleIdentifier: app.bundleIdentifier,
            name: app.localizedName,
            processIdentifier: app.processIdentifier
        )
        let info = trusted ? focusedElementInfo(pid: app.processIdentifier) : nil
        return DictationTarget(app: target, focusedElement: info, accessibilityTrusted: trusted)
    }

    public static func focusedElementInfo(pid: pid_t) -> FocusedElementInfo? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.5)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return nil
        }
        // The CFGetTypeID check above guarantees the type.
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        return info(for: element)
    }

    static func info(for element: AXUIElement) -> FocusedElementInfo {
        func string(_ attribute: String) -> String? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
            return value as? String
        }
        func isSettable(_ attribute: String) -> Bool {
            var settable = DarwinBoolean(false)
            guard AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success else { return false }
            return settable.boolValue
        }
        func has(_ attribute: String) -> Bool {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success && value != nil
        }
        var enabledValue: CFTypeRef?
        let enabled: Bool? = AXUIElementCopyAttributeValue(element, kAXEnabledAttribute as CFString, &enabledValue) == .success
            ? (enabledValue as? Bool) : nil

        return FocusedElementInfo(
            role: string(kAXRoleAttribute),
            subrole: string(kAXSubroleAttribute),
            isValueSettable: isSettable(kAXValueAttribute),
            hasStringValue: string(kAXValueAttribute) != nil,
            hasSelectedTextRange: has(kAXSelectedTextRangeAttribute),
            isEnabled: enabled
        )
    }
}
