---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# Notification Database and Switched-Off Apps

With Full Disk Access, the sidebar reads macOS's `usernoted` SQLite database and preferences to catch notifications that showed no banner (Focus, Do Not Disturb, banner style None, or delivered while the sidebar was not running), read declared notification actions, and detect apps whose notifications are switched off.

## Module files

- `Sources/SidebarKit/NotificationDatabase.swift` — read-only SQLite3 reader for `usernoted`'s database.
- `Sources/SidebarKit/NotificationDatabaseMonitor.swift` — watches `db-wal`, manages banner grace, lookback, and retries.
- `Sources/SidebarKit/NativeChoices.swift` — `NativeChoice`, `DeclaredChoices` cache, and database category/record action parsing.
- `Sources/SidebarKit/NotificationPreferences.swift` — reads each app's Allow Notifications switch from `usernoted` preferences.
- `Sources/SidebarKit/Settings/AppNotificationsModel.swift` — live switched-off app state for cards and Settings › Notifications.
- `Sources/SidebarKit/Settings/SystemSettingsNotificationSwitch.swift` — automates the **Allow** button in System Settings › Notifications.

## Full Disk Access and monitoring

- **Path:** `~/Library/Group Containers/group.com.apple.usernoted/db2/db` (opened read-only via system `SQLite3`; `FileWatcher` watches its `db-wal`).
- **Access denial:** `SQLITE_AUTH` ("authorization denied") maps to `NotificationDatabase.Failure.accessDenied` (other failures map to `.unreadable`). The monitor logs once, reports `NotificationDatabaseStatus.needsFullDiskAccess`, and retries every `5 s`. A mid-run `SQLITE_AUTH` stops watching and resumes retrying so revoked permission surfaces at the next write or immediately on `checkAccess()` after Remove.
- **Optional sidebar note:** shows **Set Up…** (PermissionFlow drag panel) and **Dismiss** (persisted in `UserDefaults` key `fullDiskAccessNoteDismissed` via `SidebarModel`'s `defaults`).
- **macOS privacy list quirk:** macOS adds an app to Full Disk Access (switched off) once it attempts to open a protected file. Setup removes the old entry first; a subsequent database check can recreate the current entry switched off.
- **Inspecting from a shell or agent:** shells typically lack Full Disk Access. To inspect the live database or preferences during debugging, push a notification with `--run` that writes the read output to a file and click the card (its child process inherits the sidebar's Full Disk Access).

## Apple-private SQLite schema

Read identically to AriSweedler/dotfiles `notif-center` and OmniWM (facts only; never copy code). Because the schema is Apple-private and may change in macOS updates, unreadable errors are logged while banner interception continues.

- **`app(app_id, identifier)`:** stores bundle identifiers in lowercase (`com.vivaldi.vivaldi`), whereas `usernoted` preferences, NotificationCenter, System Settings, and `NSRunningApplication.runningApplications(withBundleIdentifier:)` use the app's real case (`com.vivaldi.Vivaldi`, measured on macOS 26.6). Always query with `COLLATE NOCASE` and normalize cards' bundle identifiers via `InstalledApps.app(bundleIdentifier:)` (LaunchServices finds the app case-insensitively and the bundle declares canonical casing).
- **`record(rec_id, app_id, uuid, data, delivered_date)`:**
  - `uuid` is 16 bytes matching the notification's `AXIdentifier`.
  - `delivered_date` is seconds since 2001 (`nil` or future for scheduled notifications until `usernoted` delivers them via `UPDATE record SET delivered_date=…`).
  - `rec_id` is `INTEGER PRIMARY KEY` without `AUTOINCREMENT`: `usernoted` reuses deleted max IDs, and scheduled notifications keep their original low ID. Never infer delivery order from `rec_id`.
  - `data` is a binary property list whose `req` dictionary contains `titl`, `subt`, `body`, and either `cate` (declared category id) or `scat` (`id` `LEGACY`, carrying an `NSUserNotification`'s actions directly).
- **`categories(app_id, categories)`:** binary property list per app: `[{id, acts: [{id, ti, op, st, tip, tia}]}]` where `ti` is title, `op` is options (bit 1 = destructive, matching `UNNotificationActionOptions`), and `st = 1` indicates text input with placeholder `tip` and send-button title `tia`.
- **Action parsing:**
  - `NotificationDatabase.declaredChoices(ofApp:)` reads an app's categories for banner matching (see [System Notifications](system-notifications.md)).
  - For `NSUserNotification` records in `scat`, menu items set `op` bit 64 (`NativeChoice.menuItemOption`), whereas the menu header (`id` `ACTION`) does not. When menu items exist, `NativeChoice.choices(declaredBy:)` omits the header (invoking it closes unanswered) and omits untitled actions.
  - `NotificationDatabase.choices(ofNotification:)` returns `scat` actions (`DeliveredNotification.ownChoices`) or performs a fresh category lookup for `cate` (`DeliveredNotification.category`).

## Delivery timing, lookback, and retries

- **Measured write lag:** on macOS 26, `usernoted` writes records to `db-wal` ~5–7 s after delivery. With the `0.2 s` watcher debounce and `1 s` banner grace, bannerless notifications appear ~8 s after delivery (logged on the `database` logger's `"Read …"` line). Notifications closed before `usernoted` writes them (such as banners closed immediately) are never recorded.
- **Banner grace and deduplication:** each new record waits `1 s` for its banner (banners report within ~1 s). Records whose UUID is already in `NotificationIdentities` are not added as new cards; instead their choices are sent once (`choicesRead`) to `onChoices` so an existing card without choices can upgrade. Remaining records are batch-inserted via `SidebarModel.add(contentsOf:)` so persistence writes once. Records with no matching installed app get source `"macOS"` and no bundle ID or click action. Records whose choices fail to read are still listed without choices (failure logged).
- **Lookback and read cursor:** queries use `NotificationDatabase.notifications(deliveredAfter:by:)` starting `NotificationDatabaseMonitor.lookback` (`60 s`) before the newest record read, because `usernoted` batches delayed writes out of order. The cursor is saved in `UserDefaults` (`notificationDatabaseDeliveredAfter`) and never advances past a record still in its grace period, ensuring notifications delivered while quit or crashing mid-grace appear at next launch. First launch initializes from `latestDelivery(by:)`. If the system clock moves behind the cursor or newest record, the cursor resets to `lookback` before the clock and pending records restart grace from there.
- **Locking and retries:** connections wait `Connection.busyTimeout` (`250 ms`) before returning `SQLITE_BUSY`. A non-`SQLITE_AUTH` failure schedules one retry after `readRetryDelay` (`1 s`) via `retryRead` (never chained) while keeping the watcher active. Any successful read clears `lastError` so subsequent recurrences log again.

## Switched-off apps

Notifications from apps with **Allow Notifications** turned off in System Settings › Notifications are recorded in the database (`authorizationStatus: Denied`, `notificationsAllowed: false`), never shown by macOS.

- **Filtering (`list_switched_off_apps`, default `false`):**
  - When `false`, `SidebarModel.add` still records arrivals in `received` (so Settings › Notifications lists those apps) without adding a card.
  - `SidebarModel.apply(listsSwitchedOffApps:)` drops cards of currently switched-off apps when toggled off and on its initial launch call; re-applying an unchanged value drops nothing. Switched-off status is evaluated on arrival, so cards from apps switched off later remain.
- **Preferences source (`NotificationPreferences`):** reads `~/Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist` (Full Disk Access; `com.apple.ncprefs` no longer exists). Each entry in `apps` has `bundle-id` and `flags`; bit 25 (`NotificationPreferences.allowNotificationsFlag`) is the Allow Notifications switch (measured on macOS 26.6 as the sole bit toggling with the switch).
- **Live state (`AppNotificationsModel`):** reads at launch, watches via `FileWatcher`, retries every `retryInterval` (`5 s`) while unreadable, and publishes observable switch state so cards update badges, click routing, and choices live when toggled in System Settings or via **Allow**. Compares bundle identifiers case-insensitively and passes `usernoted`'s exact casing to **Allow**.
- **Settings › Notifications list:** shows switched-off apps that notified through macOS (`SidebarModel.received` entries with `nativeIdentifiers`), refreshed every second while open, sorted by name then `AppNotificationsModel.App.title`. Helper apps posting under their parent's name (e.g. `Vivaldi Helper (Alerts)`, `com.vivaldi.Vivaldi.framework.AlertNotificationService`) have independent switches, so their rows, Allow messages, and VoiceOver labels include `installedName` from `InstalledApps.app(bundleIdentifier:)`.
- **Allow automation (`SystemSettingsNotificationSwitch`):** opens `x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=<bundle id>` and presses the `AXCheckBox` with `AXIdentifier` `allow-notifications` only when the page title matches the app's name (unknown bundle IDs leave System Settings on whatever page was open, and opening the pane URL without `id` does not navigate back to the list). Because IDs come from `usernoted`'s list, this targets the right page even when an app and its alerts helper share a display name (e.g. Google Chrome). Without Accessibility permission, it only opens the page.
