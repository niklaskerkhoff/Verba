import SwiftUI
import VerbaCore

struct ModelsSettingsView: View {
    let services: AppServices
    private var models: ModelManager { services.models }

    var body: some View {
        Form {
            Section("Transcription") {
                ForEach(TranscriptionModelID.allCases) { model in
                    TranscriptionModelRow(services: services, model: model)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { models.refresh() }
    }
}

struct TranscriptionModelRow: View {
    let services: AppServices
    let model: TranscriptionModelID

    var body: some View {
        let state = services.models.state(of: model)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: model.displayName)
                    if model == .recommended {
                        Text("Recommended")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                }
                Text(detail(state: state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !model.isBuiltIn {
                ModelInstallControl(
                    state: state,
                    download: { services.models.download(model) },
                    cancel: { services.models.cancelDownload(model) },
                    delete: { services.models.delete(model) }
                )
            }
        }
    }

    private func detail(state: ModelInstallState) -> String {
        if model.isBuiltIn {
            return String(localized: "Built in, no download")
        }
        let size = model.downloadSize.map(ByteSize.string) ?? ""
        switch state {
        case .downloading(let fraction):
            return String(localized: "Downloading… \(Int(fraction * 100)) %")
        case .preparing:
            return String(localized: "Preparing model…")
        case .failed(let message):
            return String(localized: "Download failed: \(message)")
        default:
            return size
        }
    }
}
