# CLI (`Sources/SidebarCLI`)

Local rules for the `aerospace-sidebar` CLI, its ArgumentParser help tree, output contract, and agent skill synchronization.

## Reference routing

- Before modifying control socket framing, `ExchangeError`/`AnswerError`, `AskConnection`, `NotificationPayload` limits, or URL validation (`Sources/SidebarProtocol/`): read [Pushed Notifications, Protocol, Rules, Stacking, and History](../../docs/internal/pushed-notifications.md).

## Module map

- `Sources/AerospaceSidebarCLI/main.swift` — minimal process entry point only; calls `SidebarCLI.runProcess()` (keep logic out of `main.swift` because it stays unexecuted under the 90% coverage gate).
- `Sources/SidebarCLI/SidebarCLI.swift` — `runProcess()` (ignores `SIGPIPE` before running) and `main(arguments:context:)` (in-process entry called by tests), error reporting, and exit codes.
- `Sources/SidebarCLI/Commands.swift` — CLI commands and `TitledValue` (`TITLE=VALUE` split at first `=`).
- `Sources/SidebarCLI/CommandTree.swift` — full subcommand tree rendered as group `discussion`.
- `Sources/SidebarCLI/CLIContext.swift` — output mode (`AGENT=1`), `~` path folding, `hostApp` detection (`__CFBundleIdentifier`, `TERM_PROGRAM` via `terminalPrograms`, skipping own bundle ID and unknown LaunchServices apps, fallback `terminal`), and injected I/O.
- `Sources/SidebarCLI/SocketNotificationSender.swift` — control socket client, app launch + connect-only retry (`ENOENT`/`ECONNREFUSED` within `launchTimeout` 5 s).

## Standing contracts

- **Skill sync (mandatory):** update [SKILL.md](../../skills/aerospace-sidebar/SKILL.md) (and its `last_modified` timestamp) in the same change as any CLI command, argument, option, default, environment variable, output, or side-effect change. `skillDocumentsEveryCommandAndOption` fails CI/tests if any command or long option is undocumented.
- **ArgumentParser tree help:** `swift-argument-parser` lists only direct subcommands, so command groups hide children (`shouldDisplay: false`) and render the full tree via `CommandTree` in `discussion`. Trim tree lines to `width - 1` (the help wrapper wraps lines filling full width) and render with `fullMessage(for:columns:)` at the same width. Help requests surface as ArgumentParser's internal `CommandError`, not `CleanExit`; `ArgumentParserToolInfo` is not exported, so tests decode `--experimental-dump-help` JSON with local types.
- **Agent output & exit codes:**
  - In `AGENT=1` mode, every failure is a single `ERR: <code>: <detail>` line to stderr: ArgumentParser errors emit `usage` (exit `64`, using `message(for:)` without the usage block), payload errors emit `invalid` (exit `1`), unexpected errors emit `failed` (exit `1`). Only `--help` and `--experimental-dump-help` use `fullMessage`. Completion scripts (`--generate-completion-script`) emit clean output without `ALERT:`.
  - Exit codes: `0` success/help, `1` invalid/delivery/unconfirmed/`no_answer`, `2` ask `dismissed`/`timeout`, `64` invalid arguments, `74` (`EX_IOERR`) `output_write_failed`.
- **Retry safety:** never resend a notification after `UnixSocket.send` wrote it in full (`no_reply` warns the push may still appear; an unconfirmed `ask` closes its connection so the server withdraws the card and `CLIError.askNotConfirmed` notes asking again is safe).
- **Signal disposition isolation:** ignore `SIGPIPE` strictly in `SidebarCLI.runProcess()` (never in `main(arguments:context:)`), because all three test targets share one process and ignoring `SIGPIPE` in-process would mask missing `SO_NOSIGPIPE` on sockets. Test EPIPE (`EX_IOERR` 74 / `output_write_failed`) with Swift Testing's `#expect(processExitsWith:)` exit test.
