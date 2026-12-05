import AppKit
import ApplicationServices

/// What the text-field detection saw, for the diagnostic log.
///
/// Electron and Chromium apps build their accessibility tree only on demand,
/// so detection there sometimes fails. These records show which case it is
/// (no focused element at all, only a web area, a non-editable element, …)
/// before anything is changed in the detection itself.
public struct FocusDiagnostics: Codable, Sendable, Equatable {
    /// Result of reading `AXFocusedUIElement` from the application
    /// (`AXError` raw value, 0 = success).
    public var focusedElementError: Int32?
    /// The focused element as classified.
    public var element: FocusedElementInfo?
    /// `AXRoleDescription` of the focused element.
    public var roleDescription: String?
    /// Roles of the parents of the focused element, nearest first (up to 4).
    public var parentRoles: [String]
    /// Number of children of the focused element, if it reports them.
    public var childCount: Int?
    /// `AXManualAccessibility` of the application (Electron), if readable.
    public var manualAccessibility: Bool?
    /// `AXEnhancedUserInterface` of the application (Chromium), if readable.
    public var enhancedUserInterface: Bool?
    /// Role of the focused window, to see whether the app has one at all.
    public var focusedWindowRole: String?
    /// Duration of all Accessibility queries for this record, in milliseconds.
    public var queryMilliseconds: Double

    public init(
        focusedElementError: Int32? = nil,
        element: FocusedElementInfo? = nil,
        roleDescription: String? = nil,
        parentRoles: [String] = [],
        childCount: Int? = nil,
        manualAccessibility: Bool? = nil,
        enhancedUserInterface: Bool? = nil,
        focusedWindowRole: String? = nil,
        queryMilliseconds: Double = 0
    ) {
        self.focusedElementError = focusedElementError
        self.element = element
        self.roleDescription = roleDescription
        self.parentRoles = parentRoles
        self.childCount = childCount
        self.manualAccessibility = manualAccessibility
        self.enhancedUserInterface = enhancedUserInterface
        self.focusedWindowRole = focusedWindowRole
        self.queryMilliseconds = queryMilliseconds
    }
}

/// The UI framework an app is built with, as far as it matters for text-field
/// detection.
public enum AppFramework: String, Codable, Sendable {
    /// Electron (e.g. Claude, Slack, VS Code).
    case electron
    /// Chromium Embedded Framework.
    case cef
    /// A Chromium-based browser (Chrome, Edge, Brave, Arc, …).
    case chromium
    case other

    /// Looks at the frameworks bundled with the app.
    public static func detect(bundleURL: URL?) -> AppFramework {
        guard let bundleURL else { return .other }
        let frameworks = bundleURL.appending(path: "Contents/Frameworks")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: frameworks.path)) ?? []
        return detect(frameworkNames: names)
    }

    static func detect(frameworkNames names: [String]) -> AppFramework {
        if names.contains(where: { $0.hasPrefix("Electron Framework") }) { return .electron }
        if names.contains(where: { $0.hasPrefix("Chromium Embedded Framework") }) { return .cef }
        let chromiumMarkers = ["Chromium Framework", "Google Chrome Framework", "Microsoft Edge Framework",
                               "Brave Browser Framework", "Vivaldi Framework", "Opera Framework", "ArcCore"]
        if names.contains(where: { name in chromiumMarkers.contains { name.hasPrefix($0) } }) { return .chromium }
        return .other
    }
}

extension FocusReader {
    /// Captures the target like `captureTarget` and records what the
    /// Accessibility API reported on the way. Reads a few more attributes than
    /// the detection needs (parents, Electron and Chromium switches); it never
    /// changes any of them.
    @MainActor
    public static func captureTargetWithDiagnostics(
        excluding ownPID: pid_t = ProcessInfo.processInfo.processIdentifier
    ) -> (target: DictationTarget, diagnostics: FocusDiagnostics?) {
        let trusted = isTrusted
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ownPID else {
            return (DictationTarget(app: nil, focusedElement: nil, accessibilityTrusted: trusted), nil)
        }
        let targetApp = TargetApp(
            bundleIdentifier: app.bundleIdentifier,
            name: app.localizedName,
            processIdentifier: app.processIdentifier
        )
        guard trusted else {
            return (DictationTarget(app: targetApp, focusedElement: nil, accessibilityTrusted: false), nil)
        }
        let diagnostics = diagnose(pid: app.processIdentifier)
        let target = DictationTarget(app: targetApp, focusedElement: diagnostics.element, accessibilityTrusted: true)
        return (target, diagnostics)
    }

    /// Reads the focused element of `pid` with extra attributes for the log.
    public static func diagnose(pid: pid_t) -> FocusDiagnostics {
        let start = ContinuousClock.now
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.5)

        var diagnostics = FocusDiagnostics()
        var focused: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused)
        diagnostics.focusedElementError = error.rawValue
        if error == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() {
            let element = unsafeDowncast(focused, to: AXUIElement.self)
            diagnostics.element = info(for: element)
            diagnostics.roleDescription = stringAttribute(kAXRoleDescriptionAttribute, of: element)
            diagnostics.parentRoles = parentRoles(of: element, limit: 4)
            var count: CFIndex = 0
            if AXUIElementGetAttributeValueCount(element, kAXChildrenAttribute as CFString, &count) == .success {
                diagnostics.childCount = count
            }
        }
        diagnostics.manualAccessibility = boolAttribute("AXManualAccessibility", of: application)
        diagnostics.enhancedUserInterface = boolAttribute("AXEnhancedUserInterface", of: application)
        if let window = elementAttribute(kAXFocusedWindowAttribute, of: application) {
            diagnostics.focusedWindowRole = stringAttribute(kAXRoleAttribute, of: window)
        }
        diagnostics.queryMilliseconds = (ContinuousClock.now - start) / .milliseconds(1)
        return diagnostics
    }

    private static func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func boolAttribute(_ attribute: String, of element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? Bool
    }

    private static func elementAttribute(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func parentRoles(of element: AXUIElement, limit: Int) -> [String] {
        var roles: [String] = []
        var current = element
        while roles.count < limit, let parent = elementAttribute(kAXParentAttribute, of: current) {
            roles.append(stringAttribute(kAXRoleAttribute, of: parent) ?? "?")
            current = parent
        }
        return roles
    }
}
