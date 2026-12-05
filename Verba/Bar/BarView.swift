import SwiftUI
import VerbaCore

/// The dictation bar: transcript on top, controls and level meter in the
/// bottom row, model chips and settings below, all on Liquid Glass.
struct BarView: View {
    @Bindable var model: BarModel
    @FocusState private var editorFocused: Bool

    static let width: CGFloat = 660
    static let textFont = Font.system(size: 16, weight: .medium)
    private static let cornerRadius: CGFloat = 24
    /// Height of the bottom row (fits the level meter and the action button),
    /// fixed so that swapping its contents never changes the layout.
    static let bottomRowHeight: CGFloat = 30

    private var appearance: BarFocusAppearance { .forFocus(model.isKey) }

    /// A light backdrop on the glass keeps the text readable on busy
    /// backgrounds. (A fill rather than `Glass.tint`, which offscreen
    /// snapshots cannot render.)
    private var backdrop: Color { Color(nsColor: .windowBackgroundColor).opacity(0.35) }

    private var session: DictationSession { model.session }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 8) {
                bar
                HStack(spacing: 8) {
                    ModelChips(services: model.services, openPopover: $model.openPopover)
                    SettingsChip { model.openSettings() }
                }
            }
            .padding(14)
            .environment(\.barContentOpacity, appearance.contentOpacity)
            .environment(\.barBackdrop, backdrop)
        }
        // A render transform of the finished layout: nothing is laid out
        // again while the bar shrinks, so the text does not move or re-wrap.
        .scaleEffect(appearance.scale)
        .animation(.easeOut(duration: 0.2), value: appearance)
        .animation(.easeInOut(duration: 0.3), value: session.phase)
        .onChange(of: session.phase) { _, phase in
            if phase == .review { editorFocused = true }
        }
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 10) {
            mainText
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            notices
            bottomRow
        }
        .opacity(appearance.contentOpacity)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: Self.width)
        .background(backdrop, in: .rect(cornerRadius: Self.cornerRadius))
        .glassEffect(.regular, in: .rect(cornerRadius: Self.cornerRadius))
    }

    // MARK: - Bottom row

    /// Controls on the left, the level meter (or the action button) on the right.
    private var bottomRow: some View {
        HStack(spacing: 12) {
            // Both are always laid out; only their opacity changes, so focus
            // changes never resize the bar.
            ZStack(alignment: .leading) {
                BarControls(session: session, hasNotice: model.notice != nil)
                    .opacity(appearance.showsClickHint ? 0 : 1)
                    .allowsHitTesting(!appearance.showsClickHint)
                Text("Click the bar to continue.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .opacity(appearance.showsClickHint ? 1 : 0)
                    .accessibilityHidden(!appearance.showsClickHint)
                    .accessibilityIdentifier("ClickHint")
            }
            Spacer(minLength: 0)
            indicator
        }
        .frame(height: Self.bottomRowHeight)
    }

    @ViewBuilder
    private var indicator: some View {
        if showsActions {
            actionButton
                .transition(.opacity)
        } else {
            switch session.phase {
            case .idle, .recording:
                LevelMeterView(levels: session.levelHistory, isActive: session.isRecording)
                    .frame(width: 60, height: Self.bottomRowHeight)
            case .processing:
                Image(systemName: "waveform")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.tint)
                    .symbolEffect(.variableColor.iterative, options: .repeating)
                    .frame(width: 60, height: Self.bottomRowHeight)
            case .review, .inserting, .finished:
                EmptyView()
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.yellow)
            }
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
            Button("Insert") { model.insertAnyway() }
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

    // MARK: - Notices between text and bottom row

    @ViewBuilder
    private var notices: some View {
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
                    Button("Insert anyway") { model.insertAnyway() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .accessibilityIdentifier("InsertAnyway")
                } else {
                    OpenAccessibilitySettingsButton()
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
    }
}

/// The shortcuts of the current phase, clickable for the mouse.
private struct BarControls: View {
    let session: DictationSession
    let hasNotice: Bool

    var body: some View {
        HStack(spacing: 6) {
            if hasNotice {
                control("esc", "Cancel", id: "CancelControl") { session.cancel() }
            } else {
                switch session.phase {
                case .idle, .recording:
                    control("⏎", "Finish", id: "FinishControl") { session.handleEnter() }
                    control("⇧⌘⏎", "Save as Note", id: "SaveNoteControl") { session.handleSaveNote() }
                    control("esc", "Cancel", id: "CancelControl") { session.cancel() }
                case .processing, .review, .inserting:
                    control("⇧⌘⏎", "Save as Note", id: "SaveNoteControl") { session.handleSaveNote() }
                    control("esc", "Cancel", id: "CancelControl") { session.cancel() }
                case .finished, .failed:
                    control("esc", "Cancel", id: "CancelControl") { session.cancel() }
                }
            }
        }
        // Aligns the key symbols with the text above.
        .padding(.leading, -6)
    }

    private func control(_ key: String, _ label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(verbatim: key).fontWeight(.semibold)
                Text(label)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(BarControlButtonStyle())
        .accessibilityIdentifier(id)
    }
}

/// A plain button that shows a light highlight on hover and press.
private struct BarControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BarControlLabel(configuration: configuration)
    }

    private struct BarControlLabel: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(
                    Color.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.07 : 0),
                    in: .rect(cornerRadius: 6)
                )
                .onHover { hovering = $0 }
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
