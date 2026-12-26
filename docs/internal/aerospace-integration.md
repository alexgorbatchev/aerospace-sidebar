---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# AeroSpace Integration

macOS has no public API for reserving screen space (no AppBar or strut equivalent); only the menu bar and Dock shrink `NSScreen.visibleFrame`. `aerospace-sidebar` splits space reservation (AeroSpace per-monitor outer gaps) from window presentation (`SidebarPanelController`).

## Module files

- `Sources/SidebarKit/AeroSpaceConfig.swift` — parses both outer gaps from AeroSpace's TOML 1.1 config (`TOMLDecoder`).
- `Sources/SidebarKit/Settings/AeroSpaceConfigEditor.swift` — analyzes and rewrites the managed gap block and float rule in place.
- `Sources/SidebarKit/Settings/AeroSpaceSetup.swift` — atomic config edits, `.bak` backup, symlink resolution, dry-run validation, and reload.
- `Sources/SidebarKit/Settings/AeroSpaceSync.swift` — app-wide sync coordinator, file watching, rejection tracking, and Settings › Sidebar state.
- `Sources/SidebarKit/FileWatcher.swift` — `FileWatcher`, `FileWatchers`, and `URL.symlinkTarget`.
- `Sources/SidebarKit/SystemCommand.swift` — runs `aerospace` and `tccutil` off the cooperative pool (`onBlockingQueue`) with a 30 s timeout (`SystemCommand.timedOut`, status `124`, kills process group).

## Space reservation and managed block

Tiled windows on the target monitor stop short of the sidebar strip via a per-monitor outer gap:

```toml
[gaps]
outer.<side> = [{ monitor."<pattern>" = <sidebar-width + 5> }, 5]   # 5 = existing default on other monitors
```

Monitor patterns use AeroSpace's `workspace-to-monitor-force-assignment` syntax: `main`, `secondary`, a 1-based left-to-right index, or a case-insensitive regex substring of the monitor name. The last array element is the fallback.

- `[sidebar]` in `config.toml` (`side`, default `right`, and `width`) is the single source of truth; `SidebarPanelController` re-pins on every change. Never hardcode the width elsewhere or derive it from AeroSpace's config.
- The sidebar targets `monitor.main` (System Settings → Displays → "Use as: Main display"). The `main` entry on `outer.<side>` minus its trailing fallback equals the sidebar width, preserving the regular gap between the sidebar and tiled windows.
- `AeroSpaceConfigEditor.analyze` locates AeroSpace's config using AeroSpace's own precedence: `~/.aerospace.toml` or `${XDG_CONFIG_HOME:-~/.config}/aerospace/aerospace.toml` (error if both exist).
- On the sidebar's side, only a leading `monitor.main` entry counts (`AeroSpaceConfig.Gap.certainReservedWidth`), because AeroSpace applies the first matching pattern and an earlier name, index, or `secondary` pattern can match the main monitor. Settings › Sidebar warns when other patterns precede `main` (`Analysis.mainEntryWidth` tracks its width wherever it appears). On the opposite side, any `main` entry wider than the fallback counts (`AeroSpaceConfig.Gap.reservedWidth`).
- The editor maintains a managed block (`# >>> aerospace-sidebar …` to `# <<< aerospace-sidebar <<<`) inside `[gaps]` owning `outer.left` and `outer.right`:
  - Preserves other monitors' entries and both fallbacks, puts `main` first on the sidebar's side, and removes a strip-reserving `main` entry from the opposite side.
  - Moves existing `outer.left`/`outer.right` assignments into the block when none exists, lifting immediately preceding comments and trailing comments above the block.
  - Keeps only the two assignments inside `[gaps]`: TOML forbids a duplicate `[gaps]` table, and `[gaps.outer]` collides with dotted `outer.top`/`outer.bottom` keys.
  - Appends a missing float rule with `# Added by aerospace-sidebar`.

## Sync lifecycle and safe edits

`AeroSpaceSync.sync()` repairs mismatches unless the config already matches or is missing:

- **Triggers:** launch, disk changes (`FileWatchers` on both candidate paths and any symlink target via `AeroSpaceSetup.configsToWatch()`, re-resolved on every report, watching the parent directory or nearest existing ancestor with a 1 s debounce), and `[sidebar]` changes (Save or hand edit of `config.toml`).
- **Symlink handling:** resolve targets with `destinationOfSymbolicLink` (`URL.symlinkTarget`), not `resolvingSymlinksInPath()` (which leaves broken symlinks unchanged). Watching the target's directory detects a target removed and recreated later.
- **Queuing and rejections:** changes arriving mid-update (including during Update Config or Write Again) are queued. An edit rejected by AeroSpace is cached with its config text and `[sidebar]` tuple so automatic syncs skip retrying it and avoid a write/restore watcher loop. Manual **Update Config** and **Write Again** always attempt the edit and clear the cached rejection (rejections can be transient during AeroSpace restarts).
- **Failure reporting:** a failed automatic update logs the error and sets `AeroSpaceSync.failure`, shown as a sidebar note (`SidebarModel.aeroSpaceProblem`: **Settings…** opens Sidebar, **Dismiss**) until an update succeeds, the config reserves the strip, or the config disappears. Generated configs that drop the block are repaired after regeneration.

`AeroSpaceSetup.apply` enforces safe, validated writes:

- Writes a single backup (`aerospace.toml.bak`) with the original config's file permissions. Atomic writes preserve an existing file's permissions on macOS 26.6, so edits to the config and `config.toml` keep theirs; the backup is created as a separate file and copies permissions explicitly. Symlinked configs are edited at `URL.symlinkTarget`.
- When AeroSpace (`bobko.aerospace`) is running, runs `aerospace reload-config --dry-run --no-gui` before and after editing, then reloads. (When AeroSpace is not running, the CLI cannot connect and would falsely fail.)
- Only newly introduced diagnostic paragraphs trigger a restore: `ReloadConfigCommand` joins diagnostics with blank lines, and non-blocking warnings (e.g. unknown keys without `preventConfigReload`) may already exist. Array indices (such as `gaps.outer.right[1]`) are normalized out of the comparison because inserting/removing gap entries shifts indices. Edits leaving only pre-existing diagnostics succeed as `Outcome.updatedWithExistingProblems`.
- Re-reads the config after the pre-edit check so concurrent saves are not clobbered.
- Timeout (`SystemCommand.timedOut`, 30 s) and concurrent-edit behavior:
  - Pre-edit check times out: write nothing.
  - Post-edit check times out: restore original and treat as rejected (`SetupError.unanswered`).
  - Reload times out: keep the edit and report `Outcome.updatedWithoutAnswer`.
  - Restore runs only if the file still matches the edit written; if replaced during the post-edit check, keep the newer file (`SetupError.rejectedAndReplaced`).

### Settings › Sidebar actions

- **Update Config:** updates the AeroSpace config to match the saved `[sidebar]` (not unsaved draft).
- **Write Again** (`AeroSpaceSync.update(rewritingBlock: true)`): rewrites the managed block even when the config already matches (moving an unmanaged matching gap into the block), validating and reloading as usual.
- **Copy Settings:** offered when the editor refuses unsafe layouts (multi-line arrays, tables with several monitors, or an incomplete/misplaced block). Copies the managed block with the config's current gaps plus the float rule if missing.
- Never creates a missing AeroSpace config: a config without `[mode.main.binding]` drops AeroSpace's default key bindings.

## Keeping AeroSpace from managing the sidebar

AeroSpace 0.21 (`isWindowHeuristic` in `AxUiElementWindowType.swift`) classifies any window of an `.accessory` app with no close button as a popup. Popups are never tiled, never assigned to a workspace, never hidden on workspace switches, and never trigger `on-window-detected`.

- Keep the sidebar panel borderless and `LSUIElement = true` in `Resources/Info.plist`. (A merely floated window belongs to one workspace and disappears when that workspace switches.)
- Keep the fallback float rule in `base.toml` and managed additions:
  ```toml
  [[on-window-detected]]
  if = 'test %{app-bundle-id} = com.alexgorbatchev.aerospace-sidebar'
  run = 'layout floating'
  ```

## Coverage limits

- AeroSpace `fullscreen` respects outer gaps unless invoked with `--no-outer-gaps`.
- Floating windows sit outside the tiling tree; gaps do not apply. Native green-button zoom sizes them to `visibleFrame`, extending under the sidebar.
- macOS native fullscreen (`macos-native-fullscreen` or green button) opens a separate Space and ignores gaps. The sidebar hides there (`.fullScreenNone`), while notifications continue to be intercepted and listed for when a desktop Space returns.

## Dotfiles generator caveats

- `~/.config/aerospace/aerospace.toml` is generated by `~/.dotfiles/mac-apps/aerospace/select-config.sh` (alias `aerospace-select`, which restarts AeroSpace). Never edit `~/.config/aerospace/aerospace.toml` directly; ask first before editing `~/.dotfiles/mac-apps/aerospace/` or running `aerospace-select`.
- `select-config.sh` appends `configs/<profile>.toml` after `base.toml`, preserves the current generated config's managed block, and writes atomically. Because `[gaps]` lives in `base.toml`, placing `[gaps]` in a profile file causes a duplicate-table TOML error.
- `base.toml` binds `alt-f = 'fullscreen'` across all profiles. Do not add `--no-outer-gaps` (fullscreen windows would cover the sidebar). In the generated file this binding appears below `# --- Profile: <name> ---` because profile bindings are injected right after `[mode.main.binding]`, not because it is profile-specific.
- Monitor names vary across profiles (observed patterns in `configs/*.toml`: `^MAG321.*`, `DELL U3417W`, `DELL U3415W`, `^LG.*`, `EM160TP.*`, `Z1-7`, `built-in`, `secondary`; `work` profile monitors: `LG UltraFine`, `EM160TP-A`, `Built-in Retina Display`). Always target `main` rather than monitor names so the gap follows the main display in every profile.

## References

- AeroSpace guide (gaps, monitor patterns, floating, callbacks): <https://nikitabobko.github.io/AeroSpace/guide>
- AeroSpace commands (`fullscreen`, `macos-native-fullscreen`, `layout`): <https://nikitabobko.github.io/AeroSpace/commands>
- AeroSpace config generator: `~/.dotfiles/mac-apps/aerospace/select-config.sh`
