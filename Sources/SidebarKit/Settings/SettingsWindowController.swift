import AppKit
import SwiftUI

/// Owns the Settings window: a sidebar listing the groups (`SettingsGroup`) beside the selected group's
/// pane. The panes sit in a tab view controller without tabs, which switches between them.
///
/// The app never activates (its sidebar is a non-activating panel), and since macOS 14
/// `NSApp.activate()` from a background app is only a request the system may decline. Switching
/// the activation policy to `.regular` while Settings is open would make AeroSpace re-classify the
/// sidebar panel as a window. Settings is therefore a non-activating panel too: it orders itself
/// in front and takes keyboard focus without activating the app.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    public let window: NSPanel
    public let tabs = NSTabViewController()
    let navigation = SettingsNavigation()
    private let split = NSSplitViewController()
    private let detail = BelowTitleBarController()
    /// What the group list needs to show every group, as `SettingsSidebar` last reported it.
    private(set) var sidebarHeight: CGFloat = 0
    let editor: SettingsEditor
    private let store: SettingsStore
    private let onboarding: OnboardingModel
    private let appNotifications: AppNotificationsModel
    private let aeroSpace: AeroSpaceSync
    private let fontChooser: FontChooser
    /// Steps behind System Settings while it is in front.
    let follower: SystemSettingsFollower
    /// Visible frame of the screen the sidebar is on.
    private let sidebarScreenFrame: @MainActor () -> CGRect?
    /// What each pane needs to show all of its content, as it last reported it.
    private(set) var paneSizes: [SettingsGroup: CGSize] = [:]
    /// Set by opening the window until `sizeWindow` can center it: panes report their sizes after the
    /// event that opens it.
    private var centersOnNextSize = false
    private var sizeUpdateScheduled = false
    /// Where `sizeWindow` last centered the window. While the window is still there, size changes keep it
    /// centered; once moved, it keeps its top edge instead.
    private var centeredFrame: NSRect?
    /// Above the sidebar, which would otherwise cover the part of Settings over its strip.
    static let level = NSWindow.Level(rawValue: SidebarPanelController.level.rawValue + 1)
    /// A window size larger than the title bar and sidebar, for measuring them.
    private static let measuringSize = NSSize(width: 800, height: 600)

    /// - Parameters:
    ///   - appNotifications: The apps whose notifications are switched off, which Settings › Notifications lists.
    ///   - history: Every notification received lately (`SidebarModel.received`), which Settings › Rules tests
    ///     rules against.
    ///   - reveal: Shows a file in Finder.
    ///   - terminate: Called with `nil` when the user quits from Settings.
    public convenience init(
        store: SettingsStore,
        onboarding: OnboardingModel,
        appNotifications: AppNotificationsModel,
        aeroSpace: AeroSpaceSync,
        history: @escaping @MainActor () -> [SidebarNotification],
        reveal: @escaping (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
        terminate: @escaping @MainActor (Any?) -> Void = NSApplication.shared.terminate
    ) {
        self.init(
            store: store, onboarding: onboarding, appNotifications: appNotifications, aeroSpace: aeroSpace, fontChooser: FontChooser(),
            workspaceCenter: NSWorkspace.shared.notificationCenter, history: history, reveal: reveal, terminate: terminate
        )
    }

    /// - Parameter panelType: The window's class. Tests pass one that never takes keyboard focus: a titled
    ///   panel becomes key when it is ordered in, which moves the user's keyboard focus to the test process.
    init(
        store: SettingsStore,
        onboarding: OnboardingModel,
        appNotifications: AppNotificationsModel,
        aeroSpace: AeroSpaceSync,
        fontChooser: FontChooser,
        workspaceCenter: NotificationCenter,
        sidebarScreenFrame: @escaping @MainActor () -> CGRect? = SidebarPanelController.primaryScreenVisibleFrame,
        panelType: NSPanel.Type = NSPanel.self,
        history: @escaping @MainActor () -> [SidebarNotification] = { [] },
        reveal: @escaping (URL) -> Void,
        terminate: @escaping @MainActor (Any?) -> Void = NSApplication.shared.terminate
    ) {
        self.store = store
        self.onboarding = onboarding
        self.appNotifications = appNotifications
        self.aeroSpace = aeroSpace
        self.fontChooser = fontChooser
        self.sidebarScreenFrame = sidebarScreenFrame
        editor = SettingsEditor(store: store)
        window = panelType.init(
            contentRect: .zero,
            // The sidebar runs the full height of the window, under the title bar.
            styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // Settings stays above other apps' windows and the sidebar until it is closed, except System Settings,
        // where the Permissions steps send the user.
        follower = SystemSettingsFollower(window: window, level: Self.level, workspaceCenter: workspaceCenter)
        super.init()

        let close: () -> Void = { [weak self] in
            self?.window.orderOut(nil)
            self?.fontChooser.close()
            self.map { SettingsColorWell.closePanel(of: $0.window) }
        }
        let chooseFont: () -> Void = { [weak self] in self?.chooseFont() }
        tabs.tabStyle = .unspecified
        tabs.transitionOptions = []
        for group in SettingsGroup.allCases {
            let pane = switch group {
            case .general: pane(group, GeneralPane(store: store, reveal: reveal, quit: { terminate(nil) }))
            case .appearance: pane(group, AppearancePane(editor: editor, chooseFont: chooseFont, sidebarSide: { [store] in store.settings.sidebar.side }, close: close))
            case .sidebar: pane(group, SidebarPane(editor: editor, aeroSpace: aeroSpace, reveal: reveal, close: close))
            case .permissions: pane(group, PermissionsPane(onboarding: onboarding))
            case .notifications: pane(group, NotificationsPane(editor: editor, appNotifications: appNotifications, close: close))
            case .rules: pane(group, RulesPane(editor: editor, history: history, close: close))
            case .history: pane(group, HistoryPane(editor: editor, close: close))
            }
            // The tab view item takes its label from the title.
            pane.title = group.title
            tabs.addTabViewItem(NSTabViewItem(viewController: pane))
        }
        navigation.onSelect = { [weak self] in self?.select($0) }

        let sidebar = SettingsSidebar(navigation: navigation) { [weak self] height in
            self?.sidebarHeight = height
            self?.scheduleWindowSize()
        }
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: sidebar.typography(store)))
        sidebarItem.canCollapse = false
        split.addSplitViewItem(sidebarItem)
        detail.addChild(tabs)
        split.addSplitViewItem(NSSplitViewItem(viewController: detail))

        // The selected group in the sidebar names the shown pane; the title, kept for VoiceOver and the
        // window list, is not drawn.
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        // The split view still draws a title bar background with a separator line over the panes.
        window.titlebarAppearsTransparent = true
        window.contentViewController = split
        // The window takes the split view's size, which is empty until the panes report theirs. `sizeWindow`
        // measures the title bar and sidebar around them, which takes a window larger than those.
        window.setContentSize(Self.measuringSize)
        select(navigation.selection)
        window.isReleasedWhenClosed = false
        // Panels hide when their app deactivates by default; this app is never active.
        window.hidesOnDeactivate = false
        // For the same reason AppKit would show no tooltip in it.
        window.allowsToolTipsWhenApplicationIsInactive = true
        window.delegate = self
        sizePanes()
        // Text sizes follow the font, previewed or saved, so the panes grow and shrink with it.
        store.observeFont { [weak self] font in
            self?.sizePanes()
            self?.fontChooser.follow(font)
        }
    }

    /// Opens on `group`, centered on the sidebar's screen with a fresh draft and status. An open window only
    /// switches to `group`, keeping its place and the edits not saved yet.
    public func show(_ group: SettingsGroup = .general) {
        onboarding.refresh()
        aeroSpace.refresh()
        navigation.selection = group
        if window.isMiniaturized {
            // In the Dock it counts as not visible, but it is still open, with its edits.
            window.deminiaturize(nil)
        } else if !window.isVisible {
            editor.revert()
            onboarding.clearMessage()
            centersOnNextSize = true
            sizeWindow()
            // Until the panes report their sizes, center the window at the size it has.
            if centersOnNextSize, let origin = originOnSidebarScreen(for: window.frame.size) {
                window.setFrameOrigin(origin)
            }
        }
        window.orderFrontRegardless()
        window.makeKey()
    }

    /// Closing the window discards unsaved edits, like Cancel.
    public func windowWillClose(_ notification: Notification) {
        editor.revert()
        fontChooser.close()
        SettingsColorWell.closePanel(of: window)
    }

    /// Fonts picked in the font panel go into the draft, like any other edit.
    func chooseFont() {
        // The saved side is where the sidebar is; an unsaved one is not applied yet.
        fontChooser.choose(editor.draft.font, beside: window, awayFrom: store.settings.sidebar.side) { [editor] in
            editor.draft.font = $0
        }
    }

    /// The origin that centers a window of `size` on the sidebar's screen, where the gear button that opens
    /// it is. `NSWindow.center()` would pick the screen with keyboard focus, which an app that never
    /// activates does not control, so the window could open on any display.
    private func originOnSidebarScreen(for size: NSSize) -> NSPoint? {
        guard let visibleFrame = sidebarScreenFrame() else { return nil }
        return NSPoint(x: (visibleFrame.midX - size.width / 2).rounded(), y: (visibleFrame.midY - size.height / 2).rounded())
    }

    /// Shows `group`'s pane and names the window after it, for VoiceOver and the window list.
    private func select(_ group: SettingsGroup) {
        tabs.selectedTabViewItemIndex = group.rawValue
        window.title = group.title
    }

    /// Lays out every pane, shown or not, so each reports its size for the current font.
    private func sizePanes() {
        // A layout pass applies pending SwiftUI updates, such as a font change, so the sizes are current.
        tabs.tabViewItems.forEach { $0.viewController?.view.layoutSubtreeIfNeeded() }
        sizeWindow()
    }

    /// Geometry reports arrive during SwiftUI rendering. Measuring and resizing synchronously there
    /// reenters hosting-view layout and can make split-view safe-area constraints cycle indefinitely.
    private func scheduleWindowSize() {
        guard !sizeUpdateScheduled else { return }
        sizeUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.sizeUpdateScheduled = false
            self.sizeWindow()
        }
    }

    /// Fits the window to the largest pane and the group list, keeping its top edge in place, so switching
    /// groups does not resize it. It grows no larger than the sidebar's screen, which large fonts would exceed:
    /// the panes then scroll above their Cancel and Save buttons (`SettingsPage`).
    private func sizeWindow() {
        // Panes report their sizes as they load, before the window has its content, and in the running app
        // after the event that created it. Sizing from some of them, or before the split view has laid out
        // its items, measures a degenerate window and moves it off its screen.
        guard window.contentViewController != nil, paneSizes.count == SettingsGroup.allCases.count else { return }
        let pane = NSSize(width: paneSizes.values.map(\.width).max() ?? 0, height: paneSizes.values.map(\.height).max() ?? 0)
        let sidebarItem = split.splitViewItems[0]
        let sidebarWidth = (SettingsMetrics.sidebarWidth * Typography(store.font).scale).rounded()
        if sidebarItem.minimumThickness != sidebarWidth { sidebarItem.minimumThickness = sidebarWidth }
        if sidebarItem.maximumThickness != sidebarWidth { sidebarItem.maximumThickness = sidebarWidth }
        // What the window adds around the panes (title bar, sidebar) and around the group list
        // (the sidebar's margins), measured because the sidebar's margins differ between macOS versions.
        window.contentView?.layoutSubtreeIfNeeded()
        let paneArea = detail.view.safeAreaRect.size
        let sidebarArea = sidebarItem.viewController.view.frame.height
        guard paneArea.width > 0, paneArea.height > 0, sidebarArea > 0 else { return }
        let screen = sidebarScreenFrame()
        let width = min(window.frame.width - paneArea.width + pane.width, screen?.width ?? .infinity)
        let height = min(
            max(window.frame.height - paneArea.height + pane.height, window.frame.height - sidebarArea + sidebarHeight),
            screen?.height ?? .infinity
        )
        var frame = NSRect(x: window.frame.minX, y: window.frame.maxY - height, width: width, height: height)
        let centers = centersOnNextSize || window.frame == centeredFrame
        if centers, let origin = originOnSidebarScreen(for: frame.size) {
            frame.origin = origin
        } else if let screen, frame.intersects(screen) {
            // Growing down from its top edge must not push the buttons off the screen.
            frame.origin.y = max(frame.minY, screen.minY)
        }
        centersOnNextSize = false
        if window.frame != frame { window.setFrame(frame, display: true) }
        centeredFrame = centers ? window.frame : nil
    }

    /// A pane in the configured font that reports the size it needs. Hosting controllers report no sizes of
    /// their own: they update `preferredContentSize` without telling a parent that is not a window.
    private func pane(_ group: SettingsGroup, _ view: some View) -> NSViewController {
        let reportSize = EnvironmentFunction { [weak self] (size: CGSize) in
            self?.paneSizes[group] = size
            self?.scheduleWindowSize()
        }
        let controller = NSHostingController(rootView: SettingsPaneHost(pane: view, store: store, reportSize: reportSize))
        // Every pane fills the window; constraints from its own size would fight the window's.
        controller.sizingOptions = []
        // At no size, its scroll view lays the grid out without its margins, and the pane reports too little height.
        controller.view.frame.size = NSSize(width: SettingsMetrics.paneWidth, height: SettingsMetrics.paneWidth)
        return controller
    }
}

/// Lays out its first child's view in its safe area, below the title bar of a window whose content runs
/// under it. A hosting view under the title bar would include its height in its preferred size and adjust
/// it on every layout pass; AppKit gives up on such a window with an exception.
final class BelowTitleBarController: NSViewController {
    // Frames rather than constraints: constraints would also tie the window's size to the shown pane's.
    override func loadView() {
        view = NSView()
        view.addSubview(children[0].view)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        children[0].view.frame = view.safeAreaRect
    }
}

/// A pane's root view: the pane in the configured font, reporting the size it needs. A named root type
/// keeps the hosting controller's Objective-C class name resolvable; with an environment closure in its
/// generic arguments `NSStringFromClass` returns nil, and `NSTabViewItem` throws looking up an image by it.
struct SettingsPaneHost<Pane: View>: View {
    let pane: Pane
    let store: SettingsStore
    let reportSize: EnvironmentFunction<CGSize, Void>

    var body: some View {
        pane
            .typography(store)
            .environment(\.reportPaneSize, reportSize)
    }
}

