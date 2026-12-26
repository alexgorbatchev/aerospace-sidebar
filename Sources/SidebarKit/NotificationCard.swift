import SidebarProtocol
import SwiftUI

struct NotificationCard: View {
    let notification: SidebarNotification
    /// The choices the card offers (`SidebarModel.cardChoices(of:)`): the macOS notification's, or those pushed
    /// with it.
    let choices: [NativeChoice]
    /// One of its choices is being performed; the others wait for it.
    let isAnswering: Bool
    /// What a click does (`SidebarModel.clickDescription(of:)`).
    let clickDescription: String
    let isHovered: Bool
    let hover: (Bool) -> Void
    let activate: () -> Void
    let choose: (String) -> Void
    /// Sends the text typed for a choice that asks for it, such as Reply.
    let reply: (_ choice: String, _ text: String) -> Void
    /// Opens a link in the notification's body.
    let openLink: (URL) -> Void
    let dismiss: () -> Void
    /// Reports whether a reply is being typed on the card (`isComposing`), which keeps it from stacking: a stack
    /// gets a new card, without this one's field and text.
    var composingChanged: (Bool) -> Void = { _ in }
    /// Switches on the posting app's notifications in System Settings, set while they are off
    /// (`SidebarModel.appNotificationsAreOff(for:)`); the card then shows `SwitchedOffBadge`.
    var allowAppNotifications: (() -> Void)?
    /// Another card is switching an app's notifications on; the badge waits for it.
    var isAllowingAppNotifications = false
    /// The notification's choices are known to be gone (`SidebarModel.hasLostChoices(_:)`), so a note says why the
    /// card shows none.
    var hasLostChoices = false
    /// The start of the current day (`SidebarModel.today`); a card from an earlier one shows its day.
    var today = Calendar.current.startOfDay(for: Date())

    nonisolated static let cornerRadius: CGFloat = 10
    /// How far each layer under a stacked card shows, and how much narrower it is per side.
    nonisolated static let stackLayerHeight: CGFloat = 5
    nonisolated static let stackLayerInset: CGFloat = 8
    static let maxStackLayers = 2
    /// The soft shadow that lifts a card off whatever is behind the panel.
    static let shadowOpacity = 0.5
    static let shadowRadius: CGFloat = 5
    static let shadowOffset: CGFloat = 2
    /// Cards scale up slightly under the pointer.
    nonisolated static let hoverScale: CGFloat = 1.02
    /// How far the dismiss button sticks out past the card's top-trailing corner.
    static let dismissOverhang: CGFloat = 5
    /// The dismiss button's size relative to the sidebar's own buttons (diameter) and the caption text
    /// style (text). It sits outside the card's hover scale, so its edges can fall on whole pixels, and is
    /// drawn as large as it looks on the scaled card.
    nonisolated static let dismissScale = (diameter: hoverScale, text: 0.9 * hoverScale)
    /// The underline under links in the body, which keep the text's color.
    static let linkUnderline = Color.primary.opacity(0.35)
    /// The underline under the link the pointer is on, white like a hovered button's label.
    static let hoveredLinkUnderline = Color.white
    /// Space between the card's lines of text.
    static let lineSpacing: CGFloat = 4
    /// Space between the icon and the text beside it.
    static let iconSpacing: CGFloat = 8
    /// Says why a card that had buttons shows none.
    static let lostChoicesNote = "Its buttons are no longer available"
    /// The VoiceOver action that does what `SwitchedOffBadge` does.
    static let allowNotificationsAction = "Allow Notifications"
    /// How much of the icon's square its artwork fills: 824 of an app icon's 1024 points (Apple's macOS
    /// app icon grid), the rest is a transparent margin. Font icons are drawn this size to match.
    static let iconArtwork: CGFloat = 824.0 / 1024.0

    @Environment(\.typography) private var typography
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appIcon) private var appIcon
    @Environment(\.displayScale) private var displayScale
    @Environment(\.requestKeyboard) private var requestKeyboard
    /// The dismiss button overhangs the card, so the pointer can rest on it outside the card's hover area.
    @State private var isDismissHovered = false
    /// The mouse is down on the card.
    @State private var isPressedIn = false
    /// The card's size with its stack layers, before the hover scale.
    @State private var size = CGSize.zero
    /// What is typed for a choice that asks for text.
    @State var draft = ReplyDraft()

    /// The dismiss button shows only while the pointer is on the card or on the button itself.
    var showsDismiss: Bool { isHovered || isDismissHovered }

    var body: some View {
        VStack(spacing: 0) {
            card
            ForEach(1..<stackLayers + 1, id: \.self) { layer in
                let shape = UnevenRoundedRectangle(bottomLeadingRadius: Self.stackLayerHeight, bottomTrailingRadius: Self.stackLayerHeight)
                shape
                    .fill(background)
                    .background(.regularMaterial, in: shape)
                    .opacity(0.8 - 0.25 * Double(layer))
                    .frame(height: Self.stackLayerHeight)
                    .padding(.horizontal, Self.stackLayerInset * CGFloat(layer))
            }
        }
        .cutOutShadows(CardSilhouette(stackLayers: stackLayers), reach: 3 * Self.shadowRadius + Self.shadowOffset) {
            ShadowCaster(shape: CardSilhouette(stackLayers: stackLayers), opacity: Self.shadowOpacity, radius: Self.shadowRadius, y: Self.shadowOffset)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        // The press scales the shadow and the stack layers with the card: the shadow is cut out where the
        // card is, so around a card that shrank alone it would leave a bare ring.
        .scaleEffect(isPressedIn && !reduceMotion ? scale * PressableButtonStyle.pressedScale : scale)
        // Outside the scale, which would put its edges between pixels; `dismissOffset` follows the corner.
        .overlay(alignment: .topTrailing) {
            ExpandingIconButton(
                "Dismiss",
                systemImage: "xmark",
                expandsToward: .leading,
                surface: .card(notification.severity),
                action: dismiss
            )
                .onHover { isDismissHovered = $0 }
                .offset(Self.dismissOffset(cardSize: size, scale: scale, displayScale: displayScale))
                .opacity(showsDismiss ? 1 : 0)
                .allowsHitTesting(showsDismiss)
                .animation(.easeOut(duration: 0.15), value: showsDismiss)
        }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover(perform: hover)
        .preference(key: ComposingReplyKey.self, value: isComposing)
        .onChange(of: isComposing) { composingChanged($1) }
    }

    private var scale: CGFloat { isHovered && !reduceMotion ? Self.hoverScale : 1 }

    /// Where the dismiss button sits off the top-trailing corner of a card `cardSize` large, which `scale`
    /// moves out by half the growth of each side, rounded to the pixels of `displayScale`.
    static func dismissOffset(cardSize: CGSize, scale: CGFloat, displayScale: CGFloat) -> CGSize {
        let growth = (scale - 1) / 2
        func pixels(_ points: CGFloat) -> CGFloat { (points * displayScale).rounded() / displayScale }
        return CGSize(
            width: pixels(dismissOverhang + cardSize.width * growth),
            height: pixels(-(dismissOverhang + cardSize.height * growth))
        )
    }

    /// Layers drawn under the card for notifications received more than once.
    private var stackLayers: Int { min(notification.occurrences - 1, Self.maxStackLayers) }

    /// Whether a reply is being typed. The card is then no button, so that the field and its send button are
    /// controls of their own, which VoiceOver reaches; inside a button's label it reaches none.
    var isComposing: Bool { !choices.isEmpty && draft.choice?.textInput != nil }

    @ViewBuilder private var card: some View {
        if isComposing {
            face
                .accessibilityElement(children: .contain)
                .accessibilityLabel(accessibilitySummary)
                // The dismiss button shows only under the pointer; the body's links are elements of their own.
                .accessibilityActions { Button("Dismiss", action: dismiss) }
        } else {
            Button(action: activate) {
                // The card's label and actions describe it; each text would otherwise become an action.
                face.accessibilityElement(children: .ignore)
            }
            // Option-click dismisses the card without acting, like its dismiss button.
            .buttonStyle(PressableButtonStyle(isPressedIn: $isPressedIn, alternateAction: dismiss))
            // No tooltip: VoiceOver reads what a click does, commands included, as the card's hint.
            .accessibilityHint(helpText)
            .accessibilityLabel(accessibilitySummary)
            .accessibilityActions {
                ForEach(choices, id: \.title) { choice in
                    // A choice that asks for text opens its field, which the card then shows as a control.
                    Button(choice.title) {
                        guard choice.textInput != nil else { return choose(choice.title) }
                        draft.open(choice)
                        requestKeyboard()
                    }
                }
                // Links in the text are not separate elements inside the card's button.
                ForEach(bodyLinks, id: \.self) { url in
                    Button("Open \(url.host() ?? url.absoluteString)") { openLink(url) }
                }
                // Nor is the badge under the icon.
                if let allowAppNotifications, !isAllowingAppNotifications {
                    Button(Self.allowNotificationsAction, action: allowAppNotifications)
                }
                // The dismiss button shows only under the pointer.
                Button("Dismiss", action: dismiss)
            }
        }
    }

    /// What the card shows, whether it is a button or a reply is being typed on it.
    private var face: some View {
        Group {
            if hasIcon {
                // The icon spans the header and the line under it; every line sits beside it.
                LeadingIconLayout(spannedLines: 2, lineSpacing: Self.lineSpacing, iconSpacing: Self.iconSpacing) {
                    icon
                    // Only notifications from installed apps come from switched-off apps, and those have an icon.
                    if let allowAppNotifications {
                        SwitchedOffBadge(appName: notification.source, action: allowAppNotifications)
                            .disabled(isAllowingAppNotifications)
                            .underIcon()
                    }
                    content
                }
            } else {
                VStack(alignment: .leading, spacing: Self.lineSpacing) { content }
            }
        }
        // A link click opens the link only; the card's own action needs a click elsewhere on it.
        .environment(\.openURL, OpenURLAction { url in
            openLink(url)
            return .handled
        })
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        // The tints are translucent; the material keeps a card sliding over another (when one
        // above it is removed) from showing the other's text through it.
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        .overlay {
            if let accent {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(accent, lineWidth: 1)
            }
        }
        .saberBorder(RoundedRectangle(cornerRadius: Self.cornerRadius), color: saberColor, isActive: isHovered)
        .opacity(notification.severity == .low ? 0.6 : 1)
        .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
    }

    /// The icon of the app that posted the notification, unless the notification names an icon.
    private var appImage: NSImage? {
        notification.icon == nil ? notification.bundleIdentifier.flatMap { appIcon($0) } : nil
    }

    private var hasIcon: Bool { notification.icon != nil || appImage != nil }

    /// The icon the notification names, else the icon of the app that posted it, filling the square it
    /// is given.
    @ViewBuilder private var icon: some View {
        if let icon = notification.icon {
            // App icons carry their shadow; the glyph gets the same one.
            Image(nsImage: AppIconFont.image(for: icon, artwork: Self.iconArtwork))
                .resizable()
                .modifier(IconShadow())
                .accessibilityLabel(icon.accessibilityLabel)
        } else if let appImage {
            // The source in the header names the app.
            Image(nsImage: appImage).resizable().accessibilityHidden(true)
        }
    }

    /// The card's lines: header, texts, notes and the alert's choices.
    @ViewBuilder private var content: some View {
        header
        ForEach(lines) { line in
            // Links keep the text's color; only a faint underline marks them, white under the pointer.
            LinkedText(text: line.text, hoverUnderline: Self.hoveredLinkUnderline)
                .font(line.font)
                .lineLimit(line.lineLimit)
                .tint(.primary)
        }
        ForEach(notes, id: \.self) { note in
            Text(note)
                .font(typography.font(.caption2))
                .foregroundStyle(Self.detailStyle(for: notification.severity))
        }
        if !choices.isEmpty {
            // Buttons inside the card's button take their own clicks. VoiceOver cannot reach them
            // there: it sees the card as one button, and pressing a nested button through
            // accessibility runs the card's action. It gets the choices as the card's actions, until a
            // reply is typed and the card is no button.
            CardChoices(choices: choices, draft: draft, choose: choose, reply: reply, acceptsReply: acceptsReply)
                .disabled(isAnswering)
                .padding(.top, 2)
                .accessibilityHidden(!isComposing)
        }
    }

    /// Who posted the notification, when, and how often.
    private var header: some View {
        HStack(spacing: 4) {
            if let symbol = severitySymbol {
                Image(systemName: symbol)
                    .foregroundStyle(accent ?? .secondary)
                    .accessibilityLabel(notification.severity.rawValue)
            }
            if let symbol = actionSymbol {
                Image(systemName: symbol)
            }
            Text(notification.source.isEmpty ? "Notification" : notification.source)
            receivedAt
            if notification.occurrences > 1 {
                Text("×\(notification.occurrences)")
                    .monospacedDigit()
                    // Secondary text is too faint on the badge's own fill.
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 5)
                    .background(.quaternary, in: Capsule())
                    .accessibilityLabel("Received \(notification.occurrences) times")
            }
        }
        .font(typography.font(.caption1))
        .foregroundStyle(Self.detailStyle(for: notification.severity))
    }

    /// The style of the header and notes. A low card is dimmed as a whole; secondary text on it would be dimmed
    /// twice, to about 3:1 contrast.
    static func detailStyle(for severity: NotificationSeverity) -> HierarchicalShapeStyle {
        severity == .low ? .primary : .secondary
    }

    /// When it arrived: the time alone today, with the weekday in the week before, and with the date before that.
    private var receivedAt: Text {
        let date = notification.receivedAt
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0
        return switch days {
        case ...0: Text(date, format: .dateTime.hour().minute())
        case ..<7: Text(date, format: .dateTime.weekday(.abbreviated).hour().minute())
        default: Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
        }
    }

    /// One of the card's texts under the header.
    struct Line: Identifiable {
        let id: String
        let text: AttributedString
        let font: Font
        let lineLimit: Int?
    }

    /// The title, subtitle and body the notification has, in that order.
    var lines: [Line] {
        [
            Line(id: "title", text: AttributedString(notification.title), font: typography.font(.body).bold(), lineLimit: nil),
            Line(id: "subtitle", text: AttributedString(notification.subtitle), font: typography.font(.callout), lineLimit: nil),
            Line(id: "body", text: linkedBody, font: typography.font(.callout), lineLimit: 8),
        ].filter { !$0.text.characters.isEmpty }
    }

    /// Whether a reply can be sent: any text for a macOS notification, which sets no limit, and for a pushed
    /// choice text within `PushedChoice.maxReplyLength`.
    func acceptsReply(_ text: String) -> Bool {
        !text.isEmpty && (notification.pushedChoices.isEmpty || PushedChoice.fits(reply: text))
    }

    /// The body with its web links, and for a markdown body its inline styles (`NotificationMarkdown`).
    var linkedBody: AttributedString {
        let body = notification.markdown
            ? NotificationMarkdown.styled(notification.body, codeFont: typography.font(.callout).monospaced())
            : AttributedString(notification.body)
        return NotificationLinks.linked(body, underline: Self.linkUnderline)
    }

    /// The web links in the notification's body, in order.
    var bodyLinks: [URL] { linkedBody.runs[\.link].compactMap { link, _ in link } }

    /// What a click does, and that Option-click only dismisses, unless a click does nothing else: the card's
    /// VoiceOver hint.
    var helpText: String {
        if notification.nativeChoices != nil, !choices.isEmpty {
            return "Click to open, as clicking the macOS notification would\nOption-click to dismiss"
        }
        guard notification.action != nil else { return clickDescription }
        return clickDescription + "\nOption-click to dismiss"
    }

    /// Caption lines under the card's text.
    var notes: [String] {
        [
            notification.invalidIcon.map { "Invalid icon: \($0)" },
            notification.shownByMacOS ? "Shown by macOS for its buttons" : nil,
            hasLostChoices ? Self.lostChoicesNote : nil,
        ].compactMap { $0 }
    }

    /// What VoiceOver reads for the card: everything it shows, in reading order. The card is one button,
    /// which otherwise leaves its texts as unnamed custom actions.
    var accessibilitySummary: Text {
        var parts: [Text] = []
        if let icon = notification.icon {
            parts.append(Text(icon.accessibilityLabel))
        }
        if severitySymbol != nil {
            parts.append(Text(notification.severity.rawValue))
        }
        parts.append(Text(notification.source.isEmpty ? "Notification" : notification.source))
        parts.append(receivedAt)
        if notification.occurrences > 1 {
            parts.append(Text("Received \(notification.occurrences) times"))
        }
        parts += [notification.title, notification.subtitle, notification.displayedBody].filter { !$0.isEmpty }.map { Text($0) }
        parts += notes.map { Text($0) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0), \($1)") }
    }

    private var accent: Color? {
        switch notification.severity {
        case .low, .normal: nil
        case .high: .orange
        case .critical: .red
        }
    }

    /// The hover border takes the severity's color, so it does not clash with the accent stroke.
    var saberColor: Color { accent ?? .accentColor }

    private var background: AnyShapeStyle { notification.severity.cardFill }

    private var severitySymbol: String? {
        switch notification.severity {
        case .low, .normal: nil
        case .high: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }

    private var actionSymbol: String? {
        switch notification.action {
        case nil: nil
        case .open: "link"
        case .run, .activateApp: nil
        }
    }

}

extension NotificationSeverity {
    /// The tint a card of this severity draws over its material, shared by its dismiss button.
    var cardFill: AnyShapeStyle {
        switch self {
        case .critical: AnyShapeStyle(Color.red.opacity(0.25))
        case .high: AnyShapeStyle(Color.orange.opacity(0.15))
        case .low, .normal: AnyShapeStyle(.quaternary)
        }
    }
}

/// The outline of a card and the stack layers under it, laid out as `NotificationCard` lays them out: the
/// card fills the space above the layers, and each layer is `stackLayerHeight` tall and inset
/// `stackLayerInset` more per side than the one above it.
struct CardSilhouette: Shape {
    let stackLayers: Int

    func path(in rect: CGRect) -> Path {
        let layerHeight = NotificationCard.stackLayerHeight
        var card = rect
        card.size.height -= CGFloat(stackLayers) * layerHeight
        var path = RoundedRectangle(cornerRadius: NotificationCard.cornerRadius).path(in: card)
        for layer in 1..<stackLayers + 1 {
            let inset = NotificationCard.stackLayerInset * CGFloat(layer)
            let layerRect = CGRect(
                x: rect.minX + inset,
                y: card.maxY + CGFloat(layer - 1) * layerHeight,
                width: rect.width - 2 * inset,
                height: layerHeight
            )
            path.addPath(UnevenRoundedRectangle(bottomLeadingRadius: layerHeight, bottomTrailingRadius: layerHeight).path(in: layerRect))
        }
        return path
    }
}
