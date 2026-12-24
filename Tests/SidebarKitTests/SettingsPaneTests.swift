import AppKit
import PermissionFlow
import QuartzCore
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

@MainActor
@Suite(.leavesDesktopAlone)
struct SettingsPaneTests {
    let directory: TemporaryDirectory
    let store: SettingsStore
    let editor: SettingsEditor
    let permissions = FakePermissions()
    let loginItems = FakeLoginItems()
    let onboarding: OnboardingModel
    let aeroSpace: AeroSpaceSync

    init() throws {
        directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        self.store = store
        editor = SettingsEditor(store: store)
        onboarding = OnboardingModel(permissions: permissions, loginItems: loginItems)
        aeroSpace = .fake(store: store, home: directory.url)
    }

    func permissionsPane() -> PermissionsPane {
        PermissionsPane(onboarding: onboarding)
    }

    func sidebarPane(reveal: @escaping (URL) -> Void = { _ in }, close: @escaping () -> Void = {}) -> SidebarPane {
        SidebarPane(editor: editor, aeroSpace: aeroSpace, reveal: reveal, close: close)
    }

    func appearance(chooseFont: @escaping () -> Void = {}, close: @escaping () -> Void = {}) -> AppearancePane {
        AppearancePane(editor: editor, chooseFont: chooseFont, close: close)
    }

    func general(store: SettingsStore? = nil, reveal: @escaping (URL) -> Void = { _ in }, quit: @escaping () -> Void = {}) -> GeneralPane {
        GeneralPane(store: store ?? self.store, reveal: reveal, quit: quit)
    }

    func history(close: @escaping () -> Void = {}) -> HistoryPane {
        HistoryPane(editor: editor, close: close)
    }

    /// Every permission is on one page with why the sidebar needs it; a granted one shows a checkmark only.
    @Test func permissionsOfferStepsUntilGranted() async throws {
        onboarding.refresh()
        let sut = try permissionsPane().inspect()
        #expect(sut.findAll(ViewType.Image.self, where: { try $0.accessibilityLabel().string() == "Not done" }).count == 3)
        #expect(throws: Never.self) { try sut.find(textWhere: { text, _ in text == "Required to read and hide banners." }) }
        #expect(throws: Never.self) { try sut.find(textWhere: { text, _ in text.hasPrefix("Optional. Lists notifications that showed no banner") }) }
        #expect(throws: Never.self) { try sut.find(text: "Optional. Starts the sidebar when you log in.") }

        try sut.find(button: "Open Full Disk Access").tap()
        for _ in 0..<1000 where permissions.authorized.isEmpty { await Task.yield() }
        #expect(permissions.resets == [.fullDiskAccess])
        #expect(permissions.authorized == [.fullDiskAccess])
        try sut.find(button: "Open Accessibility").tap()
        for _ in 0..<1000 where permissions.authorized.count < 2 { await Task.yield() }
        #expect(permissions.resets == [.fullDiskAccess, .accessibility])
        #expect(permissions.authorized == [.fullDiskAccess, .accessibility])
        // Outside a window the buttons have no frame on screen, so the panel appears without flying in.
        #expect(permissions.sourceFrames == [nil, nil])

        permissions.states = [.accessibility: .granted, .fullDiskAccess: .granted]
        loginItems.status = .enabled
        onboarding.refresh()
        let granted = try permissionsPane().inspect()
        #expect(granted.findAll(ViewType.Image.self, where: { try $0.accessibilityLabel().string() == "Done" }).count == 3)
        // The checkmark says it; no text repeats it.
        for done in ["Accessibility granted", "Full Disk Access granted", "Opens at login"] {
            #expect(throws: (any Error).self) { try granted.find(text: done) }
        }
        #expect(throws: (any Error).self) { try granted.find(button: "Open Accessibility") }
        #expect(granted.findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Remove" }).count == 3)
    }

    /// Resetting either entry prevents another privacy action until the first can open its grant flow.
    /// Login-item controls remain usable because they do not reset a privacy permission.
    @Test func permissionActionsWaitForReset() async throws {
        let (resetGate, releaseReset) = AsyncStream<Void>.makeStream()
        defer { releaseReset.finish() }
        permissions.whileResetting = { _ in
            for await _ in resetGate {}
        }
        let changing = Task { await onboarding.authorize(.accessibility) }
        for _ in 0..<1000 where permissions.resets.isEmpty { await Task.yield() }

        let inspection = Result {
            #expect(onboarding.isChangingPermission)
            let waiting = try permissionsPane().inspect()
            #expect(try waiting.find(button: "Open Accessibility").isDisabled())
            #expect(try waiting.find(button: "Open Full Disk Access").isDisabled())
            let removes = waiting.findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Remove" })
            #expect(removes.count == 2)
            for remove in removes { #expect(try remove.isDisabled()) }
            #expect(try !waiting.find(button: "Add to Login Items").isDisabled())
            #expect(permissions.authorized.isEmpty)
        }
        releaseReset.finish()
        await changing.value
        try inspection.get()

        let finished = try permissionsPane().inspect()
        #expect(try !finished.find(button: "Open Accessibility").isDisabled())
        #expect(try !finished.find(button: "Open Full Disk Access").isDisabled())
        #expect(permissions.authorized == [.accessibility])
    }

    /// A notification database that fails for another reason than missing access leaves Full Disk Access
    /// unknown: the step stays offered, and a warning says why it cannot tell.
    @Test func fullDiskAccessThatCannotBeCheckedSaysSo() throws {
        let warning = "Cannot tell whether it is granted: the notification database does not open, which a macOS update can cause."
        #expect(throws: (any Error).self) { try permissionsPane().inspect().find(text: warning) }

        permissions.states = [.fullDiskAccess: .unknown]
        onboarding.refresh()

        let sut = try permissionsPane().inspect()
        #expect(throws: Never.self) { try sut.find(text: warning) }
        #expect(throws: Never.self) { try sut.find(button: "Open Full Disk Access") }
    }

    /// Remove takes the app off each permission's list in System Settings and reports the result.
    @Test func permissionsCanBeRemoved() async throws {
        permissions.states = [.accessibility: .granted, .fullDiskAccess: .granted]
        onboarding.refresh()
        var changes = 0
        onboarding.onPermissionsChanged = { changes += 1 }
        let removes = try permissionsPane().inspect().findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Remove" })

        try removes[0].tap()
        for _ in 0..<100 where onboarding.accessibilityGranted {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(permissions.resets == [.accessibility])
        #expect(!onboarding.accessibilityGranted)
        #expect(onboarding.message == "Removed AerospaceSidebar from Accessibility.")
        #expect(changes == 1)

        permissions.resetResult = CommandResult(status: 70, output: "tccutil: Failed to reset SystemPolicyAllFiles\n")
        await onboarding.removeFullDiskAccess()
        #expect(permissions.resets == [.accessibility, .fullDiskAccess])
        #expect(onboarding.fullDiskAccess == .granted)
        #expect(onboarding.message == "Cannot remove AerospaceSidebar from Full Disk Access: tccutil: Failed to reset SystemPolicyAllFiles")
    }

    /// VoiceOver reads a button without its row's label, so each Remove names what it removes.
    @Test func removeButtonsNameWhatTheyRemove() throws {
        loginItems.status = .enabled
        onboarding.refresh()
        let sut = try permissionsPane().inspect()

        for name in ["Accessibility", "Full Disk Access", "Login Item"] {
            #expect(try sut.find(viewWithAccessibilityLabel: "Remove \(name)").button().labelView().text().string() == "Remove")
        }
    }

    @Test func permissionsManageLoginItem() throws {
        onboarding.refresh()
        let disabled = try permissionsPane().inspect()
        #expect(disabled.findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Remove" }).count == 2)
        try disabled.find(button: "Add to Login Items").tap()
        #expect(loginItems.status == .enabled)

        let enabled = try permissionsPane().inspect()
        try enabled.findAll(ViewType.Button.self, where: { try $0.labelView().text().string() == "Remove" })[2].tap()
        #expect(loginItems.status == .disabled)

        loginItems.status = .requiresApproval
        onboarding.refresh()
        let approval = try permissionsPane().inspect()
        try approval.find(button: "Open Login Items").tap()
        #expect(loginItems.openedSettings == 1)
        #expect(throws: Never.self) { try approval.find(text: "Allow it in System Settings › General › Login Items.") }

        loginItems.status = .unavailable
        onboarding.refresh()
        #expect(throws: Never.self) { try permissionsPane().inspect().find(text: "Install the app in Applications to open it at login.") }
    }

    /// Permissions and General act immediately; the draft panes end with Cancel and Save.
    @Test func onlyDraftPanesHaveSaveAndCancel() throws {
        let immediate: [any View] = [permissionsPane(), general()]
        let draft: [any View] = [sidebarPane(), NotificationsPane(editor: editor, appNotifications: .fake(), close: {}), history(), appearance()]
        for pane in immediate {
            let sut = try AnyView(pane).inspect()
            #expect(throws: (any Error).self) { try sut.find(button: "Save") }
            #expect(throws: (any Error).self) { try sut.find(button: "Cancel") }
        }
        for pane in draft {
            let sut = try AnyView(pane).inspect()
            #expect(throws: Never.self) { try sut.find(button: "Save") }
            #expect(throws: Never.self) { try sut.find(button: "Cancel") }
        }
    }

    @Test func aeroSpaceOffersUpdateUntilConfigured() throws {
        aeroSpace.refresh()
        let missing = try sidebarPane().inspect()
        #expect(throws: Never.self) { try missing.find(text: "No AeroSpace config found.") }
        #expect(throws: Never.self) { try missing.find(button: "Update Config") }
        #expect(missing.findAll(ViewType.Image.self, where: { try $0.accessibilityLabel().string() == "Not done" }).count == 1)
        #expect(throws: (any Error).self) { try missing.find(button: "Write Again") }
        try missing.find(button: "Copy Settings").tap()

        try directory.write("[gaps]\nouter.right = [{ monitor.main = 305 }, 5]\n\n\(AeroSpaceConfigEditor.floatRule)\n", to: ".aerospace.toml")
        aeroSpace.refresh()
        let configured = try sidebarPane().inspect()
        #expect(throws: (any Error).self) { try configured.find(text: "AeroSpace configured") }
        #expect(throws: Never.self) { try configured.find(text: ".aerospace.toml reserves 300 points on the right for the sidebar.") }
        #expect(configured.findAll(ViewType.Image.self, where: { try $0.accessibilityLabel().string() == "Done" }).count == 1)
        #expect(throws: Never.self) { try configured.find(button: "Write Again") }
    }

    /// A config that already matches can be written again, which reloads AeroSpace.
    @Test func aeroSpaceWritesConfiguredConfigAgain() async throws {
        try directory.write("[gaps]\nouter.right = [{ monitor.main = 305 }, 5]\n\n\(AeroSpaceConfigEditor.floatRule)\n", to: ".aerospace.toml")
        aeroSpace.refresh()

        try sidebarPane().inspect().find(button: "Write Again").tap()
        for _ in 0..<100 where aeroSpace.message == nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(aeroSpace.message?.hasPrefix("Updated and reloaded AeroSpace.") == true)
        #expect(try String(contentsOf: directory.url.appendingPathComponent(".aerospace.toml"), encoding: .utf8).contains(AeroSpaceConfigEditor.blockStart))
    }

    @Test func aeroSpaceShowsWarningsAndUnreadableConfig() throws {
        try directory.write("[mode.main.binding]\nalt-f = 'fullscreen --no-outer-gaps'\n", to: ".aerospace.toml")
        aeroSpace.refresh()
        let sut = try sidebarPane().inspect()

        #expect(throws: Never.self) { try sut.find(text: ".aerospace.toml reserves no sidebar strip on the right and lacks the floating rule.") }
        #expect(throws: Never.self) { try sut.find(textWhere: { text, _ in text.contains("--no-outer-gaps") }) }

        try directory.write("", to: ".config/aerospace/aerospace.toml")
        aeroSpace.refresh()
        let refreshed = try sidebarPane().inspect()
        #expect(throws: Never.self) { try refreshed.find(textWhere: { text, _ in text.hasPrefix("Cannot read the AeroSpace config") }) }
    }

    @Test(arguments: [
        (300, 300, nil as Int?, false, "a.toml reserves 300 points on the left for the sidebar."),
        (250, 250, nil, true, "a.toml reserves 250 points on the left, not 300 and lacks the floating rule."),
        (nil, nil, 300, false, "a.toml reserves no sidebar strip on the left and also reserves 300 points on the right."),
        // Another pattern comes before the main entry and may win on the main display.
        (nil, 300, nil, false, "a.toml puts other monitor patterns before monitor.main on the left, which AeroSpace may match to the main display first."),
        (nil, 250, nil, false, "a.toml reserves 250 points on the left, not 300 and puts other monitor patterns before monitor.main on the left, which AeroSpace may match to the main display first."),
    ] as [(Int?, Int?, Int?, Bool, String)])
    func describesAeroSpaceConfigAgainstSettings(reserved: Int?, mainEntry: Int?, opposite: Int?, missingFloatRule: Bool, hint: String) {
        let analysis = AeroSpaceConfigEditor.Analysis(
            sidebar: .init(side: .left, width: 300),
            reservedWidth: reserved,
            mainEntryWidth: mainEntry,
            oppositeReservedWidth: opposite,
            missingFloatRule: missingFloatRule,
            warnings: []
        )

        #expect(AeroSpaceRows.describe(analysis, file: "a.toml") == hint)
    }

    @Test func aeroSpaceShowsItsConfigInFinder() throws {
        var revealed: [URL] = []
        #expect(throws: (any Error).self) { try sidebarPane().inspect().find(text: "AeroSpace config:") }

        try directory.write("", to: ".aerospace.toml")
        aeroSpace.refresh()
        let sut = try sidebarPane(reveal: { revealed.append($0) }).inspect()
        try sut.find(button: "Show in Finder").tap()

        #expect(revealed == [directory.url.appendingPathComponent(".aerospace.toml")])
        #expect(throws: Never.self) { try sut.find(text: directory.url.appendingPathComponent(".aerospace.toml").path) }
        // The file comes first, above the step that edits it.
        let labels = try sut.findAll(ViewType.Text.self).map { try $0.string() }
        #expect(try #require(labels.firstIndex(of: "AeroSpace config:")) < #require(labels.firstIndex(of: "AeroSpace:")))
    }

    @Test func aeroSpaceIsCheckedAgainstSavedSidebar() throws {
        try directory.write("[gaps]\nouter.right = [{ monitor.main = 305 }, 5]\n\n\(AeroSpaceConfigEditor.floatRule)\n", to: ".aerospace.toml")
        store.update { $0.sidebar.side = .left }
        aeroSpace.refresh()

        let sut = try sidebarPane().inspect()

        #expect(throws: Never.self) { try sut.find(button: "Update Config") }
        #expect(throws: Never.self) { try sut.find(text: ".aerospace.toml reserves no sidebar strip on the left and also reserves 300 points on the right.") }
    }

    @Test func updateButtonEditsAeroSpaceConfig() async throws {
        try directory.write("[gaps]\nouter.right = 5\n", to: ".config/aerospace/aerospace.toml")
        aeroSpace.refresh()

        try sidebarPane().inspect().find(button: "Update Config").tap()
        for _ in 0..<100 where aeroSpace.message == nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(aeroSpace.message?.hasPrefix("Updated and reloaded AeroSpace.") == true)
    }

    @Test func generalShowsSettingsFileAndQuits() throws {
        var revealed: [URL] = []
        var quits = 0
        let sut = try general(reveal: { revealed.append($0) }, quit: { quits += 1 }).inspect()

        try sut.find(button: "Show in Finder").tap()
        try sut.find(button: "Quit Sidebar").tap()

        #expect(revealed == [store.file.url])
        #expect(quits == 1)
        #expect(throws: Never.self) { try sut.find(text: store.file.url.path) }
    }

    /// The draft panes edit one draft, so Save in any of them saves every pane's edits.
    @Test func draftPanesShareOneDraft() throws {
        var closed = 0
        var chooses = 0
        let sidebar = try sidebarPane(close: { closed += 1 }).inspect()
        let notifications = try NotificationsPane(editor: editor, appNotifications: .fake(), close: { closed += 1 }).inspect()
        let font = try appearance(chooseFont: { chooses += 1 }, close: { closed += 1 }).inspect()

        try sidebar.find(ViewType.Picker.self).select(value: SidebarSettings.Sidebar.Side.left)
        try sidebar.find(ViewType.TextField.self, where: { try $0.labelView().text().string() == "Width" }).setInput("420")
        try notifications.find(ViewType.Toggle.self).tap()
        try notifications.find(ViewType.Toggle.self, where: { try $0.labelView().text().string() == "Keep banners with buttons cards cannot offer" }).tap()
        try notifications.find(ViewType.TextField.self, where: { try $0.labelView().text().string() == "Keep banners for" }).setInput("zoom.us, Calendar")
        try notifications.find(ViewType.Toggle.self, where: { try $0.labelView().text().string() == "List notifications macOS keeps hidden" }).tap()
        try font.find(ViewType.TextField.self, where: { try $0.labelView().text().string() == "Font" }).setInput("Menlo")
        try font.find(ViewType.TextField.self, where: { try $0.labelView().text().string() == "Size" }).setInput("15")
        try font.find(button: "Choose…").tap()
        #expect(chooses == 1)
        #expect(store.settings == SidebarSettings())

        try history().inspect().find(button: "Save").tap()
        try sidebar.find(button: "Save").tap()

        #expect(store.settings.sidebar == .init(side: .left, width: 420))
        #expect(store.settings.notifications == .init(
            replaceSystem: false, actionableLeftToMacOS: false, appsLeftToMacOS: ["zoom.us", "Calendar"], listsSwitchedOffApps: true
        ))
        #expect(store.settings.font == SidebarSettings.Font(name: "Menlo", size: 15))
        #expect(closed == 1)
    }

    @Test func panesUseFontSettings() throws {
        loginItems.status = .enabled
        onboarding.refresh()
        let typography = Typography(SidebarSettings.Font(name: "Menlo", size: 18))
        let font = try appearance().environment(\.typography, typography).inspect()
        let general = try general().environment(\.typography, typography).inspect()
        let permissionsPane = try permissionsPane().environment(\.typography, typography).inspect()
        let aeroSpace = try sidebarPane().environment(\.typography, typography).inspect()

        #expect(throws: Never.self) { try font.find(text: "Font:") }
        #expect(try general.find(text: store.file.url.path).attributes().font() == typography.font(.subheadline))
        #expect(try permissionsPane.find(textWhere: { text, _ in text.hasPrefix("Required to read and hide") }).attributes().font() == typography.font(.subheadline))
        for title in ["Save", "Cancel", "Choose…"] {
            #expect(try font.find(button: title).labelView().text().attributes().font() == typography.font(.body))
        }
        for title in ["Show in Finder", "Quit Sidebar"] {
            #expect(try general.find(button: title).labelView().text().attributes().font() == typography.font(.body))
        }
        for title in ["Open Accessibility", "Remove"] {
            #expect(try permissionsPane.find(button: title).labelView().text().attributes().font() == typography.font(.body))
        }
        #expect(try aeroSpace.find(button: "Copy Settings").labelView().text().attributes().font() == typography.font(.body))
    }

    /// The Banners setting says what turning it off changes.
    @Test func notificationsExplainTakingOverBanners() throws {
        let sut = try NotificationsPane(editor: editor, appNotifications: .fake(), close: {}).inspect()

        #expect(throws: Never.self) { try sut.find(text: "Banners:") }
        #expect(throws: Never.self) { try sut.find(text: "Needs Accessibility. Off, only pushed ones are listed.") }
    }

    @Test func cancelRevertsAndCloses() throws {
        var closed = 0
        editor.draft.history.maxCount = 900

        try history(close: { closed += 1 }).inspect().find(button: "Cancel").tap()

        #expect(editor.draft == store.settings)
        #expect(closed == 1)
    }

    @Test func invalidSaveStaysOpenAndShowsStatus() throws {
        var closed = 0
        editor.draft.history.retentionHours = 0
        let sut = try history(close: { closed += 1 }).inspect()

        try sut.find(button: "Save").tap()

        #expect(closed == 0)
        #expect(editor.status == "Keep for must be between 1 and 720 hours.")
    }

    @Test func settingsFileUnderHomeIsShownWithTilde() throws {
        // Never loaded or watched: a store only reads its file when made, and this one is missing.
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/aerospace-sidebar-tests-missing/config.toml")

        #expect(throws: Never.self) {
            try general(store: SettingsStore(file: SettingsFile(url: url))).inspect().find(text: "~/.config/aerospace-sidebar-tests-missing/config.toml")
        }
    }

    /// General shows why the file does not load under the file itself, where the sidebar's note sends the user.
    @Test func generalSaysWhyTheSettingsFileDoesNotLoad() throws {
        #expect(throws: (any Error).self) { try general().inspect().find(textWhere: { text, _ in text.hasPrefix("config.toml is invalid") }) }

        try directory.write("[history\n", to: "config.toml")
        store.reload()

        let problem = try #require(store.loadProblem)
        #expect(throws: Never.self) { try general().inspect().find(text: problem) }
    }

    /// The opacity slider edits the background, previewed at once, and the percentage beside it follows.
    @Test func slidesTheBackgroundsOpacity() throws {
        editor.draft.background.opacity = 0.25
        let sut = try appearance().inspect()
        #expect(throws: Never.self) { try sut.find(text: "25%") }

        try sut.find(ViewType.Slider.self).setValue(0.4)

        #expect(editor.draft.background.opacity == 0.4)
        #expect(store.background.opacity == 0.4)
        #expect(throws: Never.self) { try appearance().inspect().find(text: "40%") }
    }

    /// The well shows the draft's color and puts the color picked in the panel into the draft, as sRGB.
    @Test func colorWellShowsAndPicksTheBackgroundColor() throws {
        _ = NSApplication.shared
        editor.draft.background.color = SidebarSettings.RGBColor(red: 0x1E, green: 0x2A, blue: 0x3B)
        let host = NSHostingView(rootView: appearance())
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let well = try #require(Self.subviews(of: host).compactMap { $0 as? SettingsColorWell }.first)

        #expect(SidebarSettings.RGBColor(well.color) == editor.draft.background.color)
        #expect(!well.supportsAlpha)
        #expect(well.accessibilityLabel() == "Background color")

        well.color = NSColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1)
        well.sendAction(well.action, to: well.target)
        #expect(editor.draft.background.color == SidebarSettings.RGBColor(red: 255, green: 0, blue: 0))

        editor.draft.background.color = .black
        host.layoutSubtreeIfNeeded()
        #expect(SidebarSettings.RGBColor(well.color) == .black)
        #expect(well.sidebarSide() == .right)
    }

    @Test func everyNumberFieldHasArrows() throws {
        let panes: [any View] = [sidebarPane(), history(), appearance()]
        let steppers = try panes.map { try AnyView($0).inspect().findAll(ViewType.Stepper.self).count }

        #expect(steppers == [1, 2, 1])
    }

    @Test func numberFieldShowsUnit() throws {
        let sut = try NumberField(title: "Keep for", value: .constant(24), unit: "hours").inspect()

        #expect(throws: Never.self) { try sut.find(text: "hours") }
        #expect(throws: (any Error).self) { try sut.find(ViewType.Stepper.self) }
    }

    /// The arrows have a baseline of their own, which must not move the number off its row's at large sizes.
    @Test func arrowsLeaveTheNumberOnItsRowsBaseline() throws {
        _ = NSApplication.shared
        let typography = Typography(.init(size: 32))
        func layOut() -> NSView {
            let host = NSHostingView(rootView: HStack(alignment: .firstTextBaseline) {
                TextField("Plain", text: .constant("1")).frame(width: 100)
                NumberField(title: "Interval", value: .constant(5), stepRange: 1...9, unit: "minutes")
            }
            .environment(\.typography, typography)
            .font(typography.font(.body)))
            host.frame = NSRect(origin: .zero, size: host.fittingSize)
            host.layoutSubtreeIfNeeded()
            return host
        }
        var host = layOut()
        for _ in 0..<5 where !misjudgedFields(in: host).isEmpty { host = layOut() }
        #expect(misjudgedFields(in: host).isEmpty)

        let fields = Self.subviews(of: host).compactMap { $0 as? NSTextField }
        let middles = fields.map { $0.convert($0.bounds, to: host).midY }
        #expect(middles.count == 2)
        #expect(abs(middles[0] - middles[1]) < 0.6)
        let stepper = try #require(Self.subviews(of: host).compactMap { $0 as? NSStepper }.first)
        #expect(stepper.frame.height > NSStepper(frame: .zero).intrinsicContentSize.height)
    }

    /// A text that may truncate gives way to anything beside it in the grid, however much width is free, so the
    /// row holds on to the path's width.
    @Test func settingsFilePathShowsWholeWhenItFits() {
        let path = "/tmp/aerospace-sidebar-settings/config.toml"
        let row = Grid { SettingsFileRow(label: "Settings file", url: URL(fileURLWithPath: path), reveal: { _ in }) }

        let narrowest = NSHostingController(rootView: row).sizeThatFits(in: .zero).width
        let typography = Typography(.init())
        #expect(narrowest >= typography.width(of: "Settings file:", .body) + typography.width(of: path, .subheadline))
    }

    @Test func fontSizeArrowsStepWithinRange() throws {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: appearance())
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Size is the pane's only number field.
        let stepper = try #require(Self.subviews(of: host).compactMap { $0 as? NSStepper }.first)

        Self.click(stepper, up: true)
        #expect(editor.draft.font.size == 14)
        #expect(store.font.size == 14)
        Self.click(stepper, up: false)
        Self.click(stepper, up: false)
        #expect(editor.draft.font.size == 12)

        editor.draft.font.size = SidebarSettings.Font.sizeRange.upperBound
        host.layoutSubtreeIfNeeded()
        Self.click(stepper, up: true)
        #expect(editor.draft.font.size == SidebarSettings.Font.sizeRange.upperBound)
        editor.draft.font.size = SidebarSettings.Font.sizeRange.lowerBound
        host.layoutSubtreeIfNeeded()
        Self.click(stepper, up: false)
        #expect(editor.draft.font.size == SidebarSettings.Font.sizeRange.lowerBound)
    }

    /// What a click on an arrow does: SwiftUI's stepper reads the direction of the change.
    private static func click(_ stepper: NSStepper, up: Bool) {
        stepper.doubleValue += up ? stepper.increment : -stepper.increment
        stepper.sendAction(stepper.action, to: stepper.target)
    }

    static func subviews(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(subviews(of:))
    }
}
