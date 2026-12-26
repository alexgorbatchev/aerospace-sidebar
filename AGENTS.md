# aerospace-sidebar

A permanent, always-visible sidebar on the macOS main display that tiled windows never cover. AeroSpace reserves the screen strip; this project supplies the window that occupies it. The sidebar replaces macOS notification banners and NotifyMeHow: it intercepts native notifications and lists them alongside notifications pushed via the `aerospace-sidebar` CLI and `aerospace-sidebar://` URLs.

## Reference routing

Load the owning guide before modifying or diagnosing the corresponding subsystem:

- **Settings, `config.toml`, typography, background, or permissions (`Sources/SidebarKit/Settings/`):** read [Settings AGENTS](Sources/SidebarKit/Settings/AGENTS.md) and [Settings, Configuration, Typography, and Permissions](docs/internal/settings.md).
- **CLI, ArgumentParser help, or `SKILL.md` (`Sources/SidebarCLI/`):** read [CLI AGENTS](Sources/SidebarCLI/AGENTS.md).
- **Tests, test doubles, or macOS desktop-safety rules (`Tests/`):** read [Tests AGENTS](Tests/AGENTS.md) before writing or running tests.
- **Dev apps, screenshot helper, or glossary scene renderer (`Tools/`):** read [Tools AGENTS](Tools/AGENTS.md).
- **UI glossary maintenance (`glossary/`):** read [Glossary AGENTS](glossary/AGENTS.md).
- **AeroSpace outer gaps, config editing/sync, popup classification, or dotfiles caveats:** read [AeroSpace Integration](docs/internal/aerospace-integration.md).
- **Sidebar panel, background strip, cards, buttons, icons, links, markdown, scrolling, blackout overlay, or demo mode:** read [Sidebar Window, UI, and Rendering](docs/internal/window-and-ui.md).
- **NotificationCenter Accessibility interception, native choices, history opener, or `RecentUserInput`:** read [System Notification Interception](docs/internal/system-notifications.md).
- **`usernoted` SQLite database, Full Disk Access, or switched-off apps (`Allow`):** read [Notification Database and Switched-Off Apps](docs/internal/notification-database.md).
- **Control socket, URL scheme, asks, pushed choices, payload limits, click actions, rules/annoyance, keys, stacking, or history persistence (`Sources/SidebarProtocol/`, `ControlServer`, `SidebarModel`):** read [Pushed Notifications, Protocol, Rules, Stacking, and History](docs/internal/pushed-notifications.md).

## Commands and CI

Swift package (`Package.swift`) driven by `justfile`:

- **Setup:** `just setup` (resolves Swift packages and installs `alerter` for `test-notifications`).
- **Build & run:** `just run` quits NotifyMeHow (`just quit-notifymehow`), quits the running sidebar gracefully (`just stop`), builds `.build/AerospaceSidebar.app` and `bin/aerospace-sidebar` (`just bundle`), and opens the app bundle.
  - Always launch the `.app` bundle, never `swift run`: the bundle supplies `com.alexgorbatchev.aerospace-sidebar`, `LSUIElement = true` (required for AeroSpace popup classification), and the `aerospace-sidebar://` URL scheme.
  - `just bundle` embeds the CLI at `Contents/Helpers/aerospace-sidebar` (signed before the outer bundle so one release archive installs both) and copies `Resources/sketchybar-app-font` and `PermissionFlow_PermissionFlow.bundle` into `Contents/Resources/`.
  - Before signing, `_stamp-sdk` runs `vtool -set-build-version` to stamp the actual macOS SDK version (verified with `vtool -show-build`): Swift 6.4 otherwise records the deployment target (`sdk 15.0`), causing AppKit compatibility mode to draw blank choice buttons with titles beside them.
  - Signed with `AEROSPACE_SIDEBAR_SIGNING_IDENTITY` (default `Developer ID Application: Alex Gorb (4XCZD8P4CJ)`). A stable signing identity preserves Accessibility across rebuilds; ad-hoc signing (`-`) loses it on every build.
- **CLI:** `just cli <args>`; agent mode `just cli-ai <args>`.
- **Manual notification testing:** `just test-notifications [alert_timeout]` (default `600`) exercises CLI, URL, native `osascript`, `alerter` alerts (Script Editor—keep it out of `apps_left_to_macos`), and `Tools/NotificationSampler` (`just sampler`, logs to `.build/NotificationSampler.log`). No recipe forces the database-only path: enable Focus or set an app's banner style to None before running `just test-notifications`. `just fill-notifications [count]` (default `20`) pushes non-stacking filler cards for scroll testing.
- **README screenshot:** `just screenshot [output]` captures `docs/screenshot/` in demo mode onto `docs/screenshot/sidebar.png` and reopens the running sidebar (requires unlocked screen).
- **Tests & coverage:** `just test` and `just coverage` run with `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1` and `--no-parallel` (see [Tests AGENTS](Tests/AGENTS.md)). `just coverage` merges `llvm-cov` across all test bundles (Swift 6.4 emits one per test target; earlier versions one combined bundle), excludes `.build/` and `Tests/`, and enforces >= 90% line and function coverage plus 100% file inclusion across `Sources/**/*.swift`.
- **Glossary:** `just glossary [CODE...]` re-captures UI media; `just glossary-check` validates offline; `devhost start --detach` serves the glossary page (see [Glossary AGENTS](glossary/AGENTS.md)).
- **Permissions & assets:** `just reset-accessibility`, `just reset-full-disk-access`, `just reset-permissions`; `just update-app-font <tag>` refreshes `Resources/sketchybar-app-font/`.
- **Release archives:** `just release-archives <version>` builds `dist/AerospaceSidebar_<version>_darwin_arm64.tar.gz`, `dist/aerospace-sidebar_<version>_darwin_arm64.tar.gz`, and `checksums.txt` (README installation depends on these names). Setting `AEROSPACE_SIDEBAR_SIGNING_IDENTITY=-` overwrites `.build/AerospaceSidebar.app` with an ad-hoc build; run `just run` afterward to restore the Developer ID build.
- **Swift toolchain wrapper (`_scratch-tmpdir`):** prefix every `swift`/`swiftc` invocation in `justfile` with `with_scratch_tmpdir`. It points `TMPDIR` at a disposable `.tmp/swift.XXXXXX` (cleaned on exit/signal because Swift leaves empty `TemporaryDirectory.*` folders; Swift 6.4's build service still leaves a few `.keep-directory` folders in system temp that recipes intentionally ignore), serializes Swift commands in one checkout via `lockf` on `.state/swift.lock` (other recipe steps like `rm`/`cp`/`codesign` can still overlap, and bare `swift` outside recipes does not acquire it), and runs in its own process group translating INT/QUIT/TERM/HUP to `SIGINT` so SwiftPM halts compile jobs cleanly (40 s kill fallback).
- **CI & releases:** `.github/workflows/ci.yml` runs `node glossary/refresh.mjs --offline` on Linux plus 10 focused `ArrivalScrollHostedTests` runs and `just coverage` with `AEROSPACE_SIDEBAR_SCREEN_TESTS=1` on `macos-26` (using `.github/actions/prepare-swift` cache and `script` for line-buffered output). `.github/workflows/release.yml` triggers on `v*` tags: runs `just coverage`, `just release-archives`, and `gh release create` with ad-hoc signing.
- **AeroSpace dev commands:** `aerospace list-monitors`, `aerospace reload-config`, `bash ~/.dotfiles/mac-apps/aerospace/select-config.sh <home|mobile|work>` (`aerospace-select`; ask first—restarts AeroSpace).

## Environment

- Reference platform: macOS 26.6.2, Xcode 27.3, Swift 6.4.4, AeroSpace 0.21.3-Beta.
- Hammerspoon and SketchyBar are not installed.

## Repository layout

- `Sources/SidebarProtocol/` — shared URL routes, payload/control-socket models, `UnixSocket`, `MessageReader`, `ControlConnection`, and `onBlockingQueue`.
- `Sources/SidebarKit/` — all app logic (panel, cards, interception, notification database, control server, rules, history, demo mode); `Sources/SidebarKit/Settings/` owns `config.toml`, Settings panes, permissions, and AeroSpace sync.
- `Sources/SidebarCLI/` — `aerospace-sidebar` CLI commands, tree help, output formatting, and socket sender.
- `Sources/AerospaceSidebar/main.swift`, `Sources/AerospaceSidebarCLI/main.swift` — minimal entry points only (unexecuted in tests, counted by coverage gate). App `main.swift` acquires `InstanceLock` (`flock` on `SidebarApp.instanceLockPath` beside the control socket) via `SidebarAppDelegate.launching(arguments:)` so only one sidebar/demo runs at a time across builds/worktrees (logs holder PID and exits if locked; allows startup with a log if the lock file cannot be opened).
- `Resources/Info.plist` — bundle id `com.alexgorbatchev.aerospace-sidebar`, `LSUIElement = true`, `CFBundleURLTypes` for `aerospace-sidebar`, `OSLogPreferences` persisting info-level logs.
- `Resources/sketchybar-app-font/` — vendored [sketchybar-app-font](https://github.com/kvndrsslr/sketchybar-app-font) (CC0; `VERSION` records release tag).
- `Tools/` — `NotificationSampler`, `Screenshot`, and `Glossary` (`GlossaryScenes` target, outside `Sources/`).
- `glossary/` — UI glossary entries, captures, and generated media.
- `skills/aerospace-sidebar/SKILL.md` — CLI agent skill (referenced by `aerospace-sidebar skill` on `alexgorbatchev/aerospace-sidebar` `main`).
- `Tests/` — `SidebarProtocolTests`, `SidebarCLITests`, `SidebarKitTests`.

## Dependencies and license boundaries

- `TOMLDecoder` (`dduan/TOMLDecoder`): AeroSpace TOML 1.1 config (`singleValueContainer()` decodes scalars only; use `unkeyedContainer()` for arrays and keyed/nested `Decodable` for tables).
- `swift-toml` (`mattt/swift-toml`, `import TOML`): app `config.toml` (TOML 1.0, Codable both ways). Both libraries export `TOMLDecoder`; import only one per file. Decode every table via `strictContainer` (`AnyCodingKey`).
- `swift-argument-parser`: CLI parsing (see [CLI AGENTS](Sources/SidebarCLI/AGENTS.md)).
- `PermissionFlow` (`jaywcjlove/PermissionFlow`): drag-panel privacy onboarding; custom `NotificationDatabaseAccess` probe; resource bundle `PermissionFlow_PermissionFlow.bundle` must be in `Contents/Resources/` (see [Settings](docs/internal/settings.md)).
- `Magnet` (`Clipy/Magnet` + `Sauce`): system-wide plain Escape hot key during blackouts (`EscapeKey.system`, see [Window & UI](docs/internal/window-and-ui.md)).
- `ViewInspector` (tests only): SwiftUI control testing (see [Tests AGENTS](Tests/AGENTS.md)).
- **Prior-art license boundary:** NotifyMeHow, SignalLadder, vorssaint-utils, and OmniWM are GPL; QuietYou and the AriSweedler, tim-hilde, and volodymyr-xn dotfiles have no license. Use them strictly as factual references—never copy their code into this MIT repository.

## Cross-cutting invariants

- **Never block Swift's cooperative thread pool** (socket I/O, `Process.waitUntilExit`, blocking `Task.detached`); dispatch blocking work through `onBlockingQueue` (`Sources/SidebarProtocol/BlockingQueue.swift`).
- **Keep the sidebar borderless with `LSUIElement = true`** so AeroSpace 0.21 classifies it as an unmanaged popup, never a tiled or workspace-bound floating window.
- **Quit gracefully with `just stop`**, never `kill`: `applicationWillTerminate` restores off-screen NotificationCenter windows to `(0, 0)`. If an alert reply field jams NotificationCenter, reset with `killall NotificationCenter`.
- **Logging:** construct loggers via `Logger(category:)` (`Logging.swift`: app bundle logs to `com.alexgorbatchev.aerospace-sidebar`, tests to `….tests`). Log each interception decision once at `info` level—never per sweep and never in `debug` closures (debug closures stay uncovered in tests and fail the coverage gate). Stream live logs with `log stream --level info --predicate 'subsystem == "com.alexgorbatchev.aerospace-sidebar"'` (persisted for `log show --info` via `OSLogPreferences`).
- **Do not use SwiftPM `Bundle.module` in `SidebarKit`:** pass `Resources/` paths explicitly (`AppIconFont.bundled(in:)`).
- **Never apply `scaleEffect` to views containing AppKit controls** (`ScrollView`, text fields, push buttons); lay them out at the target size instead.
- **Keep `.regularMaterial` beneath translucent card severity tints** so sliding cards never bleed removed card text through.
- **`SaberBorder` is intentionally disabled** (`showsSaberBorder` default `false`) for future use; do not report or delete it.

## Boundaries

- **Always:** automatically record explicit standing user instructions in the narrowest applicable `AGENTS.md` without requiring a separate request; update the relevant rule in place when it changes.
- **Always:** verify AeroSpace and AppKit behavior against current official docs instead of relying on memory.
- **Always:** treat codes such as `C07` as entries in `glossary/site/entries.js` (`glossary/captures.mjs` names their source). In the same commit as an interface change, run `just glossary CODE...` for changed parts, inspect the new pictures, and correct the text. Add entries/captures for new parts; for removed parts, delete entry, capture, and media and add the code to `retired`. Never renumber or reuse a code.
- **Always:** update `skills/aerospace-sidebar/SKILL.md` (and its `last_modified`) in the same change as any CLI command, argument, option, default, environment variable, output, or side-effect change (`skillDocumentsEveryCommandAndOption` enforces this).
- **Always (code-based work):** for changes altering executable behavior, add or update meaningful behavioral tests. Maintain >= 90% line coverage and >= 90% function coverage across non-test source of each affected first-party package (`just coverage`), including unexecuted source files and excluding `scripts/` directories. Reproduce any blocking baseline failure on the untouched base and apply the smallest prerequisite repair under policy. Do not weaken coverage gates or add token tests.
- **Ask first:** edits outside this repository (including `~/.dotfiles/mac-apps/aerospace/`) and running `aerospace-select` (restarts AeroSpace).
- **Never:** edit the generated `~/.config/aerospace/aerospace.toml`.
- **Never:** record task history, progress, handoffs, or dated user amendments in any `AGENTS.md`.
- **Never:** publish releases, tags, packages, or production deployments automatically without explicit user authorization (pushing a `v*` tag publishes a GitHub release).

## References

- AeroSpace guide (gaps, monitor patterns, floating, callbacks): <https://nikitabobko.github.io/AeroSpace/guide>
- AeroSpace commands (`fullscreen`, `macos-native-fullscreen`, `layout`): <https://nikitabobko.github.io/AeroSpace/commands>
- AeroSpace config generator: `~/.dotfiles/mac-apps/aerospace/select-config.sh`
