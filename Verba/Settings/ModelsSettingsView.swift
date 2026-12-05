import SwiftUI
import VerbaCore

struct ModelsSettingsView: View {
    let services: AppServices

    var body: some View {
        Form {
            Section {
                TranscriptionModelList(services: services)
            } header: {
                Text("Transcription")
            } footer: {
                Text("Only downloaded models can be selected. Models are stored on this Mac and never leave it.")
                    .foregroundStyle(.secondary)
            }
            Section("Cleanup") {
                CleanupModelList(services: services)
            }
        }
        .formStyle(.grouped)
        .onAppear { services.models.refresh() }
    }
}
