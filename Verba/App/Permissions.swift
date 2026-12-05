import AVFoundation
import AppKit
import VerbaCore

/// Microphone and Accessibility permission helpers.
enum Permissions {
    enum Microphone {
        case authorized, notDetermined, denied
    }

    static var microphone: Microphone {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    /// Asks for microphone access (shows the system prompt the first time).
    static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    static var accessibilityTrusted: Bool { FocusReader.isTrusted }

    /// Shows the system prompt for Accessibility. Only call on user action.
    static func requestAccessibility() {
        FocusReader.requestTrust()
    }

    static func openMicrophoneSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    private static func open(_ string: String) {
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }
}
