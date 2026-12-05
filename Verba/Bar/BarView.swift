import SwiftUI
import VerbaCore

/// The dictation bar: level meter, transcript and controls on Liquid Glass.
struct BarView: View {
    @Bindable var model: BarModel
    @FocusState private var editorFocused: Bool

    static let width: CGFloat = 660
    static let textFont = Font.system(size: 16, weight: .medium)
    private static let cornerRadius: CGFloat = 24

    @AppStorage(BarFocusStyle.defaultsKey) private var focusStyle: BarFocusStyle = .default
    /// Used by the snapshot test instead of the stored style.
    var styleOverride: BarFocusStyle?

    private var appearance: BarFocusAppearance {
        (styleOverride ?? focusStyle).appearance(focused: model.isKey)
    }

    /// A light backdrop on the glass keeps the text readable on busy
    /// backgrounds; the tinted design uses the accent color instead.
    /// (A fill rather than `Glass.tint`, which offscreen snapshots cannot render.)
    private var backdrop: Color {
        appearance.tint ?? Color(nsColor: .windowBackgroundColor).opacity(0.35)
    }

    private var session: DictationSession { model.session }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 8) {
                bar
                HStack(spacing: 8) {
                    ModelChips(services: model.services)
                    BarFocusStylePicker()
                }
            }
            .padding(14)
            .environment(\.barContentOpacity, appearance.contentOpacity)
            .environment(\.barBackdrop, backdrop)
        }
        .scaleEffect(appearance.scale)
        .animation(.easeOut(duration: 0.2), value: appearance)
        .animation(.easeInOut(duration: 0.3), value: session.phase)
        .onChange(of: session.phase) { _, phase in
            if phase == .review { editorFocused = true }
        }
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                indicator
                    .frame(width: 60, height: 30)

                mainText
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    model.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 28, height: 28)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(Text("Settings"))
                .accessibilityIdentifier("SettingsButton")

                if showsActions {
                    actionButton
                        .transition(.opacity)
                }
            }
            footer
        }
        .opacity(appearance.contentOpacity)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: Self.width)
        .background {
            if appearance.glow {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .stroke(Color.accentColor, lineWidth: 6)
                    .blur(radius: 10)
                    .opacity(0.9)
            }
        }
        .background(backdrop, in: .rect(cornerRadius: Self.cornerRadius))
        .glassEffect(.regular, in: .rect(cornerRadius: Self.cornerRadius))
        .overlay {
            if appearance.outline > 0 {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: appearance.outline)
            }
        }
    }

    // MARK: - Indicator

    @ViewBuilder
    private var indicator: some View {
        switch session.phase {
        case .idle, .recording:
            LevelMeterView(levels: session.levelHistory, isActive: session.isRecording)
        case .processing:
            Image(systemName: "waveform")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.tint)
                .symbolEffect(.variableColor.iterative, options: .repeating)
        case .review, .inserting, .finished:
            Image(systemName: "text.cursor")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.secondary)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(.yellow)
        }
    }

    // MARK: - Text

    @ViewBuilder
    private var mainText: some View {
        if let notice = model.notice {
            NoticeView(notice: notice)
        } else {
            switch session.phase {
            case .idle, .recording:
                if session.text.isEmpty {
                    Text("Listening…")
                        .font(Self.textFont)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("BarPlaceholder")
                } else {
                    Text(session.text)
                        .font(Self.textFont)
                        .lineLimit(4)
                        .truncationMode(.head)
                        .accessibilityIdentifier("BarPreview")
                }
            case .processing:
                Text(session.text.isEmpty ? String(localized: "Transcribing…") : session.text)
                    .font(Self.textFont)
                    .lineLimit(1...8)
                    .shimmer()
                    .transition(.opacity)
                    .accessibilityIdentifier("BarProcessing")
            case .review, .inserting, .finished:
                TextField("", text: Bindable(session).text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Self.textFont)
                    .lineLimit(1...10)
                    .focused($editorFocused)
                    .disabled(session.phase != .review)
                    .transition(.opacity)
                    .accessibilityIdentifier("BarResult")
            case .failed:
                Text("Recording failed.")
                    .font(Self.textFont)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Actions

    private var showsActions: Bool {
        model.notice == nil && (session.phase == .review || session.phase == .inserting)
    }

    private var actionButton: some View {
        Menu {
            Button("Insert") { session.insertAnyway() }
                .keyboardShortcut(session.insertsOnEnter ? KeyboardShortcut(.return, modifiers: []) : nil)
            Button("Save as Note") { session.handleSaveNote() }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
        } label: {
            Text(session.insertsOnEnter ? "Insert" : "Save")
        } primaryAction: {
            session.handleEnter()
        }
        .menuStyle(.button)
        .buttonStyle(.glassProminent)
        .fixedSize()
        .disabled(session.phase != .review)
        .accessibilityIdentifier("PrimaryAction")
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        if let issue = session.issue {
            IssueView(issue: issue)
        } else if session.phase == .review, !session.insertsOnEnter {
            HStack(spacing: 12) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                if session.target.accessibilityTrusted {
                    Text("No text field active. Press Enter to save as note.")
                        .accessibilityIdentifier("NoTextFieldHint")
                } else {
                    Text("Verba needs Accessibility access to insert text. Press Enter to save as note.")
                        .accessibilityIdentifier("NoTextFieldHint")
                }
                Spacer(minLength: 0)
                if session.target.accessibilityTrusted {
                    Button("Insert anyway") { session.insertAnyway() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .accessibilityIdentifier("InsertAnyway")
                } else {
                    OpenAccessibilitySettingsButton()
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        } else if appearance.showsClickHint, session.phase == .recording || session.phase == .review {
            Text("Click the bar to continue.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.leading, ShortcutHints.leadingInset)
        } else if session.phase == .recording {
            ShortcutHints()
        }
    }
}

private struct ShortcutHints: View {
    /// Aligns the hints with the text (indicator width + spacing).
    static let leadingInset: CGFloat = 74

    var body: some View {
        HStack(spacing: 16) {
            hint("⏎", "Finish")
            hint("⇧⌘⏎", "Save as Note")
            hint("esc", "Cancel")
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.leading, Self.leadingInset)
    }

    private func hint(_ key: String, _ label: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: key).fontWeight(.semibold)
            Text(label)
        }
    }
}

private struct NoticeView: View {
    let notice: BarNotice

    var body: some View {
        HStack(spacing: 10) {
            switch notice {
            case .microphoneDenied:
                Text("Verba needs access to the microphone.")
                Button("Open System Settings") { Permissions.openMicrophoneSettings() }
                    .buttonStyle(.link)
            }
        }
        .font(.system(size: 13))
        .accessibilityIdentifier("BarNotice")
    }
}

private struct IssueView: View {
    let issue: DictationIssue

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .lineLimit(2)
            Spacer(minLength: 0)
            if issue == .accessibilityRequired {
                OpenAccessibilitySettingsButton()
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("BarIssue")
    }

    private var message: String {
        switch issue {
        case .accessibilityRequired:
            String(localized: "Verba needs Accessibility access to insert text. Press Enter to save as note.")
        case .recordingFailed(let detail):
            String(localized: "Recording failed: \(detail)")
        case .processingFailed(let detail):
            String(localized: "Transcription failed: \(detail)")
        case .insertFailed(let detail):
            String(localized: "Could not insert the text: \(detail)")
        case .saveFailed(let detail):
            String(localized: "Could not save the note: \(detail)")
        }
    }
}

struct OpenAccessibilitySettingsButton: View {
    var body: some View {
        Button("Open System Settings") {
            Permissions.requestAccessibility()
            Permissions.openAccessibilitySettings()
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }
}
