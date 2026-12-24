import SwiftUI

/// One of a macOS notification's choices on its card: a capsule push button that `CardButtonShadow.choice` lifts
/// under the pointer; a destructive one, such as Delete, is filled red with a white title.
struct ChoiceButton: View {
    let title: String
    var isDestructive = false
    let action: () -> Void

    /// Where the pointer starts, for tests; the button follows the pointer from there.
    var isHovered = false

    @Environment(\.typography) private var typography
    @Environment(\.isEnabled) private var isEnabled

    init(title: String, isDestructive: Bool = false, isHovered: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isDestructive = isDestructive
        self.isHovered = isHovered
        self.action = action
    }

    var body: some View {
        Group {
            if isDestructive {
                Button(role: .destructive, action: action) { label }
                    .buttonStyle(.borderedProminent)
                    .tint(Self.destructiveFill)
                    // macOS 26 draws a prominent button without its tint while the window is inactive, as the
                    // sidebar's panel nearly always is.
                    .environment(\.appearsActive, true)
            } else {
                Button(action: action) { label }
            }
        }
        // A capsule bezel, so the shadow follows its edge.
        .buttonBorderShape(.capsule)
        .modifier(CardActionLift(isHovered: isHovered))
    }

    /// The fill of a destructive choice: Apple's increased-contrast system red (#D70015). The prominent style
    /// draws it as about #D61E15, against which white text reaches 5.2:1, above WCAG AA's 4.5:1 for text this
    /// size; the plain system red reaches only 3.6:1.
    static let destructiveFill = Color(.sRGB, red: 215 / 255, green: 0, blue: 21 / 255)

    /// The title in the configured font, set on the `Text` itself, which AppKit's push buttons require. A
    /// destructive choice's title is white on its red fill, dimmed while disabled, since AppKit dims the fill
    /// only in light mode.
    var label: Text {
        let title = Text(title).font(typography.font(.callout))
        return isDestructive ? title.foregroundStyle(Color.white.opacity(isEnabled ? 1 : 0.5)) : title
    }
}

/// How a push button that acts on a card (an alert's choices, `SwitchedOffBadge`) follows the pointer: it casts
/// `CardButtonShadow.choice` while the pointer is on it. The shadow is cast from a capsule, so the button's bezel
/// must be one too (`.capsule`, or `.circle` for a round button).
struct CardActionLift: ViewModifier {
    @State private var isHovered: Bool

    /// `isHovered` sets where the pointer starts, for tests; the button follows the pointer from there.
    init(isHovered: Bool = false) {
        _isHovered = State(initialValue: isHovered)
    }

    func body(content: Content) -> some View {
        content
            .modifier(CardButtonShadowEffect(shadow: .choice, isHovered: isHovered))
            .onHover { isHovered = $0 }
    }
}
