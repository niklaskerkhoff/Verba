import SwiftUI

/// How the bar shows whether it has keyboard focus.
///
/// Focused: full contrast. Without focus (the user clicked into another app
/// while Verba keeps listening) the content is dimmed, everything shrinks a
/// little and "Click the bar to continue" replaces the shortcut hints.
///
/// The shrink is a pure scale transform of the finished layout and the hint
/// swap happens in place, so nothing is laid out again and the text does not
/// re-wrap or jump during the animation.
struct BarFocusAppearance: Equatable {
    /// Opacity of text and controls (the glass stays).
    var contentOpacity: Double
    var scale: CGFloat
    /// Replace the shortcut hints with "Click the bar to continue".
    var showsClickHint: Bool

    static let focused = BarFocusAppearance(contentOpacity: 1, scale: 1, showsClickHint: false)
    static let unfocused = BarFocusAppearance(contentOpacity: 0.55, scale: 0.97, showsClickHint: true)

    static func forFocus(_ focused: Bool) -> BarFocusAppearance {
        focused ? .focused : .unfocused
    }
}
