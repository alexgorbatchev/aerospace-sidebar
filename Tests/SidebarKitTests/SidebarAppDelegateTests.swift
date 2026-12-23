import AppKit
import PermissionFlow
@testable import SidebarKit
import SidebarProtocol
import Testing

@MainActor
@Suite(.leavesDesktopAlone)
struct SidebarAppDelegateTests {
    let directory: TemporaryDirectory
    let settings: SettingsStore
    let platform = FakePlatform()
    let permissions = FakePermissions()
    let cli = FakeAeroSpaceCLI()
    let database: NotificationDatabaseFixture
    /// Kept in the fixture's memory-only preferences, never `UserDefaults.standard`.
    let identities: NotificationIdentities

    init() throws {
        _ = NSApplication.shared
        directory = try TemporaryDirectory()
        settings = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        database = try NotificationDatabaseFixture()
        identities = NotificationIdentities(defaults: database.defaults)
    }

    /// Reads a database in the test's directory, never the real one.
    /// Keeps the read position in the fixture's memory-only preferences; the delegate hands it the fixture's database.
    func makeDatabaseMonitor(
        _ model: SidebarModel,
        _ identities: NotificationIdentities,
        _ database: NotificationDatabase,
        _ onChoices: @escaping @MainActor (String, [NativeChoice]) -> Void
    ) -> NotificationDatabaseMonitor {
        SidebarAppDelegate.makeDatabaseMonitor(
            model: model, identities: identities, database: database, defaults: self.database.defaults, onChoices: onChoices
        )
    }

    /// Edits a config in the test's directory, never the real AeroSpace config.
    func makeAeroSpaceSync(_ settings: SettingsStore) -> AeroSpaceSync {
        .fake(store: settings, home: directory.url, cli: cli)
    }

    /// - Parameters:
    ///   - activation: Hands activation over; by default to no app and deactivates nothing, so nothing on the
    ///     desktop changes.
    ///   - appNotificationSwitch: Stands in for System Settings' Allow Notifications switches.
    ///   - restored: The list the model restores at launch.
    func makeDelegate(
        socketPath: String = ControlServerTests.socketPath(),
        sender: String? = "Safari",
        activation: ActivationYielder? = nil,
        appNotificationSwitch: FakeAppNotificationSwitch = FakeAppNotificationSwitch(),
        restored: [SidebarNotification] = [],
        now: @escaping () -> Date = Date.init
    ) -> SidebarAppDelegate {
        SidebarAppDelegate(
            settings: settings,
            makeModel: { SidebarModel(performer: RecordingPerformer(), store: InMemoryStore(restored), history: $0.history, now: now) },
            icons: .vendored,
            identities: identities,
            notificationDatabase: database.database,
            makeController: { model, settings, openSettings, setUp in
                SidebarPanelController.forTesting(
                    model: model,
                    settings: settings,
                    targetVisibleFrame: { CGRect(x: 0, y: 0, width: 1440, height: 900) },
                    notificationCenter: NotificationCenter(),
                    openSettings: openSettings,
                    setUp: setUp
                )
            },
            makeMonitor: { [platform] model, settings, identities, _ in
                NotificationCenterMonitor(
                    platform: platform,
                    interceptor: SystemNotificationInterceptor(
                        identities: identities,
                        leavesToMacOS: { settings.settings.notifications.leavesToMacOS($0) },
                        // Stands in for the screen geometry: native notifications move left by the width.
                        nativeOrigin: { CGPoint(x: -CGFloat(settings.settings.sidebar.width), y: 0) },
                        onNotification: { model.add($0) }
                    ),
                    workspaceCenter: NotificationCenter(),
                    onStatus: { model.interception = $0 }
                )
            },
            makeDatabaseMonitor: makeDatabaseMonitor,
            makeServer: { SidebarAppDelegate.makeServer(model: $0, icons: $1, path: socketPath) },
            makeAeroSpaceSync: makeAeroSpaceSync,
            makeOnboarding: { [permissions] _ in OnboardingModel(permissions: permissions, loginItems: FakeLoginItems()) },
            makeAppNotifications: { [directory] model in
                AppNotificationsModel(preferences: NotificationPreferences(home: directory.url), switcher: appNotificationSwitch) { model.received }
            },
            makeSettingsWindow: { store, aeroSpace, onboarding, appNotifications, model in
                SettingsWindowController.forTesting(
                    store: store, onboarding: onboarding, appNotifications: appNotifications, aeroSpace: aeroSpace,
                    history: { model.received }
                )
            },
            urlSender: { sender },
            activation: activation ?? ActivationYielder(
                workspaceCenter: NotificationCenter(), frontmostApp: nil, isPointerOverPickerPanel: { false },
                handOver: { _ in false }, deactivate: {}
            )
        )
    }

    /// Cards learn which apps have their notifications switched off from the moment the sidebar launches, follow
    /// the switches until it quits, and switch an app on through Settings' Allow, saying what is left when that
    /// fails.
    @Test func cardsFollowAndSwitchOnAppNotifications() async throws {
        let preferences = NotificationPreferencesFixture(directory: directory)
        try preferences.write(["com.vivaldi.Vivaldi": false])
        let switcher = FakeAppNotificationSwitch()
        switcher.result = .needsAccessibility
        let delegate = makeDelegate(appNotificationSwitch: switcher)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let model = delegate.model

        #expect(model.notificationsAreOff("com.vivaldi.vivaldi"))
        let problem = await model.allowAppNotifications("com.vivaldi.vivaldi", "Vivaldi")

        #expect(switcher.requests.map(\.bundleIdentifier) == ["com.vivaldi.Vivaldi"])
        #expect(problem == "Without Accessibility, switch on Allow Notifications for Vivaldi in System Settings.")
        try preferences.write(["com.vivaldi.Vivaldi": true])
        for _ in 0..<300 where model.notificationsAreOff("com.vivaldi.vivaldi") {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!model.notificationsAreOff("com.vivaldi.vivaldi"))
    }

    /// An app no longer left to macOS has its notifications on screen taken over at once, not at NotificationCenter's
    /// next event.
    @Test func sweepsAgainWhenTheNotificationSettingsChange() {
        settings.update { $0.notifications.appsLeftToMacOS = ["Slack"] }
        let banner = FakeElement.banner(id: "b", app: "Slack")
        let window = FakeElement.window(banner)
        platform.windowsByPID[42] = [window]
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        #expect(window.position != SystemNotificationInterceptor.offScreen)

        settings.update { $0.notifications.appsLeftToMacOS = [] }

        #expect(window.position == SystemNotificationInterceptor.offScreen)
    }

    /// Notifications from switched-off apps are not listed by default, restored cards included, and the setting
    /// lists them from when it is saved until it is turned off again, which drops their cards.
    @Test func listsSwitchedOffAppsAsTheSettingsSay() throws {
        let preferences = NotificationPreferencesFixture(directory: directory)
        try preferences.write(["com.vivaldi.Vivaldi": false])
        func vivaldi(_ title: String) -> SidebarNotification {
            SidebarNotification(source: "Vivaldi", title: title, bundleIdentifier: "com.vivaldi.vivaldi", nativeIdentifiers: [title])
        }
        let codex = SidebarNotification(source: "Codex", title: "Codex", bundleIdentifier: "com.openai.codex", nativeIdentifiers: ["codex"])
        let delegate = makeDelegate(restored: [vivaldi("Restored"), codex])
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let model = delegate.model

        #expect(model.notifications.map(\.title) == ["Codex"])
        model.add(vivaldi("Hidden"))
        #expect(model.notifications.map(\.title) == ["Codex"])

        settings.update { $0.notifications.listsSwitchedOffApps = true }
        model.add(vivaldi("Listed"))
        #expect(model.notifications.map(\.title) == ["Listed", "Codex"])

        settings.update { $0.notifications.listsSwitchedOffApps = false }
        #expect(model.notifications.map(\.title) == ["Codex"])
    }

    /// Text fields get ⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V and ⌘A only from main menu items, which an `LSUIElement` app
    /// has none of until it builds them; ⌘Q stays with Settings › General.
    @Test func launchingInstallsTheMenusKeyEquivalents() throws {
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        let items = try #require(NSApplication.shared.mainMenu).items.flatMap { $0.submenu?.items ?? [] }
        let actions = Dictionary(items.filter { !$0.keyEquivalent.isEmpty }.map { ($0.keyEquivalent, $0.action) }) { first, _ in first }
        #expect(actions == [
            "z": Selector(("undo:")), "Z": Selector(("redo:")), "x": #selector(NSText.cut(_:)),
            "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "a": #selector(NSText.selectAll(_:)),
            "w": #selector(NSWindow.performClose(_:)),
        ])
        #expect(items.allSatisfy { $0.target == nil && $0.keyEquivalentModifierMask == .command })
    }

    @Test func launchingPinsSidebarStartsInterceptionAndControlSocket() async throws {
        let path = ControlServerTests.socketPath()
        platform.windowsByPID[42] = [FakeElement.window(FakeElement.banner(app: "Mail"))]
        let delegate = makeDelegate(socketPath: path)

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let payload = try NotificationPayload(title: "from cli", severity: .critical, icon: "ghostty")
        let response = try await UnixSocket.send(.pushNotification(payload), path: path).response

        #expect(try #require(delegate.controller).panel.isVisible)
        #expect(delegate.model.interception == .active)
        #expect(response == ControlResponse(error: nil))
        #expect(delegate.model.notifications.map(\.source) == ["aerospace-sidebar", "Mail"])
        #expect(delegate.model.notifications.map(\.icon?.id) == ["ghostty", nil])
        #expect(delegate.model.nativeNotifications === delegate.monitor)

        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(delegate.monitor?.isRunning == false)
    }

    /// An ask over the control socket lists a card whose choice answers the client on its connection.
    @Test func answersAsksOverTheControlSocket() async throws {
        let path = ControlServerTests.socketPath()
        let delegate = makeDelegate(socketPath: path)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let payload = try NotificationPayload(title: "Deploy?", choices: [PushedChoice(title: "Yes", action: .answer)])

        let connection = try await UnixSocket.send(.askNotification(payload), path: path)
        try await waitUntil { delegate.model.notifications.contains { $0.title == "Deploy?" } }
        let card = try #require(delegate.model.notifications.first { $0.title == "Deploy?" })
        delegate.model.choose("Yes", for: card.id)

        #expect(card.source == "aerospace-sidebar")
        #expect(try await connection.answer(within: .seconds(5)) == .answered(choice: "Yes", reply: nil))
    }

    /// The database source runs while macOS notifications are replaced, and stops with interception.
    @Test func readsTheNotificationDatabaseWhileReplacingNotifications() throws {
        try database.create()
        let delegate = makeDelegate()

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        #expect(delegate.model.database == .reading)

        settings.update { $0.notifications.replaceSystem = false }
        #expect(delegate.model.database == .stopped)
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
    }

    /// The sidebar's Set Up… shows Permissions, resets the requested entry and starts its grant flow,
    /// with PermissionFlow's drag panel flying from the clicked button.
    @Test(arguments: [PermissionFlowPane.accessibility, .fullDiskAccess])
    func setUpShowsPermissionsAndStartsTheStep(pane: PermissionFlowPane) async throws {
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let button = CGRect(x: 1200, y: 840, width: 70, height: 22)

        delegate.setUp(pane, from: button)

        let window = try #require(delegate.settingsWindow)
        defer { window.window.orderOut(nil) }
        #expect(window.window.isVisible)
        #expect(window.navigation.selection == .permissions)
        for _ in 0..<1000 where permissions.authorized.isEmpty { await Task.yield() }
        #expect(permissions.resets == [pane])
        #expect(permissions.authorized == [pane])
        #expect(permissions.sourceFrames == [button])
    }

    /// Settings › Permissions checks Full Disk Access on the database the monitor reads.
    @Test func onboardingChecksTheDatabaseTheMonitorReads() throws {
        let delegate = SidebarAppDelegate(
            settings: settings,
            makeModel: { SidebarModel(performer: RecordingPerformer(), store: InMemoryStore(), history: $0.history) },
            identities: identities,
            notificationDatabase: database.database,
            makeAeroSpaceSync: makeAeroSpaceSync
        )
        // A database that does not exist says nothing about the permission.
        #expect(delegate.onboarding.fullDiskAccess == .unknown)

        try database.create()
        delegate.onboarding.refresh()

        #expect(delegate.onboarding.fullDiskAccess == .granted)
    }

    /// Removing a permission in Settings takes effect at once, rather than at the next poll or notification.
    /// Before Accessibility goes, NotificationCenter's hidden window is moved back while the permission still
    /// allows it: left off-screen, it would hide every later notification.
    @Test(arguments: [false, true])
    func removingAPermissionChecksItAtOnce(startingSetup: Bool) async throws {
        try database.create()
        permissions.states = [.accessibility: .granted]
        let window = FakeElement.window(FakeElement.banner(id: "b"))
        platform.windowsByPID[42] = [window]
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        #expect(delegate.model.interception == .active)
        #expect(window.position == SystemNotificationInterceptor.offScreen)

        var whileRemoving: InterceptionStatus?
        permissions.whileResetting = { [platform, model = delegate.model] _ in
            // Interception has stopped, so no card offers choices nothing could perform.
            whileRemoving = model.interception
            platform.trusted = false
            // Without the permission, NotificationCenter's windows no longer move.
            window.keepsMoves = false
        }
        if startingSetup {
            await delegate.onboarding.authorize(.accessibility)
        } else {
            await delegate.onboarding.removeAccessibility()
        }

        #expect(whileRemoving == .stopped)
        #expect(window.position == .zero)
        #expect(delegate.model.interception == .needsAccessibility)
        #expect(delegate.monitor?.isRunning == true)
        #expect(delegate.model.database == .reading)
        #expect(permissions.authorized == (startingSetup ? [.accessibility] : []))
    }

    /// When macOS keeps the permission, interception attaches again and hides what it hid before; while
    /// interception is off, removing the permission leaves it off.
    @Test(arguments: [false, true])
    func removingAccessibilityThatStaysKeepsIntercepting(startingSetup: Bool) async throws {
        permissions.states = [.accessibility: .granted]
        permissions.resetResult = CommandResult(status: 1, output: "tccutil: Failed to reset Accessibility")
        let window = FakeElement.window(FakeElement.banner(id: "b"))
        platform.windowsByPID[42] = [window]
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        if startingSetup {
            await delegate.onboarding.authorize(.accessibility)
        } else {
            await delegate.onboarding.removeAccessibility()
        }
        #expect(delegate.model.interception == .active)
        #expect(window.moves == [SystemNotificationInterceptor.offScreen, .zero, SystemNotificationInterceptor.offScreen])
        #expect(delegate.onboarding.message?.hasPrefix("Cannot remove AerospaceSidebar from Accessibility") == true)
        #expect(permissions.authorized.isEmpty)

        settings.update { $0.notifications.replaceSystem = false }
        if startingSetup {
            await delegate.onboarding.authorize(.accessibility)
        } else {
            await delegate.onboarding.removeAccessibility()
        }
        #expect(delegate.monitor?.isRunning == false)
        #expect(delegate.model.interception == .disabled)
        #expect(permissions.authorized.isEmpty)
    }

    @Test func settingsTurnInterceptionOffAndOnAndApplyHistory() throws {
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        settings.update { $0.notifications.replaceSystem = false; $0.history.maxCount = 50 }
        #expect(delegate.monitor?.isRunning == false)
        #expect(delegate.model.interception == .disabled)
        #expect(delegate.model.history.maxCount == 50)

        settings.update { $0.notifications.replaceSystem = true }
        #expect(delegate.monitor?.isRunning == true)
        #expect(delegate.model.interception == .active)
    }

    @Test func appsLeftToMacOSStayNative() throws {
        settings.update { $0.notifications.appsLeftToMacOS = ["zoom.us"] }
        let banner = FakeElement.banner(app: "zoom.us", title: "Meeting")
        platform.windowsByPID[42] = [FakeElement.window(banner)]
        let delegate = makeDelegate()

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        #expect(banner.performed.isEmpty)
        #expect(delegate.model.notifications.first?.shownByMacOS == true)
    }

    /// Native notifications follow the sidebar when its side or width changes, without waiting for
    /// NotificationCenter to report anything.
    @Test func changingTheSidebarMovesNativeNotifications() throws {
        settings.update {
            $0.notifications.appsLeftToMacOS = ["zoom.us"]
            $0.sidebar = SidebarSettings.Sidebar(side: .right, width: 300)
        }
        let window = FakeElement.window(FakeElement.banner(app: "zoom.us", title: "Meeting"))
        platform.windowsByPID[42] = [window]
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        #expect(window.position == CGPoint(x: -300, y: 0))

        settings.update { $0.sidebar.width = 400 }

        #expect(window.position == CGPoint(x: -400, y: 0))
    }

    @Test func settingsButtonOpensOneSettingsWindow() throws {
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        delegate.showSettings()
        let first = try #require(delegate.settingsWindow)
        #expect(first.navigation.selection == .general)
        delegate.showSettings(.permissions)

        #expect(delegate.settingsWindow === first)
        #expect(first.window.isVisible)
        #expect(first.navigation.selection == .permissions)
    }

    /// A notification still on screen when the sidebar relaunches is the one already listed: it is
    /// neither listed again nor stacked onto its card as a repeat.
    @Test func relaunchingDoesNotListNotificationsOnScreenAgain() throws {
        settings.update { $0.notifications.appsLeftToMacOS = ["Zoom"] }
        platform.windowsByPID[42] = [FakeElement.window(FakeElement.banner(id: "meeting", app: "Zoom", title: "Meeting"))]
        let first = makeDelegate()
        first.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        first.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(first.model.notifications.map(\.title) == ["Meeting"])

        let relaunched = SidebarAppDelegate(
            settings: settings,
            makeModel: { _ in first.model },
            icons: .vendored,
            identities: NotificationIdentities(defaults: database.defaults),
            notificationDatabase: database.database,
            makeController: { model, settings, _, _ in
                SidebarPanelController(model: model, settings: settings, escapeKey: FakeEscapeKey().escapeKey, targetVisibleFrame: { nil }, notificationCenter: NotificationCenter())
            },
            makeMonitor: { [platform] model, settings, identities, _ in
                NotificationCenterMonitor(
                    platform: platform,
                    interceptor: SystemNotificationInterceptor(
                        identities: identities,
                        leavesToMacOS: { settings.settings.notifications.leavesToMacOS($0) },
                        onNotification: { model.add($0) }
                    ),
                    workspaceCenter: NotificationCenter(),
                    onStatus: { _ in }
                )
            },
            makeDatabaseMonitor: makeDatabaseMonitor,
            makeServer: { SidebarAppDelegate.makeServer(model: $0, icons: $1, path: ControlServerTests.socketPath()) },
            makeAeroSpaceSync: makeAeroSpaceSync
        )
        relaunched.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        relaunched.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        #expect(relaunched.model.notifications.map(\.occurrences) == [1])
    }

    /// An alert left to macOS for its actions menu gets the menu's choices once usernoted writes its record: its
    /// card offers them in its place, and the alert is handed over to the card and hidden at once, so a choice on
    /// the card answers it. An alert from an app left to macOS stays there, its card as it was.
    @Test func recordsGiveCardsTheChoicesOfAlertsLeftToMacOS() throws {
        try database.create()
        settings.update { $0.notifications.appsLeftToMacOS = ["Kept"] }
        let menu = UUID()
        let kept = UUID()
        let alert = FakeElement.alert(id: menu.uuidString, app: "alerter", title: "When?", choices: ["Tomorrow", "Later today", "Now", "When?"])
        let keptAlert = FakeElement.alert(id: kept.uuidString, app: "Kept", title: "Kept", choices: ["Tomorrow", "Later today", "Now", "When?"])
        let window = FakeElement.window(alert)
        let keptWindow = FakeElement.window(keptAlert)
        platform.windowsByPID[42] = [window, keptWindow]
        let delegate = SidebarAppDelegate(
            settings: settings,
            makeModel: { SidebarModel(performer: RecordingPerformer(), store: InMemoryStore(), history: $0.history) },
            icons: .vendored,
            identities: identities,
            notificationDatabase: database.database,
            makeController: { model, settings, _, _ in
                SidebarPanelController(model: model, settings: settings, escapeKey: FakeEscapeKey().escapeKey, targetVisibleFrame: { nil }, notificationCenter: NotificationCenter())
            },
            makeMonitor: { [platform] model, settings, identities, _ in
                SidebarAppDelegate.makeMonitor(
                    model: model, settings: settings, identities: identities, declaredChoices: .none, platform: platform, targetVisibleFrame: { nil }
                )
            },
            makeDatabaseMonitor: makeDatabaseMonitor,
            makeServer: { SidebarAppDelegate.makeServer(model: $0, icons: $1, path: ControlServerTests.socketPath()) },
            makeAeroSpaceSync: makeAeroSpaceSync,
            makeAppNotifications: { [directory] model in
                AppNotificationsModel(preferences: NotificationPreferences(home: directory.url), switcher: FakeAppNotificationSwitch()) { model.received }
            }
        )
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let model = delegate.model
        #expect(model.notifications.map(\.shownByMacOS) == [true, true])

        for (identifier, title) in [(menu, "When?"), (kept, "Kept")] {
            try database.insert(identifier: identifier, title: title, delivered: Date() - 1, actions: NativeChoicesTests.menuActions)
        }
        delegate.databaseMonitor?.readNewRecords()

        let card = try #require(model.notifications.first { $0.title == "When?" })
        let keptCard = try #require(model.notifications.first { $0.title == "Kept" })
        #expect(!card.shownByMacOS)
        #expect(model.offeredChoices(of: card)?.choices.map(\.title) == ["Now", "Later today", "Tomorrow"])
        #expect(window.position == SystemNotificationInterceptor.offScreen)
        #expect(keptCard.shownByMacOS && keptCard.nativeChoices == nil)
        #expect(keptWindow.moves.isEmpty)

        model.choose("Later today", for: card.id)
        #expect(alert.performed == ["Name:Later today\nTarget:0x0\nSelector:(null)"])
        #expect(model.notifications.map(\.title) == ["Kept"])
    }

    @Test func launchSurvivesUnavailableControlSocket() throws {
        let path = ControlServerTests.socketPath()
        let occupant = ControlServer(path: path) { _ in }
        try occupant.start()
        defer { occupant.stop() }
        let delegate = makeDelegate(socketPath: path)

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        #expect(delegate.controller != nil)
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(FileManager.default.fileExists(atPath: path))
    }

    @Test func launchSurvivesUnwatchableSettings() throws {
        let unwatchable = SettingsStore(file: SettingsFile(url: URL(fileURLWithPath: "/nonexistent-root/config.toml")))
        let delegate = SidebarAppDelegate(
            settings: unwatchable,
            makeModel: { SidebarModel(performer: RecordingPerformer(), store: InMemoryStore(), history: $0.history) },
            identities: identities,
            notificationDatabase: database.database,
            makeController: { model, settings, _, _ in
                SidebarPanelController(model: model, settings: settings, escapeKey: FakeEscapeKey().escapeKey, targetVisibleFrame: { nil }, notificationCenter: NotificationCenter())
            },
            makeMonitor: { [platform] model, _, _, _ in
                NotificationCenterMonitor(platform: platform, interceptor: SystemNotificationInterceptor { model.add($0) },
                                          workspaceCenter: NotificationCenter(), onStatus: { _ in })
            },
            makeDatabaseMonitor: makeDatabaseMonitor,
            makeServer: { SidebarAppDelegate.makeServer(model: $0, icons: $1, path: ControlServerTests.socketPath()) },
            makeAeroSpaceSync: makeAeroSpaceSync
        )

        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        #expect(delegate.controller != nil)
    }

    @Test func savedRulesApplyToArrivingNotifications() throws {
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }

        settings.update { $0.rules = [.init(source: "Safari", action: .hide)] }
        delegate.application(NSApplication.shared, open: [try SidebarRequest.pushNotification(NotificationPayload(title: "Hidden")).url()])

        #expect(delegate.model.notifications.isEmpty)
    }

    @Test func savingRuleOrderReclassifiesVisibleCardsAndStartsAnnoyanceDelay() throws {
        var now = Date()
        let card = SidebarNotification(source: "Slack", title: "Message", body: "Kamal", receivedAt: now)
        let delegate = makeDelegate(restored: [card], now: { now })
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        let editor = SettingsEditor(store: settings)
        let broad = SidebarSettings.Rule(source: "Slack", action: .severity(.high))
        let specific = SidebarSettings.Rule(source: "Slack", body: "Kamal", action: .severity(.critical), display: .blackout)
        editor.draft.rules = [broad, specific]
        #expect(editor.save())
        #expect(delegate.model.notifications.first?.severity == .high)
        #expect(delegate.model.annoyance.active == nil)

        now += 60
        editor.draft.rules = [specific, broad]
        #expect(delegate.model.notifications.first?.severity == .high)
        #expect(editor.save())
        #expect(delegate.model.notifications.first?.id == card.id)
        #expect(delegate.model.notifications.first?.severity == .critical)
        #expect(delegate.model.annoyance.active?.id == card.id)
        #expect(delegate.model.annoyance.deadline == now + 300)
        #expect(!delegate.model.annoyance.blocking)
        now += 299
        delegate.model.advanceAnnoyance()
        #expect(!delegate.model.annoyance.blocking)
        now += 1
        delegate.model.advanceAnnoyance()
        #expect(delegate.model.annoyance.blocking)

        editor.draft.rules = [SidebarSettings.Rule(source: "Slack", action: .hide)]
        #expect(editor.save())
        #expect(delegate.model.notifications.isEmpty)
        #expect(delegate.model.annoyance.active == nil)
        #expect(!delegate.model.annoyance.blocking)
    }

    @Test func urlsPushNotificationsLabeledWithSender() throws {
        let delegate = makeDelegate()
        let url = try SidebarRequest.pushNotification(NotificationPayload(title: "From a page", severity: .high, icon: "safari")).url()

        delegate.application(NSApplication.shared, open: [url, URL(string: "aerospace-sidebar://bogus")!])

        #expect(delegate.model.notifications.map(\.title) == ["From a page"])
        #expect(delegate.model.notifications.first?.source == "Safari")
        #expect(delegate.model.notifications.first?.icon == SidebarNotification.Icon(id: "safari"))
    }

    @Test func urlsPushLinkChoices() throws {
        let delegate = makeDelegate()
        let docs = try PushedChoice(title: "Docs", action: .open(URL(string: "https://example.com/docs")!))

        delegate.application(NSApplication.shared, open: [URL(string: "aerospace-sidebar://notification/push?title=t&choice=Docs=https://example.com/docs")!])

        #expect(delegate.model.notifications.first?.pushedChoices == [docs])
    }

    @Test func changingSideOrWidthUpdatesAndReloadsAeroSpace() async throws {
        try directory.write("[gaps]\nouter.right = [{ monitor.main = 305 }, 5]\n\n\(AeroSpaceConfigEditor.floatRule)\n", to: ".aerospace.toml")
        let delegate = makeDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        settings.update { $0.notifications.replaceSystem = false }
        #expect(cli.calls.isEmpty)

        settings.update { $0.sidebar = SidebarSettings.Sidebar(side: .left, width: 400) }
        for _ in 0..<200 where cli.calls.count < 3 {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(cli.calls == [AeroSpaceSetup.check, AeroSpaceSetup.check, ["reload-config", "--no-gui"]])
        let config = try String(contentsOf: directory.url.appendingPathComponent(".aerospace.toml"), encoding: .utf8)
        #expect(config.hasPrefix("[gaps]\n" + [
            AeroSpaceConfigEditor.blockStart, "outer.left = [{ monitor.main = 400 }, 0]", "outer.right = 5", AeroSpaceConfigEditor.blockEnd,
        ].joined(separator: "\n")))
    }

    /// Opening a URL activates the app; it hands activation back to the app the user was in.
    @Test func becomingActiveHandsActivationBack() throws {
        let previous = try #require(NSWorkspace.shared.runningApplications.first {
            $0.processIdentifier != getpid() && $0.activationPolicy == .regular
        })
        let handedOver = HandedOver()
        let delegate = makeDelegate(activation: ActivationYielder(
            workspaceCenter: NotificationCenter(), frontmostApp: previous, isPointerOverPickerPanel: { false },
            handOver: {
                handedOver.apps.append($0.processIdentifier)
                return true
            },
            deactivate: { handedOver.deactivations += 1 }
        ))

        delegate.application(NSApplication.shared, open: [try SidebarRequest.pushNotification(NotificationPayload(title: "t")).url()])
        delegate.applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))

        #expect(delegate.model.notifications.map(\.title) == ["t"])
        #expect(handedOver.apps == [previous.processIdentifier])
        #expect(handedOver.deactivations == 0)
    }

    @Test func urlsWithoutKnownSenderAreLabeledURL() throws {
        let delegate = makeDelegate(sender: nil)

        delegate.application(NSApplication.shared, open: [try SidebarRequest.pushNotification(NotificationPayload(body: "b")).url()])

        #expect(delegate.model.notifications.first?.source == "URL")
    }

    @Test func noAppleEventMeansNoSender() {
        #expect(SidebarAppDelegate.currentAppleEventSender() == nil)
    }

    @Test func defaultFactoriesBuildWithoutStarting() {
        let model = SidebarModel(performer: RecordingPerformer(), store: InMemoryStore())

        let monitor = SidebarAppDelegate.makeMonitor(model: model, settings: settings, declaredChoices: DeclaredChoices(database: database.database))
        let databaseMonitor = SidebarAppDelegate.makeDatabaseMonitor(model: model, identities: NotificationIdentities(), database: database.database)
        let window = SettingsWindowController(
            store: settings,
            onboarding: SidebarAppDelegate.makeOnboarding(notificationDatabase: database.database),
            appNotifications: SidebarAppDelegate.makeAppNotifications(model: model, home: directory.url),
            aeroSpace: SidebarAppDelegate.makeAeroSpaceSync(settings: settings),
            history: { model.received }
        )

        #expect(!monitor.isRunning)
        #expect(databaseMonitor.status == .stopped)
        #expect(model.interception == .starting)
        #expect(!window.window.isVisible)
    }
}
