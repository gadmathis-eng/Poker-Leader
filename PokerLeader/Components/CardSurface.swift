import SwiftUI

extension View {
    /// The rounded card the app is built out of: one fill, one hairline border.
    func cardSurface(padding: CGFloat = 14, cornerRadius: CGFloat = AppTheme.cornerRadius) -> some View {
        self
            .padding(padding)
            .background(AppTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(AppTheme.cardBorder)
            )
    }
}

extension View {
    /// A solid cut-off under the toolbar, so a scrolled title never shows
    /// faintly behind the clock and the floating toolbar buttons.
    @ViewBuilder
    func hardTopScrollEdge() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            self
        }
    }
}

/// A light press response for full-width buttons and tappable cards.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.88 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One pull handle, in the same color as sheet titles, so it does not sit gray
/// against white copy. Use this instead of the system grabber.
struct SheetDragHandle: View {
    var body: some View {
        Capsule()
            .fill(AppTheme.text)
            .frame(width: 36, height: 5)
            .accessibilityHidden(true)
    }
}
