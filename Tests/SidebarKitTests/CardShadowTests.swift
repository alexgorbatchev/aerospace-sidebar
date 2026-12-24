import Foundation
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

/// The shadows cards and the buttons on them cast, and the outline a card's falls around (`cutOutShadows`, `CardButtonShadow`, `CardSilhouette`).
@MainActor
struct CardShadowTests {
    /// Drawn on a clear capsule, the shadows are all there is: the halo just past the edge, the hover
    /// shadow below the bottom edge while hovered, and nothing inside, where they are cut out.
    @Test(arguments: [false, true])
    func cardButtonShadowsFallAroundTheButton(isDismiss: Bool) throws {
        let shadow: CardButtonShadow = isDismiss ? .dismiss : .choice
        for hovered in [false, true] {
            // The capsule spans 4 to 44 points across and 4 to 24 points down: 16 to 176 and 16 to 96
            // pixels at this scale.
            let view = Color.clear.frame(width: 40, height: 20)
                .modifier(CardButtonShadowEffect(shadow: shadow, isHovered: hovered))
                .padding(4)
            let renderer = ImageRenderer(content: view.settledForRendering())
            renderer.scale = 4
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let alpha = { (x: Int, y: Int) in Double(bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) }

            // Half a point above the top edge only the halo reaches.
            #expect((alpha(96, 14) > 0.1) == (shadow.halo > 0))
            // Just over a point below the bottom edge the hover shadow covers whatever halo is left. Its
            // caster is a pixel smaller than the button, so it ends a pixel short of two points.
            #expect((alpha(96, 101) > 0.4) == hovered)
            #expect(alpha(96, 56) < 0.01)
        }
    }

    /// A cut-out shadow falls only around a translucent view: inside it the view looks as it does without a
    /// shadow, and its curved edge pixels stay between the inside and the shadowed outside. A shadow on the
    /// view itself shows through it, darkening the inside and the partly covered edge pixels.
    @Test func cutOutShadowFallsOnlyAroundTheView() throws {
        func render(shadowed: Bool) throws -> NSBitmapImageRep {
            let card = RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.5)).frame(width: 40, height: 40)
            let view = Group {
                if shadowed {
                    card.cutOutShadows(RoundedRectangle(cornerRadius: 10), reach: 20) {
                        ShadowCaster(shape: RoundedRectangle(cornerRadius: 10), opacity: 0.5, radius: 5, y: 2)
                    }
                } else {
                    card
                }
            }
            let renderer = ImageRenderer(content: view.padding(10).background(Color(white: 0.6)).settledForRendering())
            renderer.scale = 4
            let image = try #require(renderer.cgImage)
            return NSBitmapImageRep(cgImage: image)
        }
        // Along the diagonal through the bottom-left corner, `d` pixels in from the padded corner; the arc
        // crosses it between pixels 10 and 12.
        func brightness(_ bitmap: NSBitmapImageRep, _ d: Int) -> Double {
            Double(bitmap.colorAt(x: 40 + d, y: 199 - d)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0)
        }
        let plain = try render(shadowed: false), shadowed = try render(shadowed: true)
        let inside = brightness(shadowed, 14), edge = brightness(shadowed, 11), outside = brightness(shadowed, 9)

        #expect(abs(inside - brightness(plain, 14)) < 0.005)
        #expect(edge > outside && edge < inside)
        #expect(outside < brightness(plain, 9) - 0.05)
    }

    /// The card's outline holds the card and each stack layer under it, inset more per layer.
    @Test func cardSilhouetteLaysOutTheStackLayers() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let path = CardSilhouette(stackLayers: 2).path(in: rect)

        #expect(path.boundingRect == rect)
        // The card ends 10 points up; the first layer spans 8 to 92, the second 16 to 84.
        #expect(path.contains(CGPoint(x: 50, y: 49)))
        #expect(path.contains(CGPoint(x: 10, y: 52)))
        #expect(!path.contains(CGPoint(x: 6, y: 52)))
        #expect(path.contains(CGPoint(x: 18, y: 56)))
        #expect(!path.contains(CGPoint(x: 12, y: 56)))
        #expect(CardSilhouette(stackLayers: 0).path(in: rect) == RoundedRectangle(cornerRadius: NotificationCard.cornerRadius).path(in: rect))
    }

    /// Without a shadow, the effect adds no shadow casters; with one, it adds the halo's and the hover
    /// shadow's. Checked in the view tree: a render here can come back with another test's drawing.
    @Test func cardButtonShadowEffectWithoutAShadowDrawsNothing() throws {
        func casters(_ shadow: CardButtonShadow?) throws -> Int {
            try Color.clear.modifier(CardButtonShadowEffect(shadow: shadow, isHovered: true)).inspect()
                .findAll(ShadowCaster<Capsule>.self).count
        }

        #expect(try casters(nil) == 0)
        #expect(try casters(.dismiss) == 2)
    }
}

extension View {
    /// The view with animations off, for `ImageRenderer`, so it renders its final state.
    func settledForRendering() -> some View {
        transaction { $0.disablesAnimations = true }
    }
}
