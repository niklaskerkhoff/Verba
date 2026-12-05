import SwiftUI
import VerbaCore

/// The two small model chips below the bar. Clicking one opens a popover
/// with the model list.
struct ModelChips: View {
    let services: AppServices
    @State private var showsTranscription = false
    @State private var showsCleanup = false

    var body: some View {
        HStack(spacing: 8) {
            ModelChip(systemImage: "waveform", title: services.transcriptionModel.displayName) {
                showsTranscription.toggle()
            }
            .popover(isPresented: $showsTranscription, arrowEdge: .bottom) {
                ModelPopover(title: "Transcription") {
                    TranscriptionModelList(services: services)
                }
            }
            .accessibilityIdentifier("TranscriptionChip")

            ModelChip(systemImage: "sparkles", title: cleanupTitle) {
                showsCleanup.toggle()
            }
            .popover(isPresented: $showsCleanup, arrowEdge: .bottom) {
                ModelPopover(title: "Cleanup") {
                    CleanupModelList(services: services)
                }
            }
            .accessibilityIdentifier("CleanupChip")
        }
    }

    private var cleanupTitle: String {
        let model = services.cleanupModel
        return model == .off ? String(localized: "Cleanup off") : model.displayName
    }
}

struct ModelChip: View {
    let systemImage: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                Text(verbatim: title)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

private struct ModelPopover<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                content
            }
        }
        .padding(14)
        .frame(width: 340)
    }
}
