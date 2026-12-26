# Tests (`Tests`)

Safety invariants, required test doubles, and macOS window-server caveats for `SidebarProtocolTests`, `SidebarCLITests`, and `SidebarKitTests`.

## Commands and execution requirements

- Run full suite: `just test`
- Run one suite: `just _scratch-tmpdir swift test --no-parallel --filter <SuiteName>`
- Run coverage gate (>= 90% lines and functions over `Sources/`, every `Sources/**/*.swift` included): `just coverage`
- Both recipes run serially with `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1` and `--no-parallel`:
  - Strict 1-thread cooperative pool catches blocking calls (`read`/`accept`/`write`, `Process.waitUntilExit`, blocking `Task.detached`) locally instead of deadlocking on 3-core CI runners. Route blocking work through `onBlockingQueue` (`Sources/SidebarProtocol/BlockingQueue.swift`).
  - `--no-parallel` prevents concurrent AppKit/SwiftUI setup from starving timed main-actor checks (serial cases do not disable concurrency inside a test).
- **Screen unlock:** window-server tests (e.g. `transparentListAreaRetainsMouseEvents` with `AEROSPACE_SIDEBAR_SCREEN_TESTS=1`, and `ArrivalScrollHostedTests`) fail while the screen is locked because lock shield windows intercept hit tests and stall scroll animations. Unlock before running `just test` or `just coverage`.
- **Interrupted runs:** killing `swift test` (Ctrl-C, `timeout`) leaves `swiftpm-testing-helper` alive with test panels still open. Clean up with `pkill -f swiftpm-testing-helper`.

## Desktop-isolation rules (mandatory)

Tests run on the user's live macOS desktop. Never steal focus, show opaque windows, mutate user state, or touch live system services.

- **Windows & `@Suite(.leavesDesktopAlone)`:**
  - Order in only `TestPanel` / `TestSidebarPanel` (`SidebarKitTests/TestWindows.swift`: never key, `alphaValue = 0`, `isVisible = true`, unconstrained `constrainFrameRect(_:to:)` so mocked screens like 1920×1200 work on shorter CI displays like 674 pt).
  - Build Settings via `SettingsWindowController.forTesting` and the sidebar via `SidebarPanelController.forTesting`. Never call `makeKey()`.
  - Tag every suite creating windows with `@Suite(.leavesDesktopAlone)`.
  - Never show real system panels (shared color/font panels) without `.showsWindowsOnScreen`; substitute a `TestPanel` via `SettingsColorWell.show(_:placing:)` / `closePanel(of:panel:)`.
  - Tests that genuinely require WindowServer hit-testing (`transparentListAreaRetainsMouseEvents`, `realFontPanelReachesTheScreenWhileTheAppIsInactive`) tag their panel with `NSUserInterfaceItemIdentifier.windowServerProbe`, take `.showsWindowsOnScreen`, and run only when `AEROSPACE_SIDEBAR_SCREEN_TESTS=1` (CI sets it; local runs skip them; `frameClearOfDialogs` avoids `UserNotificationCenter` dialogs). Never loop the test suite on the user's machine.
  - Tests needing a real primary screen disable themselves when `NSScreen.screens` is empty.
- **No live system hooks or production files:**
  - **Accessibility / control socket:** never call `NotificationCenterMonitor.start()` with `SystemAccessibility` or bind `SidebarApp.controlSocketPath`. Inject `FakePlatform` / `FakeElement` (`TestSupport.swift`, including `FakeElement.replyBanner` and string-literal `NativeChoice`) and a short `/tmp` socket path (`sockaddr_un` limit is 104 bytes).
  - **User input:** pass `FakeUserInput` (`RecentUserInputTests.swift`) to `NotificationHistoryOpener` and `NotificationCenterMonitor(userInput:)` whenever a late history panel can occur so real desk activity does not interfere. Test sidebar-owned input via `RecentUserInput.secondsSince(_:uptime:sessionAge:receivedAt:)` and `ReceivedInput.record(_:at:)`.
  - **Notification database & preferences:** never touch the real `usernoted` database or `UserDefaults.standard`. Use `NotificationDatabaseFixture` (`NotificationDatabaseTests.swift`) and `InMemoryPreferences` (`Preferences` protocol), passing the fixture database to `SidebarAppDelegate(notificationDatabase:)` and defaults via `makeDatabaseMonitor`. Never create persistent test suites in `~/Library/Preferences` (removing a persistent domain leaves an empty plist on macOS). Pass `NotificationIdentities()` (memory-only) or fixture preferences.
  - **Notification store:** `SidebarModel` has no default store; always inject an in-memory store.
  - **AeroSpace sync & clipboard:** always inject a temp-home `AeroSpaceSync` (`makeAeroSpaceSync`, `AeroSpaceSync.fake`, `AeroSpaceSetup.forTesting`) into `SidebarAppDelegate` so tests never edit `~/.config/aerospace/aerospace.toml` or write `NSPasteboard.general`. To test clipboard copying, pass `NSPasteboard.withUniqueName()` to `AeroSpaceSync.copying(to:)` and call `releaseGlobally()` afterward.
  - **System Settings switch:** pass `FakeSystemSettings.makeSwitch()` or `FakeAppNotificationSwitch`, and read preferences from `NotificationPreferencesFixture`.
  - **Instance lock:** never call `SidebarAppDelegate.launching(arguments:)` without a temporary `lockPath:` (default collides with the running sidebar).
  - **Escape hot key:** never register `EscapeKey.system`. Pass `FakeEscapeKey().escapeKey` (`TestWindows.swift`) via `SidebarPanelController.forTesting` or an injected `makeController` in delegate tests showing a blackout.
  - **Activation yielding:** pass an `ActivationYielder` with a private `NotificationCenter` and recording `handOver`/`deactivate`/`isPointerOverPickerPanel` seams.
  - **Process-wide state:** all three test targets share one process; never mutate signal dispositions (e.g. `SIGPIPE`) in-process. Use `#expect(processExitsWith:)` for exit/signal tests.

## Known test caveats

- **`HostedSidebar` (`ArrivalScrollTests.swift`):** renders `SidebarPanelContent` directly in a 300×600 alpha-zero `TestPanel` without `SidebarPanelController`, `SidebarBackground`, or the full-height strip. It does **not** reproduce the launch offset drift caused by scaling `ScrollView`—do not treat it as launch-regression coverage. Keep the structural guard `contentGrowsOutOfItsCornersOnTheScreenEdge`. Any replacement behavioral test must fail with scroll-view scaling restored, pass without it, and take `.showsWindowsOnScreen` if it shows a panel.
- **Hosted arrival-scroll waits:** wait for SwiftUI to observe the current arrival count, an idle scroll phase, and stable clip bounds and content extent (long gaps between main-actor samples do not count as stability; initial readiness timeout 30 s, subsequent arrival waits 10 s). Two matching offset samples alone can pass before the arrival renders.
- **SwiftUI borrowed text-field height:** tests comparing field/pane heights across font changes must check `misjudgedFields(in:)` (`TestWindows.swift`) and re-measure (as `SettingsPaneTests` and `SettingsWindowControllerTests` do; the latter records known issues).
- **ViewInspector:** SwiftUI `NSHostingView` exposes no accessibility children in tests (`accessibilityPerformPress()` cannot reach SwiftUI buttons), so UI tests use `ViewInspector`. `ViewInspector` evaluates a view's body on search, not on `inspect()`—assert pre-action text before tapping buttons that mutate state.
- **Logging in tests:** `Logger(category:)` routes non-app-bundle processes (including the test runner) to subsystem `com.alexgorbatchev.aerospace-sidebar.tests`. Debug-level `Logger` closures stay unexecuted and fail the function coverage gate—log interception decisions once at `info` level instead.
- **Swift 6.3 `#require` compiler crash:** `swiftc` 6.3 crashes on immediately calling a `#require` result (`try #require(closure)(arg)`); bind the unwrapped closure to a local variable first.
- **Coverage report inclusion:** test targets depend on both `AerospaceSidebar` and `AerospaceSidebarCLI` so their `main.swift` files appear in `llvm-cov`; keep both `main.swift` files minimal.
