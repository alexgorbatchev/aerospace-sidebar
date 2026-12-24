import AppKit
import PermissionFlow
@testable import SidebarKit
import SidebarProtocol

/// Made-up notifications and stand-ins for everything through which the app would act on the Mac it runs on.
@MainActor
enum Fixtures {
    /// The scenes' clock. It lies ahead of any real one: the timer that starts an interruption at a moment of this
    /// clock then never fires by itself.
    static let now = Date(timeIntervalSinceReferenceDate: 947_842_860) // 2031-01-14 09:41 UTC

    static func minutesAgo(_ minutes: Double) -> Date { now.addingTimeInterval(-60 * minutes) }

    static func icon(_ id: String) -> SidebarNotification.Icon { SidebarNotification.Icon(id: id) }

    static func link(_ title: String) -> PushedChoice {
        try! PushedChoice(title: title, action: .open(URL(string: "https://example.com/runs/4812")!))
    }

    static func command(_ title: String, asksForText: Bool = false) -> PushedChoice {
        try! PushedChoice(title: title, action: .run(command: "true", workingDirectory: "/tmp"), asksForText: asksForText)
    }

    static let deployFailed = SidebarNotification(
        source: "GitHub Actions", title: "Production deploy failed", subtitle: "api · main",
        body: "Health checks timed out on 2 of 6 instances, so the deploy rolled back.",
        severity: .critical, icon: icon("git_hub"), action: .open(URL(string: "https://example.com/runs/4812")!),
        pushedChoices: [command("Retry"), link("Logs")], receivedAt: minutesAgo(3)
    )
    static let checklist = SidebarNotification(
        source: "Slack", title: "Dana (#release)", body: "Could someone sign off on the release checklist before 10?",
        severity: .high, icon: icon("slack"), receivedAt: minutesAgo(1)
    )
    static let tests = SidebarNotification(
        source: "aerospace-sidebar", title: "checkout-service", body: "214 tests pass, coverage 93.1%.",
        icon: icon("claude"), receivedAt: minutesAgo(5)
    )
    static let staging = SidebarNotification(
        source: "aerospace-sidebar", title: "Deploy web 2.31.0 to staging?", body: "The image is built and scanned.",
        icon: icon("docker"), pushedChoices: [command("Deploy"), command("Not now"), command("Note", asksForText: true)],
        receivedAt: minutesAgo(8)
    )
    static let review = SidebarNotification(
        source: "Calendar", title: "Design review", subtitle: "In 10 minutes · Room 4", body: "Onboarding flow and empty states",
        icon: icon("calendar"), receivedAt: minutesAgo(11)
    )
    static let updates = SidebarNotification(
        source: "GitHub", title: "3 dependency updates", body: "eslint, vite and typescript in web-app",
        severity: .low, icon: icon("git_hub"), receivedAt: minutesAgo(46)
    )
    static let everyday = [deployFailed, checklist, tests, staging, review, updates]

    /// Enough cards to scroll.
    static let many = everyday + (1...8).map { index in
        SidebarNotification(
            source: "Reminders", title: "Weekly report \(index)", body: "Add last week's numbers to the shared sheet.",
            icon: icon("reminders"), receivedAt: minutesAgo(Double(12 + index))
        )
    }

    static let message = native(
        source: "Messages", app: "com.apple.MobileSMS", title: "Robin", body: "Are we still on for the demo at three?",
        choices: [NativeChoice(title: "Reply", textInput: .init(placeholder: "Message", sendTitle: "Send")), NativeChoice(title: "Mark as Read")],
        minutesAgo: 2
    )
    static let podcast = native(
        source: "Podcasts", app: "com.apple.podcasts", title: "New episode",
        body: "Field Notes: how small teams keep a changelog people read.", minutesAgo: 4
    )

    /// One card of each kind that `everyday` leaves out, in the order the list shows them.
    static let unusual = [
        checklist.stacking(checklist).stacking(checklist),
        SidebarNotification(
            source: "aerospace-sidebar", title: "checkout-service",
            body: "Fixed the **flaky retry test**: the clock now comes in through `RetryPolicy`. Details in [the pull request](https://example.com/pull/318).",
            markdown: true, icon: icon("claude"), receivedAt: minutesAgo(3)
        ),
        podcast,
        native(
            source: "Mail", app: "com.apple.mail", title: "Your parcel is on its way", body: "Track the delivery or change the address.",
            choices: [NativeChoice(title: "Archive"), NativeChoice(title: "Delete", isDestructive: true)], minutesAgo: 6
        ),
        SidebarNotification(
            source: "aerospace-sidebar", title: "Backup finished", body: "42 GB copied. See https://example.com/logs/42 for the full report.",
            invalidIcon: "backup_drive", receivedAt: minutesAgo(9)
        ),
        updates,
    ]

    /// A notification macOS posted, which its card can open and act on.
    static func native(
        source: String, app: String, title: String, body: String, choices: [NativeChoice] = [], severity: NotificationSeverity = .normal,
        minutesAgo minutes: Double = 2
    ) -> SidebarNotification {
        let identifier = "6F1C2A4E-1B6E-4A8E-9C1F-2E7B9D0A0100"
        return SidebarNotification(
            source: source, title: title, body: body, severity: severity, bundleIdentifier: app, action: .activateApp(name: source),
            nativeChoices: choices.isEmpty ? nil : .init(identifier: identifier, choices: choices),
            nativeIdentifiers: [identifier], receivedAt: minutesAgo(minutes)
        )
    }

    static let rules = [
        SidebarSettings.Rule(source: "^GitHub", title: "failed", action: .severity(.critical), display: .blackout, intervalMinutes: 10),
        SidebarSettings.Rule(source: "^Slack$", body: "sign off|approve", action: .severity(.high), display: .jiggle, intervalMinutes: 5),
        SidebarSettings.Rule(title: "dependency updates?", action: .severity(.low)),
        SidebarSettings.Rule(source: "Reminders", title: "weekly report", action: .hide),
    ]

    static let aeroSpaceConfig = """
        start-at-login = true

        [gaps]
        inner.horizontal = 5
        inner.vertical = 5
        outer.top = 5
        outer.bottom = 5
        # >>> aerospace-sidebar: managed block, rewritten when the sidebar's side or width changes >>>
        outer.left = 5
        outer.right = [{ monitor.main = 305 }, 5]
        # <<< aerospace-sidebar <<<

        [mode.main.binding]
        alt-f = 'fullscreen'

        [[on-window-detected]]
        if = 'test %{app-bundle-id} = com.alexgorbatchev.aerospace-sidebar'
        run = 'layout floating'
        """
}

@MainActor
struct MemoryStore: NotificationStore {
    var notifications: [SidebarNotification] = []
    func load() -> [SidebarNotification] { notifications }
    func save(_ notifications: [SidebarNotification]) {}
}

/// Opens and runs nothing.
@MainActor
struct IdlePerformer: NotificationActionPerforming {
    func perform(_ action: SidebarNotification.ClickAction, bundleIdentifier: String?) -> String? { nil }
    func run(_ command: String, in workingDirectory: String, environment: [String: String]) -> String? { nil }
}

/// Reports permissions and never asks for or removes one.
@MainActor
struct FixedPermissions: PermissionGuiding {
    let granted: Set<PermissionFlowPane>
    func state(of pane: PermissionFlowPane) -> PermissionAuthorizationState { granted.contains(pane) ? .granted : .notGranted }
    func authorize(_ pane: PermissionFlowPane, from sourceFrame: CGRect?) {}
    func reset(_ pane: PermissionFlowPane) async -> CommandResult { CommandResult(status: 1, output: "") }
}

@MainActor
struct FixedLoginItem: LoginItemService {
    let status = LoginItemStatus.disabled
    func register() throws {}
    func unregister() throws {}
    func openSystemSettings() {}
}

@MainActor
struct IdleSwitch: AppNotificationSwitching {
    func allowNotifications(bundleIdentifier: String, name: String) async -> AppNotificationSwitchResult { .refused }
}

struct IdleAeroSpace: AeroSpaceCommandRunning {
    func run(_ arguments: [String]) async -> CommandResult { CommandResult(status: 0, output: "") }
}
