---
review_sha: 3727a6da0910fdc36ef6bdab4ef8f377308b2683
reviewed_at: 2026-12-23T14:11:34Z
---

# Review Summary

- Findings: critical=0, moderate=0, minor=0
- Coverage: 96.95% lines, 92.63% functions, 93.98% regions (target: 90%)
- Test status: pass: 936 tests (49 protocol, 811 app, 76 CLI)

The first full review covered every source file, the CLI, the `justfile`, both workflows and the documentation. No problem it found is open; [Issue Lifecycle](#issue-lifecycle) lists what was fixed.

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

None open.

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

None open.

## File Size and Modularity

None open.

## API and Design Gaps (libraries only)

Not applicable: an application and its CLI.

# Test Results

- Commands run: `just coverage`
- Result: pass: 936 tests (49 protocol, 811 app, 76 CLI)
- Failures: none

# Test Coverage

- Overall: 96.95% lines, 92.63% functions, 93.98% regions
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
- Fixed after the review:
  - REV-001: an `aerospace` or `tccutil` command that takes longer than 30 s is ended with everything it started and reported as failed; while AeroSpace does not answer, its config is left alone or restored, and Settings says so.
  - REV-002: notifications the database lists together are saved once.
  - REV-003: `SidebarNotification.swift` and `NotificationCard.swift` hold what moved, unchanged, out of `SidebarModel.swift` and `SidebarView.swift`; the protocols the model works through moved beside their implementations.
  - REV-004: every test suite in the five largest files has a file of its own, named after it.
  - REV-005: a SwiftUI fault, reproduced with nothing but SwiftUI: a new view's text fields can take the height of fields laid out shortly before in another font. An open window's fields did once in CI, after a cancelled font preview, and never in about 1600 font changes outside the app. The app sets all its fields in one font, so a borrowed height shows only around a font change, until the next one or a relaunch; it is not worked around there. The tests that compare heights recognize such fields, measure again, and log it as a known issue.
- Still open: none
- Partially fixed: none
