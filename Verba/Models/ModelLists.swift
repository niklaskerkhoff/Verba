import SwiftUI
import VerbaCore
import VerbaEngines

/// One selectable model with its download state.
struct ModelRow: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let isSelectable: Bool
    var isRecommended = false
    var installState: ModelInstallState?
    var download: () -> Void = {}
    var cancel: () -> Void = {}
    /// `nil` hides the delete button (the popovers below the bar only
    /// download; deleting is done in Settings).
    var delete: (() -> Void)?
    let select: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tint)
                .opacity(isSelected ? 1 : 0)
                .frame(width: 14)
                .accessibilityHidden(!isSelected)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: title)
                    if isRecommended {
                        Text("Recommended")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                }
                Text(verbatim: subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .opacity(isSelectable ? 1 : 0.6)

            Spacer(minLength: 8)

            if let installState {
                ModelInstallControl(state: installState, download: download, cancel: cancel, delete: delete)
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            if isSelectable { select() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if isSelectable { select() } }
    }
}

enum ModelText {
    static func subtitle(size: Int64?, state: ModelInstallState, builtIn: String) -> String {
        switch state {
        case .downloading(let fraction):
            return String(localized: "Downloading… \(Int(fraction * 100)) %")
        case .preparing:
            return String(localized: "Preparing model…")
        case .failed(let message):
            return String(localized: "Download failed: \(message)")
        case .notInstalled:
            return size.map { String(localized: "\(ByteSize.string($0)) · Download to use") } ?? builtIn
        case .installed:
            return size.map(ByteSize.string) ?? builtIn
        }
    }
}

struct TranscriptionModelList: View {
    let services: AppServices
    var allowsDeletion = true

    var body: some View {
        let selected = services.transcriptionModel
        ForEach(TranscriptionModelID.allCases) { model in
            let state = services.models.state(of: model)
            ModelRow(
                title: model.displayName,
                subtitle: subtitle(for: model, state: state),
                isSelected: model == selected,
                isSelectable: state == .installed,
                isRecommended: model == .recommended,
                installState: model.isBuiltIn ? nil : state,
                download: { services.models.download(model) },
                cancel: { services.models.cancelDownload(model) },
                delete: allowsDeletion ? { services.models.delete(model) } : nil,
                select: { services.preferences.transcriptionModel = model }
            )
            .accessibilityIdentifier("TranscriptionModel.\(model.rawValue)")
        }
    }

    private func subtitle(for model: TranscriptionModelID, state: ModelInstallState) -> String {
        if model == .appleSpeech {
            return String(localized: "Built in · live preview engine")
        }
        return ModelText.subtitle(size: model.downloadSize, state: state, builtIn: "")
    }
}

struct CleanupModelList: View {
    let services: AppServices
    var allowsDeletion = true

    var body: some View {
        let selected = services.cleanupModel
        ForEach(CleanupModelID.allCases) { model in
            let state = services.models.state(of: model)
            let available = isAvailable(model)
            ModelRow(
                title: displayName(model),
                subtitle: subtitle(for: model, state: state),
                isSelected: model == selected,
                isSelectable: state == .installed && available,
                installState: model.isBuiltIn ? nil : state,
                download: { services.models.download(model) },
                cancel: { services.models.cancelDownload(model) },
                delete: allowsDeletion ? { services.models.delete(model) } : nil,
                select: { services.preferences.cleanupModel = model }
            )
            .accessibilityIdentifier("CleanupModel.\(model.rawValue)")
        }
    }

    private func isAvailable(_ model: CleanupModelID) -> Bool {
        model != .appleIntelligence || FoundationModelsCleaner.availability.isAvailable
    }

    private func displayName(_ model: CleanupModelID) -> String {
        model == .off ? String(localized: "Off") : model.displayName
    }

    private func subtitle(for model: CleanupModelID, state: ModelInstallState) -> String {
        switch model {
        case .appleIntelligence:
            if let reason = FoundationModelsCleaner.availability.reason {
                return reason
            }
            return String(localized: "Built in, no download")
        case .off:
            return String(localized: "Insert the transcript as recognized")
        case .qwen3_4B, .gemma4_E4B, .gemma4_E2B, .ministral3_8B, .ministral3_3B, .llama3_2_3B:
            return ModelText.subtitle(size: model.downloadSize, state: state, builtIn: "")
        }
    }
}
