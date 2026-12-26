import Foundation
import PermissionFlow
@testable import SidebarKit
import SidebarProtocol
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct SidebarViewTests {
    let performer = RecordingPerformer()
    var model: SidebarModel

    init() {
        model = SidebarModel(performer: performer, store: InMemoryStore())
    }

    func view(
        side: SidebarSettings.Sidebar.Side = .right,
        settingsProblem: String? = nil,
        openSettings: @escaping (SettingsGroup) -> Void = { _ in },
        setUp: @escaping (PermissionFlowPane, CGRect?) -> Void = { _, _ in }
    ) -> SidebarView {
        SidebarView(model: model, side: side, settingsProblem: settingsProblem, openSettings: openSettings, setUp: setUp)
    }

    func button(_ title: String, in sut: InspectableView<ViewType.ClassifiedView>) throws -> InspectableView<ViewType.Button> {
        try sut.find(viewWithAccessibilityLabel: title).button()
    }

    @Test func showsEmptyStateWithClearAllDisabled() throws {
        let sut = try view().inspect()

        #expect(throws: Never.self) { try sut.find(text: "No notifications") }
        #expect(try button("Clear All", in: sut).isDisabled())
    }

    @Test func clickingCardRunsActionAndDismisses() throws {
        model.add(SidebarNotification(source: "cli", title: "Build done", action: .run(command: "open .", workingDirectory: "/repo")))

        try view().inspect().find(text: "Build done").find(ViewType.Button.self, relation: .parent).tap()

        #expect(performer.actions == [.run(command: "open .", workingDirectory: "/repo")])
        #expect(model.notifications.isEmpty)
    }

    func card(_ notification: SidebarNotification, hovered: Bool, draft: ReplyDraft = ReplyDraft()) -> NotificationCard {
        NotificationCard(
            notification: notification,
            choices: model.cardChoices(of: notification),
            isAnswering: model.answering.contains(notification.id),
            clickDescription: model.clickDescription(of: notification),
            isHovered: hovered,
            hover: { _ in },
            activate: { model.activate(notification.id) },
            choose: { model.choose($0, for: notification.id) },
            reply: { model.reply($0, text: $1, for: notification.id) },
            openLink: { model.openLink($0) },
            dismiss: { model.dismiss(notification.id) },
            draft: draft
        )
    }

    @Test func dismissButtonRemovesWithoutAction() throws {
        model.add(SidebarNotification(source: "cli", title: "Keep quiet", action: .open(URL(string: "https://a.example")!)))

        try card(model.notifications[0], hovered: true).inspect().find(viewWithAccessibilityLabel: "Dismiss").button().tap()

        #expect(performer.actions.isEmpty)
        #expect(model.notifications.isEmpty)
    }

    /// Option-click dismisses a card without its action, so a click that opens something says so.
    @Test func optionClickDismissesWithoutAction() throws {
        model.add(SidebarNotification(source: "cli", title: "Keep quiet", action: .open(URL(string: "https://a.example")!)))
        let sut = card(model.notifications[0], hovered: false)

        let style = try #require(try sut.inspect().find(ViewType.Button.self).buttonStyle() as? PressableButtonStyle)
        let alternateAction = try #require(style.alternateAction)
        alternateAction()

        #expect(sut.helpText == "Click to open https://a.example\nOption-click to dismiss")
        #expect(performer.actions.isEmpty)
        #expect(model.notifications.isEmpty)
    }

    @Test func helpMentionsOptionClickOnlyWhenAClickDoesMore() throws {
        model.add(SidebarNotification(source: "cli", title: "Plain"))
        model.add(SidebarNotification(source: "macOS", title: "Privacy", nativeChoices: .init(identifier: "a", choices: ["Allow…"])))
        model.interception = .active

        let plain = try #require(model.notifications.first { $0.title == "Plain" })
        let alert = try #require(model.notifications.first { $0.title == "Privacy" })

        #expect(card(plain, hovered: false).helpText == "Click to dismiss")
        #expect(card(alert, hovered: false).helpText == "Click to open, as clicking the macOS notification would\nOption-click to dismiss")
    }

    @Test func dismissButtonShowsOnlyWhileTheCardIsHovered() throws {
        model.add(SidebarNotification(source: "cli", title: "Keep quiet"))

        let sut = try card(model.notifications[0], hovered: false).inspect()

        #expect(try sut.find(ExpandingIconButton.self).opacity() == 0)
        #expect(throws: (any Error).self) { try sut.find(viewWithAccessibilityLabel: "Dismiss").button().tap() }
        #expect(model.notifications.count == 1)
    }

    /// The dismiss button is drawn for the card it sits on, in that card's tint.
    @Test(arguments: NotificationSeverity.allCases)
    func dismissButtonSitsOnTheCard(severity: NotificationSeverity) throws {
        model.add(SidebarNotification(source: "cli", title: "On a card", severity: severity))

        let button = try card(model.notifications[0], hovered: true).inspect().find(ExpandingIconButton.self).actualView()

        #expect(button.surface == .card(severity))
        let style = try #require(try button.inspect().button().buttonStyle() as? ExpandingIconButtonStyle)
        #expect(style.surface == .card(severity))
    }

    @Test func clearAllRemovesEverything() throws {
        model.add(SidebarNotification(source: "a", title: "one"))
        model.add(SidebarNotification(source: "b", title: "two"))

        let sut = try view().inspect()
        #expect(try !button("Clear All", in: sut).isDisabled())
        try button("Clear All", in: sut).tap()

        #expect(model.notifications.isEmpty)
    }

    @Test func rendersEverySeverityActionAndField() throws {
        let actions: [SidebarNotification.ClickAction?] = [
            nil, .open(URL(string: "https://a.example")!), .run(command: "ls", workingDirectory: "/"), .activateApp(name: "Mail"),
        ]
        for (severity, action) in zip(NotificationSeverity.allCases, actions) {
            model.add(SidebarNotification(
                source: severity == .low ? "" : "source-\(severity)",
                title: "title-\(severity)",
                subtitle: "subtitle-\(severity)",
                body: "body-\(severity)",
                severity: severity,
                action: action
            ))
        }

        let sut = try view().inspect()

        for severity in NotificationSeverity.allCases {
            #expect(throws: Never.self) { try sut.find(text: "subtitle-\(severity)") }
            #expect(throws: Never.self) { try sut.find(text: "body-\(severity)") }
        }
        #expect(throws: Never.self) { try sut.find(text: "Notification") }
        #expect(throws: Never.self) { try sut.find(viewWithAccessibilityLabel: "critical") }
        #expect(throws: Never.self) { try sut.find(viewWithAccessibilityLabel: "high") }
        #expect(throws: (any Error).self) { try sut.find(viewWithAccessibilityLabel: "normal") }
    }

    @Test func drawsIconInTheAppIconFontLabeledWithItsApp() throws {
        model.add(SidebarNotification(source: "cli", title: "Browse", icon: AppIconFont.vendored.icon(for: "google_chrome")))

        let icon = try view().inspect().find(viewWithAccessibilityLabel: "Google Chrome").image()

        let image = try icon.actualImage().nsImage()
        #expect(image === AppIconFont.image(for: .init(id: "google_chrome"), artwork: NotificationCard.iconArtwork))
        #expect(image.isTemplate)
    }

    /// The header marks a card that opens a link; a command's card shows the app it was pushed from instead.
    @Test func marksOnlyLinksInTheHeader() throws {
        model.add(SidebarNotification(source: "url", title: "Link", action: .open(URL(string: "https://a.example")!)))
        model.add(SidebarNotification(source: "cli", title: "Command", action: .run(command: "ls", workingDirectory: "/")))

        let symbols = try view().inspect().findAll(ViewType.Image.self).compactMap { try? $0.actualImage().name() }

        #expect(symbols.contains("link"))
        #expect(!symbols.contains("terminal"))
    }

    /// A notification from an app shows the app's icon, leaving the app's name to the source text.
    @Test func drawsTheIconOfTheAppThatPosted() throws {
        let appIcon = NSImage(size: NSSize(width: 64, height: 64))
        model.add(SidebarNotification(source: "Slack", title: "Ping", bundleIdentifier: "com.tinyspeck.slackmacgap"))

        let sut = try view()
            .environment(\.appIcon, EnvironmentFunction { $0 == "com.tinyspeck.slackmacgap" ? appIcon : nil })
            .inspect()
        let image = try sut.find(ViewType.Image.self) { try $0.actualImage().nsImage() === appIcon }

        #expect(try image.accessibilityHidden())
        #expect(throws: Never.self) { try sut.find(text: "Slack") }
    }

    /// An icon the notification names wins over its app's, and an app that is no longer installed shows none.
    @Test func prefersTheNamedIconAndSkipsMissingApps() throws {
        let appIcon = NSImage(size: NSSize(width: 64, height: 64))
        model.add(SidebarNotification(
            source: "Chrome", title: "Named", icon: AppIconFont.vendored.icon(for: "google_chrome"), bundleIdentifier: "com.google.Chrome"
        ))
        model.add(SidebarNotification(source: "Gone", title: "Removed", bundleIdentifier: "com.example.removed"))

        let sut = try view()
            .environment(\.appIcon, EnvironmentFunction { $0 == "com.google.Chrome" ? appIcon : nil })
            .inspect()

        #expect(throws: Never.self) { try sut.find(viewWithAccessibilityLabel: "Google Chrome") }
        #expect(sut.findAll(ViewType.Image.self) { try $0.actualImage().nsImage() === appIcon }.isEmpty)
    }

    /// Links in the body are links in the card's text; VoiceOver, which sees the card as one button, gets
    /// each as an action. Opening one keeps the card.
    @Test func opensLinksInTheBodyWithoutDismissing() throws {
        model.add(SidebarNotification(source: "cli", title: "Build failed", body: "Log: https://ci.example.com/runs/42"))
        let notification = try #require(model.notifications.first)

        let sut = try card(notification, hovered: false).inspect()
        let body = try sut.find(text: "Log: https://ci.example.com/runs/42")
        try sut.find(ViewType.Button.self).accessibilityActions().find(button: "Open ci.example.com").tap()

        #expect(try body.attributes().font() == Typography(SidebarSettings.Font()).font(.callout))
        #expect(performer.actions == [.open(URL(string: "https://ci.example.com/runs/42")!)])
        #expect(model.notifications.map(\.id) == [notification.id])
    }

    /// A markdown body shows without its syntax, which VoiceOver does not read either; its web links are actions
    /// like any link in a body, while a link to another scheme keeps only its text.
    @Test func showsMarkdownBodiesWithoutTheirSyntax() throws {
        let body = "**Build** failed: [log](https://ci.example.com/runs/42), [app](slack://open), `make test`"
        model.add(SidebarNotification(source: "cli", title: "CI", body: body, markdown: true))
        let notification = try #require(model.notifications.first)

        let sut = try card(notification, hovered: false).inspect()
        let button = try sut.find(ViewType.Button.self)

        #expect(throws: Never.self) { try sut.find(text: "Build failed: log, app, make test") }
        #expect(try button.accessibilityLabel().string().hasSuffix(", CI, Build failed: log, app, make test"))
        try button.accessibilityActions().find(button: "Open ci.example.com").tap()
        #expect(throws: (any Error).self) { try button.accessibilityActions().find(button: "Open open") }
        #expect(performer.actions == [.open(URL(string: "https://ci.example.com/runs/42")!)])
    }

    /// Without the flag, markdown syntax is text like any other.
    @Test func showsPlainBodiesAsWritten() throws {
        model.add(SidebarNotification(source: "cli", title: "CI", body: "**Build** failed"))
        let notification = try #require(model.notifications.first)

        #expect(throws: Never.self) { try card(notification, hovered: false).inspect().find(text: "**Build** failed") }
    }

    @Test func notesUnknownIconLikeOtherCardNotes() throws {
        model.add(SidebarNotification(source: "cli", title: "Typo", invalidIcon: "slak"))

        let note = try view().inspect().find(text: "Invalid icon: slak")

        #expect(try note.attributes().font() == Typography(SidebarSettings.Font()).font(.caption2))
    }

    @Test func marksNotificationsMacOSStillShows() throws {
        model.add(SidebarNotification(source: "Calendar", title: "Standup", shownByMacOS: true))

        #expect(throws: Never.self) { try view().inspect().find(text: "Shown by macOS for its buttons") }
    }

    /// A card offers its notification's choices while notifications are intercepted, until the notification is
    /// known to have lost them.
    @Test func offersTheChoicesOfANotificationThatHasThem() throws {
        let alerts = RecordingNativeNotifications()
        model.nativeNotifications = alerts
        model.add(SidebarNotification(source: "macOS", title: "Privacy & Security", nativeChoices: .init(identifier: "a", choices: ["Allow…", "Later"])))

        #expect(throws: (any Error).self) { try view().inspect().find(button: "Allow…") }

        model.interception = .active
        model.unavailableChoices = ["a"]
        #expect(throws: (any Error).self) { try view().inspect().find(button: "Allow…") }

        model.unavailableChoices = []
        // The card's label holds the buttons the pointer clicks; its accessibility actions repeat them.
        let label = try view().inspect().find(NotificationCard.self).find(ViewType.Button.self).labelView()
        #expect(try label.find(button: "Later").labelView().text().attributes().font() == Typography(SidebarSettings.Font()).font(.callout))
        try label.find(button: "Allow…").tap()

        #expect(alerts.performed == ["Allow… a"])
        #expect(performer.actions.isEmpty)
        #expect(model.notifications.isEmpty)
    }

    /// A pushed notification's choices show and work like a native one's, without interception, and VoiceOver
    /// reaches them as the card's actions. The card shows no tooltip; its VoiceOver hint says what each does.
    @Test func offersPushedChoices() throws {
        let logs = URL(string: "https://ci.example/logs")!
        model.add(SidebarNotification(source: "cli", title: "Build", pushedChoices: [
            try PushedChoice(title: "Deploy", action: .run(command: "make deploy", workingDirectory: "/repo")),
            try PushedChoice(title: "Note", action: .run(command: "notes", workingDirectory: "/repo"), asksForText: true),
            try PushedChoice(title: "Logs", action: .open(logs)),
        ]))
        model.add(SidebarNotification(source: "cli", title: "Docs", pushedChoices: [try PushedChoice(title: "Logs", action: .open(logs))]))
        let build = try #require(model.notifications.first { $0.title == "Build" })
        let docs = try #require(model.notifications.first { $0.title == "Docs" })

        let buildCard = try card(build, hovered: false).inspect().find(ViewType.Button.self)
        #expect(throws: (any Error).self) { try buildCard.help() }
        #expect(try buildCard.accessibilityHint().string() == "Click to dismiss\nDeploy runs in /repo:\nmake deploy\nNote asks for text, then runs in /repo:\nnotes\nLogs opens https://ci.example/logs")
        try buildCard.labelView().find(button: "Deploy").tap()
        try card(docs, hovered: false).inspect().find(ViewType.Button.self).accessibilityActions().find(button: "Logs").tap()

        #expect(performer.runs.map(\.command) == ["make deploy"])
        #expect(performer.actions == [.open(logs)])
        #expect(model.notifications.isEmpty)
    }

    /// A pushed reply is sent only while it fits `PushedChoice.maxReplyLength`; the field's Send button says so.
    @Test func sendsPushedRepliesWithinTheirLimit() throws {
        let note = try PushedChoice(title: "Note", action: .run(command: "notes", workingDirectory: "/repo"), asksForText: true)
        model.add(SidebarNotification(source: "cli", title: "Build", pushedChoices: [note]))
        let draft = ReplyDraft()
        draft.open(note.shown)
        draft.text = String(repeating: "x", count: PushedChoice.maxReplyLength + 1)

        let composer = card(model.notifications[0], hovered: false, draft: draft)
        #expect(try composer.inspect().find(button: "Send").isDisabled())
        draft.text = "ship it"
        try card(model.notifications[0], hovered: false, draft: draft).inspect().find(button: "Send").tap()

        #expect(performer.runs == [.init(command: "notes", workingDirectory: "/repo", environment: [
            "AEROSPACE_SIDEBAR_CHOICE": "Note", "AEROSPACE_SIDEBAR_REPLY": "ship it",
        ])])
    }

    /// A card tells the model while a reply is typed on it, so that a repeat does not stack onto it: the stack
    /// would get a new card, without the open field and its text.
    @Test func cardsBeingRepliedOnTakeNoRepeats() throws {
        let note = try PushedChoice(title: "Note", action: .run(command: "notes", workingDirectory: "/repo"), asksForText: true)
        func build() -> SidebarNotification { SidebarNotification(source: "cli", title: "Build", pushedChoices: [note]) }
        model.add(build())

        try view().inspect().find(NotificationCard.self).vStack().callOnChange(oldValue: false, newValue: true)
        model.add(build())

        #expect(model.notifications.map(\.occurrences) == [1, 1])
    }

    /// A card the notification database gave its notification's choices shows them in place of the note that macOS
    /// shows the notification for its buttons.
    @Test func showsChoicesTheDatabaseNamedInPlaceOfTheMacOSNote() throws {
        model.interception = .active
        model.add(SidebarNotification(source: "alerter", title: "When?", shownByMacOS: true, nativeIdentifiers: ["menu"]))
        #expect(throws: Never.self) { try view().inspect().find(text: "Shown by macOS for its buttons") }

        model.offer(["Now", "Later today"], forNotification: "menu")

        let sut = try view().inspect()
        #expect(throws: (any Error).self) { try sut.find(text: "Shown by macOS for its buttons") }
        #expect(throws: Never.self) { try sut.find(NotificationCard.self).find(ViewType.Button.self).labelView().find(button: "Later today") }
    }

    /// While a reply is typed the card is no button, so that VoiceOver reaches the field and its send button;
    /// VoiceOver opens the field with the card's action for the choice.
    @Test func turnsIntoAComposerWhileAReplyIsTyped() throws {
        let reply = NativeChoice(title: "Reply", textInput: NativeChoice.TextInput(placeholder: "Message", sendTitle: "Send"))
        let alerts = RecordingNativeNotifications()
        model.nativeNotifications = alerts
        model.add(SidebarNotification(source: "Slack", title: "Ada", nativeChoices: .init(identifier: "r", choices: [reply, "Later"]), nativeIdentifiers: ["r"]))
        model.interception = .active
        let notification = model.notifications[0]
        let draft = ReplyDraft()

        let button = card(notification, hovered: false, draft: draft)
        #expect(!button.isComposing)
        #expect(try button.inspect().find(CardChoices.self).accessibilityHidden())
        try button.inspect().find(ViewType.Button.self).accessibilityActions().find(button: "Reply").tap()
        #expect(draft.choice == reply)
        #expect(alerts.performed.isEmpty)

        let composer = card(notification, hovered: false, draft: draft)
        #expect(composer.isComposing)
        #expect(try !composer.inspect().find(CardChoices.self).accessibilityHidden())
        draft.text = "On my way"
        try composer.inspect().find(button: "Send").tap()

        #expect(alerts.performed == ["Reply r: On my way [Send]"])
        #expect(model.notifications.isEmpty)
    }

    /// VoiceOver can dismiss a card while a reply is typed on it; the dismiss button shows only under the pointer.
    @Test func composerKeepsItsDismissAction() throws {
        let reply = NativeChoice(title: "Reply", textInput: NativeChoice.TextInput(placeholder: "Message", sendTitle: "Send"))
        let alerts = RecordingNativeNotifications()
        model.nativeNotifications = alerts
        model.add(SidebarNotification(source: "Slack", title: "Ada", nativeChoices: .init(identifier: "r", choices: [reply]), nativeIdentifiers: ["r"]))
        model.interception = .active
        let draft = ReplyDraft()
        draft.open(reply)

        let composer = try card(model.notifications[0], hovered: false, draft: draft).inspect()
        try composer.find(where: { (try? $0.accessibilityActions().find(button: "Dismiss")) != nil })
            .accessibilityActions().find(button: "Dismiss").tap()

        #expect(model.notifications.isEmpty)
        #expect(alerts.performed.isEmpty)
    }

    /// VoiceOver sees a card as one button: its label reads what the card shows, and its actions offer the
    /// alert's choices and Dismiss, whose buttons VoiceOver cannot press inside the card.
    @Test func voiceOverReadsCardsAndReachesTheirButtons() throws {
        let alerts = RecordingNativeNotifications()
        model.nativeNotifications = alerts
        model.add(SidebarNotification(source: "macOS", title: "Privacy & Security", body: "Allow it?", nativeChoices: .init(identifier: "a", choices: ["Allow…", "Later"])))
        for _ in 0..<2 {
            model.add(SidebarNotification(source: "Calendar", title: "Standup", severity: .high, shownByMacOS: true))
        }
        model.interception = .active
        let privacy = try #require(model.notifications.first { $0.title == "Privacy & Security" })
        let standup = try #require(model.notifications.first { $0.title == "Standup" })

        let privacyCard = try card(privacy, hovered: false).inspect().find(ViewType.Button.self)
        let standupCard = try card(standup, hovered: false).inspect().find(ViewType.Button.self)

        let privacyLabel = try privacyCard.accessibilityLabel().string()
        #expect(privacyLabel.hasPrefix("macOS, "))
        #expect(privacyLabel.hasSuffix(", Privacy & Security, Allow it?"))
        let standupLabel = try standupCard.accessibilityLabel().string()
        #expect(standupLabel.hasPrefix("high, Calendar, "))
        #expect(standupLabel.hasSuffix(", Received 2 times, Standup, Shown by macOS for its buttons"))
        #expect(throws: (any Error).self) { try standupCard.accessibilityActions().find(button: "Allow…") }

        try privacyCard.accessibilityActions().find(button: "Later").tap()
        try standupCard.accessibilityActions().find(button: "Dismiss").tap()

        #expect(alerts.performed == ["Later a"])
        #expect(performer.actions.isEmpty)
        #expect(model.notifications.isEmpty)
    }

    @Test func showsCountAndLayersForStackedNotifications() throws {
        model.add(SidebarNotification(source: "ci", title: "single"))
        for _ in 0..<2 {
            model.add(SidebarNotification(source: "ci", title: "twice"))
        }
        for _ in 0..<5 {
            model.add(SidebarNotification(source: "ci", title: "often"))
        }

        let sut = try view().inspect()
        let cards = sut.findAll(NotificationCard.self)

        #expect(try cards.map { try $0.actualView().notification.title } == ["often", "twice", "single"])
        #expect(throws: Never.self) { try sut.find(text: "×5") }
        #expect(throws: Never.self) { try sut.find(viewWithAccessibilityLabel: "Received 2 times") }
        #expect(throws: (any Error).self) { try sut.find(text: "×1") }
        #expect(try cards.map { try $0.find(ViewType.ForEach.self).count } == [NotificationCard.maxStackLayers, 1, 0])
    }

    @Test func hoverPassesFromCardToCardInEitherReportOrder() {
        let first = UUID()
        let second = UUID()

        #expect(SidebarView.hoveredID(nil, card: first, hovering: true) == first)
        #expect(SidebarView.hoveredID(first, card: first, hovering: false) == nil)
        // Entering the second card before leaving the first must not lose the second.
        #expect(SidebarView.hoveredID(first, card: second, hovering: true) == second)
        #expect(SidebarView.hoveredID(second, card: first, hovering: false) == second)
    }

    @Test func hoverScalesCardWithoutFadingIt() throws {
        func card(hovered: Bool) throws -> InspectableView<ViewType.ClassifiedView> {
            try NotificationCard(
                notification: SidebarNotification(source: "s", title: "t"),
                choices: [],
                isAnswering: false,
                clickDescription: "Click to dismiss",
                isHovered: hovered,
                hover: { _ in },
                activate: {},
                choose: { _ in },
                reply: { _, _ in },
                openLink: { _ in },
                dismiss: {}
            ).inspect()
        }

        /// No opacity modifier counts as fully opaque.
        func opacity(_ view: () throws -> InspectableView<some BaseViewType>) -> Double {
            (try? view().opacity()) ?? 1
        }

        for hovered in [false, true] {
            let sut = try card(hovered: hovered)
            #expect(opacity { try sut.vStack() } == 1)
            #expect(opacity { try sut.find(text: "t").find(ViewType.VStack.self, relation: .parent) } == 1)
            #expect(opacity { try sut.find(ExpandingIconButton.self) } == (hovered ? 1 : 0))
            #expect(try sut.vStack().scaleEffect().width == (hovered ? NotificationCard.hoverScale : 1))
        }
    }

    @Test func laterCardsDrawAboveEarlierOnesSoTheyCoverRemovals() throws {
        // The model runs on the real clock and keeps only notifications within the retention.
        let start = Date()
        model.add(SidebarNotification(source: "s", title: "old-normal", receivedAt: start))
        model.add(SidebarNotification(source: "s", title: "new-normal", receivedAt: start.addingTimeInterval(1)))
        model.add(SidebarNotification(source: "s", title: "old-critical", severity: .critical, receivedAt: start.addingTimeInterval(-3600)))
        model.add(SidebarNotification(source: "s", title: "low", severity: .low, receivedAt: start.addingTimeInterval(3600)))

        let before = try view().inspect().findAll(NotificationCard.self)
        let zIndexBefore = try before.map { try $0.zIndex() }
        model.dismiss(model.notifications[1].id)
        let after = try view().inspect().findAll(NotificationCard.self)

        #expect(try before.map { try $0.actualView().notification.title } == ["old-critical", "new-normal", "old-normal", "low"])
        #expect(zIndexBefore == zIndexBefore.sorted() && Set(zIndexBefore).count == zIndexBefore.count)
        // The card that slides into the removed card's place keeps a value above it.
        #expect(try after[1].zIndex() == zIndexBefore[2])
        #expect(try after[1].zIndex() > zIndexBefore[1])
    }

    /// A low card is dimmed as a whole, so secondary text on it would be dimmed twice.
    @Test func lowCardsDimTheirDetailsOnlyOnce() throws {
        func headerStyle(_ severity: NotificationSeverity) throws -> String {
            let card = try card(SidebarNotification(source: "Sender", title: "t", severity: severity), hovered: false).inspect()
            let header = try card.find(text: "Sender").find(ViewType.HStack.self, relation: .parent)
            return String(describing: try header.foregroundStyleShapeStyle(HierarchicalShapeStyle.self))
        }

        #expect(try headerStyle(.low) == String(describing: HierarchicalShapeStyle.primary))
        #expect(try headerStyle(.normal) == String(describing: HierarchicalShapeStyle.secondary))
    }

    @Test func bodyOnlyNotificationOmitsTitle() throws {
        model.add(SidebarNotification(source: "s", title: "", body: "just a body"))

        #expect(throws: Never.self) { try view().inspect().find(text: "just a body") }
    }

    /// Set Up… starts PermissionFlow's Accessibility step rather than only opening Settings.
    @Test func promptsForSetupWhenAccessibilityIsMissing() throws {
        model.interception = .needsAccessibility
        var setUps: [PermissionFlowPane] = []

        let sut = try view(setUp: { pane, _ in setUps.append(pane) }).inspect()
        try button("Set Up Accessibility", in: sut).tap()

        #expect(throws: Never.self) { try sut.find(text: "Grant Accessibility access to show macOS notifications here.") }
        #expect(setUps == [.accessibility])
        #expect(throws: (any Error).self) { try sut.find(text: SidebarView.fullDiskAccessNote) }
    }

    /// Full Disk Access is optional: the note asking for it starts its step or goes for good.
    @Test func asksForFullDiskAccessUntilDismissed() throws {
        model.database = .needsFullDiskAccess
        var setUps: [PermissionFlowPane] = []

        let sut = try view(setUp: { pane, _ in setUps.append(pane) }).inspect()
        try button("Set Up Full Disk Access", in: sut).tap()
        #expect(setUps == [.fullDiskAccess])
        try sut.find(button: "Dismiss").tap()

        #expect(model.fullDiskAccessNoteDismissed)
        #expect(throws: (any Error).self) { try view().inspect().find(text: SidebarView.fullDiskAccessNote) }
    }

    /// A `config.toml` that does not load moves the sidebar to the default strip and drops the user's rules, so
    /// the sidebar says why and opens Settings on General, which shows the file.
    @Test func saysWhenTheSettingsFileDoesNotLoad() throws {
        let problem = "config.toml is invalid, so the default settings are in effect: sidebar: unknown key wide"
        var opened: [SettingsGroup] = []

        let sut = try view(settingsProblem: problem, openSettings: { opened.append($0) }).inspect()
        try button("Open Settings", in: sut).tap()

        #expect(throws: Never.self) { try sut.find(text: problem) }
        #expect(opened == [.general])
        #expect(throws: (any Error).self) { try view().inspect().find(viewWithAccessibilityLabel: "Open Settings") }
    }

    @Test func asksForFullDiskAccessOnlyWhileMacOSRefusesIt() throws {
        for status in [NotificationDatabaseStatus.stopped, .reading, .unreadable] {
            model.database = status
            #expect(throws: (any Error).self) { try view().inspect().find(text: SidebarView.fullDiskAccessNote) }
        }
    }

    /// A card from an app whose notifications are off in macOS can only switch to the app; a badge under its icon
    /// says so and switches them on, like Allow in Settings › Notifications. VoiceOver gets it as an action. While
    /// one app's are being switched on, every badge waits.
    @Test func badgesCardsOfSwitchedOffAppsAndSwitchesThemOn() async throws {
        let appIcon = NSImage(size: NSSize(width: 64, height: 64))
        model.apply(listsSwitchedOffApps: true)
        model.notificationsAreOff = { $0 == "com.vivaldi.Vivaldi" }
        var allowed: [String] = []
        var finish: CheckedContinuation<Void, Never>?
        model.allowAppNotifications = { identifier, name in
            allowed.append("\(identifier) \(name)")
            await withCheckedContinuation { finish = $0 }
            return nil
        }
        model.add(SidebarNotification(
            source: "Vivaldi", title: "Off", bundleIdentifier: "com.vivaldi.Vivaldi", action: .activateApp(name: "Vivaldi"), nativeIdentifiers: ["a"]
        ))
        model.add(SidebarNotification(
            source: "Slack", title: "On", bundleIdentifier: "com.tinyspeck.slackmacgap", action: .activateApp(name: "Slack"), nativeIdentifiers: ["b"]
        ))

        func sidebar() throws -> InspectableView<ViewType.ClassifiedView> {
            try view().environment(\.appIcon, EnvironmentFunction { _ in appIcon }).inspect()
        }
        let badges = try sidebar().findAll(SwitchedOffBadge.self)
        #expect(badges.count == 1)
        let badge = try #require(badges.first)
        #expect(try badge.actualView().appName == "Vivaldi")
        #expect(try badge.find(where: { (try? $0.modifier(SidebarTooltipModifier.self)) != nil })
            .modifier(SidebarTooltipModifier.self).actualView().text == """
            This card can only switch to Vivaldi because notifications are switched off in macOS System Settings.

            Click to switch them on.
            """)
        #expect(try badge.button().accessibilityLabel().string() == "Notifications from Vivaldi are off; switch them on")
        try badge.button().tap()
        for _ in 0..<100 where finish == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(allowed == ["com.vivaldi.Vivaldi Vivaldi"])
        #expect(model.allowingAppNotifications == "com.vivaldi.Vivaldi")
        // The badge took the click; the card stays.
        #expect(model.notifications.count == 2)

        // Meanwhile the badge is disabled and VoiceOver has no action for it.
        let waiting = try sidebar()
        #expect(try waiting.find(SwitchedOffBadge.self).button().isDisabled())
        let card = try waiting.find(text: "Off").find(ViewType.Button.self, relation: .parent)
        #expect(throws: (any Error).self) { try card.accessibilityActions().find(button: NotificationCard.allowNotificationsAction) }
        model.allowAppNotifications(for: model.notifications[1].id)
        #expect(allowed.count == 1)

        finish?.resume()
        for _ in 0..<100 where model.allowingAppNotifications != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.allowingAppNotifications == nil)
        let done = try sidebar()
        try done.find(text: "Off").find(ViewType.Button.self, relation: .parent)
            .accessibilityActions().find(button: NotificationCard.allowNotificationsAction).tap()
        for _ in 0..<100 where allowed.count < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(allowed == ["com.vivaldi.Vivaldi Vivaldi", "com.vivaldi.Vivaldi Vivaldi"])
        finish?.resume()
        let other = try done.find(text: "On").find(ViewType.Button.self, relation: .parent)
        #expect(throws: (any Error).self) { try other.accessibilityActions().find(button: NotificationCard.allowNotificationsAction) }
    }

    /// When a badge cannot switch its app's notifications on, the sidebar says what is left to do until dismissed;
    /// the next attempt starts without it.
    @Test func saysWhatIsLeftWhenABadgeCannotSwitchAnAppOn() async throws {
        model.apply(listsSwitchedOffApps: true)
        model.notificationsAreOff = { _ in true }
        model.allowAppNotifications = { _, name in "Switch on Allow Notifications for \(name) in System Settings." }
        model.add(SidebarNotification(
            source: "Vivaldi", title: "Off", bundleIdentifier: "com.vivaldi.Vivaldi", action: .activateApp(name: "Vivaldi"), nativeIdentifiers: ["a"]
        ))

        model.allowAppNotifications(for: model.notifications[0].id)
        for _ in 0..<100 where model.allowingAppNotifications != nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        let problem = "Switch on Allow Notifications for Vivaldi in System Settings."
        #expect(model.appNotificationsProblem == problem)
        let sut = try view().inspect()
        #expect(throws: Never.self) { try sut.find(text: problem) }
        try sut.find(button: "Dismiss").tap()
        #expect(model.appNotificationsProblem == nil)
    }

    /// A command or link that did not start and an AeroSpace config the sidebar could not update each show a note.
    @Test func notesFailedActionsAndAeroSpaceUpdates() throws {
        performer.problem = "Cannot open https://a.example."
        model.openLink(URL(string: "https://a.example")!)
        #expect(throws: Never.self) { try view().inspect().find(text: "Cannot open https://a.example.") }
        try view().inspect().find(button: "Dismiss").tap()
        #expect(model.actionProblem == nil)

        model.aeroSpaceProblem = "Cannot update the config: disk"
        var opened: [SettingsGroup] = []
        let sut = try view(openSettings: { opened.append($0) }).inspect()
        #expect(throws: Never.self) { try sut.find(text: SidebarView.aeroSpaceNote) }
        try sut.find(viewWithAccessibilityLabel: "Open Sidebar Settings").button().tap()
        #expect(opened == [.sidebar])
        try sut.find(button: "Dismiss").tap()
        #expect(model.aeroSpaceProblem == nil)
        #expect(throws: (any Error).self) { try view().inspect().find(text: SidebarView.aeroSpaceNote) }
    }

    /// A time alone would read as today's, so older cards name their weekday, and past a week their date.
    @Test(arguments: [(0, ""), (1, "Mon"), (6, "Wed"), (7, "Nov 7"), (20, "Oct 25")])
    func showsTheDayOfOlderCards(daysAgo: Int, day: String) throws {
        let calendar = Calendar.current
        // Tuesday, November 14, 2023.
        let today = try #require(calendar.date(from: DateComponents(year: 2023, month: 11, day: 14)))
        let arrival = try #require(calendar.date(byAdding: .day, value: -daysAgo, to: today.addingTimeInterval(9 * 3600 + 5 * 60)))
        var sut = card(SidebarNotification(source: "cli", title: "Card", receivedAt: arrival), hovered: false)
        sut.today = today

        let texts = try sut.inspect().findAll(ViewType.Text.self).compactMap { try? $0.string(locale: Locale(identifier: "en_US")) }
        let time = try #require(texts.first { $0.contains("9:05") }, "\(texts)")

        #expect(day.isEmpty ? time.hasPrefix("9:05") : time.hasPrefix(day), "\(time)")
    }

    /// A card whose notification is known to have lost its buttons says so instead of dropping them silently; a
    /// card from a switched-off app has the badge to say why instead.
    @Test func notesCardsThatLostTheirButtons() throws {
        model.interception = .active
        model.add(SidebarNotification(
            source: "Slack", title: "Gone", bundleIdentifier: "com.tinyspeck.slackmacgap",
            nativeChoices: .init(identifier: "a", choices: ["Reply"]), nativeIdentifiers: ["a"]
        ))
        model.add(SidebarNotification(
            source: "Vivaldi", title: "Off", bundleIdentifier: "com.vivaldi.Vivaldi",
            nativeChoices: .init(identifier: "b", choices: ["Settings"]), nativeIdentifiers: ["b"]
        ))
        model.notificationsAreOff = { $0 == "com.vivaldi.Vivaldi" }
        func notes() throws -> [String] {
            try view().inspect().findAll(NotificationCard.self).compactMap { card in
                try card.actualView().notes.contains(NotificationCard.lostChoicesNote) ? card.actualView().notification.title : nil
            }
        }
        #expect(try notes().isEmpty)

        model.unavailableChoices = ["a", "b"]

        #expect(try notes() == ["Gone"])
        #expect(throws: Never.self) { try view().inspect().find(text: NotificationCard.lostChoicesNote) }
        #expect(try view().inspect().findAll(ChoiceButton.self).isEmpty)
    }

    /// A click on the badge hides its tooltip, as AppKit hides its own, and it stays hidden while the pointer stays.
    @Test func clickingTheBadgeHidesItsTooltip() throws {
        let tooltip = SidebarTooltipHover(isShown: true)
        var allowed = 0

        try SwitchedOffBadge(appName: "Vivaldi", tooltip: tooltip) { allowed += 1 }.inspect().button().tap()

        #expect(allowed == 1)
        #expect(!tooltip.isShown)
    }

    @Test func settingsButtonOpensSettings() throws {
        var opened: [SettingsGroup] = []

        try button("Settings", in: view(openSettings: { opened.append($0) }).inspect()).tap()

        #expect(opened == [.general])
    }

    /// The buttons sit under the list and hug the sidebar's screen edge, Clear All outermost (Settings, then Clear
    /// All from left to right on a right-hand sidebar), and open their labels away from it.
    @Test(arguments: [
        (SidebarSettings.Sidebar.Side.right, ["Settings", "Clear All"], HorizontalEdge.leading),
        (.left, ["Clear All", "Settings"], .trailing),
    ])
    func controlsFollowTheSidebarSide(side: SidebarSettings.Sidebar.Side, order: [String], expandsToward: HorizontalEdge) throws {
        let sut = try view(side: side).inspect().vStack()
        let buttons = try sut.findAll(ExpandingIconButton.self).map { try $0.actualView() }

        // Notes, the list, then the buttons.
        #expect(throws: Never.self) { try sut.scrollView(1) }
        #expect(try sut.hStack(2).findAll(ExpandingIconButton.self).count == 2)
        #expect(buttons.map(\.title) == order)
        #expect(buttons.allSatisfy { $0.expandsToward == expandsToward })
        // They belong to no card, so they float over the background.
        #expect(buttons.allSatisfy { $0.surface == .floating })
    }

    /// The scroll indicator only exists while the list scrolls, so this checks the edge it is placed on.
    @Test(arguments: [(SidebarSettings.Sidebar.Side.right, HorizontalAlignment.trailing), (.left, .leading)])
    func buttonsAndScrollIndicatorSitOnTheScreenEdge(side: SidebarSettings.Sidebar.Side, edge: HorizontalAlignment) {
        #expect(view(side: side).screenEdge == edge)
    }

    /// Until it first appears, the content is collapsed into its corners on the screen edge, so it grows out of
    /// them: the notes, the cards and the empty list's label out of the top corner, the buttons out of the bottom
    /// one, where they sit. Each part scales on its own, while the list's scroll view does not, which scaled would
    /// scroll itself down.
    @Test(arguments: [(SidebarSettings.Sidebar.Side.right, UnitPoint.topTrailing, UnitPoint.bottomTrailing), (.left, .topLeading, .bottomLeading)])
    func contentGrowsOutOfItsCornersOnTheScreenEdge(side: SidebarSettings.Sidebar.Side, top: UnitPoint, bottom: UnitPoint) throws {
        let sut = try view(side: side).inspect().vStack()
        let collapsed = SidebarReveal(isRevealed: false, side: side, reduceMotion: false)

        let effects = try sut.findAll(where: { (try? $0.modifier(RevealEffect.self)) != nil })
            .map { try $0.modifier(RevealEffect.self).actualView() }
        #expect(effects.map(\.reveal) == [collapsed, collapsed, collapsed, collapsed])
        #expect(effects.map(\.anchor) == [top, top, top, bottom])
        #expect(collapsed.scale == SidebarReveal.collapsedScale)
        let scrollView = try sut.find(ViewType.ScrollView.self)
        #expect(throws: (any Error).self) { try scrollView.scaleEffect() }
        #expect(throws: (any Error).self) { try sut.scaleEffect() }
        #expect(try sut.opacity() == 1)
        try sut.callOnAppear()
    }

    @Test func revealGrowsTheContentOrOnlyFadesItInWithReduceMotion() {
        func look(_ isRevealed: Bool, reduceMotion: Bool) -> (CGFloat, Double) {
            let reveal = SidebarReveal(isRevealed: isRevealed, side: .right, reduceMotion: reduceMotion)
            return (reveal.scale, reveal.opacity)
        }

        #expect(look(false, reduceMotion: false) == (SidebarReveal.collapsedScale, 1))
        #expect(look(true, reduceMotion: false) == (1, 1))
        #expect(look(false, reduceMotion: true) == (1, 0))
        #expect(look(true, reduceMotion: true) == (1, 1))
    }

    @Test func explainsDisabledInterception() throws {
        model.interception = .disabled

        #expect(throws: Never.self) { try view().inspect().find(text: "macOS notifications are left to macOS (see Settings).") }
    }

    @Test func reportsUnavailableNotificationCenterWithoutSettingsButton() throws {
        model.interception = .notificationCenterUnavailable

        let sut = try view().inspect()

        #expect(throws: Never.self) { try sut.find(text: "macOS notifications cannot be read right now.") }
        #expect(throws: (any Error).self) { try sut.find(button: "Set Up…") }
    }

    @Test func hidesStatusWhileActive() throws {
        model.interception = .active

        #expect(throws: (any Error).self) { try view().inspect().find(text: "macOS notifications cannot be read right now.") }
    }

    @Test func textUsesFontSettings() throws {
        let typography = Typography(SidebarSettings.Font(name: "Menlo", size: 20))
        model.add(SidebarNotification(source: "ci", title: "Build done", subtitle: "main", body: "All green", shownByMacOS: true))

        let sut = try view().environment(\.typography, typography).inspect()

        #expect(try sut.find(text: "Build done").attributes().font() == typography.font(.body).bold())
        #expect(try sut.find(text: "main").attributes().font() == typography.font(.callout))
        #expect(try sut.find(text: "All green").attributes().font() == typography.font(.callout))
        #expect(try sut.find(text: "Shown by macOS for its buttons").attributes().font() == typography.font(.caption2))
    }

    /// The saber border is switched off for now, but cards and icon buttons keep asking for it.
    @Test(arguments: [(NotificationSeverity.normal, Color.accentColor), (.high, .orange), (.critical, .red)])
    func cardsAskForTheirBorderOnlyWhileHovered(severity: NotificationSeverity, color: Color) throws {
        model.add(SidebarNotification(source: "s", title: "t", severity: severity))

        for hovered in [false, true] {
            let sut = try card(model.notifications[0], hovered: hovered).inspect()
            let saber = try sut.find(where: { (try? $0.modifier(SaberBorderModifier<RoundedRectangle>.self)) != nil })
                .modifier(SaberBorderModifier<RoundedRectangle>.self).actualView()
            #expect(saber.isActive == hovered)
            #expect(saber.color == color)
            #expect(throws: (any Error).self) { try sut.find(SaberBorder<RoundedRectangle>.self) }
        }
    }

    /// A choice casts the choice shadow under the pointer, keeps its size and takes its own clicks.
    @Test func choiceButtonsLiftUnderThePointer() throws {
        var chosen = 0
        for hovered in [false, true] {
            let sut = try ChoiceButton(title: "Allow", isHovered: hovered) { chosen += 1 }.inspect()
            let shadow = try sut.find(where: { (try? $0.modifier(CardButtonShadowEffect.self)) != nil })
                .modifier(CardButtonShadowEffect.self).actualView()

            #expect(shadow.shadow == .choice)
            #expect(shadow.isHovered == hovered)
            #expect(throws: (any Error).self) { try sut.find(where: { (try? $0.scaleEffect()) != nil }) }
            try sut.find(button: "Allow").tap()
        }
        #expect(chosen == 2)
    }

    /// The switched-off badge acts on its card like a choice, so it lifts under the pointer as choices do.
    @Test func switchedOffBadgeLiftsUnderThePointerLikeAChoice() throws {
        var opened = 0
        for hovered in [false, true] {
            let sut = try SwitchedOffBadge(appName: "Vivaldi", isHovered: hovered) { opened += 1 }.inspect()
            let shadow = try sut.find(where: { (try? $0.modifier(CardButtonShadowEffect.self)) != nil })
                .modifier(CardButtonShadowEffect.self).actualView()

            #expect(shadow.shadow == .choice)
            #expect(shadow.isHovered == hovered)
            try sut.button().tap()
        }
        #expect(opened == 2)
    }

    /// The dismiss button follows the corner of the card, which the hover scale moves out by half the
    /// growth of each side, on whole pixels.
    @Test func dismissButtonFollowsTheScaledCornerOnWholePixels() {
        let size = CGSize(width: 301, height: 87)

        #expect(NotificationCard.dismissOffset(cardSize: size, scale: 1, displayScale: 2) == CGSize(width: 5, height: -5))
        // 5 + 3.01 and 5 + 0.87 points, to the nearest half point.
        #expect(NotificationCard.dismissOffset(cardSize: size, scale: 1.02, displayScale: 2) == CGSize(width: 8, height: -6))
        #expect(NotificationCard.dismissOffset(cardSize: size, scale: 1.02, displayScale: 1) == CGSize(width: 8, height: -6))
    }

    @Test func edgesFadeOnlyWhileCardsAreHiddenPastThem() throws {
        for (top, bottom) in [(false, false), (true, false), (false, true), (true, true)] {
            let gradients = try EdgeFadeMask(fadesTop: top, fadesBottom: bottom).inspect().findAll(ViewType.LinearGradient.self)

            #expect(try gradients.map { try $0.gradient().stops.map(\.color) } == [
                [.black, .black.opacity(top ? 0 : 1)],
                [.black, .black.opacity(bottom ? 0 : 1)],
            ])
            #expect(try gradients.map { try $0.endPoint() } == [.top, .bottom])
        }
    }
}
