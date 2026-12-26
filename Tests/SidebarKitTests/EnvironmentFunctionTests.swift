@testable import SidebarKit
import SwiftUI
import Testing

@MainActor
struct EnvironmentFunctionTests {
    @Test func callsItsFunction() {
        #expect(EnvironmentFunction { (number: Int) in number * 2 }(21) == 42)
        #expect(EnvironmentFunction { "answer" }() == "answer")
    }

    /// Two functions that do the same are told apart, because nothing says that they do.
    @Test func equalsItselfAlone() {
        let function = EnvironmentFunction { 1 }

        #expect(function == function)
        #expect(function != EnvironmentFunction { 1 })
    }

    /// `@Entry` evaluates its default at every read, so one made there would differ each time.
    @Test func defaultsStayTheSameBetweenReads() {
        #expect(EnvironmentValues().appIcon == EnvironmentValues().appIcon)
        #expect(EnvironmentValues().requestKeyboard == EnvironmentValues().requestKeyboard)
        #expect(EnvironmentValues().pointerIsOnSidebar == EnvironmentValues().pointerIsOnSidebar)
        #expect(EnvironmentValues().reportPaneSize == EnvironmentValues().reportPaneSize)
    }
}
