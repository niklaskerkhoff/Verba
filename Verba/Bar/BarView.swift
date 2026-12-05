import SwiftUI
import VerbaCore

/// The dictation bar: level meter, transcript and controls on Liquid Glass.
struct BarView: View {
    @Bindable var model: BarModel

    static let width: CGFloat = 640

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(spacing: 8) {
                bar
            }
            .padding(12)
        }
    }

    private var bar: some View {
        HStack(alignment: .center, spacing: 14) {
            LevelMeterView(levels: model.session.levelHistory, isActive: model.session.isRecording)
                .frame(width: 104)

            content
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                model.openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help(Text("Settings"))
            .accessibilityIdentifier("SettingsButton")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: Self.width)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    @ViewBuilder
    private var content: some View {
        if let notice = model.notice {
            NoticeView(notice: notice)
        } else if model.session.text.isEmpty {
            Text(placeholder)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("BarPlaceholder")
        } else {
            Text(model.session.text)
                .font(.system(size: 15))
                .lineLimit(1...6)
                .accessibilityIdentifier("BarText")
        }
    }

    private var placeholder: LocalizedStringKey {
        switch model.session.phase {
        case .failed: "Recording failed."
        default: "Listening…"
        }
    }
}

private struct NoticeView: View {
    let notice: BarNotice

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            switch notice {
            case .microphoneDenied:
                Text("Verba needs access to the microphone.")
                Button("Open System Settings") { Permissions.openMicrophoneSettings() }
                    .buttonStyle(.link)
            case .accessibilityMissing:
                Text("Verba needs Accessibility access to insert text.")
                Button("Open System Settings") {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
                .buttonStyle(.link)
            case .error(let message):
                Text(message)
                    .lineLimit(2)
            }
        }
        .font(.system(size: 13))
        .accessibilityIdentifier("BarNotice")
    }
}
