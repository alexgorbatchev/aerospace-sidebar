import Foundation
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

/// The border that runs around a hovered card or button once it is switched on (`SaberBorder`).
@MainActor
struct SaberBorderTests {
    /// Switched on, the border shows its glow only while active.
    @Test func saberBorderShowsWhileActiveOnceSwitchedOn() throws {
        for active in [false, true] {
            let sut = try Color.clear
                .saberBorder(Capsule(), color: .red, isActive: active)
                .environment(\.showsSaberBorder, true)
                .inspect()
            let saber = try sut.find(SaberBorder<Capsule>.self)
            #expect(try saber.actualView().isActive == active)
            #expect(try saber.zStack().opacity() == (active ? 1 : 0))
        }
    }

    /// On a rectangle, a stretch of outline turning at most one corner is as long as its bounds are wide
    /// plus tall, so equal steps of the head cover equal distances on horizontal and vertical edges alike.
    @Test func saberBeamKeepsOnePaceOnEveryEdge() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let perimeter = 2 * (rect.width + rect.height)
        let length: CGFloat = 0.05

        for head in stride(from: length, through: 1, by: 0.01) {
            let bounds = SaberTrail(outline: Rectangle(), head: head, length: length).path(in: rect).boundingRect
            #expect(abs(bounds.width + bounds.height - length * perimeter) < 0.01, "head \(head)")
        }
    }

    /// A rectangle's outline runs clockwise from its top-left corner.
    @Test(arguments: [(50.0, -5.0, 50.0), (210, 20, 220), (100, 45, 340), (0, 20, 460)])
    func saberBeamStartsNearestTheEntryPoint(x: Double, y: Double, distance: Double) {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let entry = CGPoint(x: x, y: y)

        #expect(abs(SaberTrail<Rectangle>.fraction(nearest: entry, along: Rectangle().path(in: rect)) - distance / 480) < 1e-6)
    }

    /// From an entry on the left edge, the beam grows upward out of it, crosses the outline's start at the
    /// top-left corner as two pieces, and keeps one pace throughout.
    @Test func saberBeamRunsFromTheEntryAcrossTheOutlineStart() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let entry = CGPoint(x: -3, y: 30)
        func trail(head: CGFloat) -> CGRect {
            SaberTrail(outline: Rectangle(), entry: entry, head: head, length: 0.05).path(in: rect).boundingRect
        }

        let first = trail(head: 0.01)
        #expect(first.minX == 0 && first.width == 0)
        #expect(abs(first.maxY - 30) < 0.01 && abs(first.height - 4.8) < 0.01, "\(first)")
        for head in stride(from: 0.05, through: 1, by: 0.01) {
            let bounds = trail(head: head)
            #expect(abs(bounds.width + bounds.height - 24) < 0.01, "head \(head)")
        }
        // Crossing the start: up the left edge and on along the top.
        let crossing = trail(head: 0.08)
        #expect(crossing.minX == 0 && crossing.minY == 0 && crossing.width > 0 && crossing.height > 0)
    }

    @Test func saberBorderKeepsThePointerEntryUntilItLeaves() {
        let first = CGPoint(x: 3, y: 4)

        #expect(SaberBorderModifier<Capsule>.entry(nil, after: .active(first)) == first)
        #expect(SaberBorderModifier<Capsule>.entry(first, after: .active(CGPoint(x: 9, y: 9))) == first)
        #expect(SaberBorderModifier<Capsule>.entry(first, after: .ended) == nil)
    }

    /// The beam grows out of the outline's start while fading in, and fades out while its head runs on past
    /// the start at full length, so neither end of the lap cuts it off.
    @Test func saberBeamFadesInAtTheStartAndOutPastIt() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        // A quarter-lap beam, so the stretch past the start stays on the edges asserted below.
        let length: CGFloat = 0.25
        func trail(head: CGFloat) -> CGRect {
            SaberTrail(outline: Rectangle(), head: head, length: length).path(in: rect).boundingRect
        }
        func extent(_ bounds: CGRect) -> CGFloat { bounds.width + bounds.height }

        #expect(SaberTrail(outline: Rectangle(), head: 0, length: length).path(in: rect).isEmpty)
        // Entering, only the part already past the start shows.
        #expect(extent(trail(head: 0.1)) < extent(trail(head: 0.5)))
        // Past the start the head runs on: up the left edge and 48 points (a tenth of the outline) along the top.
        let past = trail(head: 1.1)
        #expect(past.minX == 0 && past.minY == 0 && abs(past.maxX - 0.1 * 480) < 0.01, "\(past)")
        #expect(SaberBeam.fade(at: 0) == 0)
        #expect(SaberBeam.fade(at: SaberBeam.length / 2) == 0.5)
        #expect(SaberBeam.fade(at: SaberBeam.length) == 1)
        #expect(SaberBeam.fade(at: 0.5) == 1)
        #expect(SaberBeam.fade(at: 1) == 1)
        #expect(SaberBeam.fade(at: 1 + SaberBeam.length / 2) == 0.5)
        #expect(SaberBeam.fade(at: SaberBeam.end) == 0)
        for head in stride(from: CGFloat(0), to: SaberBeam.length, by: 0.01) {
            #expect(SaberBeam.fade(at: head) < SaberBeam.fade(at: head + 0.01))
            #expect(SaberBeam.fade(at: 1 + head) > SaberBeam.fade(at: 1 + head + 0.01))
        }
        // SwiftUI animates the head of the trail and the blade, so the lap and its fade play out.
        var animated = SaberTrail(outline: Rectangle(), head: 0, length: length)
        animated.animatableData = 0.5
        #expect(animated.path(in: rect).boundingRect == trail(head: 0.5))
        var blade = SaberBlade(shape: Rectangle(), color: .red, entry: nil, head: 0)
        blade.animatableData = 1.1
        #expect(blade.head == 1.1)
    }

    /// From an entry late in the outline, the head runs past the entry at full length, across the outline's
    /// start again.
    @Test func saberBeamRunsOnPastTheEntry() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let entry = CGPoint(x: -3, y: 30)

        for head in stride(from: CGFloat(1), through: SaberBeam.end, by: 0.01) {
            let bounds = SaberTrail(outline: Rectangle(), entry: entry, head: head, length: 0.05).path(in: rect).boundingRect
            #expect(abs(bounds.width + bounds.height - 24) < 0.01, "head \(head)")
        }
    }
}
