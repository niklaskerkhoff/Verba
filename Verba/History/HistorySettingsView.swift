import SwiftUI
import VerbaCore

struct HistorySettingsView: View {
    let services: AppServices
    @State private var model: HistoryListModel

    init(services: AppServices) {
        self.services = services
        _model = State(initialValue: HistoryListModel(services: services))
    }

    var body: some View {
        @Bindable var preferences = services.preferences
        Form {
            Section {
                Picker("Keep dictations for", selection: $preferences.retention) {
                    ForEach(HistoryRetention.allCases) { retention in
                        Text(retention.title).tag(retention)
                    }
                }
            } footer: {
                Text("Recordings and texts are deleted automatically afterwards. They never leave this Mac.")
                    .foregroundStyle(.secondary)
            }

            Section {
                if model.entries.isEmpty {
                    Text("No dictations yet.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 12)
                } else {
                    ForEach(model.entries) { entry in
                        HistoryRow(entry: entry, model: model)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.reload() }
        .onChange(of: preferences.retention) {
            services.purgeHistory()
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    let model: HistoryListModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if entry.text.isEmpty {
                Text("No text")
                    .foregroundStyle(.secondary)
                    .italic()
            } else {
                Text(entry.text)
                    .lineLimit(5)
                    .textSelection(.enabled)
            }
            if let error = model.errors[entry.id] {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            actions
        }
        .padding(.vertical, 4)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(entry.date, format: .dateTime.hour().minute())
                .monospacedDigit()
            if let name = entry.targetApp?.name {
                Text(verbatim: "·")
                Text(name)
            }
            Text(verbatim: "·")
            Text(entry.status.title)
            Spacer()
            if let duration = entry.duration {
                Text(Duration.seconds(duration), format: .time(pattern: .minuteSecond))
                    .monospacedDigit()
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Copy", systemImage: "doc.on.doc") { model.copy(entry) }
                .disabled(entry.text.isEmpty)

            let target = model.insertionTarget(for: entry)
            Button(insertTitle(target), systemImage: "text.insert") {
                Task { await model.insert(entry) }
            }
            .disabled(target == nil || entry.text.isEmpty)
            .help(target == nil ? Text("The app is not running.") : Text("Inserts the text into the focused field of the app."))

            if model.reprocessing.contains(entry.id) {
                ProgressView()
                    .controlSize(.small)
                Text("Transcribing…")
                    .foregroundStyle(.secondary)
            } else {
                Button("Transcribe Again", systemImage: "arrow.clockwise") {
                    Task { await model.reprocess(entry) }
                }
                .disabled(!model.hasAudio(entry))
                .help(Text("Transcribes the recording again with the selected models."))
            }

            Spacer()

            Button("Delete", systemImage: "trash", role: .destructive) { model.delete(entry) }
                .labelStyle(.iconOnly)
                .help(Text("Delete"))
        }
        .controlSize(.small)
        .buttonStyle(.bordered)
    }

    private func insertTitle(_ target: NSRunningApplication?) -> String {
        if let name = target?.localizedName ?? entry.targetApp?.name {
            return String(localized: "Insert into \(name)")
        }
        return String(localized: "Insert")
    }
}
