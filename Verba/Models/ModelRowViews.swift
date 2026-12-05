import SwiftUI
import VerbaCore

/// Download state control: arrow → progress → checkmark (+ trash).
struct ModelInstallControl: View {
    let state: ModelInstallState
    let download: () -> Void
    let cancel: () -> Void
    let delete: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            switch state {
            case .notInstalled, .failed:
                Button(action: download) {
                    Image(systemName: "arrow.down.circle")
                }
                .help(Text("Download"))
                .accessibilityLabel(Text("Download"))
            case .downloading(let fraction):
                ProgressView(value: fraction)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                Button(action: cancel) {
                    Image(systemName: "xmark.circle")
                }
                .help(Text("Cancel download"))
                .accessibilityLabel(Text("Cancel download"))
            case .preparing:
                ProgressView()
                    .controlSize(.small)
                    .help(Text("Preparing model…"))
            case .installed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel(Text("Downloaded"))
                if let delete {
                    Button(action: delete) {
                        Image(systemName: "trash")
                    }
                    .help(Text("Delete model"))
                    .accessibilityLabel(Text("Delete model"))
                }
            }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 15))
    }
}

enum ByteSize {
    static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
