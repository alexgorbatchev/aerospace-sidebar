---
review_sha: 3727a6da0910fdc36ef6bdab4ef8f377308b2683
reviewed_at: 2026-12-23T14:11:34Z
---

# Review Summary

- Findings: critical=0, moderate=1, minor=4
- Coverage: 96.90% lines, 92.47% functions, 93.98% regions (target: 90%)
- Test status: pass: 924 tests (49 protocol, 799 app, 76 CLI), locally and in CI; one earlier CI run failed (REV-005)

The first full review covered every source file, the CLI, the `justfile`, both workflows and the documentation. The problems left open are below, and [Issue Lifecycle](#issue-lifecycle) lists what was fixed with it.

# Project Review Runbook

- Last verified at: 2026-12-23T14:11:34Z (3727a6da0910fdc36ef6bdab4ef8f377308b2683)
- Setup/install commands:
  - `just setup`
- Test commands:
  - `just test`
  - One suite: `just _scratch-tmpdir swift test --no-parallel --filter <SuiteName>`
- Coverage commands:
  - `just coverage`
- Build/typecheck/lint commands:
  - `just bundle` (app bundle and CLI, signed); there is no separate lint command
- Required env/services/fixtures:
  - macOS 26 with a window-server session and an unlocked screen
  - `AEROSPACE_SIDEBAR_SCREEN_TESTS=1` adds the tests that show windows on screen; CI sets it, a desk leaves it out
  - `AEROSPACE_SIDEBAR_SIGNING_IDENTITY=-` signs ad hoc on a machine without the Developer ID identity
- Monorepo/package working-directory notes:
  - One Swift package; run every command from the repository root
- Known caveats:
  - Swift commands in one checkout wait for each other on `.state/swift.lock`
  - The toolchain decides how release builds draw: compare a release bundle with a debug one after an Xcode change (`_stamp-sdk` in the `justfile`)
  - Swift 6.4 builds one test bundle per target, Swift 6.3 one for the package; `just coverage` reads both

# Findings by Category

## Correctness Bugs

### [REV-001] [minor] A stuck `aerospace` or `tccutil` command blocks its step until the app restarts

- Location: `Sources/SidebarKit/SystemCommand.swift` (`SystemCommand`)
- Current behavior: the command is waited for without a time limit. If it never exits, `AeroSpaceSync.isUpdating` stays true, so later syncs only queue, or a permission row stays disabled.
- Expected behavior: a command that runs far past its usual time is ended and reported like a failed one.
- Why it matters: the config stops following the sidebar without saying so. No hang has been observed; both tools normally answer in well under a second.

### [REV-005] [minor] Text fields in Settings are rarely measured at another font's height

- Location: `Sources/SidebarKit/Settings/SettingsPanes.swift` (`NumberField`) and the other text fields of the Settings panes
- Current behavior: seen twice. In one local capture of Settings › Appearance at 13 points, the Size field was about 38 points tall instead of 24, the height of a field at 26 points, which that window never used but an earlier test in the process had. In one of eleven full CI runs (macOS 26.7.3, Xcode 26.6), every text field kept its 26-point height after a font preview was cancelled, and `arrowsLeaveTheNumberOnItsRowsBaseline` and `previewResizesWindowAndCancelRestoresIt` failed; a rerun of the same commit passed.
- Expected behavior: a field is as tall as its own font needs.
- What was tried: about 400 preview cycles locally and on CI, with the panes' scroll view, starting size and arrow sizes each switched off in turn, and eight full suites on CI for this version and for `e188796`. None failed, so neither the cause nor whether this round's changes play a part is established. A measurement reused between windows would explain both cases.
- Why it matters: the fields stay usable, but a pane can look broken until it is laid out again, and CI can fail without a code change. If those two tests fail together, compare the field heights they report before rerunning.

## Security Issues

None open. The control socket's mode and peer check, the limits on `aerospace-sidebar://` URLs and the way replies reach commands (environment only) hold.

## Project-Specific Policy Violations (always critical)

None open.

## Cross-Component Contract Misalignment

None open.

## Stub Implementations

None.

## Unfinished Features

None. `SaberBorder` is switched off on purpose (`AGENTS.md`, Architecture item 2).

## Dead Code

None open.

## Overlapping Functionality and Responsibility Drift

None open.

## Optimization Opportunities

### [REV-002] [minor] Notifications listed at launch are saved one at a time

- Location: `Sources/SidebarKit/SidebarModel.swift` (`SidebarModel.add(_:)`), called per record by `NotificationDatabaseMonitor`
- Current behavior: each record the database lists after a launch encodes and writes `notifications.json` and `received.json` in full on the main actor: 0.67 s for 200 notifications in a debug build.
- Expected behavior: a batch is saved once.
- Why it matters: only after a long time not running, and only as the app starts; ordinary arrivals cost about 3 ms each.

## File Size and Modularity

### [REV-003] [moderate] The model and the view files hold several responsibilities each

- Location: `Sources/SidebarKit/SidebarModel.swift` (over 900 lines), `Sources/SidebarKit/SidebarView.swift` (over 850 lines)
- Current behavior: `SidebarModel.swift` holds the `SidebarNotification` value type with its click descriptions and coding, the performer, asker and native-notification protocols, and the model. `SidebarView.swift` holds the panel content, the list with its notes and the whole `NotificationCard`.
- Expected behavior: `SidebarNotification.swift` (value type, `ClickAction`, `NativeChoices`), `NotificationHandling.swift` (the protocols), and `NotificationCard.swift` with its layout constants, each moved without changes.
- Why it matters: most changes to cards touch both files, which makes parallel work conflict and reviews slow.

### [REV-004] [minor] The largest test files cover several types

- Location: `Tests/SidebarKitTests/SettingsWindowTests.swift`, `NotificationInterceptionTests.swift`, `SidebarViewTests.swift`, `SidebarModelTests.swift`, `NotificationCenterMonitorTests.swift` (each over 1100 lines)
- Current behavior: for example, `SettingsWindowTests.swift` holds the editor, pane and window suites, and `SidebarModelTests.swift` also holds `WorkspaceActionPerformerTests`.
- Expected behavior: one file per suite, named after it.
- Why it matters: finding a suite by file name fails, and unrelated changes meet in one file.

## API and Design Gaps (libraries only)

Not applicable: an application and its CLI.

# Test Results

- Commands run: `just coverage`
- Result: pass: 924 tests (49 protocol, 799 app, 76 CLI), locally and in CI; one earlier CI run failed (REV-005)
- Failures: none

# Test Coverage

- Overall: 96.90% lines, 92.47% functions, 93.98% regions
- Target: 90%
- Below-target areas: the gate is overall. Files under 90% of lines: both `main.swift` and `EscapeKey.swift` (0%, the real entry points and hot key), `LoginItem.swift` 52.6%, `SaberBorder.swift` 72.5% (switched off), `SystemSettingsNotificationSwitch.swift` 77.2%, `InstanceLock.swift` 84.4%, `ColorWell.swift` 84.9%, `ActivationYielder.swift` 86.3%, `SidebarAppDelegate.swift` 87.0%, `SocketNotificationSender.swift` 89.3%, `PermissionGuide.swift` 89.7%

# Issue Lifecycle

- Fixed this round:
  - Interception: notifications with buttons that a rule hides are closed instead of returning on screen; a slow NotificationCenter no longer drops hidden notifications or leaves the monitor without events; a panel opened by a refused clock press is closed; changed notification settings apply to what is on screen at once; records with only a subtitle are listed; the app switches are watched again once they can be read.
  - Settings: large fonts keep Save and Cancel on the screen; a minimized window keeps its draft; tooltips show; Return, Escape and ⌘W work; the font panel follows typed sizes; Cancel takes back a failed save, and a second attempt no longer blames the file; an uninstalled font in the file blocks nothing else; errors read as sentences; Remove buttons have names for VoiceOver.
  - Data safety: an invalid or missing `config.toml` no longer trims the history to the default limits.
  - Cards: a link or command that cannot start keeps its card and says why; older cards show their day; cards of apps switched off later survive unrelated settings changes.
  - AeroSpace: a failed automatic update shows a note; Copy Settings keeps the config's own gaps.
  - CLI: text may start with a dash; empty commands are refused; completion scripts are clean with `AGENT=1`; the "not installed" message names the release page.
  - Appearance: pop-ups and stepper arrows grow with the font; the settings path shows whole when it fits; the details of low cards and the stack count reach 4.5:1 contrast.
  - Build: `just coverage` reads Swift 6.4's test bundles. Blank push buttons in release builds were found in this review and fixed separately (`e188796`).
- Still open: REV-001, REV-002, REV-003, REV-004, REV-005
- Partially fixed: none
