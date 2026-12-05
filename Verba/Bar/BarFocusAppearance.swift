import SwiftUI

/// How the bar shows whether it has keyboard focus.
///
/// Temporary: five candidates to try out with the picker below the bar. Once
/// one is chosen, the others and the picker go away.
enum BarFocusStyle: String, CaseIterable, Identifiable {
    case contrast
    case tint
    case outline
    case glow
    case fade

    static let defaultsKey = "barFocusStyle"
    static let `default`: BarFocusStyle = .contrast

    var id: String { rawValue }

    /// Not localized: the picker is a temporary tool.
    var title: String {
        switch self {
        case .contrast: "1 · Kontrast"
        case .tint: "2 · Getönt"
        case .outline: "3 · Rahmen"
        case .glow: "4 · Leuchten"
        case .fade: "5 · Ausblenden"
        }
    }

    func appearance(focused: Bool) -> BarFocusAppearance {
        guard !focused else {
            switch self {
            case .contrast: return BarFocusAppearance()
            case .tint: return BarFocusAppearance(tint: .accentColor.opacity(0.22))
            case .outline: return BarFocusAppearance(outline: 2)
            case .glow: return BarFocusAppearance(outline: 1, glow: true)
            case .fade: return BarFocusAppearance()
            }
        }
        switch self {
        case .contrast: return BarFocusAppearance(contentOpacity: 0.55)
        case .tint: return BarFocusAppearance(contentOpacity: 0.7)
        case .outline: return BarFocusAppearance(contentOpacity: 0.7)
        case .glow: return BarFocusAppearance(contentOpacity: 0.7)
        case .fade:
            return BarFocusAppearance(contentOpacity: 0.45, scale: 0.97, showsClickHint: true)
        }
    }
}

/// The visual parameters of one focus state.
struct BarFocusAppearance: Equatable {
    /// Tint of the glass.
    var tint: Color?
    /// Width of an accent-colored outline, 0 for none.
    var outline: CGFloat = 0
    /// A soft accent glow around the bar.
    var glow = false
    /// Opacity of text and controls (the glass stays).
    var contentOpacity: Double = 1
    var scale: CGFloat = 1
    /// Replace the shortcut hints with "Click the bar to continue".
    var showsClickHint = false
}

/// The temporary design picker shown next to the model chips.
struct BarFocusStylePicker: View {
    @AppStorage(BarFocusStyle.defaultsKey) private var style: BarFocusStyle = .default

    var body: some View {
        Menu {
            Picker(selection: $style) {
                ForEach(BarFocusStyle.allCases) { style in
                    Text(verbatim: style.title).tag(style)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "paintpalette")
                Text(verbatim: "Design \(style.title)")
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.visible)
        .modifier(ChipStyle())
        .fixedSize()
        .accessibilityIdentifier("FocusStylePicker")
    }
}
