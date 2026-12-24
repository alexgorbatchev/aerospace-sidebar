import Foundation
import Observation
import SidebarProtocol

/// State rendered by the sidebar. Every change is saved to the store, and notifications beyond the
/// history limits are dropped, so a relaunch restores the list as it was.
@MainActor
@Observable
public final class SidebarModel {
    /// Most severe first, newest first within a severity.
    public private(set) var notifications: [SidebarNotification] = []
    /// Every notification as it arrived, before any rule, newest first, also after its card was dismissed or a
    /// rule hid it: what Settings › Rules tests rules against. Repeats stack, and the history limits apply.
    public private(set) var received: [SidebarNotification] = []
    /// The notifications that arrived and were listed, whose cards the sidebar scrolls into view. Only `add(_:)`
    /// changes it, and only for a notification that no rule hides and the history limits keep, so restoring the
    /// list at launch, applying rules, pruning and dismissals scroll nothing.
    public private(set) var arrivals = Arrivals()
    private(set) var annoyance = NotificationAnnoyance()
    @ObservationIgnored var annoyanceChanged: @MainActor () -> Void = {}

    func advanceAnnoyance() {
        annoyance.advance(at: now())
        annoyanceChanged()
    }

    private func reconcileAnnoyance() {
        annoyance.reconcile(notifications, rules: rules, now: now())
        annoyanceChanged()
    }
    public var interception: InterceptionStatus = .starting
    /// Whether notifications that showed no banner are listed from the notification database.
    public var database: NotificationDatabaseStatus = .stopped
    /// Whether the user dismissed the sidebar's note asking for Full Disk Access; Settings › Permissions
    /// still offers it.
    public private(set) var fullDiskAccessNoteDismissed: Bool
    /// Identifiers of the macOS notifications whose cards list their choices although the notifications are
    /// known not to offer them any more (`SystemNotificationInterceptor`); those cards offer none. It is not
    /// saved: after a relaunch every card offers its choices until performing one finds its notification gone.
    public var unavailableChoices: Set<String> = []
    /// Cards one of whose choices is being performed, which can take a moment in the history; their other
    /// choices wait for it.
    public private(set) var answering: Set<SidebarNotification.ID> = []
    /// Opens native notifications, performs alert choices and closes hidden notifications whose cards are gone;
    /// set once interception is wired up.
    @ObservationIgnored public weak var nativeNotifications: (any NativeNotificationControlling)?
    /// Whether an app, by bundle identifier, has its notifications switched off in System Settings. macOS then
    /// keeps them out of NotificationCenter, so its cards can only bring the app forward.
    @ObservationIgnored public var notificationsAreOff: @MainActor (String) -> Bool = { _ in false }
    /// Switches on the notifications of an app, by bundle identifier and the name its notifications show, in
    /// System Settings (`AppNotificationsModel.switchOn(bundleIdentifier:name:)`), and returns what is left to
    /// the user when the switch did not move.
    @ObservationIgnored public var allowAppNotifications: @MainActor (_ bundleIdentifier: String, _ name: String) async -> String? = { _, _ in nil }
    /// The app, by bundle identifier, whose notifications a card is switching on; the others wait for it.
    public private(set) var allowingAppNotifications: String?
    /// What is left to the user after a card could not switch its app's notifications on, shown until dismissed.
    public private(set) var appNotificationsProblem: String?
    /// Why the last link or command a card started did not start, such as a working directory that is gone; shown
    /// until dismissed or until another one starts. The card stays, with the reply typed on it.
    public private(set) var actionProblem: String?
    /// Why AeroSpace does not reserve the sidebar's strip although the sidebar tried (`AeroSpaceSync.failure`);
    /// shown until dismissed or resolved.
    public var aeroSpaceProblem: String?
    /// The start of the day it is by the model's clock. Cards from earlier days show theirs beside the time.
    public private(set) var today: Date

    @ObservationIgnored private let performer: any NotificationActionPerforming
    @ObservationIgnored private let store: any NotificationStore
    /// Where `received` is kept; without one it lasts until the app quits.
    @ObservationIgnored private let receivedStore: (any NotificationStore)?
    /// Where choices such as `fullDiskAccessNoteDismissed` are kept; without one they last until the app quits.
    @ObservationIgnored private let defaults: (any Preferences)?
    @ObservationIgnored private let now: () -> Date
    /// How long and how many notifications are kept.
    @ObservationIgnored public private(set) var history: SidebarSettings.History
    /// Change or hide notifications as they arrive.
    @ObservationIgnored private var rules: NotificationRules
    /// Whether notifications from apps whose notifications are switched off (`notificationsAreOff`) are listed.
    /// macOS never shows them; while this is off they are only recorded in `received`, which Settings ›
    /// Notifications lists the apps from.
    @ObservationIgnored public private(set) var listsSwitchedOffApps: Bool
    /// Whether `listsSwitchedOffApps` was applied to the restored cards, which can only happen once
    /// `notificationsAreOff` can tell.
    @ObservationIgnored private var restoredCardsChecked = false
    /// The native notifications listed after the last change, to tell when a change drops one.
    @ObservationIgnored private var listedNotifications: Set<String> = []
    /// Cards on which the user is typing a reply. Nothing stacks onto them, nor they onto another card: a stack
    /// gets a new card (`SidebarView`), which would drop the open field and its text.
    @ObservationIgnored private var composing: Set<SidebarNotification.ID> = []
    /// The clients waiting for the answers to asked notifications, by card. A card that goes without an answer
    /// answers `dismissed` (`settleAsks()`).
    @ObservationIgnored private var askers: [SidebarNotification.ID: any NotificationAsking] = [:]

    public init(
        performer: any NotificationActionPerforming = WorkspaceActionPerformer(),
        store: any NotificationStore,
        receivedStore: (any NotificationStore)? = nil,
        defaults: (any Preferences)? = nil,
        history: SidebarSettings.History = SidebarSettings.History(),
        rules: [SidebarSettings.Rule] = [],
        listsSwitchedOffApps: Bool = false,
        now: @escaping () -> Date = Date.init
    ) {
        self.performer = performer
        self.store = store
        self.receivedStore = receivedStore
        self.defaults = defaults
        fullDiskAccessNoteDismissed = defaults?.bool(forKey: Self.fullDiskAccessNoteDismissedKey) ?? false
        self.history = history
        self.rules = NotificationRules(rules)
        self.listsSwitchedOffApps = listsSwitchedOffApps
        self.now = now
        today = Calendar.current.startOfDay(for: now())
        let cutoff = now().addingTimeInterval(-history.retention)
        // A relaunch lost the clients waiting for asks, so their cards no longer offer the choices that answer them.
        notifications = Array(store.load()
            .map(\.withoutAnswers)
            .filter { $0.receivedAt >= cutoff }
            .sorted { ($0.severity, $0.receivedAt) > ($1.severity, $1.receivedAt) }
            .prefix(history.maxCount))
        received = Array((receivedStore?.load() ?? [])
            .filter { $0.receivedAt >= cutoff }
            .sorted { $0.receivedAt > $1.receivedAt }
            .prefix(history.maxCount))
        listedNotifications = Self.nativeIdentifiers(in: notifications)
        reconcileAnnoyance()
    }

    static let fullDiskAccessNoteDismissedKey = "fullDiskAccessNoteDismissed"

    /// Stops asking for Full Disk Access in the sidebar, also after a relaunch.
    public func dismissFullDiskAccessNote() {
        fullDiskAccessNoteDismissed = true
        defaults?.set(true, forKey: Self.fullDiskAccessNoteDismissedKey)
    }

    /// Applies new history limits, dropping notifications they no longer allow.
    public func apply(history: SidebarSettings.History) {
        self.history = history
        pruneExpired()
        if notifications.count > history.maxCount {
            trimNotifications()
            didChange()
        }
        if received.count > history.maxCount {
            received.removeLast(received.count - history.maxCount)
            receivedStore?.save(received)
        }
    }

    /// Applies new rules to arriving notifications and to the listed ones, which start over from the
    /// severity they arrived with: a card the rules now hide goes, the others move to their new severity
    /// and stack with cards that now have the same content, as if they had just arrived.
    public func apply(rules: [SidebarSettings.Rule]) {
        self.rules = NotificationRules(rules)
        let listed = notifications
        notifications = []
        for notification in listed.sorted(by: { $0.receivedAt < $1.receivedAt }) {
            insert(notification.with(severity: notification.ownSeverity))
        }
        if notifications != listed {
            didChange()
        }
        reconcileAnnoyance()
    }

    /// Lists notifications from apps whose notifications are switched off as they arrive, or stops listing them
    /// and drops the listed cards of apps that are switched off now, as the first call does with restored cards.
    /// Applying the same setting again, as every change to other settings does, keeps the cards of apps switched
    /// off since their notifications arrived.
    public func apply(listsSwitchedOffApps: Bool) {
        let applies = listsSwitchedOffApps != self.listsSwitchedOffApps || !restoredCardsChecked
        self.listsSwitchedOffApps = listsSwitchedOffApps
        restoredCardsChecked = true
        guard applies, !listsSwitchedOffApps, notifications.contains(where: appNotificationsAreOff) else { return }
        notifications.removeAll(where: appNotificationsAreOff)
        didChange()
    }

    /// Inserts the notification by severity, then recency, after the first matching rule has changed its
    /// severity or hidden it. A notification with the same content as a listed one, or a push with the key of a
    /// listed push from its source, is stacked onto it instead: the entry counts both, shows the newer content
    /// for a key, and moves up as the newest. A rule that hides a keyed push leaves the listed card as it was. Beyond `history.maxCount`, the least
    /// severe and oldest entries are dropped.
    ///
    /// A notification older than `history.retention`, such as one the notification database lists after a
    /// relaunch, is not added at all: the next prune would drop it, after it had pushed newer notifications
    /// past `history.maxCount`. One from an app whose notifications are switched off is only recorded in
    /// `received` unless `listsSwitchedOffApps`.
    public func add(_ notification: SidebarNotification) {
        add(contentsOf: [notification])
    }

    /// Adds notifications that arrive together, in order, each like `add(_:)`, and saves the lists once: each save
    /// writes them whole, and the notification database can name hundreds after a long time not running.
    public func add(contentsOf arriving: [SidebarNotification]) {
        let cutoff = now().addingTimeInterval(-history.retention)
        let arriving = arriving.filter { $0.receivedAt >= cutoff }
        guard !arriving.isEmpty else { return settleAsks() }
        updateToday()
        var isListed = false
        for notification in arriving {
            record(notification)
            guard listsSwitchedOffApps || !appNotificationsAreOff(for: notification), let card = insert(notification) else { continue }
            arrivals.record(card, listed: notifications)
            // The first card to ask for attention owns the cycle, also when a later repeat stacks onto it.
            annoyance.reconcile(notifications, rules: rules, now: now())
            isListed = true
        }
        receivedStore?.save(received)
        if isListed {
            didChange()
        } else {
            settleAsks()
        }
    }

    /// Adds a notification whose choices answer `asker`, like `add(_:)`. Its card goes once it is answered;
    /// when it goes without an answer, or never shows because a rule hides it, `asker` gets `dismissed`; when
    /// `asker` stops waiting first, the card goes.
    public func ask(_ notification: SidebarNotification, asker: any NotificationAsking) {
        let id = notification.id
        askers[id] = asker
        asker.onHangUp { [weak self] in self?.withdraw(id) }
        add(notification)
    }

    /// Removes the card of an ask whose client stopped waiting, without answering it.
    private func withdraw(_ id: SidebarNotification.ID) {
        guard askers.removeValue(forKey: id) != nil, notifications.contains(where: { $0.id == id }) else { return }
        dismiss(id)
    }

    /// Answers `dismissed` to every asker whose card is gone.
    private func settleAsks() {
        let listed = Set(notifications.map(\.id))
        for (id, asker) in askers where !listed.contains(id) {
            askers[id] = nil
            asker.answer(.dismissed)
        }
    }

    /// Adds an arriving notification to `received`, as the newest, stacked onto a copy with the same content, or
    /// with the same key, whose entry then holds the newest push's content. Does not save it.
    private func record(_ notification: SidebarNotification) {
        var notification = notification
        if let existing = received.firstIndex(where: { $0.stacks(with: notification) }) {
            notification = received.remove(at: existing).stacking(notification)
        }
        // Newest first by arrival: the database lists a notification seconds after a newer banner may have.
        let index = received.firstIndex { $0.receivedAt <= notification.receivedAt } ?? received.endIndex
        received.insert(notification, at: index)
        if received.count > history.maxCount {
            received.removeLast(received.count - history.maxCount)
        }
    }

    /// `add(_:)` without saving: the card the notification was listed on, which the history limits may have
    /// dropped at once; nil when a rule hides the notification.
    @discardableResult
    private func insert(_ notification: SidebarNotification) -> SidebarNotification.ID? {
        guard var notification = rules.apply(to: notification) else { return nil }
        if !composing.contains(notification.id), let existing = notifications.firstIndex(where: {
            $0.stacks(with: notification) && !composing.contains($0.id)
        }) {
            notification = notifications.remove(at: existing).stacking(notification)
        }
        let index = notifications.firstIndex {
            ($0.severity, $0.receivedAt) <= (notification.severity, notification.receivedAt)
        } ?? notifications.endIndex
        notifications.insert(notification, at: index)
        if notifications.count > history.maxCount {
            trimNotifications()
        }
        return notification.id
    }

    /// Tells whether the user is typing a reply on the card, which keeps it from stacking (`composing`).
    public func setComposing(_ isComposing: Bool, on id: SidebarNotification.ID) {
        if isComposing {
            composing.insert(id)
        } else {
            composing.remove(id)
        }
        // The blackout gives Escape back to a reply field typed on its card.
        if id == annoyance.active?.id { annoyanceChanged() }
    }

    /// Whether a reply is being typed on the card that owns the annoyance cycle.
    var isComposingOnAnnoyance: Bool {
        annoyance.active.map { composing.contains($0.id) } ?? false
    }

    public func dismiss(_ id: SidebarNotification.ID) {
        notifications.removeAll { $0.id == id }
        didChange()
    }

    public func clear() {
        notifications.removeAll()
        didChange()
    }

    /// Moves `today` on once a day has passed.
    private func updateToday() {
        let today = Calendar.current.startOfDay(for: now())
        if today != self.today { self.today = today }
    }

    /// Drops notifications older than `history.retention`, listed and received alike. It runs every minute, so
    /// `today` follows the clock here.
    public func pruneExpired() {
        updateToday()
        let cutoff = now().addingTimeInterval(-history.retention)
        if received.contains(where: { $0.receivedAt < cutoff }) {
            received.removeAll { $0.receivedAt < cutoff }
            receivedStore?.save(received)
        }
        guard notifications.contains(where: { $0.receivedAt < cutoff && $0.id != protectedAnnoyance }) else { return }
        notifications.removeAll { $0.receivedAt < cutoff && $0.id != protectedAnnoyance }
        didChange()
    }

    /// A blackout has no expiry, including history eviction while it is awaiting an answer.
    private var protectedAnnoyance: SidebarNotification.ID? {
        annoyance.blocking ? annoyance.active?.id : nil
    }

    private func trimNotifications() {
        while notifications.count > history.maxCount,
              let index = notifications.lastIndex(where: { $0.id != protectedAnnoyance }) {
            notifications.remove(at: index)
        }
    }

    /// Runs the notification's click action, then dismisses it. A card that stands for native notifications
    /// opens the newest one NotificationCenter still has, as clicking it in macOS would, which tells the posting
    /// app which notification it was (a browser then shows the page that posted it); the card's own action
    /// runs only when none can be opened, and at once for an app whose notifications are switched off, which
    /// NotificationCenter never holds. A link or command that cannot be started keeps the card (`actionProblem`).
    public func activate(_ id: SidebarNotification.ID) {
        guard let notification = notifications.first(where: { $0.id == id }) else { return }
        let action = notification.action
        let bundleIdentifier = notification.bundleIdentifier
        let performer = performer
        if let nativeNotifications, !notification.nativeIdentifiers.isEmpty, !appNotificationsAreOff(for: notification) {
            nativeNotifications.perform(.open, on: notification.nativeIdentifiers, from: notification.source) { opened in
                if !opened, let action {
                    performer.perform(action, bundleIdentifier: bundleIdentifier)
                }
            }
        } else if let action, !started(performer.perform(action, bundleIdentifier: bundleIdentifier)) {
            return
        }
        dismiss(id)
    }

    /// Whether what the performer was asked to start did; `problem` says why it did not.
    private func started(_ problem: String?) -> Bool {
        if problem != actionProblem { actionProblem = problem }
        return problem == nil
    }

    public func dismissActionProblem() {
        actionProblem = nil
    }

    /// What clicking the notification's card does, shown before it happens.
    public func clickDescription(of notification: SidebarNotification) -> String {
        guard case .activateApp(let name) = notification.action, appNotificationsAreOff(for: notification) else {
            return notification.clickDescription
        }
        return "Click to switch to \(name)\nIts notifications are off in System Settings, so this one cannot open"
    }

    /// Switches on the notifications of the app the card's notification came from, while they are off and no
    /// other app's are being switched on. Its cards can then open their notifications.
    public func allowAppNotifications(for id: SidebarNotification.ID) {
        guard allowingAppNotifications == nil, let notification = notifications.first(where: { $0.id == id }),
              let bundleIdentifier = notification.bundleIdentifier, appNotificationsAreOff(for: notification)
        else { return }
        allowingAppNotifications = bundleIdentifier
        appNotificationsProblem = nil
        Task {
            appNotificationsProblem = await allowAppNotifications(bundleIdentifier, notification.source)
            allowingAppNotifications = nil
        }
    }

    public func dismissAppNotificationsProblem() {
        appNotificationsProblem = nil
    }

    /// Whether the card stands for a macOS notification from an app whose notifications are switched off, which
    /// NotificationCenter keeps out of sight: the card can neither open it nor perform its choices.
    public func appNotificationsAreOff(for notification: SidebarNotification) -> Bool {
        guard !notification.nativeIdentifiers.isEmpty else { return false }
        return notification.bundleIdentifier.map(notificationsAreOff) ?? false
    }

    /// Opens a link from a notification's text. The card stays: the link is part of what it says, not
    /// the notification's action.
    public func openLink(_ url: URL) {
        _ = started(performer.perform(.open(url), bundleIdentifier: nil))
    }

    /// Performs one of the notification's choices, then dismisses the card. The card stays when the notification
    /// is gone or refuses the choice.
    public func choose(_ choice: String, for id: SidebarNotification.ID) {
        if let pushed = pushedChoice(choice, of: id), !pushed.asksForText {
            return perform(pushed, reply: nil, for: id)
        }
        answer(id) { alert in
            alert.choices.contains { $0.title == choice && $0.textInput == nil } ? .choice(choice) : nil
        }
    }

    /// Answers a choice that asks for text, such as Reply, with `text`, then dismisses the card. The card stays
    /// when the notification is gone or refuses the reply.
    public func reply(_ choice: String, text: String, for id: SidebarNotification.ID) {
        if let pushed = pushedChoice(choice, of: id) {
            guard pushed.asksForText, !text.isEmpty, PushedChoice.fits(reply: text) else { return }
            return perform(pushed, reply: text, for: id)
        }
        answer(id) { alert in
            guard !text.isEmpty, let input = alert.choices.first(where: { $0.title == choice })?.textInput else { return nil }
            return .reply(choice: choice, text: text, send: input.sendTitle)
        }
    }

    /// The pushed choice titled `title` on the card. Pushed choices are performed at once, so a card never waits
    /// for one (`answering`).
    private func pushedChoice(_ title: String, of id: SidebarNotification.ID) -> PushedChoice? {
        notifications.first { $0.id == id }?.pushedChoices.first { $0.title == title }
    }

    /// Performs a pushed choice, with `reply` for one that asks for text, then dismisses the card: runs its
    /// command with the choice (and the reply) in its environment, opens its link, or answers the asker. A command or
    /// link that cannot be started keeps the card, and with it the reply.
    private func perform(_ choice: PushedChoice, reply: String?, for id: SidebarNotification.ID) {
        switch choice.action {
        case .run(let command, let workingDirectory):
            var environment = [PushedChoice.choiceVariable: choice.title]
            environment[PushedChoice.replyVariable] = reply
            guard started(performer.run(command, in: workingDirectory, environment: environment)) else { return }
        case .open(let url):
            guard started(performer.perform(.open(url), bundleIdentifier: nil)) else { return }
        case .answer:
            askers.removeValue(forKey: id)?.answer(.answered(choice: choice.title, reply: reply))
        }
        dismiss(id)
    }

    /// The choices the card shows: those of the macOS notification it stands for (`offeredChoices(of:)`), else
    /// those pushed with it.
    public func cardChoices(of notification: SidebarNotification) -> [NativeChoice] {
        offeredChoices(of: notification)?.choices ?? notification.pushedChoices.map(\.shown)
    }

    /// Performs what `action` makes of the card's notification, one answer at a time per card
    /// (`answering`), and dismisses the card once it was performed.
    private func answer(_ id: SidebarNotification.ID, _ action: (SidebarNotification.NativeChoices) -> NativeAction?) {
        guard !answering.contains(id), let nativeNotifications,
              let notification = notifications.first(where: { $0.id == id }),
              let alert = offeredChoices(of: notification), let action = action(alert)
        else { return }
        answering.insert(id)
        nativeNotifications.perform(action, on: [alert.identifier], from: notification.source) { [weak self] performed in
            self?.answering.remove(id)
            if performed { self?.dismiss(id) }
        }
    }

    /// The choices the card offers: those of the macOS notification it stands for, while notifications are
    /// intercepted, its app's notifications are on (NotificationCenter keeps none of a switched-off app's to act
    /// on), and the notification is not known to have lost them (`unavailableChoices`).
    public func offeredChoices(of notification: SidebarNotification) -> SidebarNotification.NativeChoices? {
        guard interception == .active, let choices = notification.nativeChoices, !unavailableChoices.contains(choices.identifier),
              !appNotificationsAreOff(for: notification)
        else { return nil }
        return choices
    }

    /// Whether the card lists choices its macOS notification is known not to offer any more (`unavailableChoices`),
    /// so it shows none: the notification left NotificationCenter, returned to macOS for a control only macOS
    /// presents, or its history entry is gone. Its app being switched off is told apart by its badge.
    public func hasLostChoices(_ notification: SidebarNotification) -> Bool {
        guard let choices = notification.nativeChoices, !appNotificationsAreOff(for: notification) else { return false }
        return unavailableChoices.contains(choices.identifier)
    }

    /// Lets the card that stands for the native notification with `identifier` alone, and lists it without its
    /// choices, offer `choices`, which the notification database named after the card was listed: an
    /// NSUserNotification's actions menu, which NotificationCenter shows with its header as one more choice, or
    /// a category its app declared under the same titles as another. The card keeps its place and identity, and
    /// no longer counts as shown by macOS: the next sweep hands the notification over to it. False when no such
    /// card exists.
    @discardableResult
    public func offer(_ choices: [NativeChoice], forNotification identifier: String) -> Bool {
        guard let index = notifications.firstIndex(where: { $0.nativeIdentifiers == [identifier] && $0.nativeChoices == nil }) else {
            return false
        }
        notifications[index] = notifications[index].offering(SidebarNotification.NativeChoices(identifier: identifier, choices: choices))
        didChange()
        return true
    }

    /// Whether a card stands for the native notification with `identifier`.
    public func lists(notification identifier: String) -> Bool {
        listedNotifications.contains(identifier)
    }

    /// Whether a card lists the choices of the native alert with `identifier`. A card the notification
    /// database listed from a record that names no choices, or one listing the alert as shown by macOS that the
    /// database has not given choices (`offer(_:forNotification:)`), stands for it without them.
    public func lists(choicesOf identifier: String) -> Bool {
        notifications.contains { $0.nativeChoices?.identifier == identifier }
    }

    /// Saves the list and reports native notifications whose cards it no longer holds, so they do not stay
    /// hidden.
    private func didChange() {
        reconcileAnnoyance()
        settleAsks()
        composing.formIntersection(notifications.map(\.id))
        store.save(notifications)
        let listed = Self.nativeIdentifiers(in: notifications)
        let released = !listedNotifications.isSubset(of: listed)
        listedNotifications = listed
        if released {
            nativeNotifications?.notificationsReleased()
        }
    }

    private static func nativeIdentifiers(in notifications: [SidebarNotification]) -> Set<String> {
        Set(notifications.flatMap(\.nativeIdentifiers))
    }
}
