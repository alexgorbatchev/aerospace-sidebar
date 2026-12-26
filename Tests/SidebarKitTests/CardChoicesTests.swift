import AppKit
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct CardChoicesTests {
    static let reply = NativeChoice(title: "Reply", textInput: NativeChoice.TextInput(placeholder: "Message", sendTitle: "Send"))

    final class Recorder {
        var chosen: [String] = []
        var replies: [String] = []
    }

    func choices(_ choices: [NativeChoice], draft: ReplyDraft, recorder: Recorder) -> CardChoices {
        CardChoices(choices: choices, draft: draft, choose: { recorder.chosen.append($0) }, reply: { recorder.replies.append("\($0): \($1)") })
    }

    @Test func runsAChoiceAtOnce() throws {
        let recorder = Recorder()
        let sut = choices([NativeChoice(title: "Approve"), NativeChoice(title: "Reject", isDestructive: true)], draft: ReplyDraft(), recorder: recorder)

        try sut.inspect().find(button: "Reject").tap()

        #expect(recorder.chosen == ["Reject"])
        #expect(try sut.inspect().find(button: "Reject").role() == .destructive)
        #expect(try sut.inspect().find(button: "Approve").role() == nil)
    }

    /// A choice that asks for text opens a field with the app's send button, which sends what was typed.
    @Test func repliesThroughAField() throws {
        let recorder = Recorder()
        let draft = ReplyDraft()
        let sut = choices([NativeChoice(title: "Later"), Self.reply], draft: draft, recorder: recorder)
        #expect(throws: (any Error).self) { try sut.inspect().find(ViewType.TextField.self) }

        try sut.inspect().find(button: "Reply").tap()
        #expect(draft.choice == Self.reply)
        #expect(recorder.chosen.isEmpty)
        try sut.inspect().find(ViewType.TextField.self).setInput("On my way")
        #expect(draft.text == "On my way")
        try sut.inspect().find(button: "Send").tap()

        #expect(recorder.replies == ["Reply: On my way"])
    }

    /// Nothing is sent empty; pressing the choice again closes its field and drops the text.
    @Test func closesTheFieldWithoutSending() throws {
        let recorder = Recorder()
        let draft = ReplyDraft()
        let sut = choices([Self.reply], draft: draft, recorder: recorder)
        try sut.inspect().find(button: "Reply").tap()
        #expect(try sut.inspect().find(button: "Send").isDisabled())

        draft.text = "draft"
        try sut.inspect().find(button: "Reply").tap()

        #expect(draft.choice == nil)
        #expect(draft.text.isEmpty)
        #expect(recorder.replies.isEmpty)
        #expect(throws: (any Error).self) { try sut.inspect().find(ViewType.TextField.self) }
    }

    /// An app that names no send button gets the choice's own title on it.
    @Test func sendsUnderTheChoicesTitleWithoutASendTitle() throws {
        let recorder = Recorder()
        let draft = ReplyDraft()
        draft.choice = NativeChoice(title: "Answer", textInput: NativeChoice.TextInput())
        draft.text = "yes"
        let sut = choices([draft.choice!], draft: draft, recorder: recorder)

        try sut.inspect().findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Answer" }).last?.tap()

        #expect(recorder.replies == ["Answer: yes"])
    }

    /// Opening a field makes the sidebar take the keyboard and focuses the field once; a field shown again, as
    /// when the list scrolls it back into view, takes neither. Return sends what was typed, Escape closes it.
    @Test func fieldTakesTheKeyboardOnceAndAnswersReturnAndEscape() async throws {
        let recorder = Recorder()
        let draft = ReplyDraft()
        var keyboardRequests = 0
        let sut = choices([Self.reply], draft: draft, recorder: recorder).environment(\.requestKeyboard, EnvironmentFunction { keyboardRequests += 1 })

        try sut.inspect().find(button: "Reply").tap()
        #expect(keyboardRequests == 1)
        #expect(draft.focusRequested)
        try await sut.inspect().find(ViewType.TextField.self).callTask()
        #expect(!draft.focusRequested)
        try await sut.inspect().find(ViewType.TextField.self).callTask()
        #expect(keyboardRequests == 1)

        draft.text = "On my way"
        try sut.inspect().find(ViewType.TextField.self).callOnSubmit()
        #expect(recorder.replies == ["Reply: On my way"])
        try sut.inspect().find(ViewType.TextField.self).callOnExitCommand()
        #expect(draft.choice == nil)
        #expect(draft.text.isEmpty)
    }

    /// Each row starts at the leading edge, one row height and the spacing below the last.
    @Test func placesButtonsRowByRow() {
        final class Frames { var byIndex: [Int: CGRect] = [:] }
        let frames = Frames()
        let host = NSHostingView(rootView: WrappingLayout(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Color.clear.frame(width: 60, height: 20)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("layout")) }) { frames.byIndex[index] = $0 }
            }
        }.frame(width: 130, alignment: .topLeading).coordinateSpace(.named("layout")))
        host.frame = CGRect(x: 0, y: 0, width: 130, height: 46)
        host.layoutSubtreeIfNeeded()

        #expect(frames.byIndex[0]?.origin == CGPoint(x: 0, y: 0))
        #expect(frames.byIndex[1]?.origin == CGPoint(x: 66, y: 0))
        #expect(frames.byIndex[2]?.origin == CGPoint(x: 0, y: 26))
    }

    /// A button wider than the column takes the column's width and a row of its own, as measured.
    @Test func narrowsButtonsWiderThanTheColumn() {
        final class Frames { var byIndex: [Int: CGRect] = [:] }
        let frames = Frames()
        let host = NSHostingView(rootView: WrappingLayout(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                let width: CGFloat = index == 0 ? 100 : 30
                Color.clear.frame(minWidth: 10, idealWidth: width, maxWidth: width).frame(height: 20)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("layout")) }) { frames.byIndex[index] = $0 }
            }
        }.frame(width: 80, alignment: .topLeading).coordinateSpace(.named("layout")))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()

        #expect(host.fittingSize.height == 46)
        #expect(frames.byIndex[0] == CGRect(x: 0, y: 0, width: 80, height: 20))
        #expect(frames.byIndex[1]?.origin == CGPoint(x: 0, y: 26))
        #expect(frames.byIndex[2]?.origin == CGPoint(x: 36, y: 26))
    }

    /// A destructive choice is a red capsule with a white title, legible at WCAG AA's 4.5:1 in light and dark
    /// appearances alike; other choices stay unfilled. The buttons are drawn as in an inactive window, which the
    /// sidebar's nearly always is: macOS leaves the fill out of a prominent button there.
    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func fillsDestructiveChoicesRedWithWhiteTitles(appearance: NSAppearance.Name) throws {
        /// The rendered button's opaque pixels as sRGB colors.
        func pixels(_ button: some View) throws -> [NSColor] {
            let host = NSHostingView(rootView: button.environment(\.appearsActive, false))
            host.appearance = NSAppearance(named: appearance)
            host.frame = CGRect(origin: .zero, size: host.fittingSize)
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return (0..<bitmap.pixelsWide).flatMap { x in
                (0..<bitmap.pixelsHigh).compactMap { y in
                    bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB).flatMap { $0.alphaComponent > 0.99 ? $0 : nil }
                }
            }
        }
        /// `ChoiceButton.destructiveFill`, which the prominent style draws with a little green (about #D61E15).
        func isFill(_ color: NSColor) -> Bool {
            abs(color.redComponent - 215 / 255) < 0.04 && color.greenComponent < 0.16 && abs(color.blueComponent - 21 / 255) < 0.04
        }
        func isWhite(_ color: NSColor) -> Bool {
            min(color.redComponent, color.greenComponent, color.blueComponent) > 0.96
        }
        func luminance(_ color: NSColor) -> CGFloat {
            func linear(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }

        let destructive = try pixels(ChoiceButton(title: "Install Tonight", isDestructive: true) {})
        let fill = destructive.filter(isFill)
        // The fill covers most of the button, and the title is drawn in white on it.
        #expect(fill.count > destructive.count / 2)
        #expect(destructive.filter(isWhite).count > 20)
        let fillColor = try #require(fill.first)
        #expect((1.05) / (luminance(fillColor) + 0.05) >= 4.5)

        // Disabled, its title is dimmed too: AppKit dims the fill only in light mode.
        let disabled = try pixels(ChoiceButton(title: "Install Tonight", isDestructive: true) {}.disabled(true))
        #expect(disabled.filter(isWhite).isEmpty)

        let plain = try pixels(ChoiceButton(title: "Install Tonight") {})
        #expect(plain.filter(isFill).isEmpty)
    }

    /// Buttons that do not fit beside each other start a new row.
    @Test func wrapsButtonsOntoNewRows() {
        func size(width: CGFloat) -> CGSize {
            NSHostingView(rootView: WrappingLayout(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in Color.clear.frame(width: 60, height: 20) }
            }.frame(width: width)).fittingSize
        }

        #expect(size(width: 200).height == 20)
        #expect(size(width: 130).height == 46)
        #expect(size(width: 50).height == 72)
    }
}
