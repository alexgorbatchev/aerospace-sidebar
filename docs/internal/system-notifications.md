---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# System Notification Interception (NotificationCenter)

The sidebar intercepts native macOS banners and alerts through the Accessibility API on `com.apple.notificationcenterui`, hiding NotificationCenter's window off-screen while keeping notifications open so cards can deliver clicks, choices, and replies.

> **License boundary (prior art):** NotifyMeHow, SignalLadder, vorssaint-utils, and OmniWM are GPL; QuietYou and the AriSweedler, tim-hilde, and volodymyr-xn dotfiles have no license. Use them strictly as sources of observed macOS behavior—never copy code into this MIT project.

## Module files (`Sources/SidebarKit/`)

- `NotificationBanners.swift` — discovers, parses, expands, closes, and performs actions (`perform(_:on:labels:)`) on notifications via `AccessibilityElement`.
- `NotificationCenterLabels.swift` — reads localized NotificationCenter and permission-request strings from macOS `.loctable` files.
- `SystemNotificationInterceptor.swift` — single-sweep logic: hide, dedupe, report, hand over choices, and perform actions on live/hidden notifications.
- `NotificationCenterMonitor.swift` — Accessibility polling, AX observer, sweep scheduling, exit/wake reattach, action dispatch, and real adapters (`SystemAccessibility`, `AXElement`, `ProcessExitWatch`).
- `NotificationHistoryOpener.swift` — opens notifications or performs choices/replies from the Notification Center history panel while keeping it off-screen.
- `RecentUserInput.swift` — distinguishes user-opened history panels from late sidebar-triggered panels (`RecentUserInput`, `ReceivedInput`).
- `NotificationIdentities.swift` — tracks listed UUIDs across interception and database sources.

## AX observation and sweep cadence

`NotificationCenterMonitor` observes `com.apple.notificationcenterui` for `kAXWindowCreated`, `kAXValueChanged`, `kAXLayoutChanged`, `kAXFocusedWindowChanged`, and `kAXWindowMoved` (NotificationCenter resets its window to `(0, 0)` when the history panel closes; sidebar moves also fire it, and sweeps are no-ops when windows are already positioned).

- Every event sweeps all of NotificationCenter's windows, never only the signaling element.
- Sweeps repeat every `0.25 s` while notifications are closing or stacks are expanding, stop `1.5 s` after the last event once settled, and give up `10 s` after it.
- The observer run-loop source uses `.commonModes` (otherwise events stall while a menu is open), and AX calls use a `1 s` timeout (NotificationCenter can take ~15 s to respond after wake).
- While NotificationCenter does not answer, `AccessibilityPlatform.windows(ofProcess:)` returns `nil` and the sweep remains pending (treating `nil` as empty windows would forget hidden notifications).
- An observer that fails registration (`AXNotificationObservation` for `.cannotComplete`, `.invalidUIElement`, `.apiDisabled`) counts as none; a failed reattach on the already-observed PID retains the existing observation while retrying.
- Process exit is monitored with `DispatchSourceProcess` (launch notifications miss relaunches), reattaching with exponential backoff up to `30 s`, and also reattaching on `NSWorkspace.didWakeNotification`.

## Observed macOS 26 NotificationCenter behavior

- **Single window:** all active banners and alerts live in one `AXWindow` titled `"Notification Center"` (subrole `AXSystemDialog`) under `AXHostingView` › group › `AXScrollArea` › group `AXNotificationListItems`. A second banner arriving while one is visible creates no window and only emits `kAXLayoutChanged`.
- **Exact subroles:** match `AXNotificationCenterBanner` (temporary), `AXNotificationCenterAlert` (persistent), `AXNotificationCenterAlertStack`, and `AXNotificationCenterBannerStack` exactly; ignore other `AXNotificationCenter…` subroles such as `…NextFocus`.
- **Stacks:**
  - Persistent alerts from one app collapse into `AXNotificationCenterAlertStack` (exposing only the newest alert's text, description ending with `", stacked"`); millisecond bursts collapse the same way. `AXPress` expands it into flat siblings (`AXHeading`, `Confirm Show Less`, `Clear`, and individual `AXNotificationCenterAlert` elements with UUIDs). The interceptor presses a stack at most once per `2 s` (a second press collapses it) and leaves stacks for apps in `apps_left_to_macos` collapsed.
  - `AXNotificationCenterBannerStack` groups entries in the history panel with localized descriptions `"Stacked summary: %@"` or `"Stacked summary: %@, from iPhone"` (`NotificationCenterLabels.stackedSummaries`), which `NotificationBanners.appName` strips so `NotificationHistoryOpener` identifies the app.
- **History panel:** uses the same window and subroles; detected by `AXExpanded = true` on the application element and a button with `AXIdentifier` `widget-editor-button`. While open (and user-initiated), sweeps touch nothing and restore hidden windows—closing a history entry deletes it.
- **Content extraction:** text nodes have `AXIdentifier` `title`, `subtitle`, `body` (ignore `header` and `date`). App name is extracted from the prefix of `AXDescription` before the exact texts (else first segment); macOS system notifications (e.g., Disk Not Ejected Properly) begin with the title and get source `"macOS"` with no click action. Because `AXDescription` can lag live countdown bodies, exact matching is best-effort.
  - If `title`, `subtitle`, and `body` are all empty (unpopulated or AX timeout), the notification is neither listed, hidden, nor closed; the sweep stays pending so it is not deleted before `usernoted` records it. Notifications already hidden or closing bypass this check. Subtitle-only notifications are listed.
- **Localized strings (`NotificationCenterLabels`):** reads localized action names (`Close`, `Show`, `Show Details`, `Hide Details`), description separator (e.g. `、` in Japanese), and stack suffixes from `/System/Library/CoreServices/NotificationCenter.app/Contents/Resources/Localizable.loctable` for `AXPreferredLanguage` (skipping plural dictionaries). Raw AX actions look like `Name:Close\nTarget:0x0\nSelector:(null)`. If reading `AXPreferredLanguage` fails (e.g. post-wake timeout), keep the previous labels rather than falling back to English (which would treat localized actions as unknown interactive controls) and retry on subsequent sweeps.
- **Interactive classification:** plain notifications expose only `AXPress` and localized Show Details / Hide Details / Show / Close. `NotificationBanners.needsInteraction` treats any other action, any control besides a close or plain-action button (text fields, Reply, Options pop-ups), or `AXIdentifier` `action_button` as interactive. Hovering an alert adds Close and Show buttons. Alerts without choices are intercepted like banners.
  - Interactive notifications whose choices a card can offer are handed over (see **Choices** below).
  - For all others, `actionable_left_to_macos` controls handling: when `true` (default), they stay native and are listed with `shownByMacOS`; when `false`, they are hidden and listed without buttons. When uncertain, prefer leaving native over dropping buttons.
- **Kept, not closed:** every intercepted notification with a UUID is hidden but left open while a card lists its UUID (`SidebarNotification.nativeIdentifiers`, `SidebarModel.lists(notification:)`), and closed once its card is removed. Closing prematurely destroys click delivery (and Chromium reports closure to the page). Hidden banners still time out into history normally. Notifications without a UUID, or previously identified notifications with no card, are closed.
- **Permission requests:** macOS asks notification permission via an `AXNotificationCenterAlert` from `com.apple.notificationcenter.askpermissions` (`"“X” Notifications"`, Don't Allow / Allow). Closing it answers Don't Allow (`Authorization set for <app> to allow: NO`). `SystemNotificationInterceptor` checks `NotificationBanners.isPermissionRequest` first—matching localized `ALLOW_TITLE`, `ALLOW_BODY`, and `_CRITICAL` variants from `com.apple.notificationcenter.askpermissions.bundle`'s `Localizable.loctable`—and leaves it on screen, unlisted, never closed, and records its UUID so `NotificationDatabaseMonitor` skips it too.

## Native choices and replies

App actions (Reply, Approve, Delete, etc.) appear as named AX actions on banners, alerts, and history entries in reverse declaration order and work while the window is off-screen or in history (measured on macOS 26.6).

- **Discovery (`NotificationBanners.namedChoices`):** returns every action other than `AXPress` and localized plain actions. Returns `nil` for stacks or notifications carrying extra controls (open reply field, pop-up, non-choice `action_button`). Hovering shows 1 choice as a button (duplicating the named action) or 2+ under an `"Options"` menu button whose items are not in the AX tree.
- **Metadata (`DeclaredChoices`):** action titles, text-input flags/placeholders/send titles, and destructive flags come from the notification database (see [Notification Database](notification-database.md)). Because `usernoted` writes records 5–7 s after delivery, `DeclaredChoices.choices(ofApp:titled:)` matches named-action titles against the app's cached categories (`lifetime = 60 s`, failed reads retain prior cache and retry after `retryInterval = 5 s`). Only a unique exact-title category match (or identical duplicates) succeeds. Database-listed cards read choices directly from their record (`NotificationDatabase.choices(ofNotification:)`).
- **Hand-over (`NotificationBanners.choices(of:labels:declared:)`):**
  - Hidden and kept (regardless of `actionable_left_to_macos`) with `SidebarNotification.nativeChoices` when the notification has a UUID, is not in `apps_left_to_macos`, and either its app declared the matching choices (banners or alerts, any count) or it is an alert with at most `NotificationBanners.maxChoices` (2) named actions (offered as plain titles in reversed/app order).
  - `NSUserNotification` action menus (`alerter --actions a,b --dropdown-label X`) expose their menu header as an extra named action right before Close; performing it dismisses unanswered. When Full Disk Access confirms an app declares no categories (`DeclaredChoices.declaresNone(ofApp:)`), a notification with unknown choices (banners, or alerts with 3+ actions such as custom-header menus) and no extra controls is hidden at once without choices (`SystemNotificationInterceptor.awaitsRecordedChoices`) if its record has not yet arrived.
  - When `NotificationDatabaseMonitor` later reads the record (`onChoices`), the delegate upgrades the card via `SidebarModel.offer(_:forNotification:)` (same id/position, clears `shownByMacOS`, skipped for `apps_left_to_macos`) and triggers `NotificationCenterMonitor.refresh()`, handing the alert over via `listsChoices`. The same upgrade resolves ambiguous multi-category matches.
- **Availability (`SidebarModel.offeredChoices(of:)`):** requires `nativeChoices`, interception `.active` (not `.stopped`), app notifications enabled (`!notificationsAreOff`), and UUID absent from `SidebarModel.unavailableChoices`.
  - `onUnavailableChoices` flags: (1) handed-over alerts that vanished externally (alerts never enter history), (2) handed-over notifications that regained a macOS-only control, and (3) notifications missing from history (`SystemNotificationInterceptor.choicesGone(of:)` on `.absent`).
  - Timed-out banners keep their choices via history. A later sweep finding the notification again clears it from `unavailableChoices`.
  - Cards with lost choices display `"Its buttons are no longer available"` (`SidebarModel.hasLostChoices(_:)`, `NotificationCard.lostChoicesNote`); `unavailableChoices` is not persisted across relaunches.
- **Answering and replies:**
  - `SidebarModel.choose(_:for:)` and `reply(_:text:for:)` run one action per card at a time (`answering`, disabling buttons) and dismiss the card on success; failure/refusal keeps the card.
  - `NotificationCenterMonitor.perform(_:on:from:completion:)` tries live/hidden notifications first (`SystemNotificationInterceptor.perform(_:on:in:)`), then falls back to `NotificationHistoryOpener`.
  - `NotificationBanners.perform(_:on:labels:)` counts a `.choice` as done on AX success or if the action list changed (NotificationCenter returns `kAXErrorFailure` when opening a reply field even though the field opens immediately).
  - `.reply(choice:text:send:)`: opens the field (actions become `AXPress`, Hide Details, send title, Close; children gain `AXMenuButton`, `AXScrollArea` › `AXTextArea`, send `AXButton`), writes `AXValue` to `AXTextArea`, and invokes the send action (or the single newly added action if no send title). No artificial sleep is needed between steps. On failure, performs Hide Details to collapse the field.
- **Open reply field hazard:** while an alert's reply field stays open, NotificationCenter holds back all new notifications and keeps the alert even if the sender exits (`alerter` timeout/kill makes Close only collapse the field). Clear with `killall NotificationCenter` (launchd restarts it and the sidebar reattaches). Undeclared choices that unexpectedly open a reply field are returned on screen regardless of `actionable_left_to_macos`.
- **Release:** removing a card calls `notificationsReleased()` → sweep → closes handed-over notifications after `choiceGrace` (`2 s`) following a performed choice, reply, or click so the notification can exit naturally (a just-replied notification still shows its open field briefly and stays hidden). Restored cards keep their notifications hidden across relaunches.

## Opening from history (`NotificationHistoryOpener`, `RecentUserInput`)

Clicking a card delivers a real notification click to the newest UUID in `nativeIdentifiers` (so Chromium/Electron apps route `notificationclick` to the exact tab/chat; merely activating the app does not). Live/hidden notifications (never collapsed stacks) are pressed directly; otherwise `NotificationHistoryOpener` uses the history panel:

1. Presses the menu bar clock (`SystemAccessibility.menuBarClock`: `com.apple.menuextra.clock` on `ControlCenter`'s `AXExtrasMenuBar` on macOS 26, or one level down in `com.apple.MenuBarAgent` on later versions). Ignored while screen is locked; a refused press may still have landed, so the opener watches for a late panel.
2. Moves `AXSystemDialog` off-screen as soon as `AXExpanded` becomes true (~50 ms flash on built-in display vs ~0.3 s unmoved).
3. Expands collapsed stacks matching a target UUID or the card's app (never pressing `Clear`), then performs the `NativeAction` on the matching entry. (Judge delivery by app logs/behavior—`usernoted` brings the app forward even if Electron drops an unmatched click.)
4. Re-reads live AX state and presses the clock again to close the panel if still open. A refused close press retries at most once after `closeRetryDelay` (`0.3 s`) within `closeTimeout` (`1 s`). Every step hides the window first and waits `closeGrace` (`0.5 s`) after closing (`kAXWindowMoved` answers NotificationCenter's `(0, 0)` reset immediately, though a 30–70 ms flash remains while NotificationCenter's main thread finishes animating). Steps run every `20 ms` (`historyStepInterval`), pausing regular sweeps.
5. Fails after `listGrace` (`0.3 s`) with no entry or expanding stack, or `timeout` (`2 s`), falling back to `activateApp`. Requests serialize in FIFO order.
6. **Late panel adoption (`latePanelGrace = 2 s`):** if NotificationCenter opens the panel after a request times out, `adoptLatePanel` hides and closes it unless `RecentUserInput` indicates the user opened it within `userInputWindow` (`1 s`):
   - `RecentUserInput.system` reads `CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:)` (works without Input Monitoring) and subtracts sidebar-owned input recorded by `ReceivedInput` (`NSEvent.addLocalMonitorForEvents`).
   - Counts left mouse down inside a screen's menu bar strip (top gap excluded from `visibleFrame`: 30–32 pt, not `NSStatusBar.system.thickness` which reports 22 pt), key down, scroll, or Dock control event (type `30`). Ignores trackpad `.gesture` events (which fire on resting fingers). Hot corners and slow >1 s NotificationCenter opens remain ambiguous.
7. **Switched-off apps:** cards whose app has notifications turned off (`SidebarModel.appNotificationsAreOff(for:)`) run `activateApp` immediately without touching history (NotificationCenter keeps them at visibility `[]`). `SwitchedOffBadge` enables them via `AppNotificationsModel.allow(bundleIdentifier:name:)`.
8. **Stop:** stopping the monitor fails queued requests, closes any panel opened by the active request before restoring windows, and skips clock presses if NotificationCenter has exited.

## Hiding, closing, identity, and permissions

- **Hiding and restoring:** individual banners cannot be repositioned, and Close only works after the ~1.3 s slide-in. Move the `AXSystemDialog` window (`NotificationBanners.isNotificationWindow`—never desktop widget windows on other displays) to `(-5000, -5000)` only when every notification inside is intercepted, reading the position back. When any notification stays native, position the window at `nativeOrigin` (shifted left by `SidebarLayout.coverage(ofRightEdgeOf:)` on a right-side sidebar to keep the 16 pt margin beside the strip; re-swept on side/width changes). Restore to `(0, 0)` on attach, user-opened history, and graceful quit (`just stop`; `kill` skips `applicationWillTerminate`).
- **Closing:** invoke only an action named exactly localized Close / `AXCancel`, or a single matching close button; if two match, leave alone (avoids clicking an app's `"Close Ticket"`).
- **Identity (`NotificationIdentities`):** UUID `AXIdentifier` survives stack expansion and NotificationCenter restarts. Deduplicate identified notifications strictly by UUID (persisting the newest 2000 UUIDs in `UserDefaults` key `notificationIdentities`); fall back to 10 s content dedupe only when no UUID exists (content-deduping identified notifications would suppress real repeats that `SidebarModel` stacks).
- **Permission lifecycle:** never call `AXIsProcessTrustedWithOptions` with prompt. Without Accessibility, report `.needsAccessibility` (sidebar shows **Set Up…**), poll every `permissionPollInterval` (`2 s`), attach when granted, and detach cleanly if revoked. Before `tccutil reset Accessibility`, `OnboardingModel.willRemoveAccessibility` stops the monitor so it can restore off-screen windows while permission is still active; stopping a running monitor emits `InterceptionStatus.stopped` (hiding choices), while stopping an inactive one leaves `.disabled`.

## Prior art references (facts only)

GitHub repositories consulted for macOS NotificationCenter AX and database behavior: `coryfklein/macos-notification-cli`, `ZingerLittleBee/AnyDoor`, `meetstream-ai/MeetingMute`, `vorssaint/vorssaint-utils`, `JWhite212/SignalLadder`, `chessper53/NotificationNanny`, `Mason363/Tactile`, `OmniNull/OmniWM`, `roycetech/applescript-core`, `lahfir/agent-desktop`, `phillco/talon-axkit`, `AriSweedler/dotfiles` (`.config/bin/notif-center`), and `mbinde/NotifyMeHow`.
