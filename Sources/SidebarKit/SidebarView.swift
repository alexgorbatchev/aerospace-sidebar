import PermissionFlow
import SidebarProtocol
import SwiftUI

/// Root content of the sidebar panel.
struct SidebarView: View {
    let model: SidebarModel
    /// The screen edge the sidebar is pinned to; the top buttons and the scroll indicator align to it.
    let side: SidebarSettings.Sidebar.Side
    /// Why `config.toml` did not load (`SettingsStore.loadProblem`): the sidebar may sit on the default strip
    /// with the default rules, and Settings is the only other place that says so.
    var settingsProblem: String?
    /// Shows the Settings window on a group.
    let openSettings: (SettingsGroup) -> Void
    /// Starts granting a permission from the clicked button's frame on screen.
    let setUp: (PermissionFlowPane, CGRect?) -> Void

    nonisolated static let margin: CGFloat = 16
    /// The panel starts right under the menu bar, which already leaves room above the notes and cards.
    static let topMargin: CGFloat = 2
    /// Room under the buttons at the bottom of the screen.
    static let bottomMargin: CGFloat = 8
    static let motion: Animation = .snappy

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.typography) private var typography
    @Environment(\.pointerIsOnSidebar) private var pointerIsOnSidebar
    @State private var scrollPosition = ScrollPosition(edge: .top)
    /// The list's scroll geometry, which changes on every frame of a scroll. Only the views drawn from it read it, so
    /// a scroll does not evaluate this body, and with it every visible card's, on every frame.
    @State private var listScroll = ListScroll()
    @State private var scrollPhase = ScrollPhase.idle
    @State private var isComposing = false
    @State private var arrivalScroll = ArrivalScroll()
    @State private var isRevealed = false
    @State private var hoveredID: SidebarNotification.ID?
    /// PermissionFlow's drag panel flies from the clicked Set Up… button to System Settings.
    @State private var accessibilityAnchor = ScreenFrameAnchor()
    @State private var fullDiskAccessAnchor = ScreenFrameAnchor()

    var body: some View {
        VStack(alignment: screenEdge, spacing: 6) {
            // Everything but the scroll view grows out of its corner on the screen edge (`SidebarReveal`).
            notes
                .modifier(RevealEffect(reveal: reveal))
            list
            controls
                .modifier(RevealEffect(reveal: reveal, edge: .bottom))
        }
        .padding(.top, Self.topMargin)
        .padding(.bottom, Self.bottomMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Above the list and outside its edge fade, so a tooltip is never cut off.
        .sidebarTooltips()
        .opacity(reveal.opacity)
        .onAppear { withAnimation(Self.motion) { isRevealed = true } }
        // With Reduce Motion an arrival's jump goes again once the cards are in place (`ArrivalScroll.scroll`).
        .transaction(value: model.notifications) { transaction in
            let change = arrivalScroll.layoutWillMove()
            transaction.addAnimationCompletion(criteria: .removed) {
                if let step = arrivalScroll.layoutMoved(change, isUsingList: { activity.isUsingList }) { scroll(by: step) }
            }
        }
        // Changes arrive from the model, outside any view action, so the view animates them itself.
        .animation(Self.motion, value: model.notifications)
        .animation(Self.motion, value: model.interception)
        .animation(Self.motion, value: asksForFullDiskAccess)
        .animation(Self.motion, value: settingsProblem)
        .animation(Self.motion, value: model.appNotificationsProblem)
        .animation(Self.motion, value: model.actionProblem)
        .animation(Self.motion, value: model.aeroSpaceProblem)
        .animation(Self.motion, value: model.unavailableChoices)
    }

    /// What the sidebar needs or has to say, above the list.
    @ViewBuilder private var notes: some View {
            if let message = statusMessage {
                StatusNote(text: message) {
                    if model.interception == .needsAccessibility {
                        Button("Set Up…", font: typography.font(.body)) { setUp(.accessibility, accessibilityAnchor.screenFrame) }
                            .screenFrameAnchor(accessibilityAnchor)
                            .accessibilityLabel("Set Up Accessibility")
                    }
                }
            }
            if let settingsProblem {
                StatusNote(text: settingsProblem) {
                    // General shows the file with Show in Finder; any group with Save replaces it.
                    Button("Settings…", font: typography.font(.body)) { openSettings(.general) }
                        .accessibilityLabel("Open Settings")
                }
            }
            if let problem = model.appNotificationsProblem {
                StatusNote(text: problem) {
                    Button("Dismiss", font: typography.font(.body)) { model.dismissAppNotificationsProblem() }
                }
            }
            if let problem = model.actionProblem {
                StatusNote(text: problem) {
                    Button("Dismiss", font: typography.font(.body)) { model.dismissActionProblem() }
                }
            }
            if model.aeroSpaceProblem != nil {
                // Settings › Sidebar says what went wrong and offers the steps that repair it.
                StatusNote(text: Self.aeroSpaceNote) {
                    HStack(spacing: 6) {
                        Button("Settings…", font: typography.font(.body)) { openSettings(.sidebar) }
                            .accessibilityLabel("Open Sidebar Settings")
                        Button("Dismiss", font: typography.font(.body)) { model.aeroSpaceProblem = nil }
                    }
                }
            }
            if asksForFullDiskAccess {
                StatusNote(text: Self.fullDiskAccessNote) {
                    HStack(spacing: 6) {
                        Button("Set Up…", font: typography.font(.body)) { setUp(.fullDiskAccess, fullDiskAccessAnchor.screenFrame) }
                            .screenFrameAnchor(fullDiskAccessAnchor)
                            .accessibilityLabel("Set Up Full Disk Access")
                        Button("Dismiss", font: typography.font(.body)) { model.dismissFullDiskAccessNote() }
                    }
                }
            }
    }

    /// The cards. The list spans the full width so the scroll indicator sits in the margin on the sidebar's screen edge.
    private var list: some View {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(model.notifications, id: \.viewIdentity) { notification in
                        NotificationCard(
                            notification: notification, model: model,
                            isHovered: hoveredID == notification.id,
                            hover: { hoveredID = Self.hoveredID(hoveredID, card: notification.id, hovering: $0) }
                        )
                        .phaseAnimator([0.0, -5, 5, -5, 5, 0], trigger: model.annoyance.active?.id == notification.id ? model.annoyance.jiggle : 0) { card, offset in
                            card.offset(x: reduceMotion ? 0 : offset)
                        } animation: { _ in .easeInOut(duration: 0.09) }
                        .transition(cardTransition)
                        // Later cards draw above earlier ones, so when a card is removed the card
                        // sliding up into its place covers it while it fades out.
                        .zIndex(notification.drawingOrder)
                        // Where the card sits, for scrolling it into view when it arrives: outside the transition,
                        // which still holds an arriving card above its place as it reports its first frame. The
                        // scroll waits a turn of the main actor: the list scrolls to a card by identity during the
                        // layout that lays the card out, and an offset set then is lost (measured on macOS 26.6).
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(ArrivalScroll.space)) }) { frame in
                            let identity = notification.viewIdentity
                            guard let offset = arrivalScroll.laidOut(identity, at: frame, isUsingList: { activity.isUsingList }) else { return }
                            Task { @MainActor in scroll(by: .offset(offset)) }
                        }
                        .onDisappear { arrivalScroll.disappeared(notification.viewIdentity) }
                    }
                }
                // Room for the first card's dismiss button, which overhangs its top edge.
                .padding(.top, NotificationCard.dismissOverhang)
                .padding(.horizontal, Self.margin)
                .coordinateSpace(.named(ArrivalScroll.space))
                // Inside the scroll view: AppKit's scroll view, scaled, moves its own scroll position while the scale
                // animates, and left the list scrolled down past the first card (measured on macOS 26.6).
                .modifier(RevealEffect(reveal: reveal))
            }
            // The list runs to the screen edge; scrolled to the end, the last card keeps a margin under it.
            .contentMargins(.bottom, Self.margin, for: .scrollContent)
            .scrollIndicators(.never)
            .scrollPosition($scrollPosition)
            .onChange(of: model.annoyance.jiggle) { _, _ in
                guard !activity.isUsingList,
                      let card = model.notifications.first(where: { $0.id == model.annoyance.active?.id }) else { return }
                scrollPosition.scrollTo(id: card.viewIdentity, anchor: .center)
            }
            // Notifications arriving while the user is elsewhere scroll into view. `scrollPosition` finds a card by
            // its `ForEach` identity; `scrollTargetLayout()` would also hold the top edge at the first card's top,
            // hiding the room above it for its dismiss button.
            .onChange(of: model.arrivals) { old, new in
                let step = arrivalScroll.arrived(
                    on: new.cards(after: old.count), in: model.notifications, offset: listScroll.metrics.offset, isUsingList: activity.isUsingList
                )
                if let step { scroll(by: step) }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { arrivalScroll.visibleHeight = $0 }
            .onScrollGeometryChange(for: ScrollMetrics.self, of: ScrollMetrics.init) { listScroll.metrics = $1 }
            .onScrollPhaseChange {
                scrollPhase = $1
                if $1.isUserScrolling { arrivalScroll.cancel() }
            }
            .onPreferenceChange(ComposingReplyKey.self) { isComposing = $0 }
            .mask { ListEdgeFade(scroll: listScroll) }
            .overlay(alignment: Alignment(horizontal: screenEdge, vertical: .center)) {
                ListScrollIndicator(scroll: listScroll, isScrolling: scrollPhase.isScrolling) { scrollPosition.scrollTo(y: $0) }
            }
            .overlay {
                if model.notifications.isEmpty {
                    Text("No notifications")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .floatingShadow()
                        .modifier(RevealEffect(reveal: reveal))
                }
            }
    }

    /// The sidebar's screen edge, where the top buttons and the scroll indicator sit.
    var screenEdge: HorizontalAlignment { side == .left ? .leading : .trailing }

    private var reveal: SidebarReveal {
        SidebarReveal(isRevealed: isRevealed, side: side, reduceMotion: reduceMotion)
    }

    /// What the user is doing in the sidebar, which an arriving notification leaves alone.
    private var activity: SidebarActivity {
        SidebarActivity(pointerIsOn: pointerIsOnSidebar(), scrollPhase: scrollPhase, isComposing: isComposing)
    }

    /// Scrolls the list to show an arriving card (`ArrivalScroll`).
    private func scroll(by step: ArrivalScroll.Step) {
        arrivalScroll.scroll($scrollPosition, by: step, reduceMotion: reduceMotion)
    }

    /// Settings and Clear All as small round icon buttons in the bottom corner on the sidebar's screen edge, Clear
    /// All outermost: Settings, then Clear All from left to right on a right-hand sidebar. Their labels open away
    /// from that edge, so the icon under the pointer stays put.
    private var controls: some View {
        let expandsToward: HorizontalEdge = side == .left ? .trailing : .leading
        let clearAll = ExpandingIconButton("Clear All", systemImage: "xmark", expandsToward: expandsToward, action: model.clear)
            .disabled(model.notifications.isEmpty)
        let settings = ExpandingIconButton("Settings", systemImage: "gearshape", expandsToward: expandsToward) { openSettings(.general) }
            .keyboardShortcut(",", modifiers: .command)
        return HStack(spacing: 4) {
            if side == .left {
                clearAll
                settings
            } else {
                settings
                clearAll
            }
        }
        .padding(.horizontal, Self.margin)
    }

    /// The card under the pointer after `card` reports entering or leaving. Entering the next card
    /// can be reported before leaving the previous one, so leaving only clears the card that left.
    static func hoveredID(
        _ current: SidebarNotification.ID?,
        card: SidebarNotification.ID,
        hovering: Bool
    ) -> SidebarNotification.ID? {
        if hovering { return card }
        return current == card ? nil : current
    }

    /// New cards drop in from above; removed ones fade and shrink in place, since removal also covers
    /// expiry and restacking, not only dismissal. With Reduce Motion cards only fade.
    private var cardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: .top).combined(with: .opacity),
            removal: .scale(scale: 0.95, anchor: .top).combined(with: .opacity)
        )
    }

    static let aeroSpaceNote = "AeroSpace could not reserve this strip, so windows can sit under the sidebar."
    static let fullDiskAccessNote = "Grant Full Disk Access to also list notifications that showed no banner."

    /// Full Disk Access is optional, so the note asking for it can be dismissed for good.
    private var asksForFullDiskAccess: Bool {
        model.database == .needsFullDiskAccess && !model.fullDiskAccessNoteDismissed
    }

    private var statusMessage: String? {
        switch model.interception {
        case .starting, .active, .stopped: nil
        case .disabled: "macOS notifications are left to macOS (see Settings)."
        case .needsAccessibility: "Grant Accessibility access to show macOS notifications here."
        case .notificationCenterUnavailable: "macOS notifications cannot be read right now."
        }
    }
}

/// Grows a part of the sidebar out of its corner on the screen edge as the sidebar first appears
/// (`SidebarReveal`): the top corner, or the bottom one for the buttons that sit there. Each part scales on its
/// own, never the list's scroll view.
struct RevealEffect: ViewModifier {
    let reveal: SidebarReveal
    var edge: VerticalEdge = .top

    func body(content: Content) -> some View {
        content.scaleEffect(reveal.scale, anchor: anchor)
    }

    var anchor: UnitPoint {
        guard edge == .bottom else { return reveal.anchor }
        return UnitPoint(x: reveal.anchor.x, y: 1)
    }
}

/// How the sidebar's content looks before and after it first appears: it grows out of its top corner on the
/// screen edge, where the top buttons sit, or with Reduce Motion only fades in.
struct SidebarReveal: Equatable {
    let scale: CGFloat
    let opacity: Double
    let anchor: UnitPoint

    /// Too small to see, but not zero: AppKit inverts the content's transform and asserts on a zero scale.
    static let collapsedScale: CGFloat = 0.01

    init(isRevealed: Bool, side: SidebarSettings.Sidebar.Side, reduceMotion: Bool) {
        scale = isRevealed || reduceMotion ? 1 : Self.collapsedScale
        opacity = isRevealed || !reduceMotion ? 1 : 0
        anchor = side == .left ? .topLeading : .topTrailing
    }
}

/// A note above the list, such as what the sidebar needs to work, with buttons that act on it.
private struct StatusNote<Actions: View>: View {
    let text: String
    @ViewBuilder let actions: () -> Actions

    @Environment(\.typography) private var typography

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(typography.font(.callout))
                .foregroundStyle(.secondary)
            actions()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The panel is transparent, so text outside cards gets the cards' material.
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: NotificationCard.cornerRadius))
        .floatingShadow()
        .padding(.horizontal, SidebarView.margin)
        .transition(.opacity)
    }
}

/// The list's scroll geometry (`ScrollMetrics`), observed by the views drawn from it alone (`ListEdgeFade`,
/// `ListScrollIndicator`).
@MainActor
@Observable
final class ListScroll {
    var metrics = ScrollMetrics()
}

/// `EdgeFadeMask` for the list as it is scrolled.
struct ListEdgeFade: View {
    let scroll: ListScroll

    var body: some View {
        EdgeFadeMask(fadesTop: scroll.metrics.hasContentAbove, fadesBottom: scroll.metrics.hasContentBelow)
    }
}

/// The list's `ScrollIndicator` while it scrolls at all.
struct ListScrollIndicator: View {
    let scroll: ListScroll
    let isScrolling: Bool
    /// Scrolls the list to an offset from the top.
    let scrollTo: (CGFloat) -> Void

    var body: some View {
        if scroll.metrics.isScrollable {
            ScrollIndicator(metrics: scroll.metrics, isScrolling: isScrolling, scrollTo: scrollTo)
        }
    }
}

/// Opaque except for its top and bottom `height` points, which fade out while cards are hidden past that
/// edge, so cards cut off by the edge fade instead of ending abruptly.
struct EdgeFadeMask: View {
    let fadesTop: Bool
    let fadesBottom: Bool

    nonisolated static let height: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            Self.edge(fading: fadesTop, toward: .top)
            Color.black
            Self.edge(fading: fadesBottom, toward: .bottom)
        }
        .animation(.easeOut(duration: 0.2), value: fadesTop)
        .animation(.easeOut(duration: 0.2), value: fadesBottom)
    }

    /// Opaque on the inner side, transparent at `edge` while `fading`.
    private static func edge(fading: Bool, toward edge: UnitPoint) -> some View {
        LinearGradient(colors: [.black, .black.opacity(fading ? 0 : 1)], startPoint: edge == .top ? .bottom : .top, endPoint: edge)
            .frame(height: height)
    }
}

extension View {
    /// Lifts a card or button off whatever is behind the transparent panel. The shadow is cast by the
    /// composited view, so text inside it casts none of its own. Not for AppKit controls such as push
    /// buttons: the composited glass bezel has nothing behind it to blend with and turns black.
    func floatingShadow(isShown: Bool = true) -> some View {
        compositingGroup().shadow(color: .black.opacity(isShown ? 0.5 : 0), radius: 5, y: 2)
    }
}

extension SidebarNotification {
    struct ViewIdentity: Hashable {
        let id: UUID
        let occurrences: Int
    }

    /// A restacked notification gets a new card rather than moving the old one across the list: the
    /// old copy fades out where it was and the stack drops in at its new position.
    var viewIdentity: ViewIdentity { ViewIdentity(id: id, occurrences: occurrences) }

    /// Grows down the list, which is sorted by severity, then newest first. It belongs to the
    /// notification rather than its position, because a list index would pass a removed card's value to
    /// the card replacing it, and SwiftUI does not define which of two equal values draws on top.
    var drawingOrder: Double {
        let severityRank = Double(NotificationSeverity.allCases.firstIndex(of: severity)!)
        return -(severityRank * 1e10 + receivedAt.timeIntervalSinceReferenceDate)
    }
}
