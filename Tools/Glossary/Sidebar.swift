import AppKit
@testable import SidebarKit
import SwiftUI

/// The sidebar on a stage: the app's own controller, model and settings, fed made-up notifications.
@MainActor
final class SidebarRig {
    let model: SidebarModel
    let controller: SidebarPanelController
    let settings: SettingsStore
    let stage: Stage
    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }
    private let clock = Clock(Fixtures.now)

    var panel: NSPanel { controller.panel }

    /// - Parameters:
    ///   - strip: Where the sidebar sits, measured from the stage's top left corner. It may reach past the stage, to
    ///     leave out what is not the subject.
    ///   - prepare: Changes the model before the sidebar shows.
    init(
        on stage: Stage, strip: CGRect, cards: [SidebarNotification], settings values: SidebarSettings = SidebarSettings(),
        invalidSettings: String? = nil, prepare: @MainActor (SidebarModel) -> Void = { _ in }
    ) throws {
        self.stage = stage
        var values = values
        values.sidebar.width = Int(strip.width)
        settings = try SettingsStore.scene(values, invalid: invalidSettings)
        model = SidebarModel(
            performer: IdlePerformer(), store: MemoryStore(notifications: cards), history: values.history, rules: values.rules,
            now: { [clock] in clock.now }
        )
        model.interception = .active
        prepare(model)
        let screen = stage.onScreen(CGRect(origin: .zero, size: stage.size))
        let visible = stage.onScreen(strip)
        controller = SidebarPanelController(
            model: model, settings: settings, targetVisibleFrame: { visible }, targetScreenFrame: { screen },
            notificationCenter: NotificationCenter(), workspaceCenter: NotificationCenter(), panelType: ScenePanel.self,
            // Escape stays with the Mac's own apps; the blackout only says that it has the key.
            escapeKey: EscapeKey { _ in NSObject() }, openSettings: { _ in }, setUp: { _, _ in }
        )
        controller.pin()
        if settings.background.isVisible { stage.addBehind(controller.background.window) }
        stage.add(controller.panel)
        stage.owned.append(self)
    }

    /// Lets the interval of the rule that interrupts pass.
    func interrupt() {
        clock.now += 3600
        model.advanceAnnoyance()
        if model.annoyance.blocking { stage.add(controller.annoyancePanel.panel) }
    }

    func hover(_ point: CGPoint) { stage.hover(point, in: panel) }

    /// Scrolls the list to `offset` from its top.
    func scroll(to offset: CGFloat) async throws {
        guard let scroll = panel.contentView?.descendant(NSScrollView.self) else { throw SceneError("the sidebar has no list") }
        // In steps, as a user does: the list makes its cards as they come into view.
        for step in 1...10 {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: (offset * CGFloat(step) / 10).rounded()))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    /// Types into the reply field that is open on a card.
    func type(_ text: String) throws {
        guard let field = panel.contentView?.descendant(NSTextField.self) else { throw SceneError("no reply field is open") }
        guard let editor = field.currentEditor() as? NSTextView else { throw SceneError("the reply field has no keyboard focus") }
        editor.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        // A blinking caret never lets the picture settle.
        editor.insertionPointColor = .clear
    }
}

/// Keeps the frame a scene gives it, which may reach past the display.
final class ScenePanel: SidebarPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension NSView {
    /// The first view of a type under this one.
    func descendant<View: NSView>(_ type: View.Type) -> View? {
        for view in subviews {
            if let found = view as? View ?? view.descendant(type) { return found }
        }
        return nil
    }
}

/// The scenes' home folder. The program runs with it as the user's own, so that a path in Settings reads as it does for
/// anyone.
enum SceneHome {
    static let url = FileManager.default.homeDirectoryForCurrentUser

    static func write(_ text: String, to path: String) throws -> URL {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}

extension SettingsStore {
    static func scene(_ settings: SidebarSettings, invalid: String? = nil) throws -> SettingsStore {
        let file = SettingsFile(home: SceneHome.url, environment: [:])
        try file.save(settings)
        let store = SettingsStore(file: file)
        if let invalid {
            _ = try SceneHome.write(invalid, to: ".config/aerospace-sidebar/config.toml")
            store.reload()
        }
        return store
    }
}

/// Settings on a stage, with permissions, AeroSpace config and app switches that exist only in the scene.
@MainActor
final class SettingsRig {
    let window: SettingsWindowController
    let store: SettingsStore

    init(on stage: Stage, group: SettingsGroup, settings: SidebarSettings = SidebarSettings(), aeroSpaceWidth: Int = 300) throws {
        store = try SettingsStore.scene(settings)
        let config = Fixtures.aeroSpaceConfig.replacingOccurrences(of: "305", with: "\(aeroSpaceWidth + 5)")
        _ = try SceneHome.write(config, to: ".config/aerospace/aerospace.toml")
        let switchedOff = ["com.apple.podcasts", "com.apple.Notes"]
        let preferences = SceneHome.url.appendingPathComponent("usernoted.plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["apps": switchedOff.map { ["bundle-id": $0, "flags": 0] as [String: Any] }], format: .binary, options: 0
        ).write(to: preferences)
        let received = Fixtures.everyday + Fixtures.many.suffix(8) + [
            Fixtures.native(source: "Podcasts", app: "com.apple.podcasts", title: "New episode", body: ""),
            Fixtures.native(source: "Notes", app: "com.apple.Notes", title: "Shared note edited", body: ""),
        ]
        let store = store
        let screen = stage.onScreen(CGRect(origin: .zero, size: stage.size))
        window = SettingsWindowController(
            store: store,
            onboarding: OnboardingModel(permissions: FixedPermissions(granted: [.accessibility]), loginItems: FixedLoginItem()),
            appNotifications: AppNotificationsModel(preferences: NotificationPreferences(url: preferences), switcher: IdleSwitch()) { received },
            aeroSpace: AeroSpaceSync(
                setup: AeroSpaceSetup(home: SceneHome.url, environment: [:], cli: IdleAeroSpace(), isAeroSpaceRunning: { false }),
                sidebar: { store.settings.sidebar }, copy: { _ in }
            ),
            fontChooser: FontChooser(), workspaceCenter: NotificationCenter(), sidebarScreenFrame: { screen },
            history: { received }, reveal: { _ in }, terminate: { _ in }
        )
        window.show(group)
        // No field has the keyboard, so no caret blinks.
        window.window.makeFirstResponder(nil)
        stage.add(window.window)
        stage.owned.append(self)
    }
}
