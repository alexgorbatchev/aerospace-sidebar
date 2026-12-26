---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# Pushed Notifications, Protocol, Rules, Stacking, and History

This document covers the URL scheme and Unix control socket trust boundaries, interactive asks, pushed choices, payload limits, click actions, rules/annoyance scheduling, keyed and content stacking, and history persistence.

## Module files

- **`Sources/SidebarProtocol/`:** `SidebarRequest.swift` (URL routes, `NotificationPayload`, `NotificationSeverity`, `NotificationAction`, `PushedChoice`, `ControlRequest`, `ControlResponse`, `AskAnswer`), `ControlSocket.swift` (`UnixSocket`, `MessageReader`, `ControlConnection`, `ExchangeError`, `AnswerError`), `BlockingQueue.swift` (`onBlockingQueue`).
- **`Sources/SidebarKit/`:** `ControlServer.swift` (`AskConnection`, `NotificationAsking`), `SidebarNotification.swift`, `SidebarModel.swift`, `WorkspaceActionPerformer.swift`, `FileNotificationStore.swift`, `Settings/NotificationRule.swift` (`NotificationRules`), `NotificationAnnoyance.swift`.

## Entry points and trust boundaries

### URL scheme (`aerospace-sidebar://notification/push`)

Handled in `SidebarAppDelegate.application(_:open:)`. Any process or web page (after browser confirmation) can open it.

- **Restricted capabilities:** never allow `run` actions, reply fields, or asks.
- **Allowed parameters:** `title`, `subtitle`, `body`, `markdown` (`1`), `severity`, `icon`, `open` (`http`/`https` only), `choice` (repeatable `TITLE=URL` split at first `=`, URL `http`/`https` only via `SidebarRequest.webURL`), and `key`.
- `SidebarRequest.url()` refuses non-link choices (`actionNotAllowedInURL`) and titles containing `=` (`equalsInURLChoiceTitle`).
- Source label comes from Apple Event `keySenderPIDAttr`, else `"URL"`.

### Control socket (`$(getconf DARWIN_USER_TEMP_DIR)com.alexgorbatchev.aerospace-sidebar.sock`)

Trusted local CLI path—the only entry point permitted to attach `run` actions, reply fields, or asks.

- **Permissions and auth:** mode `0600` in the per-user temp directory; peer UID verified with `getpeereid`.
- **Framing:** one compact JSON `ControlRequest` per connection, newline-delimited (`UnixSocket.writeMessage` appends `\n`; `MessageReader` splits on `\n`, reads trailing bytes on EOF, and rejects messages over `UnixSocket.maxMessageSize` with `EMSGSIZE`). Clients do not half-close their write side because the server monitors EOF to detect ask hang-ups.
- **`SO_NOSIGPIPE`:** enabled via `UnixSocket.disableSIGPIPE` on every socket (listener and accepted connections) so early client disconnects never kill the app.
- **Immediate ACK and retry contract:** the server replies `ControlResponse(error: nil)` directly from its socket queue as soon as decoding and `ControlRequest.validate()` pass (only asks carry `answer` choices, and asks carry at least one and only `answer` choices), then dispatches `ControlServer.Request` asynchronously to the main actor. This prevents main-actor stalls (e.g. post-wake NotificationCenter) from causing CLI timeouts and duplicate pushes.
- `UnixSocket.send` classifies failures via `ExchangeError`: `tooLarge` (checked before connecting), `notConnected`, `notSent`, and `noReply` (written in full; server may still deliver). `SocketNotificationSender` launches the app and retries only `ENOENT`/`ECONNREFUSED` (`meansNoListener`) within `launchTimeout` (`5 s`). Never resend after a full write (`CLIError.noReply` / `no_reply`). Exception: for an unconfirmed ask, the CLI closes the connection so the server either never delivers or removes the card on hang-up (`CLIError.askNotConfirmed` says asking again is safe).

## Asks (`ControlRequest.askNotification`)

- After sending the ACK, `ControlServer` keeps the socket open as an `AskConnection` in non-blocking mode so a stalled client (e.g. Ctrl-Z) never blocks the accept queue.
- A `DispatchSourceRead` on the server queue watches for client hang-up (0 bytes or error from Ctrl-C or `--timeout`), invoking the main-actor hang-up handler to remove the card unanswered (`SidebarModel.ask(_:asker:)`).
- Once an answer is ready, a `DispatchSourceWrite` streams one `AskAnswer` line (`answered(choice:reply:)` or `dismissed`) and closes the descriptor.
- `ControlServer.stop()` closes all pending asks so quitting the app terminates waiting CLIs with `CLIError.noAnswer` (`no_answer`, exit `1`).
- `SidebarModel` tracks askers by card ID outside the persisted list; `settleAsks()` runs on every list change (and when a rule hides or retention rejects an ask) to answer `dismissed` for any vanished card.
- The CLI waits on a Dispatch thread via `ControlConnection.answer(within:)` (`SO_RCVTIMEO` updated from remaining time), exiting `2` on `dismissed`/`timeout`.
- Restored cards from `notifications.json` drop answering choices via `SidebarNotification.withoutAnswers` because their client connections are gone.

## Pushed choices, payload limits, and click actions

- **Pushed choices (`PushedChoice`):** title plus `run` (login shell `-lc`, `AEROSPACE_SIDEBAR_CHOICE` set to title, `AEROSPACE_SIDEBAR_REPLY` set to reply text when `asksForText`), `open` (`http`/`https`, never `asksForText`), or `answer` (ask only). Choice titles and reply text reach commands strictly through `Process.environment` merged over the app environment (`NotificationActionPerforming.run(_:in:environment:)`), never interpolated into command strings. Replies must satisfy `PushedChoice.fits(reply:)` (`maxReplyLength`, no NUL). Run and link choices persist across relaunches.
- **Field limits (`NotificationPayload`):**
  - `open` URL: `maxOpenURLLength` (`8192`); `run` command: `maxCommandLength` (`4096`); working directory: `PATH_MAX`; `key`: `maxKeyLength` (`128`, non-whitespace, refused on asks via `keyOnAsk`).
  - Choices: at most `NotificationPayload.maxChoices` (`8`) with unique, non-empty titles up to `PushedChoice.maxTitleLength` (`64`); `run` requires a non-empty command.
  - Every character limit also enforces `maxBytesPerCharacter` (`4`) UTF-8 bytes per character (bounding stacked combining marks/emoji sequences).
  - **NUL rejection:** commands, working directories, choice titles, and replies reject NUL (`SidebarRequestError.nulCharacter`, also guarded in `WorkspaceActionPerformer.run`). `Process` throws an uncatchable Objective-C exception on NUL arguments/environment, aborting the app before `applicationWillTerminate` restores NotificationCenter windows.
  - Whole-message JSON size is checked against `UnixSocket.maxMessageSize` before connecting (`too_large`).
- **Click actions (`WorkspaceActionPerformer`):**
  - `open`: LaunchServices.
  - `run`: user's login shell from `getpwuid` with `-lc` in the CLI's working directory, stdout/stderr discarded.
  - `activateApp` (fallback when a native notification cannot be opened directly): launches/activates via `NSWorkspace.openApplication` (unlike `NSRunningApplication.activate()`, which cannot launch and may be declined on macOS 14+ from an inactive sidebar), resolving `bundleIdentifier` to a running instance first (distinguishing Xcode vs Xcode-beta), then LaunchServices, falling back to running app name only when no bundle ID exists. `WorkspaceActionPerformer.app(standingFor:)` walks out of nested agent/background-only helpers (`LSUIElement`/`LSBackgroundOnly` Boolean or string in `Info.plist`, such as `Google Chrome Helper (Alerts)`) to the enclosing GUI app while preserving standalone GUI sub-apps like Simulator inside Xcode.
  - Startup failures (missing URL handler, vanished working directory) keep the card and any typed reply and display `SidebarModel.actionProblem` (also shown under the card during a blackout) until an action succeeds.
- **CLI host app icon:** `notification push` sets `bundleIdentifier` from `CLIContext.hostApp` (`__CFBundleIdentifier`, else `TERM_PROGRAM` via `CLIContext.terminalPrograms`, skipping the sidebar's own bundle ID and unknown LaunchServices apps); without one and without `--icon`, falls back to the font's `terminal` icon.

## Severity, rules, and annoyance scheduling

- **Ordering:** `low < normal < high < critical`, then newest first; excess entries past `max_count` (default `200`) drop least severe, oldest first.
- **Rules (`SidebarSettings.Rule`, `NotificationRules`):** `[[rules]]` match `source`, `title`, `subtitle`, `body` with case-insensitive Swift `Regex` substring search (omitted matches anything; at least one pattern required). `action` is `hide` or a severity. Optional `display` is `sidebar` (default), `jiggle`, or `blackout`; `interval_minutes` is `1...1440` (default `5`).
  - `SidebarModel.add` evaluates rules before stacking; the first matching rule wins.
  - Updating rules calls `SidebarModel.apply(rules:)`, re-evaluating each listed card from its original `postedSeverity` so cards move, restack (keeping the first card's `postedSeverity`), or disappear when hidden. Hidden native notifications are not listed, so the interceptor closes them (unless left to macOS).
- **Annoyance cycle (`NotificationAnnoyance`):**
  - Only the oldest eligible card owns the active cycle, waiting a full `interval_minutes` before its first interruption and between jiggles.
  - New arrivals and stacks preserve the active owner and deadline; dismissing or acting on the owner starts a full interval for the next eligible card.
  - Once active, a blackout has no deadline and protects its owner card from retention pruning and capacity eviction. Removing/changing its rule stops or reschedules it; relaunch starts a fresh countdown for restored cards.

## Keys, stacking, and history persistence

- **Keyed stacking (`NotificationPayload.key`):** `SidebarNotification.stacks(with:)` matches two keyed cards by identical `(key, source)` regardless of content (source scoping prevents URL pushes from hijacking CLI cards). `stacking(_:)` replaces content with the newer push, increments `occurrences`, and moves the card to newest. A card with an open reply draft accepts no stacks; a hiding rule on a keyed push leaves the existing card untouched. `received` folds keyed pushes identically so Settings › Rules previews reflect current card content.
- **Content stacking:** unkeyed notifications stack only with unkeyed notifications matching `hasSameContent` (`source`, `bundleIdentifier`, `title`, `subtitle`, `body`, `markdown`, `severity`, `icon`, `invalidIcon`, `action`, `shownByMacOS`, `nativeChoices`, `pushedChoices`). Asks and cards being replied to never stack. Stacked native notifications retain up to `SidebarNotification.maxNativeIdentifiers` (`20`) UUIDs newest-first and release older ones to close on the next sweep. `SidebarView` keys cards by `(id, occurrences)` so restacking fades out/in rather than sliding across translucent cards. (Distinct from the interceptor's 10 s dedupe of duplicate NotificationCenter reports.)
- **History (`FileNotificationStore`):** persists `notifications.json` and `received.json` under `~/Library/Application Support/com.alexgorbatchev.aerospace-sidebar/` on every change.
  - Drops entries older than `retention_hours` (default `24`) on load and every minute; `add` rejects already-expired notifications so old database records never evict newer cards.
  - `received.json` keeps pre-rule arrivals (including dismissed, cleared, and hidden notifications) under the same limits for Settings › Rules matching.
  - `FileNotificationStore.load` skips and logs individual undecodable entries rather than discarding the entire file. `SidebarModel` has no default store so tests never write production files (and keeps `received` in memory when `receivedStore` is nil).
