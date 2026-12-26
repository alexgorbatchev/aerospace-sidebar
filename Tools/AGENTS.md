# Tools (`Tools`)

Development, screenshot, and glossary capture helpers kept outside `Sources/` so the 90% `just coverage` gate does not require tests for them.

## Subdirectories

- **`Tools/NotificationSampler/`:** standalone dev app (`com.alexgorbatchev.aerospace-sidebar.sampler`, `LSUIElement = true`) built with `just sampler` (`swiftc -swift-version 6` into `.build/NotificationSampler.app`, signed like `just bundle`) and invoked by `just test-notifications [alert_timeout]` (default `600`).
  - Registers `UNUserNotificationCenter` categories `choices` (Approve, destructive Reject, Later) and `reply` (`UNTextInputNotificationAction`, placeholder `"Say something"`, send title `"Send"`), both with `.customDismissAction`.
  - Invocation: `open -g -n --stderr <log> .build/NotificationSampler.app --args <absolute CLI path> <timeout seconds> <kind>…`. Pass an absolute CLI path because `open` sets cwd to `/`. Errors go to `.build/NotificationSampler.log` (cleared before each `test-notifications` run because `open --stderr` appends).
  - Pushes each response back through the CLI as `"Notification Sampler got <action>"`. If macOS refuses notification authorization (`requestAuthorization` returns `false`), pushes a card with an **Open Settings** choice.
  - Because `removeDeliveredNotifications(withIdentifiers:)` runs asynchronously without a completion handler (and a post-exit response relaunches the app without arguments and fails), the timeout path removes unanswered notifications and polls up to 2 s until macOS no longer lists them before exiting.
  - Set its style to **Alerts** in System Settings › Notifications to test persistent variants, or to **None** / enable Focus before `just test-notifications` to exercise the database-only path.
- **`Tools/Screenshot/`:** README demo screenshot script (`screenshot.sh`) and helper (`main.swift`), run via `just screenshot [output]`.
  - Quits the running sidebar gracefully (`screenshot-helper quit <pid>` via Apple Event to that PID), launches a demo-mode copy (`--demo docs/screenshot/`), captures the panel window (`screencapture -o -l`), crops the transparent strip under the cards, and relaunches the sidebar. Requires an unlocked screen.
  - Edit `docs/screenshot/notifications.json` and `docs/screenshot/config.toml`, re-run `just screenshot`, and commit `docs/screenshot/sidebar.png`. See [Sidebar Window, UI, and Rendering](../docs/internal/window-and-ui.md#demo-mode-sidebardemo) for demo-mode behavior.
- **`Tools/Glossary/`:** SwiftPM executable target `GlossaryScenes` (not in any product, outside `Sources/`) that renders the app's real controllers with fixture data for [`glossary/`](../glossary/AGENTS.md).
  - `Scenes.swift` lists scenes, `Sidebar.swift` mounts real controllers with `Fixtures.swift`, and `Stage.swift` paints the desktop backdrop, drives a synthetic pointer, and captures windows.
  - `scenes.sh list | capture <directory> [scene…]` builds and runs with a temporary home directory; intercepts nothing, binds no socket, registers no hot key, and never activates.
  - Captures only the process's own windows by window number via `CGWindowListCreateImageFromArray` (resolved with `dlsym` because newer SDKs omit the declaration), avoiding Screen Recording permission and working over SSH.
  - SwiftUI tracks synthetic pointer moves only after the hosting view's tracking-area owner receives `mouseEntered`; `mouseMoved` alone is ignored.
