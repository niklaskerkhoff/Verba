import SwiftUI
import VerbaCore

/// The two small model chips below the bar. Clicking one opens a popover
/// with the model list.
struct ModelChips: View {
    let services: AppServices
    /// Which popover is open; kept in `BarModel` so that Esc can close it.
    @Binding var openPopover: BarPopover?

    private var showsTranscription: Binding<Bool> { binding(for: .transcription) }
    private var showsCleanup: Binding<Bool> { binding(for: .cleanup) }

    private func binding(for popover: BarPopover) -> Binding<Bool> {
        Binding(
            get: { openPopover == popover },
            set: { isOpen in
                if isOpen {
                    openPopover = popover
                } else if openPopover == popover {
                    openPopover = nil
                }
            }
        )
    }

    var body: some View {
        HStack(spacing: 8) {
            ModelChip(systemImage: "waveform", title: services.transcriptionModel.displayName) {
                showsTranscription.wrappedValue.toggle()
            }
            .popover(isPresented: showsTranscription, arrowEdge: .bottom) {
                ModelPopover(title: "Transcription") {
                    TranscriptionModelList(services: services, allowsDeletion: false)
                }
            }
            .accessibilityIdentifier("TranscriptionChip")

            ModelChip(systemImage: "sparkles", title: cleanupTitle) {
                showsCleanup.wrappedValue.toggle()
            }
            .popover(isPresented: showsCleanup, arrowEdge: .bottom) {
                ModelPopover(title: "Cleanup") {
                    CleanupModelList(services: services, allowsDeletion: false)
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
                    .foregroundStyle(.secondary)
            }
            .modifier(ChipStyle())
        }
        .buttonStyle(.plain)
    }
}

/// The gear next to the model chips: opens Settings.
struct SettingsChip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .modifier(ChipStyle())
        }
        .buttonStyle(.plain)
        .help(Text("Settings"))
        .accessibilityLabel(Text("Settings"))
        .accessibilityIdentifier("SettingsButton")
    }
}

/// Text and glass of the small controls below the bar.
struct ChipStyle: ViewModifier {
    @Environment(\.barContentOpacity) private var contentOpacity
    @Environment(\.barBackdrop) private var backdrop

    func body(content: Content) -> some View {
        content
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary)
            .opacity(contentOpacity)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(backdrop, in: .capsule)
            .contentShape(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

extension EnvironmentValues {
    /// Dims text and controls of the bar while it does not have focus.
    @Entry var barContentOpacity: Double = 1
    /// A fill on the glass of the bar and its chips, for contrast.
    @Entry var barBackdrop: Color = .clear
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
