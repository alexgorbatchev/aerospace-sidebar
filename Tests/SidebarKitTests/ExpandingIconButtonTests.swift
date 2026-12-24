import Foundation
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

/// The round icon buttons under the list and on cards.
@MainActor
struct ExpandingIconButtonTests {
    @Test func iconButtonsTurnWhiteWhilePressed() throws {
        let style = ExpandingIconButtonStyle(expandsToward: .leading)

        for pressed in [false, true] {
            let labels = try style.inspect(isPressed: pressed).findAll(ViewType.StyleConfiguration.Label.self)
            let white = try #require(labels.first { (try? $0.foregroundStyleShapeStyle(Color.self)) == .white })
            #expect(try white.opacity() == (pressed ? 1 : 0))
        }
    }

    /// On a card an icon button casts the dismiss shadow while highlighted instead of the floating shadow,
    /// has a primary label that stays put and the dismiss sizes. Floating, it has the floating shadow, a
    /// secondary label that turns white, and the sidebar's sizes.
    @Test(arguments: [false, true])
    func iconButtonsOnACardTakeTheDismissLooks(onCard: Bool) throws {
        let surface: ExpandingIconButton.Surface = onCard ? .card(.high) : .floating
        for pressed in [false, true] {
            let sut = try ExpandingIconButtonStyle(expandsToward: .leading, surface: surface).inspect(isPressed: pressed)
            let hoverShadow = try sut.find(where: { (try? $0.modifier(CardButtonShadowEffect.self)) != nil })
                .modifier(CardButtonShadowEffect.self).actualView()
            let labels = sut.findAll(ViewType.StyleConfiguration.Label.self)
            let white = try #require(labels.first { (try? $0.foregroundStyleShapeStyle(Color.self)) == .white })
            let shadow = try sut.find(where: { (try? $0.shadow()) != nil }).shadow()

            #expect(hoverShadow.shadow == (onCard ? .dismiss : nil))
            #expect(hoverShadow.isHovered == pressed)
            #expect(try white.opacity() == (pressed && !onCard ? 1 : 0))
            #expect(shadow.color == .black.opacity(onCard ? 0 : 0.5))
            // Drawn at its own size, never scaled, so its edges can fall on whole pixels.
            #expect(throws: (any Error).self) { try sut.find(where: { (try? $0.scaleEffect()) != nil }) }
        }
        #expect(surface.diameterScale == (onCard ? NotificationCard.hoverScale : 1))
        #expect(surface.textScale == (onCard ? 0.9 * NotificationCard.hoverScale : 1))
    }

    /// Icon buttons are as wide as the text needs, rounded to whole pixels; on a card, as large as they
    /// look on the card scaled under the pointer.
    @Test(arguments: [1.0, 2.0])
    func iconButtonDiametersFallOnWholePixels(displayScale: CGFloat) {
        let typography = Typography(SidebarSettings.Font(name: "", size: SidebarSettings.Font.defaultSize))
        let floating = ExpandingIconButton.diameter(.floating, typography: typography, displayScale: displayScale)
        let card = ExpandingIconButton.diameter(.card(.high), typography: typography, displayScale: displayScale)

        #expect(floating == ExpandingIconButton.diameter)
        // 18 × 1.02 = 18.36 points: 18 at 1×, 37 pixels (18.5 points) at 2×.
        #expect(card == (displayScale == 1 ? 18 : 18.5))
    }

    @Test func iconButtonsAskForTheirBorderWhilePressed() throws {
        let style = ExpandingIconButtonStyle(expandsToward: .leading)

        for pressed in [false, true] {
            let sut = try style.inspect(isPressed: pressed)
            let saber = try sut.find(where: { (try? $0.modifier(SaberBorderModifier<Capsule>.self)) != nil })
                .modifier(SaberBorderModifier<Capsule>.self).actualView()
            #expect(saber.isActive == pressed)
            #expect(saber.color == .accentColor)
            #expect(throws: (any Error).self) { try sut.find(SaberBorder<Capsule>.self) }
        }
    }

    /// The title is always beside the icon on the chosen side; collapsed, the label is the icon's width,
    /// pinned to the icon's side, and the title is invisible.
    @Test(arguments: [HorizontalEdge.leading, .trailing])
    func iconButtonLabelRevealsTitleBesideTheIcon(edge: HorizontalEdge) throws {
        // The stack holds a slot for a leading title, the icon, then a slot for a trailing title.
        let iconIndex = 1
        let titleIndex = edge == .leading ? 0 : 2
        for expanded in [false, true] {
            let stack = try ExpandingLabelStyle(isExpanded: expanded, titleEdge: edge, diameter: 18).inspect().hStack()

            #expect(try stack.styleConfigurationIcon(iconIndex).fixedFrame().width == 18)
            #expect(try stack.styleConfigurationTitle(titleIndex).opacity() == (expanded ? 1 : 0))
            #expect((try? stack.fixedWidth()) == (expanded ? nil : 18))
            #expect(try stack.fixedAlignment().horizontal == (edge == .leading ? .trailing : .leading))
        }
    }
}
