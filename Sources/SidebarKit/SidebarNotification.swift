import Foundation
import SidebarProtocol

/// One notification shown in the sidebar.
public struct SidebarNotification: Identifiable, Codable, Equatable, Sendable {
    public enum ClickAction: Codable, Equatable, Sendable {
        case open(URL)
        case run(command: String, workingDirectory: String)
        /// Brings the app that posted an intercepted system notification to the front. What a click does when
        /// none of the card's `nativeIdentifiers` can be opened any more.
        case activateApp(name: String)
    }

    /// A sketchybar-app-font icon (`AppIconFont`).
    public struct Icon: Codable, Equatable, Sendable {
        /// Icon id without the surrounding colons, such as `slack`.
        public let id: String

        /// The ligature that the font draws as the icon.
        var glyph: String { ":\(id):" }

        /// The id in words, such as "Google Chrome". Several apps can share an icon (`mail` stands for Mail,
        /// Spark, HEY and others), so the label names the icon rather than one of its apps.
        var accessibilityLabel: String { id.replacingOccurrences(of: "_", with: " ").capitalized }
    }

    /// A macOS notification whose card offers its choices, kept hidden while NotificationCenter shows it: an
    /// alert's named actions (`NotificationBanners.choices(of:labels:)`), the actions any notification's app
    /// declared (`SystemNotificationInterceptor`), or those its record in the notification database names
    /// (`NotificationDatabaseMonitor`).
    public struct NativeChoices: Codable, Equatable, Sendable {
        /// The notification's `AXIdentifier`, a UUID that NotificationCenter keeps for its lifetime.
        public let identifier: String
        /// The actions it offers besides opening and closing it, such as "Allow…" or Reply.
        public let choices: [NativeChoice]

        public init(identifier: String, choices: [NativeChoice]) {
            self.identifier = identifier
            self.choices = choices
        }
    }

    public let id: UUID
    /// The app that posted the notification, or the process that pushed it.
    public let source: String
    public let title: String
    public let subtitle: String
    public let body: String
    /// The body is markdown (`NotificationPayload.markdown`); only pushes set it.
    public let markdown: Bool
    public let severity: NotificationSeverity
    /// The severity it arrived with, when a rule changed it; nil when `severity` is its own. Changed rules
    /// start over from it.
    public let postedSeverity: NotificationSeverity?
    public let icon: Icon?
    /// The bundle identifier of the app that posted it, or that the CLI pushing it ran in, whose icon the card
    /// shows; nil for URL pushes and notifications macOS posts itself.
    public let bundleIdentifier: String?
    /// The icon id a push named that the font does not have; the card notes it under the text.
    public let invalidIcon: String?
    public let action: ClickAction?
    /// macOS kept presenting the original notification because it needs interaction.
    public let shownByMacOS: Bool
    /// The macOS notification this entry stands for, whose choices the card offers (`SidebarModel.offeredChoices(of:)`).
    public let nativeChoices: NativeChoices?
    /// Buttons a push put on the card besides its click action (`SidebarModel.cardChoices(of:)`).
    public let pushedChoices: [PushedChoice]
    /// The key a push named (`NotificationPayload.key`): a later push from the same source with the same key
    /// replaces this entry's content and stacks onto it (`stacks(with:)`).
    public let key: String?
    /// The NotificationCenter notifications this entry stands for, newest first: their `AXIdentifier`s, which
    /// are also their UUIDs in the notification database. A click opens the newest one that still exists, as
    /// clicking it in macOS would, so the posting app learns which notification was clicked.
    public let nativeIdentifiers: [String]
    /// When the most recent copy arrived.
    public let receivedAt: Date
    /// How many identical notifications, or pushes with its key, this entry stands for (see `SidebarModel.add(_:)`).
    public let occurrences: Int

    /// Reads a saved entry. An entry without pushed choices, a markdown body or a key may leave out their keys, like
    /// `nativeChoices`: every entry in a list saved before cards carried them does, and none of those has either.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            source: try container.decode(String.self, forKey: .source),
            title: try container.decode(String.self, forKey: .title),
            subtitle: try container.decode(String.self, forKey: .subtitle),
            body: try container.decode(String.self, forKey: .body),
            markdown: try container.decodeIfPresent(Bool.self, forKey: .markdown) ?? false,
            severity: try container.decode(NotificationSeverity.self, forKey: .severity),
            postedSeverity: try container.decodeIfPresent(NotificationSeverity.self, forKey: .postedSeverity),
            icon: try container.decodeIfPresent(Icon.self, forKey: .icon),
            bundleIdentifier: try container.decodeIfPresent(String.self, forKey: .bundleIdentifier),
            invalidIcon: try container.decodeIfPresent(String.self, forKey: .invalidIcon),
            action: try container.decodeIfPresent(ClickAction.self, forKey: .action),
            shownByMacOS: try container.decode(Bool.self, forKey: .shownByMacOS),
            nativeChoices: try container.decodeIfPresent(NativeChoices.self, forKey: .nativeChoices),
            pushedChoices: try container.decodeIfPresent([PushedChoice].self, forKey: .pushedChoices) ?? [],
            key: try container.decodeIfPresent(String.self, forKey: .key),
            nativeIdentifiers: try container.decode([String].self, forKey: .nativeIdentifiers),
            receivedAt: try container.decode(Date.self, forKey: .receivedAt),
            occurrences: try container.decode(Int.self, forKey: .occurrences)
        )
    }

    public init(
        id: UUID = UUID(),
        source: String,
        title: String,
        subtitle: String = "",
        body: String = "",
        markdown: Bool = false,
        severity: NotificationSeverity = .normal,
        postedSeverity: NotificationSeverity? = nil,
        icon: Icon? = nil,
        bundleIdentifier: String? = nil,
        invalidIcon: String? = nil,
        action: ClickAction? = nil,
        shownByMacOS: Bool = false,
        nativeChoices: NativeChoices? = nil,
        pushedChoices: [PushedChoice] = [],
        key: String? = nil,
        nativeIdentifiers: [String] = [],
        receivedAt: Date = Date(),
        occurrences: Int = 1
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.markdown = markdown
        self.severity = severity
        self.postedSeverity = postedSeverity
        self.icon = icon
        self.bundleIdentifier = bundleIdentifier
        self.invalidIcon = invalidIcon
        self.action = action
        self.shownByMacOS = shownByMacOS
        self.nativeChoices = nativeChoices
        self.pushedChoices = pushedChoices
        self.key = key
        self.nativeIdentifiers = nativeIdentifiers
        self.receivedAt = receivedAt
        self.occurrences = occurrences
    }

    /// A pushed notification. An icon id that `icons` does not know is kept as `invalidIcon`; the sender's app,
    /// when it names one, provides the card's icon instead.
    public init(payload: NotificationPayload, source: String, icons: AppIconFont, receivedAt: Date = Date()) {
        let icon = payload.icon.flatMap(icons.icon(for:))
        let action: ClickAction? = switch payload.action {
        case nil: nil
        case .open(let url): .open(url)
        case .run(let command, let workingDirectory): .run(command: command, workingDirectory: workingDirectory)
        }
        self.init(
            source: source,
            title: payload.title,
            subtitle: payload.subtitle,
            body: payload.body,
            markdown: payload.markdown,
            severity: payload.severity,
            icon: icon,
            bundleIdentifier: payload.bundleIdentifier,
            invalidIcon: icon == nil ? payload.icon : nil,
            action: action,
            pushedChoices: payload.choices,
            key: payload.key,
            receivedAt: receivedAt
        )
    }
}

extension SidebarNotification {
    /// Same sender and its app, text, severity, icon, click action, choices and presentation as shown; only
    /// identity, time, count and the native notifications it stands for may differ. Two alerts with choices are
    /// never the same content: each card answers its own alert. Neither are two asks: each card answers its own
    /// asker. A stack keeps the severity its first card arrived with (`postedSeverity`).
    func hasSameContent(as other: SidebarNotification) -> Bool {
        source == other.source && bundleIdentifier == other.bundleIdentifier && title == other.title
            && subtitle == other.subtitle && body == other.body && markdown == other.markdown
            && severity == other.severity && icon == other.icon && invalidIcon == other.invalidIcon
            && action == other.action && shownByMacOS == other.shownByMacOS && nativeChoices == other.nativeChoices
            && pushedChoices == other.pushedChoices && !asks && !other.asks
    }

    /// Whether `other` stacks onto this entry, or this one onto it: two pushes from one source with the same key,
    /// whatever their content, or two entries without a key and with the same content. Asks never stack: each card
    /// answers its own asker.
    func stacks(with other: SidebarNotification) -> Bool {
        guard key == other.key else { return false }
        guard key != nil else { return hasSameContent(as: other) }
        return source == other.source && !asks && !other.asks
    }

    /// Whether a choice answers the `notification ask` command waiting for the card.
    var asks: Bool { pushedChoices.contains { $0.action == .answer } }

    /// This entry without the choices that answer an ask, whose asker a relaunch lost.
    var withoutAnswers: SidebarNotification {
        guard asks else { return self }
        return SidebarNotification(
            id: id,
            source: source,
            title: title,
            subtitle: subtitle,
            body: body,
            markdown: markdown,
            severity: severity,
            postedSeverity: postedSeverity,
            icon: icon,
            bundleIdentifier: bundleIdentifier,
            invalidIcon: invalidIcon,
            action: action,
            shownByMacOS: shownByMacOS,
            nativeChoices: nativeChoices,
            pushedChoices: pushedChoices.filter { $0.action != .answer },
            key: key,
            nativeIdentifiers: nativeIdentifiers,
            receivedAt: receivedAt,
            occurrences: occurrences
        )
    }

    /// The most native notifications one entry stands for. A click opens the newest one NotificationCenter
    /// still has, so the oldest of an app that keeps repeating itself would only grow the saved lists without
    /// bound; they are released like those of a dismissed card, which closes them if they are still hidden.
    static let maxNativeIdentifiers = 20

    /// This entry with `newer` folded in: it keeps its identity, takes `newer`'s time, adds its count, and
    /// stands for `newer`'s native notifications too, newest first, up to `maxNativeIdentifiers`. A keyed entry
    /// also takes `newer`'s content, which may differ from its own.
    func stacking(_ newer: SidebarNotification) -> SidebarNotification {
        let content = key == nil ? self : newer
        return SidebarNotification(
            id: id,
            source: content.source,
            title: content.title,
            subtitle: content.subtitle,
            body: content.body,
            markdown: content.markdown,
            severity: content.severity,
            postedSeverity: content.postedSeverity,
            icon: content.icon,
            bundleIdentifier: content.bundleIdentifier,
            invalidIcon: content.invalidIcon,
            action: content.action,
            shownByMacOS: content.shownByMacOS,
            nativeChoices: content.nativeChoices,
            pushedChoices: content.pushedChoices,
            key: key,
            nativeIdentifiers: Array((newer.nativeIdentifiers + nativeIdentifiers.filter { !newer.nativeIdentifiers.contains($0) })
                .prefix(Self.maxNativeIdentifiers)),
            receivedAt: max(receivedAt, newer.receivedAt),
            occurrences: occurrences + newer.occurrences
        )
    }

    /// The severity it arrived with, before any rule.
    var ownSeverity: NotificationSeverity { postedSeverity ?? severity }

    /// This entry offering `nativeChoices`, so no longer shown by macOS for its buttons.
    func offering(_ nativeChoices: NativeChoices) -> SidebarNotification {
        SidebarNotification(
            id: id,
            source: source,
            title: title,
            subtitle: subtitle,
            body: body,
            markdown: markdown,
            severity: severity,
            postedSeverity: postedSeverity,
            icon: icon,
            bundleIdentifier: bundleIdentifier,
            invalidIcon: invalidIcon,
            action: action,
            shownByMacOS: false,
            nativeChoices: nativeChoices,
            pushedChoices: pushedChoices,
            key: key,
            nativeIdentifiers: nativeIdentifiers,
            receivedAt: receivedAt,
            occurrences: occurrences
        )
    }

    /// This entry with the severity a rule sets, remembering its own; with its own severity, as it arrived.
    func with(severity: NotificationSeverity) -> SidebarNotification {
        SidebarNotification(
            id: id,
            source: source,
            title: title,
            subtitle: subtitle,
            body: body,
            markdown: markdown,
            severity: severity,
            postedSeverity: severity == ownSeverity ? nil : ownSeverity,
            icon: icon,
            bundleIdentifier: bundleIdentifier,
            invalidIcon: invalidIcon,
            action: action,
            shownByMacOS: shownByMacOS,
            nativeChoices: nativeChoices,
            pushedChoices: pushedChoices,
            key: key,
            nativeIdentifiers: nativeIdentifiers,
            receivedAt: receivedAt,
            occurrences: occurrences
        )
    }

    /// What a click does, shown before it happens, then what each pushed choice does; includes the full command
    /// for `run` actions and choices.
    public var clickDescription: String {
        let click = switch action {
        case nil where asks: "Click to dismiss without answering"
        case nil: "Click to dismiss"
        case .open(let url): "Click to open \(url.absoluteString)"
        case .run(let command, let directory): "Click to run in \(directory):\n\(command)"
        case .activateApp(let name) where nativeIdentifiers.isEmpty: "Click to switch to \(name)"
        case .activateApp(let name): "Click to open in \(name)"
        }
        return ([click] + pushedChoices.compactMap(\.description)).joined(separator: "\n")
    }
}

extension PushedChoice {
    /// What the choice's button does, for a card's help; nil for a choice that only answers an ask, whose
    /// button says it all.
    var description: String? {
        switch action {
        case .run(let command, let directory) where asksForText: "\(title) asks for text, then runs in \(directory):\n\(command)"
        case .run(let command, let directory): "\(title) runs in \(directory):\n\(command)"
        case .open(let url): "\(title) opens \(url.absoluteString)"
        case .answer: nil
        }
    }

    /// The choice as the card shows it: a choice that asks for text opens a field whose placeholder is its title
    /// and whose send button reads Send.
    var shown: NativeChoice {
        NativeChoice(title: title, textInput: asksForText ? NativeChoice.TextInput(sendTitle: "Send") : nil)
    }
}
