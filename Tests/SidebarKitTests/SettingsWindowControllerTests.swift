import AppKit
import PermissionFlow
import QuartzCore
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

@MainActor
@Suite(.leavesDesktopAlone)
struct SettingsWindowControllerTests {
    @Test func opensOnGeneralInFrontWithoutActivatingTheApp() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        controller.navigation.selection = .history
        controller.editor.draft.history.maxCount = 999

        controller.show()

        #expect(controller.window.isVisible)
        #expect(controller.navigation.selection == .general)
        #expect(controller.tabs.selectedTabViewItemIndex == 0)
        // The selected group names the pane; the title is only for VoiceOver and the window list.
        #expect(controller.window.title == "General")
        #expect(controller.window.titleVisibility == .hidden)
        #expect(controller.tabs.tabViewItems.map(\.label) == ["General", "Appearance", "Sidebar", "Permissions", "Notifications", "Rules", "History"])
        #expect(controller.window.styleMask.contains(.nonactivatingPanel))
        #expect(!controller.window.styleMask.contains(.resizable))
        #expect(!controller.window.hidesOnDeactivate)
        // Above the sidebar, which would otherwise cover the part over its strip.
        #expect(controller.window.level > SidebarPanelController.level)
        #expect(controller.tabs.view.frame.width == SettingsMetrics.paneWidth)
        #expect(controller.editor.draft == store.settings)

        controller.editor.draft.history.maxCount = 999
        controller.window.close()
        #expect(controller.editor.draft == store.settings)
    }

    /// The gear and Set Up… buttons open Settings while it may already be open; that only switches groups
    /// and keeps the edits not saved yet.
    @Test func showingAnOpenWindowKeepsItsDraft() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        controller.show()
        defer { controller.window.close() }
        controller.editor.draft.sidebar.width = 420

        controller.show(.permissions)

        #expect(controller.editor.draft.sidebar.width == 420)
        #expect(controller.navigation.selection == .permissions)
        #expect(controller.tabs.selectedTabViewItemIndex == SettingsGroup.permissions.rawValue)
    }

    @Test func quitButtonTerminatesApp() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        var terminateCalls = 0
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), terminate: { _ in terminateCalls += 1 })
        let general = try #require(
            controller.tabs.tabViewItems[SettingsGroup.general.rawValue].viewController as? NSHostingController<SettingsPaneHost<GeneralPane>>
        )

        try general.rootView.pane.inspect().find(button: "Quit Sidebar").tap()

        #expect(terminateCalls == 1)
    }

    /// Settings opens centered on the sidebar's screen, wherever it was left; while it is open, opening it
    /// again leaves it where it is.
    @Test func opensCenteredOnTheSidebarScreen() throws {
        _ = NSApplication.shared
        let screen = CGRect(x: 0, y: 40, width: 1600, height: 1000)
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), sidebarScreenFrame: { screen })
        defer { controller.window.close() }

        controller.show()
        #expect(abs(controller.window.frame.midX - screen.midX) <= 1)
        #expect(abs(controller.window.frame.midY - screen.midY) <= 1)

        let moved = NSPoint(x: screen.minX + 10, y: screen.maxY - controller.window.frame.height)
        controller.window.setFrameOrigin(moved)
        controller.show()
        #expect(controller.window.frame.origin == moved)

        // Moved, the window keeps its top edge as it grows.
        let top = controller.window.frame.maxY
        store.update { $0.font.size = 20 }
        #expect(controller.window.frame.minX == moved.x)
        #expect(controller.window.frame.maxY == top)

        controller.window.close()
        controller.show()
        #expect(abs(controller.window.frame.midX - screen.midX) <= 1)
        #expect(abs(controller.window.frame.midY - screen.midY) <= 1)
    }

    /// Settings floats above other apps and the sidebar, but steps behind System Settings so the permission
    /// lists and their switches stay visible.
    @Test func stepsBehindSystemSettings() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let workspaceCenter = NotificationCenter()
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), workspaceCenter: workspaceCenter)
        controller.follower.follow(frontmostApp: SystemSettingsFollower.systemSettingsBundleID)
        #expect(controller.window.level == .normal)
        controller.show()
        defer { controller.window.orderOut(nil) }

        workspaceCenter.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                             userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current])
        #expect(controller.window.level == SettingsWindowController.level)
        #expect(controller.window.isVisible)

        controller.follower.follow(frontmostApp: SystemSettingsFollower.systemSettingsBundleID)
        #expect(controller.window.level == .normal)
        #expect(controller.window.isVisible)
    }

    @Test func fontPanelPicksGoIntoTheDraftUntilTheWindowCloses() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let panel = TestPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        let picked = try #require(NSFont(name: "Menlo-Regular", size: 16))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), fontChooser: FontChooser(panel: { panel }, convert: { _ in picked }))
        controller.show()

        controller.chooseFont()
        try #require(NSFontManager.shared.target as? FontChooser).changeFont(NSFontManager.shared)

        #expect(controller.editor.draft.font == SidebarSettings.Font(name: "Menlo", size: 16))
        #expect(store.settings.font == SidebarSettings.Font())
        controller.window.close()
        #expect(!panel.isVisible)
        #expect(NSFontManager.shared.target == nil)
    }

    /// The window fits the largest pane, so picking another group in the sidebar keeps its size.
    @Test func everyGroupShowsInOneWindowSize() async throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        controller.show()
        defer { controller.window.close() }
        let frame = controller.window.frame

        for group in SettingsGroup.allCases {
            controller.navigation.selection = group
            let pane = try #require(controller.tabs.tabViewItems[group.rawValue].viewController)
            // A pane that measures itself anew once shown resizes the window on the next main-queue turn.
            pane.view.layoutSubtreeIfNeeded()
            await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }

            #expect(controller.tabs.selectedTabViewItemIndex == group.rawValue)
            #expect(controller.window.title == group.title)
            #expect(controller.window.frame == frame)
            #expect(pane.view.frame.height >= pane.view.fittingSize.height.rounded(.down))
            // Panes sit below the toolbar, so the toolbar is not counted in their size.
            #expect(pane.view.convert(pane.view.bounds, to: nil).maxY <= controller.window.contentLayoutRect.maxY)
        }
    }

    /// Drive AppKit's window updates between native row selections; changing the navigation model
    /// synchronously misses constraint loops that arise when presenting a new pane.
    @Test(arguments: [false, true])
    func switchingGroupsSettlesWithInvalidOrCurrentSettings(invalid: Bool) throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let file = SettingsFile(url: directory.url.appendingPathComponent("config.toml"))
        if invalid {
            try "unknown_setting = true".write(to: file.url, atomically: true, encoding: .utf8)
        } else {
            try file.save(SidebarSettings(rules: [.init(source: "Slack", display: .blackout)]))
        }
        let store = SettingsStore(file: file)
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        controller.show()
        defer { controller.window.close() }
        let split = try #require(controller.window.contentViewController as? NSSplitViewController)
        let sidebar = split.splitViewItems[0].viewController.view
        let table = try #require(SettingsPaneTests.subviews(of: sidebar).compactMap { $0 as? NSTableView }.first)

        func displayCycle() {
            let deadline = Date().addingTimeInterval(0.1)
            repeat {
                CATransaction.flush()
                NSApp.updateWindows()
                controller.window.updateConstraintsIfNeeded()
                controller.window.displayIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            } while Date() < deadline
        }
        displayCycle()
        for group in [SettingsGroup.rules] + SettingsGroup.allCases {
            table.selectRowIndexes([group.rawValue], byExtendingSelection: false)
            displayCycle()
            #expect(controller.window.isVisible)
            #expect(controller.tabs.selectedTabViewItemIndex == group.rawValue)
            let frame = controller.window.frame
            displayCycle()
            #expect(controller.window.frame == frame)
        }
        #expect((store.loadError != nil) == invalid)
    }

    /// The group list is a sidebar `List`: selecting a row shows its group, and an empty selection, as
    /// after a click below the rows, keeps the shown group.
    @Test func sidebarSelectsGroups() throws {
        _ = NSApplication.shared
        let navigation = SettingsNavigation()
        var shown: [SettingsGroup] = []
        navigation.onSelect = { shown.append($0) }
        let host = NSHostingView(rootView: SettingsSidebar(navigation: navigation, onHeightChange: { _ in }))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let table = try #require(SettingsPaneTests.subviews(of: host).compactMap { $0 as? NSTableView }.first)
        #expect(table.numberOfRows == SettingsGroup.allCases.count)

        table.selectRowIndexes([SettingsGroup.history.rawValue], byExtendingSelection: false)
        table.deselectAll(nil)
        host.layoutSubtreeIfNeeded()

        #expect(navigation.selection == .history)
        #expect(shown == [.history])
    }

    /// Group rows use the configured font, with an icon column sized from it.
    @Test func sidebarRowsUseFontSettings() throws {
        let typography = Typography(SidebarSettings.Font())
        let row = try SettingsSidebarLabelStyle().inspect().view(SettingsSidebarRow.self).hStack()

        #expect(try row.font() == typography.font(.body))
        #expect(try row.styleConfigurationIcon(0).fixedWidth() == typography.size * SettingsMetrics.sidebarIconWidth)
    }

    /// A pane whose content grows past the largest pane grows the window, which stays centered beside the
    /// sidebar until it is moved.
    @Test func windowFollowsPaneContentThatChangesWhileOpen() async throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let loginItems = FakeLoginItems()
        let onboarding = OnboardingModel(permissions: FakePermissions(), loginItems: loginItems)
        let controller = SettingsWindowController.forTesting(store: store, onboarding: onboarding, aeroSpace: .fake(store: store, home: directory.url))
        controller.show()
        defer { controller.window.close() }
        let before = controller.window.frame

        // Make the error taller than the measured window, regardless of which settings pane is largest.
        let reason = Array(repeating: "The login item service refused the request.", count: Int(before.height / 10) + 1).joined(separator: "\n")
        loginItems.error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
        onboarding.addLoginItem()
        for _ in 0..<100 where controller.window.frame.height == before.height {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(controller.window.frame.height > before.height)
        #expect(abs(controller.window.frame.midY - before.midY) <= 1)
        #expect(controller.window.frame.width == before.width)
    }

    /// Waits up to 2 s until `isDone`: SwiftUI reports geometry after layout, and AppKit's synchronous layout pass can
    /// leave some panes reporting a preview's measurements until the next update. A window whose fields SwiftUI
    /// misjudged never gets there, so `again` changes the font and back, which measures them anew. Each time is
    /// reported as a known issue: were it to become common, the cause would be the app's.
    private static func wait(for controller: SettingsWindowController, until isDone: () -> Bool, again: () -> Void) async throws {
        let clock = ContinuousClock()
        for _ in 0..<3 {
            let deadline = clock.now.advanced(by: .seconds(2))
            while clock.now < deadline, !isDone() {
                try await Task.sleep(for: .milliseconds(10))
            }
            let panes = controller.tabs.tabViewItems.compactMap { $0.viewController?.view }
            guard !isDone(), panes.contains(where: { !misjudgedFields(in: $0).isEmpty }) else { return }
            withKnownIssue { Issue.record("SwiftUI misjudged the height of text fields; measuring again") }
            again()
        }
    }

    @Test func previewResizesWindowAndCancelRestoresIt() async throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        controller.show()
        defer { controller.window.close() }
        let before = controller.window.frame
        let panes = controller.paneSizes
        let list = controller.sidebarHeight

        controller.editor.draft.font.size = 26
        #expect(controller.window.frame.height > before.height)

        controller.editor.revert()
        try await Self.wait(for: controller) {
            controller.window.frame == before && controller.paneSizes == panes && controller.sidebarHeight == list
        } again: {
            controller.editor.draft.font.size = 26
            controller.editor.revert()
        }
        #expect(store.font == store.settings.font)
        #expect(controller.paneSizes == panes)
        #expect(controller.sidebarHeight == list)
        #expect(
            controller.window.frame == before,
            "panes \(panes) became \(controller.paneSizes); group list \(list) became \(controller.sidebarHeight)"
        )
    }

    /// Panes in a large font can need more room than the screen has. The window then takes the screen and its panes
    /// scroll above their Cancel and Save buttons, which must stay within reach; it returns to its size with the font.
    @Test func growsNoLargerThanItsScreen() async throws {
        _ = NSApplication.shared
        let screen = CGRect(x: 0, y: 40, width: 1400, height: 900)
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), sidebarScreenFrame: { screen })
        controller.show(.rules)
        defer { controller.window.close() }
        let before = controller.window.frame

        store.preview(font: SidebarSettings.Font(size: 32))

        #expect(controller.paneSizes.values.contains { $0.height > screen.height })
        #expect(controller.window.frame == screen)
        controller.window.contentView?.layoutSubtreeIfNeeded()
        let pane = controller.tabs.tabViewItems[SettingsGroup.rules.rawValue].viewController?.view
        #expect(try #require(pane).frame.height <= screen.height)

        store.preview(font: nil)
        try await Self.wait(for: controller) { controller.window.frame == before } again: {
            store.preview(font: SidebarSettings.Font(size: 32))
            store.preview(font: nil)
        }
        #expect(controller.window.frame == before)
    }

    /// A window the user moved near the bottom grows down from its top edge only as far as the screen goes.
    @Test func growingKeepsTheButtonsOnTheScreen() throws {
        _ = NSApplication.shared
        let screen = CGRect(x: 0, y: 40, width: 1600, height: 1000)
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url), sidebarScreenFrame: { screen })
        controller.show()
        defer { controller.window.close() }
        controller.window.setFrameOrigin(NSPoint(x: screen.minX + 10, y: screen.minY + 10))
        let height = controller.window.frame.height

        store.update { $0.font.size = 18 }

        #expect(controller.window.frame.height > height)
        #expect(controller.window.frame.minY == screen.minY)
    }

    /// Return saves and Escape cancels, as in any macOS dialog. The window gets the key equivalents, as from AppKit.
    @Test func returnSavesAndEscapeCancels() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))
        defer { controller.window.close() }
        func press(_ characters: String, keyCode: UInt16) throws -> Bool {
            controller.window.contentView?.layoutSubtreeIfNeeded()
            return controller.window.performKeyEquivalent(with: try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: controller.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            )))
        }

        controller.show(.history)
        controller.editor.draft.history.maxCount = 300
        #expect(try press("\u{1b}", keyCode: 53))
        #expect(!controller.window.isVisible)
        #expect(controller.editor.draft == store.settings && store.settings.history.maxCount == 200)

        controller.show(.history)
        controller.editor.draft.history.maxCount = 300
        #expect(try press("\r", keyCode: 36))
        #expect(!controller.window.isVisible)
        #expect(store.settings.history.maxCount == 300)
    }

    /// Settings minimized to the Dock is still open: opening it again brings it back with its edits.
    @Test func showingAMinimizedWindowKeepsItsDraft() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(
            store: store, aeroSpace: .fake(store: store, home: directory.url), panelType: MinimizablePanel.self
        )
        controller.show()
        defer { controller.window.close() }
        controller.editor.draft.sidebar.width = 420
        let window = try #require(controller.window as? MinimizablePanel)
        window.isInDock = true
        window.orderOut(nil)

        controller.show(.sidebar)

        #expect(!window.isInDock)
        #expect(window.isVisible)
        #expect(controller.editor.draft.sidebar.width == 420)
    }

    /// The app is never active, and AppKit shows tooltips in an inactive app only where a window asks for them.
    @Test func showsTooltipsAlthoughTheAppIsInactive() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let controller = SettingsWindowController.forTesting(store: store, aeroSpace: .fake(store: store, home: directory.url))

        #expect(controller.window.allowsToolTipsWhenApplicationIsInactive)
    }

    /// The open font panel follows a size typed in Settings, which its next pick would otherwise undo.
    @Test func fontPanelFollowsTheDraft() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        let panel = TestPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        let controller = SettingsWindowController.forTesting(
            store: store, aeroSpace: .fake(store: store, home: directory.url), fontChooser: FontChooser(panel: { panel })
        )
        controller.show(.appearance)
        defer { controller.window.close() }
        controller.chooseFont()

        controller.editor.draft.font.size = 19

        #expect(NSFontManager.shared.selectedFont?.pointSize == 19)
    }

    @Test func resizesWithFontSizeKeepingTopEdge() throws {
        _ = NSApplication.shared
        let directory = try TemporaryDirectory()
        let store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
        // Room for the largest pane at 26 pt below the window's top edge, on any machine.
        let controller = SettingsWindowController.forTesting(
            store: store, aeroSpace: .fake(store: store, home: directory.url),
            sidebarScreenFrame: { CGRect(x: -5000, y: -5000, width: 10000, height: 10000) }
        )
        let before = controller.window.frame

        store.update { $0.font.size = 26 }

        #expect(controller.window.frame.height > before.height)
        let width = SettingsMetrics.paneWidth * Typography(SidebarSettings.Font(size: 26)).scale
        #expect(abs(controller.tabs.view.frame.width - width) <= 1)
        #expect(controller.window.frame.maxY == before.maxY)
        #expect(controller.window.frame.minX == before.minX)
    }
}

/// A `TestPanel` that says it is in the Dock while a test says so, without going there.
final class MinimizablePanel: TestPanel {
    var isInDock = false

    override var isMiniaturized: Bool { isInDock }

    override func deminiaturize(_ sender: Any?) {
        isInDock = false
        orderFrontRegardless()
    }
}
