import KeyboardShortcuts
import SwiftUI
import VerbaCore

struct GeneralSettingsView: View {
    let services: AppServices
    @State private var launchAtLogin = LaunchAtLogin()
    @State private var microphone = Permissions.microphone
    @State private var accessibility = Permissions.accessibilityTrusted

    var body: some View {
        @Bindable var preferences = services.preferences
        Form {
            Section {
                KeyboardShortcuts.Recorder("Start dictation", name: .toggleDictation)
                Picker("Language", selection: $preferences.language) {
                    ForEach(DictationLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
            } footer: {
                Text("With Automatic, Whisper detects the language. Apple Speech uses your system language if it is German or English.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                if launchAtLogin.requiresApproval {
                    LabeledContent {
                        Button("Open Login Items") { launchAtLogin.openLoginItemsSettings() }
                    } label: {
                        Text("Allow Verba in System Settings to open it at login.")
                            .foregroundStyle(.secondary)
                    }
                }
                if let message = launchAtLogin.errorMessage {
                    Text(message)
                        .foregroundStyle(.red)
                }
            }

            Section("Permissions") {
                PermissionRow(
                    title: "Microphone",
                    detail: "Records your dictation.",
                    isGranted: microphone == .authorized
                ) {
                    if microphone == .notDetermined {
                        Button("Allow…") {
                            Task {
                                _ = await Permissions.requestMicrophone()
                                refreshPermissions()
                            }
                        }
                    } else {
                        Button("Open System Settings") { Permissions.openMicrophoneSettings() }
                    }
                }
                PermissionRow(
                    title: "Accessibility",
                    detail: "Finds the active text field and inserts the text.",
                    isGranted: accessibility
                ) {
                    Button("Open System Settings") {
                        Permissions.requestAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                }
            }

            Section {
                LabeledContent {
                    Button("Quit Verba") { NSApp.terminate(nil) }
                } label: {
                    Text("Verba runs in the background and has no menu bar icon. Open it again to show this window.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refreshPermissions)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
            launchAtLogin.refresh()
        }
    }

    private func refreshPermissions() {
        microphone = Permissions.microphone
        accessibility = Permissions.accessibilityTrusted
    }
}

private struct PermissionRow<Action: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let isGranted: Bool
    @ViewBuilder var action: Action

    var body: some View {
        LabeledContent {
            if isGranted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                action
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}
