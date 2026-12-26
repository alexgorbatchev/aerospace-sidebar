# Settings (`Sources/SidebarKit/Settings`)

Local rules for `config.toml` decoding, Settings panes, onboarding permissions, and AeroSpace config synchronization.

## Reference routing

- Before modifying `config.toml` schema, `SettingsWindowController`, `SettingsEditor`, `Typography`, `FontChooser`, `ColorWell`, `RulesPane`, or `PermissionFlow`: read [Settings, Configuration, Typography, and Permissions](../../../docs/internal/settings.md).
- Before modifying `AeroSpaceConfigEditor`, `AeroSpaceSetup`, or `AeroSpaceSync`: read [AeroSpace Integration](../../../docs/internal/aerospace-integration.md).
- Before modifying `AppNotificationsModel` or `SystemSettingsNotificationSwitch`: read [Notification Database and Switched-Off Apps](../../../docs/internal/notification-database.md).

## Standing contracts

- **TOML library separation:** `SidebarKit` uses `swift-toml` (`import TOML`) for `config.toml` and `TOMLDecoder` for AeroSpace's TOML 1.1 config. Both export `TOMLDecoder`; import only one per file.
- **Strict key decoding:** decode every `config.toml` table through `Decoder.strictContainer(keyedBy:)` with a `CaseIterable` `CodingKeys` enum so typos and unknown keys fail the whole file instead of silently falling back to defaults. Never store Launch at Login in `config.toml` (macOS owns `SMAppService.mainApp`).
- **Symlink preservation:** write `config.toml` and AeroSpace configs atomically to `URL.symlinkTarget` so dotfiles symlinks stay symlinks; watch both the link and its target's directory via `FileWatchers`.
- **History data safety:** apply `SettingsStore.historyLimits` (not raw `settings.history`) so an invalid-at-launch or temporarily missing `config.toml` never prunes notification history (`History.largest` fallback).
- **Non-activating panel:** keep Settings as a non-activating `NSPanel` above the sidebar (`SettingsWindowController.level`) and never switch activation policy to `.regular` (AeroSpace would reclassify the sidebar as a managed window). Keep `SystemSettingsFollower` dropping Settings and the sidebar behind System Settings while System Settings is frontmost.
- **Sizing & layout safety:**
  - Coalesce window sizing via `scheduleWindowSize` on the next main-queue turn; never force layout synchronously inside a SwiftUI geometry callback (crashes AppKit with an Update Constraints loop).
  - Keep `sizingOptions = []` on pane hosting controllers, wrap panes in `SettingsPaneHost<Pane>` (avoids `NSStringFromClass` nil throw in `NSTabViewItem`), and set `measuringSize` after assigning `contentViewController`.
  - Keep text fields fixed-width, grids `.fixedSize(horizontal: false, vertical: true)`, and `RulesPane` editor widths computed from `SettingsMetrics.groupPadding` + measured label width (layout-measuring the box or list triggers a resize feedback loop).
  - Use `Button(_:font:action:)` for push buttons, `PopUpPicker` (`.flexiblePush`) for pop-ups, and `SettingsColorWell(frame:)` + `colorWellStyle` (never `NSColorWell(style:)`, which returns a plain `NSColorWell`).
- **Permissions:** route every Accessibility and Full Disk Access grant through `OnboardingModel.authorize(_:from:)` (`tccutil reset` first, then `PermissionFlow`). Never call `AXIsProcessTrustedWithOptions` with prompt. Before revoking Accessibility, call `OnboardingModel.willRemoveAccessibility` so hidden NotificationCenter windows are restored while permission still holds.
- **AeroSpace config safety:** never create a missing AeroSpace config (missing `[mode.main.binding]` drops AeroSpace's default bindings). Keep `[sidebar]` in `config.toml` as the single source of truth for side and width.
