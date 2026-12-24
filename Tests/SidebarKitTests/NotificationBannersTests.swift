import ApplicationServices
import Foundation
@testable import SidebarKit
import Testing

@MainActor
struct NotificationBannersTests {
    @Test func findsBannersWithoutDescendingIntoThem() {
        let nested = FakeElement.banner(id: "inner")
        let outer = FakeElement([kAXSubroleAttribute: "AXNotificationCenterAlert"], children: [nested])
        let root = FakeElement(children: [FakeElement(children: [outer]), FakeElement.banner(id: "second")])

        let banners = NotificationBanners.find(in: root)

        #expect(banners.map { $0.string(kAXIdentifierAttribute) } == [nil, "second"])
    }

    /// Only the four subroles NotificationCenter uses for notifications count, matched exactly.
    @Test func recognizesExactlyTheNotificationSubroles() {
        let subroles = [
            "AXNotificationCenterBanner", "AXNotificationCenterAlert", "AXNotificationCenterBannerStack",
            "AXNotificationCenterAlertStack", "AXNotificationCenterNextFocus", "AXNotificationCenterBannerWindow",
        ]
        let root = FakeElement(children: subroles.map { FakeElement([kAXSubroleAttribute: $0, kAXIdentifierAttribute: $0]) })

        #expect(NotificationBanners.find(in: root).map { $0.string(kAXIdentifierAttribute) } == Array(subroles.prefix(4)))
        #expect(NotificationBanners.kind(of: FakeElement.alertStack()) == .stack)
        #expect(NotificationBanners.kind(of: FakeElement.banner()) == .banner)
        #expect(NotificationBanners.kind(of: FakeElement()) == nil)
    }

    @Test func detectsTheOpenHistoryPanel() {
        let application = FakeElement()
        let window = FakeElement.window(FakeElement.banner())
        #expect(!NotificationBanners.isPanelOpen(application: application, windows: [window]))
        #expect(!NotificationBanners.isPanelOpen(application: nil, windows: []))

        application.flags["AXExpanded"] = true
        #expect(NotificationBanners.isPanelOpen(application: application, windows: [window]))

        let panel = FakeElement.window(FakeElement([kAXIdentifierAttribute: NotificationBanners.panelMarker]))
        #expect(NotificationBanners.isPanelOpen(application: nil, windows: [window, panel]))
    }

    @Test func stopsAtMaxDepth() {
        var element = FakeElement.banner()
        for _ in 0..<3 {
            element = FakeElement(children: [element])
        }

        #expect(NotificationBanners.find(in: element, maxDepth: 2).isEmpty)
        #expect(NotificationBanners.find(in: element, maxDepth: 3).count == 1)
    }

    @Test func readsLabeledTextsAndAppName() {
        let banner = FakeElement([kAXDescriptionAttribute: "Slack, Alex, hello"], children: [
            FakeElement([kAXValueAttribute: "hello there", kAXIdentifierAttribute: "body"]),
            FakeElement([kAXValueAttribute: "#general", kAXIdentifierAttribute: "subtitle"]),
            FakeElement([kAXValueAttribute: "Alex", kAXIdentifierAttribute: "title"]),
        ])

        #expect(NotificationBanners.content(of: banner)
            == BannerContent(appName: "Slack", title: "Alex", subtitle: "#general", body: "hello there"))
    }

    @Test func unlabeledTextsFillRemainingFieldsInOrder() {
        let banner = FakeElement(children: [
            FakeElement([kAXValueAttribute: "Body", kAXIdentifierAttribute: "body"]),
            FakeElement([kAXValueAttribute: "First"]),
            FakeElement([kAXValueAttribute: ""]),
            FakeElement(children: [FakeElement([kAXValueAttribute: "Second"]), FakeElement([kAXValueAttribute: "Extra"])]),
        ])

        #expect(NotificationBanners.content(of: banner) == BannerContent(title: "First", subtitle: "Second", body: "Body"))
    }

    /// macOS's own notifications have no app: their description starts with the title instead.
    @Test func descriptionStartingWithTheTitleNamesNoApp() {
        let banner = FakeElement([kAXDescriptionAttribute: "Disk Not Ejected Properly, Eject “4TB” before disconnecting"], children: [
            FakeElement([kAXValueAttribute: "Disk Not Ejected Properly", kAXIdentifierAttribute: "title"]),
            FakeElement([kAXValueAttribute: "Eject “4TB” before disconnecting", kAXIdentifierAttribute: "body"]),
        ])

        #expect(NotificationBanners.content(of: banner)
            == BannerContent(appName: "", title: "Disk Not Ejected Properly", body: "Eject “4TB” before disconnecting"))
    }

    @Test func skipsHeaderAndDateTexts() {
        let banner = FakeElement([kAXDescriptionAttribute: "Mail, Hi, Lunch?"], children: [
            FakeElement([kAXValueAttribute: "Mail", kAXIdentifierAttribute: "header"]),
            FakeElement([kAXValueAttribute: "now", kAXIdentifierAttribute: "date"]),
            FakeElement([kAXValueAttribute: "Hi", kAXIdentifierAttribute: "title"]),
            FakeElement([kAXValueAttribute: "Lunch?", kAXIdentifierAttribute: "body"]),
        ])

        #expect(NotificationBanners.content(of: banner) == BannerContent(appName: "Mail", title: "Hi", body: "Lunch?"))
    }

    @Test(arguments: [
        // The app name is whatever precedes the exact texts, commas included.
        ("Acme, Inc., Build, Passed", "Acme, Inc."),
        // A collapsed stack ends its description with ", stacked".
        ("Self Service, Build, Passed, stacked", "Self Service"),
        // A stack in the history panel starts with "Stacked summary: ", and ends with ", from iPhone" when mirrored.
        ("Stacked summary: Slack, Build, Passed", "Slack"),
        ("Stacked summary: Slack, Build, Passed, from iPhone", "Slack"),
        ("Stacked summary: Slack, Build, Pa", "Slack"),
        // Its summary is often titled with the app's name, which does not make it one of macOS's own.
        ("Stacked summary: Build, Build, Passed and more", "Build"),
        // macOS's own notifications start with the title.
        ("Build, Passed", ""),
        // A description that lags behind the texts falls back to its first part.
        ("Slack, Build, Pass", "Slack"),
        ("Build, Pass", ""),
    ])
    func readsAppNameFromDescription(description: String, appName: String) {
        let content = BannerContent(title: "Build", body: "Passed")

        #expect(NotificationBanners.appName(in: description, content: content, labels: .english) == appName)
    }

    @Test func readsAppNameWithLocalizedSeparator() {
        var labels = NotificationCenterLabels.english
        labels.separator = "、"
        labels.stackedSuffix = "、スタック"
        let content = BannerContent(title: "Build", body: "Passed")

        #expect(NotificationBanners.appName(in: "Xcode、Build、Passed、スタック", content: content, labels: labels) == "Xcode")
    }

    @Test func unlabeledTextCanFillBody() {
        let banner = FakeElement(children: ["A", "B", "C"].map { FakeElement([kAXValueAttribute: $0]) })

        #expect(NotificationBanners.content(of: banner) == BannerContent(title: "A", subtitle: "B", body: "C"))
    }

    @Test func plainBannerNeedsNoInteraction() {
        #expect(!NotificationBanners.needsInteraction(FakeElement.banner()))
        let withCloseButton = FakeElement.banner()
        withCloseButton.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXSubroleAttribute: kAXCloseButtonSubrole]))
        #expect(!NotificationBanners.needsInteraction(withCloseButton))
    }

    /// Alerts stay on screen until dismissed; only their actions and controls decide.
    @Test func alertsWithoutChoicesNeedNoInteraction() {
        let alert = FakeElement.banner()
        alert.attributes[kAXSubroleAttribute] = "AXNotificationCenterAlert"
        alert.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXTitleAttribute: "Close"]))
        alert.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXDescriptionAttribute: "Show"]))

        #expect(!NotificationBanners.needsInteraction(alert))

        alert.childElements.append(FakeElement([kAXRoleAttribute: kAXMenuButtonRole, kAXTitleAttribute: "Options"]))
        #expect(NotificationBanners.needsInteraction(alert))
    }

    @Test func buttonsOtherThanPlainActionsNeedInteraction() {
        let banner = FakeElement.banner()
        banner.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXTitleAttribute: "Reply"]))

        #expect(NotificationBanners.needsInteraction(banner))
    }

    @Test func extraActionsNeedInteraction() {
        let banner = FakeElement.banner()
        banner.actions.append("Name:Snooze\nTarget:0x0\nSelector:(null)")

        #expect(NotificationBanners.needsInteraction(banner))
    }

    @Test(arguments: [kAXTextFieldRole, kAXButtonRole, kAXPopUpButtonRole])
    func nestedControlsNeedInteraction(role: String) {
        let banner = FakeElement.banner()
        banner.childElements.append(FakeElement(children: [FakeElement([kAXRoleAttribute: role])]))

        #expect(NotificationBanners.needsInteraction(banner))
    }

    @Test func judgesActionsInNotificationCentersLanguage() {
        let labels = NotificationCenterLabels(
            close: "Schließen", show: "Anzeigen", showDetails: "Details einblenden", separator: ", ", stackedSuffix: ", gestapelt"
        )
        let banner = FakeElement.banner()
        banner.actions = ["AXPress", "Name:Details einblenden\nTarget:0x0\nSelector:(null)", "Name:Schließen\nTarget:0x0\nSelector:(null)"]
        banner.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXDescriptionAttribute: "Anzeigen"]))

        #expect(!NotificationBanners.needsInteraction(banner, labels: labels))
        #expect(NotificationBanners.needsInteraction(banner, labels: .english))
        #expect(NotificationBanners.dismiss(banner, labels: labels))
        #expect(banner.performed == ["Name:Schließen\nTarget:0x0\nSelector:(null)"])
    }

    @Test func actionButtonsNeedInteraction() {
        let banner = FakeElement.banner()
        banner.childElements.append(FakeElement([kAXIdentifierAttribute: "action_button"]))

        #expect(NotificationBanners.needsInteraction(banner))
    }

    /// An app's own action that merely contains "Close" is not NotificationCenter's Close, and two actions
    /// that both look like Close leave the notification alone.
    @Test func dismissesOnlyWithAnUnambiguousCloseAction() {
        let ticket = FakeElement(actions: ["Name:Close Ticket\nTarget:0x0\nSelector:(null)"])
        #expect(!NotificationBanners.dismiss(ticket))
        #expect(ticket.performed.isEmpty)

        let twice = FakeElement(actions: ["Name:Close\nTarget:0x1\nSelector:(null)", "Name:Close\nTarget:0x2\nSelector:(null)"])
        #expect(!NotificationBanners.dismiss(twice))
        #expect(twice.performed.isEmpty)

        let buttons = (0..<2).map { _ in FakeElement([kAXRoleAttribute: kAXButtonRole, kAXDescriptionAttribute: "Close"]) }
        #expect(!NotificationBanners.dismiss(FakeElement(children: buttons)))
        #expect(buttons.allSatisfy { $0.performed.isEmpty })

        let described = FakeElement([kAXRoleAttribute: kAXButtonRole, kAXDescriptionAttribute: "Close"])
        #expect(NotificationBanners.dismiss(FakeElement(children: [described])))
        #expect(described.performed == [kAXPressAction])
    }

    @Test(arguments: [
        ("Name:Show Details\nTarget:0x0\nSelector:(null)", "Show Details"),
        ("AXPress", "AXPress"),
        ("Name:Close", "Close"),
    ])
    func parsesActionNames(raw: String, name: String) {
        #expect(NotificationBanners.actionName(raw) == name)
    }

    @Test func dismissesWithCloseAction() {
        let banner = FakeElement.banner()

        #expect(NotificationBanners.dismiss(banner))
        #expect(banner.performed == ["Name:Close\nTarget:0x0\nSelector:(null)"])
    }

    @Test func fallsBackToCloseButton() {
        let button = FakeElement([kAXRoleAttribute: kAXButtonRole, kAXSubroleAttribute: kAXCloseButtonSubrole])
        let banner = FakeElement(children: [FakeElement([kAXRoleAttribute: kAXButtonRole]), button], actions: ["AXCancel"])
        banner.actionSucceeds = false

        #expect(NotificationBanners.dismiss(banner))
        #expect(banner.performed == ["AXCancel"])
        #expect(button.performed == [kAXPressAction])
    }

    @Test func reportsWhenNothingCanClose() {
        #expect(!NotificationBanners.dismiss(FakeElement(actions: ["AXPress"])))
    }

    /// macOS 26's "Privacy & Security" alert offers Allow… as a named action beside Show Details and Close.
    /// NotificationCenter lists choices the other way round from the app, so the card shows them reversed.
    @Test func offersAnAlertsNamedActionsAsChoices() {
        let alert = FakeElement.alert(choices: ["Allow…", "Later"])

        #expect(NotificationBanners.choices(of: alert) == ["Later", "Allow…"])

        // Hovering shows the choices as buttons too, beside Close and Show.
        alert.childElements.append(FakeElement([kAXIdentifierAttribute: "action_button", kAXTitleAttribute: "Allow…"]))
        alert.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXDescriptionAttribute: "Later"]))
        alert.childElements.append(FakeElement([kAXRoleAttribute: kAXButtonRole, kAXTitleAttribute: "Close"]))
        #expect(NotificationBanners.choices(of: alert) == ["Later", "Allow…"])
    }

    @Test func offersNoChoicesWhereOnlyMacOSCanPresentThem() {
        let banner = FakeElement.alert()
        banner.attributes[kAXSubroleAttribute] = "AXNotificationCenterBanner"
        #expect(NotificationBanners.choices(of: banner) == nil)

        #expect(NotificationBanners.choices(of: FakeElement.alert(choices: [])) == nil)
        // An actions menu lists its header, which only closes the alert, beside the items: "When?" here.
        #expect(NotificationBanners.choices(of: FakeElement.alert(choices: ["Tomorrow", "Later", "Now", "When?"])) == nil)
        #expect(NotificationBanners.choices(of: FakeElement.alert(choices: ["Tomorrow", "Later", "Now"])) == nil)

        for control in [
            FakeElement([kAXRoleAttribute: kAXTextFieldRole]),
            FakeElement([kAXRoleAttribute: kAXPopUpButtonRole, kAXTitleAttribute: "Allow…"]),
            FakeElement([kAXIdentifierAttribute: "action_button", kAXTitleAttribute: "Options"]),
            FakeElement([kAXIdentifierAttribute: "action_button"]),
        ] {
            let alert = FakeElement.alert()
            alert.childElements.append(FakeElement(children: [control]))
            #expect(NotificationBanners.choices(of: alert) == nil)
        }
    }

    @Test func readsChoicesInNotificationCentersLanguage() {
        let labels = NotificationCenterLabels(
            close: "Schließen", show: "Anzeigen", showDetails: "Details einblenden", separator: ", ", stackedSuffix: ", gestapelt"
        )
        let alert = FakeElement.alert()
        alert.actions = ["AXPress", "Name:Details einblenden", "Name:Erlauben …", "Name:Schließen"]

        #expect(NotificationBanners.choices(of: alert, labels: labels) == ["Erlauben …"])
    }

    /// Banners offer their app's actions as named actions too. Hide Details, which an alert shows while its
    /// details are open, is no choice, and an open reply field only works on screen.
    @Test func readsTheNamedChoicesOfAnyNotification() {
        let banner = FakeElement.replyBanner()
        #expect(NotificationBanners.namedChoices(of: banner) == ["Reply"])
        #expect(NotificationBanners.namedChoices(of: FakeElement.alertStack()) == nil)
        #expect(NotificationBanners.namedChoices(of: FakeElement.alert(choices: ["Hide Details", "Allow…"])) == ["Allow…"])

        _ = banner.perform("Name:Reply\nTarget:0x0\nSelector:(null)")
        #expect(NotificationBanners.namedChoices(of: banner) == nil)
    }

    /// What the app declared under a notification's titles decides its choices, in the app's order, for banners
    /// and for alerts with more than `maxChoices`; NotificationCenter lists them the other way round.
    @Test func offersWhatTheAppDeclared() {
        let declared: [NativeChoice] = ["Approve", NativeChoice(title: "Reject", isDestructive: true), "Later"]
        let banner = FakeElement.banner()
        banner.actions = ["AXPress", "Name:Show Details", "Name:Later", "Name:Reject", "Name:Approve", "Name:Close"]
        let alert = FakeElement.alert(choices: ["Later", "Reject", "Approve"])

        #expect(NotificationBanners.choices(of: banner) { $0 == ["Later", "Reject", "Approve"] ? declared : nil } == declared)
        #expect(NotificationBanners.choices(of: alert) { _ in declared } == declared)
        #expect(NotificationBanners.choices(of: banner) == nil)
        #expect(NotificationBanners.choices(of: alert) == nil)
    }

    /// A choice that asks for text is answered the way a user would: performing it opens a field, which is
    /// filled and sent with the app's send action, or with the one action the field adds when the app named
    /// none. Every step reports failure but takes effect.
    @Test func repliesThroughTheFieldAChoiceOpens() {
        let banner = FakeElement.replyBanner(send: "Send")
        #expect(NotificationBanners.perform(.reply(choice: "Reply", text: "On my way", send: "Send"), on: banner))
        #expect(banner.string("sent") == "On my way")

        let unnamed = FakeElement.replyBanner(send: "Post")
        #expect(NotificationBanners.perform(.reply(choice: "Reply", text: "Later", send: ""), on: unnamed))
        #expect(unnamed.string("sent") == "Later")
    }

    /// A reply that cannot be written or sent closes its field again: while one is open, NotificationCenter
    /// holds back every new notification.
    @Test func closesTheFieldOfAReplyThatFails() throws {
        let unsent = FakeElement.replyBanner(send: "Send")
        #expect(!NotificationBanners.perform(.reply(choice: "Reply", text: "x", send: "Post"), on: unsent))
        #expect(unsent.performed.last == "Name:Hide Details\nTarget:0x0\nSelector:(null)")
        #expect(NotificationBanners.namedChoices(of: unsent) == ["Reply"])

        let unwritable = FakeElement.replyBanner()
        let opens = try #require(unwritable.onPerform)
        unwritable.onPerform = { banner in
            opens(banner)
            Self.textArea(in: banner)?.acceptsValues = false
        }
        #expect(!NotificationBanners.perform(.reply(choice: "Reply", text: "x", send: "Send"), on: unwritable))
        #expect(unwritable.performed.last == "Name:Hide Details\nTarget:0x0\nSelector:(null)")
        #expect(unwritable.string("sent") == nil)

        let other = FakeElement.replyBanner()
        #expect(!NotificationBanners.perform(.reply(choice: "Answer", text: "x", send: "Send"), on: other))
        #expect(other.performed.isEmpty)

        // A send that neither reports success nor changes anything.
        let refusesSend = FakeElement.replyBanner()
        let opensField = try #require(refusesSend.onPerform)
        refusesSend.onPerform = { banner in
            if banner.performed.last != "Name:Send\nTarget:0x0\nSelector:(null)" { opensField(banner) }
        }
        #expect(!NotificationBanners.perform(.reply(choice: "Reply", text: "x", send: "Send"), on: refusesSend))
        #expect(refusesSend.performed.last == "Name:Hide Details\nTarget:0x0\nSelector:(null)")
        #expect(refusesSend.string("sent") == nil)
        #expect(NotificationBanners.namedChoices(of: refusesSend) == ["Reply"])
    }

    static func textArea(in element: FakeElement) -> FakeElement? {
        element.childElements.lazy.compactMap { $0.attributes[kAXRoleAttribute] == kAXTextAreaRole ? $0 : textArea(in: $0) }.first
    }
}
