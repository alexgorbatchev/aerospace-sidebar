---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# Settings, Configuration, Typography, and Permissions

This document covers `config.toml` strict decoding and persistence, the Settings window and panes, typography and appearance previews, layout invariants, and PermissionFlow onboarding.

## Module files

- `Sources/SidebarKit/Settings/`: `SidebarSettings.swift`, `SettingsFile.swift`, `SettingsStore.swift`, `SettingsEditor.swift`, `SettingsWindowController.swift`, `SettingsSidebar.swift`, `SettingsGrid.swift`, `SettingsPanes.swift`, `SetupPanes.swift`, `RulesPane.swift`, `PopUpPicker.swift`, `ColorWell.swift`, `FontChooser.swift`, `OnboardingModel.swift`, `PermissionGuide.swift`, `LoginItem.swift`, `AppNotificationsModel.swift`, `SystemSettingsNotificationSwitch.swift`, `AeroSpaceSync.swift`, `AeroSpaceConfigEditor.swift`, `AeroSpaceSetup.swift`.
- `Sources/SidebarKit/`: `Typography.swift`, `ScreenFrameAnchor.swift`, `SystemSettingsFollower.swift`, `FileWatcher.swift`.

## Configuration schema, watching, and strict decoding

Path: `${XDG_CONFIG_HOME:-~/.config}/aerospace-sidebar/config.toml` (TOML 1.0 via `swift-toml` / `import TOML`).

- **Tables and bounds:**
  - `[sidebar]`: `side` (`left`|`right`), `width` (`150...1000`).
  - `[notifications]`: `replace_system`, `actionable_left_to_macos`, `apps_left_to_macos`, `list_switched_off_apps`.
  - `[history]`: `retention_hours` (`1...720`), `max_count` (`10...2000`).
  - `[font]`: `name` (empty = system font), `size` (`8...32`).
  - `[background]`: `color` (`#RRGGBB`), `opacity` (`0...1`).
  - `[[rules]]`: `source`, `title`, `subtitle`, `body`, `action`, `display`, `interval_minutes` (`1...1440`).
- **Launch at login is never stored in `config.toml`:** macOS owns login-item state (`SMAppService.mainApp`), and persisting a copy would re-enable an item the user disabled in System Settings.
- **Strict key decoding:** every table decodes via `Decoder.strictContainer(keyedBy:)` using `AnyCodingKey` (because `swift-toml`'s `allKeys` only reports keys matching the container's `CodingKeys` enum). Any unknown or misspelled key fails the whole file with `DecodingError.dataCorrupted` naming the path and valid keys (preventing a typo like `titel` from turning a rule into a catch-all). Adding a setting needs a case in its table's `CaseIterable` `CodingKeys`; adding a new table requires decoding through `strictContainer`.
- **Symlink-safe watching and saving:** `SettingsStore` watches `config.toml` and any symlink target via `FileWatchers` (catching in-place writes, atomic replacements, and recreated dotfiles targets). `SettingsFile.save` writes atomically to `URL.symlinkTarget` (even when the target does not yet exist) so a symlinked dotfiles config stays a symlink.
- **Invalid config and data safety:**
  - An invalid file retains the last valid settings (or defaults if invalid at launch) and exposes `loadError` / `loadProblem` (shown as a sidebar note opening General, under the settings file in General, and in the Settings status bar).
  - **History limit protection:** `SettingsStore.historyLimits` (applied instead of `settings.history`) uses `History.largest` when the file is invalid at launch and stays unchanged if the file disappears, so a broken or missing config never permanently prunes notification history.
  - A successful save clears `loadError`; a reload clears `saveError`. A failed save still applies settings in memory (Cancel calls `discardUnsaved()`). Saving writes even when unchanged if disk does not match memory (`saveError != nil` or load failure), allowing a second Save to overwrite an invalid file.

## Settings window architecture

- **Groups (`SettingsGroup`):** General, Appearance, Sidebar, Permissions, Notifications, Rules, History (no section headers). Gear button opens General; sidebar **Set Up…** buttons open Permissions via `SidebarAppDelegate.setUp(_:from:)` and start the step. The delegate owns the single lazily created `OnboardingModel`.
- **Window structure:** `NSSplitViewController` pairing a fixed-width non-collapsible SwiftUI sidebar `List` (`.listStyle(.sidebar)`, `SettingsMetrics.sidebarWidth` scaled by `Typography.scale`, `SettingsSidebarLabelStyle` aligning icons with `sidebarIconWidth`/`sidebarIconSpacing`) and an `NSTabViewController` (`tabStyle = .unspecified`). `SettingsNavigation.selection` drives pane selection and window title (used by VoiceOver/window list). Visual title chrome is hidden (`titleVisibility = .hidden`, `titlebarAppearsTransparent = true`, no toolbar, `.fullSizeContentView`), with `BelowTitleBarController` framing panes in the safe area (frames, not constraints, to avoid coupling window size to the active pane).
- **Non-activating panel behavior:** `NSPanel` at `SettingsWindowController.level` (one above `SidebarPanelController.level`, ordered via `orderFrontRegardless()`). Do not switch activation policy to `.regular` (AeroSpace would reclassify the sidebar as a managed window).
  - Centers on `SidebarPanelController.primaryScreenVisibleFrame` when opened from closed (`NSWindow.center()` uses `NSScreen.main`, which an inactive app does not control). Size changes keep it centered until moved by the user, then anchor the top edge while keeping the bottom on screen. Clamps to screen height so panes scroll above their button bars (`SettingsPage`).
  - Re-opening while open (even when minimized to Dock) preserves the unsaved draft and switches groups.
  - Sets `allowsToolTipsWhenApplicationIsInactive = true`.
  - `SystemSettingsFollower` drops Settings and the sidebar to `.normal` behind System Settings while System Settings is frontmost, restoring levels explicitly when another app activates.
- **Draft, save, and conflict model (`SettingsEditor`):**
  - Mirrors `simple-ptt`'s settings layout: right-aligned `Label:` column, 13 pt / 11 pt secondary hints, 8 pt spacing, 20 pt margins, checkboxes, 80 pt `NumberField` + `Stepper`. Config-editing panes (Appearance, Sidebar, Notifications, Rules, History) share one `SettingsEditor` and show separator + status line + Cancel/Save; General, Permissions, AeroSpace rows (`AeroSpaceRows`), and switched-off apps (`SwitchedOffAppsRows`) act immediately.
  - Tracks starting values per table (`start`): unedited tables follow live `config.toml` reloads; Save merges only edited tables onto current settings. Conflicting edits (edited both in draft and on disk) or an unloadable file require a second Save after a status-line warning. Return saves, Escape cancels, Cancel/close discards draft.
  - Font and background edits preview live in memory (`SettingsStore.preview(font:)` / `preview(background:)`), ending on Save or Cancel.
  - Uninstalled font families block Save only when typed by the user, not when already present in `config.toml`.
- **Controls:**
  - `PopUpPicker` wraps `NSPopUpButton` with `.flexiblePush` bezel (grows with large fonts; standard push clips) and sets both button and menu fonts (SwiftUI `Picker` ignores configured fonts; verified to open while another app is frontmost).
  - `ColorWell` wraps `SettingsColorWell` (no alpha, constructed via `init(frame:)` + `colorWellStyle`, never `NSColorWell(style:)`). `activate(_:)` sets `hidesOnDeactivate = false`, positions the color panel beside Settings away from the sidebar (`FontChooser.frame(of:beside:awayFrom:in:)`), and orders it in; closing Settings calls `SettingsColorWell.closePanel()`. Colors save as sRGB (`SidebarSettings.RGBColor`, clamped to 1/255 steps). Opacity slider + percentage share the font field width, reserving `100%` width so the slider does not shift while dragged.

## Typography and `FontChooser`

- `[font] name` is a Font Book family name (empty = system font); `size` is body size (`8...32`).
- `Typography` scales every `NSFont.TextStyle` proportionally to `.body` (preserving bold traits), reproducing system styles at 13 pt.
- `.typography(store)` publishes `\.typography` and sets the root body font (reading preview while editing, else saved font via `observeFont`). Views use `typography.font(.callout)` etc. rather than SwiftUI `.font(...)` or hardcoded sizes.
- AppKit-backed push buttons ignore inherited SwiftUI fonts unless applied directly to the `Text` label—use `Button(_:font:action:)`.
- `FontChooser` makes itself `NSFontManager.target`, sets `hidesOnDeactivate = false` (WindowServer otherwise hides panels of inactive apps), places the font panel beside Settings away from the saved sidebar side, limits it to collection/face/size, maps `.AppleSystemUIFont` to `""`, and syncs typed edits via `FontChooser.follow(_:)`. Uninstalled families render the system font (avoiding `Font.custom`'s silent Helvetica fallback) and show a warning.
- On font changes, Settings calls `layoutSubtreeIfNeeded()` on all panes (shown or hidden) so pending SwiftUI updates report new sizes.

## Sizing and layout invariants

- **Uniform window size:** the window fits the largest pane plus the sidebar list so switching groups never resizes it. `SettingsPage` reports grid + button bar height via `onGeometryChange` (`reportPaneSize`), and `SettingsSidebar` reports content height + insets via `onScrollGeometryChange`.
- **Coalesced resize:** `scheduleWindowSize` coalesces resizes onto the next main-queue turn—forcing layout synchronously inside a SwiftUI geometry callback reenters hosting-view rendering and can crash AppKit with an Update Constraints loop. Unchanged sidebar widths and frames are skipped.
- **Hosting controllers:** use `sizingOptions = []` (since `NSHostingController` does not notify non-window parents) and start at a real size (zero size drops scroll view grid margins). `sizeWindow` waits until every pane reports before centering on first show. `init` sets `measuringSize` after assigning `contentViewController` (which shrinks the window to the empty split view; measuring a degenerate window shifts Settings off-screen).
- **`SettingsPaneHost<Pane>`:** every pane wraps in `SettingsPaneHost<Pane>` so the hosting controller's generic parameter does not include an environment closure (`NSStringFromClass` returns `nil` for closure-generic controllers and `NSTabViewItem(viewController:)` throws).
- **Scaled widths:** `paneWidth`, `fieldWidth`, `numberFieldWidth` scale by `Typography.scale` (measured sample text width relative to 13 pt system font—point size alone undercounts wide families like Menlo).
- **Grid rules (`SettingsGrid`, `SettingsPanes`, `RulesPane`):**
  - Give text fields fixed widths (flexible fields destabilize grid column widths). Keep grids `.fixedSize(horizontal: false, vertical: true)` and truncating paths `.lineLimit(1)`.
  - Keep labels, checkboxes, `NumberField` (arrows take `Typography.controlSize` as `.id(...)`, baseline from text field alone), and short fixed hints `.fixedSize()`; only dynamic status/warning/error text passes `wraps: true`. Place extra step buttons (Remove, Write Again, Copy Settings) in a `fixedSize` `HStack`, not an accessory column.
  - File rows share `SettingsFileRow` (`~`-abbreviated up to `SettingsMetrics.pathWidth`, middle-truncated beyond, Show in Finder in accessory column).
  - `RulesPane`: full-width rule list with `+`, `−`, `↑`, `↓` buttons along its bottom edge (no drag reordering in an inactive window), editor below in `SettingsGroupBoxStyle` (known `SettingsMetrics.groupPadding`), computed widths rather than layout-measured widths (measuring box/list fed back through hint wrapping into an infinite layout loop), invisible/disabled/accessibility-hidden placeholder rows when unselected so selecting a rule never resizes the window, `RulesPane.matchLines` reserved match preview height, `SettingsHint(columns: 1)` when no accessory column exists, and `SettingsRow(alignment: .center)` for baseline-less AppKit controls like pop-ups.

## Permissions and `PermissionFlow`

- Every Accessibility and Full Disk Access grant path (Settings › Permissions and sidebar **Set Up…** buttons) calls `OnboardingModel.authorize(_:from:)`, which runs `tccutil reset` first, then opens the privacy pane via `PermissionFlowController.authorize(pane:sourceFrameInScreen:)` showing a drag panel anchored from `ScreenFrameAnchor` (an `NSView` reading screen coordinates behind the SwiftUI button).
- Never call `AXIsProcessTrustedWithOptions` with prompt (it opens System Settings without the drag panel).
- A failed reset surfaces its error in Settings without opening the grant flow. Only one permission action runs at a time (including **Remove**); both permission rows disable during reset. **Remove** stays visible even when a permission reads not granted (stale post-update TCC entries read as not granted).
- **Custom Full Disk Access probe:** `PermissionFlowGuide` registers `NotificationDatabaseAccess` for `.fullDiskAccess` on `SidebarAppDelegate.notificationDatabase`: `.granted` on open, `.notGranted` only on `SQLITE_AUTH`, `.unknown` on other errors (shown as an orange hint in Settings › Permissions while keeping the step enabled).
- **Resource bundle:** `PermissionFlow` reads `PermissionFlow_PermissionFlow.bundle` from `Bundle.main.resourceURL` (without `Bundle.module`); `just bundle` copies it into `Contents/Resources/`, never the `.app` root.
- **Login item:** `LoginItem` wraps `SMAppService.mainApp` (`unregister` for Remove).
