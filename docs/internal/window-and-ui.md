---
created_on: 2026-12-26 05:22
last_modified: 2026-12-26 05:22
status: current
---

# Sidebar Window, UI, and Rendering

This document covers the sidebar panel, background strip, cards, buttons, hover effects, scrolling, blackout overlay, demo mode, and AppKit/SwiftUI rendering invariants.

## Module files (`Sources/SidebarKit/`)

- **Window & panel:** `SidebarLayout.swift`, `SidebarPanelController.swift` (with `SidebarPanel`, `SidebarHostingView`), `SidebarBackground.swift`, `SidebarAppDelegate.swift`, `ActivationYielder.swift`, `SystemSettingsFollower.swift`, `InstanceLock.swift`.
- **List & scrolling:** `SidebarView.swift`, `ScrollIndicator.swift`, `ArrivalScroll.swift` (`SidebarActivity`, `SidebarModel.Arrivals`).
- **Cards & content:** `NotificationCard.swift`, `LeadingIconLayout.swift`, `AppIconFont.swift`, `IconShadow.swift`, `InstalledApps.swift`, `NotificationLinks.swift` (`LinkedText`), `NotificationMarkdown.swift`, `TextCache.swift`, `SwitchedOffBadge.swift`, `SidebarTooltip.swift`.
- **Controls & effects:** `ExpandingIconButton.swift`, `PressableButtonStyle.swift`, `CardChoices.swift` (`WrappingLayout`, `ReplyDraft`), `ChoiceButton.swift` (`CardActionLift`), `CardButtonShadow.swift`, `CutOutShadow.swift` (`ShadowCaster`), `SaberBorder.swift`.
- **Annoyance & hot key:** `NotificationAnnoyance.swift`, `AnnoyancePanel.swift` (`BlackoutEscape`), `EscapeKey.swift`.
- **Demo:** `SidebarDemo.swift`.

## Sidebar panel (`SidebarPanelController`, `SidebarPanel`)

AeroSpace cannot position floating windows from config, so `SidebarPanelController` pins its own frame to the reserved strip on `NSScreen.screens.first` (the menu-bar screen, matching AeroSpace's `main`) using `visibleFrame`. It re-pins on `NSApplication.didChangeScreenParametersNotification` and hides the panel when no screen exists.

- **Window class and level:** borderless `NSPanel` subclass (`SidebarPanel`) with `.nonactivatingPanel`, `hidesOnDeactivate = false`, and `level` one below `.mainMenu` (layer 23): above app windows, the Dock, and NotificationCenter (layer 21), and below the macOS screenshot thumbnail at the menu bar's layer 24 (measured on macOS 26.6). While System Settings is frontmost, `SystemSettingsFollower` drops both the sidebar and Settings to `.normal` and orders them behind so System Settings privacy lists are never covered.
- **Collection behavior:** `[.canJoinAllSpaces, .stationary, .fullScreenNone, .ignoresCycle]` (shared with `SidebarBackground`). Leaving `.fullScreenAuxiliary` off is insufficient: macOS still shows an accessory window joining all Spaces over native full-screen apps unless `.fullScreenNone` is set (measured on macOS 26.6). `AnnoyancePanel` intentionally keeps `.fullScreenAuxiliary` so blackouts cover full-screen apps.
- **Hit testing and backing:** `isOpaque = false`, 1% black background, `hasShadow = false`, with the hosting view directly as `contentView`. WindowServer passes mouse events through 0% transparent pixels before view hit testing; the 1% backing keeps scrolling continuous across card gaps and margins.
- **Key-window discipline:**
  - `becomesKeyOnlyIfNeeded = true` so clicks make the panel key only on controls whose `needsPanelToBecomeKey` is true (SwiftUI `NSTextField`s). Because `NSHostingView` returns true everywhere, the content view is `SidebarHostingView`, which returns `false` for itself. Clicking cards, choices, or buttons leaves keyboard focus with the active app.
  - `SidebarPanel` overrides `canBecomeKey` to return `true` only while handling a mouse-down on the panel (`NSWindow.currentEvent`) or during the single `takeKeyboard()` call (`grantsKeyStatus`; tests record the `becomeKey` seam instead of keying a real window). `CardChoices` and the card's accessibility action request this via the `requestKeyboard` environment value when opening a reply field (VoiceOver opens it without a click). Once key, the panel stays key regardless of later `canBecomeKey` results (measured on macOS 26.6).
  - Borderless windows refuse key status by default (breaking typing), whereas an unconditional `true` steals keyboard focus at `_sendFinishLaunchingNotification` and when Settings closes. Keep `.nonactivatingPanel` and the gated `canBecomeKey` together.
  - A reply field takes focus only once after the user opens it (`ReplyDraft.focusRequested`), scheduled one main-actor turn after appearing (focus set synchronously on appear does not take). Re-appearing after scrolling asks for nothing.
- **Initial frame and launch reveal:** create the panel directly on the strip (`SidebarLayout` in `SidebarPanelController.init`), never at `.zero` (from zero width, the first animated model change expands cards out of nothing while re-wrapping text). On first appearance, `SidebarView` scales content up from `SidebarReveal.collapsedScale` (never `0`: AppKit inverts the transform and asserts on zero scale) out of the corners on the sidebar's screen edge using `SidebarView.motion` (Reduce Motion fades only). Notes, cards inside the scroll view, the empty label, and footer buttons each apply `RevealEffect` individually—never scale the `ScrollView` itself: scaling AppKit's scroll view while the lazy list measures cards shifts scroll offset 40–90 pt down and pushes the first card under the top fade (measured on macOS 26.6; not reproduced by `HostedSidebar`).

## Background strip (`SidebarBackground`)

`[background]` fills the sidebar strip across the full screen height (including behind the transparent menu bar) in `color` at `opacity` (default `0`, hidden).

- Borderless, non-activating panel that ignores mouse events, at `SidebarBackground.level` (just below the Dock: above app and floating windows, below Dock, menu bar, and sidebar panel).
- When System Settings is frontmost, moves to `.normal` just behind the sidebar panel (`SystemSettingsFollower.onFollow`).
- Framed via `SidebarLayout.fullHeightFrame(in:of:)` (`targetScreenFrame`) whenever `SidebarPanelController` pins the panel and on `SettingsStore.observeBackground` (including Settings previews).

## Main menu and activation yielding

- `SidebarAppDelegate.makeMainMenu()` installs Edit (Undo, Redo, Cut, Copy, Paste, Select All) and Window (Close) menus targeting the first responder. `LSUIElement` apps show no menu bar, but ⌘C/⌘V/⌘W reach text fields and Settings only through main menu key equivalents. Omit a Quit item so ⌘Q does not quit from every Settings group; **Quit Sidebar** lives in Settings › General (⌘Q there) and calls `NSApplication.terminate`.
- Launch Services activates the app on launch and on `aerospace-sidebar://` URLs opened without `-g`. Because nothing in the app needs activation, `SidebarAppDelegate.applicationDidBecomeActive` returns focus via `ActivationYielder`: calls `NSApp.yieldActivation(to:)` then `activate(from: .current)` on the last regular app tracked from `NSWorkspace.didActivateApplicationNotification` (seeded with the frontmost app at launch).
  - Accessory apps (Spotlight, Raycast, Alfred) are skipped because they close immediately on URL open, leaving no key window.
  - Falls back to `NSApp.deactivate()` if no regular app exists or `activate(from:)` returns `false`.
  - Leaves activation alone when the pointer is over a visible font or color panel (`ActivationYielder.isPointerOverPickerPanel`, which does not lazily instantiate either shared panel; checks pointer position rather than mouse-down state because mouse-up may already have fired on a busy main thread).

## Footer buttons, card dismiss, hover border, and press sequence

- **Footer controls (`ExpandingIconButton`):** Settings (⌘,) and Clear All sit at the bottom corner on the sidebar's screen edge with Clear All outermost (Settings then Clear All left-to-right on a right sidebar, mirrored on a left sidebar; `SidebarPanelContent` reads `side` live from `SettingsStore`). There is no header; notes and cards start at the top.
  - On hover, a button widens into a capsule away from the screen edge (so the icon stays stationary), revealing its title and turning white. `ExpandingLabelStyle` always lays the title out beside the icon and clips the collapsed label to the icon's width pinned to the icon side so widening reveals the title in place without sliding.
  - Diameters are rounded to whole pixels (`ExpandingIconButton.diameter(_:typography:displayScale:)`).
- **Card dismiss button:** same `ExpandingIconButton` (`Surface.card`), shown only while the card or button is hovered, overhanging the card's top-trailing corner and expanding leftward. Uses the card's severity tint (`NotificationSeverity.cardFill`) over `.regularMaterial`, primary label, no floating shadow, sized by `NotificationCard.dismissScale`. Positioned outside the card's hover scale at `NotificationCard.dismissOffset` (scaled corner rounded to whole pixels) and drawn at scaled size so edges never sit between pixels. Casts `CardButtonShadow.dismiss` through `CardButtonShadowEffect` (constant 2 pt soft halo + hover 2 pt downward hard shadow fading on its own `change`). Has no rim or outline (a 1 px stroke steps around the small curve).
- **Hover border (`SaberBorder`):** intentionally switched off (`showsSaberBorder` environment default `false`) and kept for later use—do not report or delete it. When enabled, draws a faint outline plus a `SaberBeam` (`SaberBlade: Animatable`, `SaberTrail` using `Path.trimmedPath` by arc length so speed is uniform across long/short edges, screen-space entry point, pale core inside severity/accent glow, Reduce Motion leaves outline only).
- **Card press (`PressableButtonStyle`, `PressSequence`):** clicking a card runs press (scale down) then release; press always finishes before release starts, and the action triggers at release start so fade-out runs alongside it. The card draws the scale over its stack layers and cut-out shadow too (shrinking the card alone exposes a bare ring inside the shadow). Releasing outside cancels. Holding Option at mouse-up (`NSEvent.modifierFlags`) triggers `alternateAction`, dismissing without acting (noted in VoiceOver hint whenever clicking does more than dismiss; tests inject `modifierFlags` directly).

## Notification cards

- **Surface and shadows:** cards and buttons sit on `.regularMaterial`. Card severity tints are translucent, so `.regularMaterial` prevents a removed card's text from bleeding through a card sliding over it despite `zIndex` (`drawingOrder`). Clear All and Settings use `floatingShadow()`; cards use `cutOutShadows` (`ShadowCaster` of `CardSilhouette`, including stack layers, `NotificationCard.shadowOpacity`/`shadowRadius`/`shadowOffset`), casting from a black copy 1 px smaller behind the card with the card's interior cut out to avoid a stepped dark ring along anti-aliased edges over busy wallpaper.
- **Severity styling:** `low` is dimmed as a whole and uses the primary foreground style for headers and notes (`NotificationCard.detailStyle(for:)`; secondary text dimmed twice drops near 3:1 contrast); `high` is orange; `critical` is red.
- **Header and accessibility:** shows timestamp (time today, weekday from the next day, date from a week on via `SidebarModel.today`). Only `open` actions show an SF Symbol (`link`); command cards show their originating app icon instead. Cards show no tooltip; their VoiceOver hint (`NotificationCard.helpText`) is `clickDescription` (including full commands).
- **Icons (`LeadingIconLayout`, `AppIconFont`, `IconShadow`, `InstalledApps`):**
  - Named font icons (`icon` id like `slack` or `:slack:`, case-insensitive) win over app icons. `AppIconFont.image(for:artwork:)` renders the ligature as a template image centered on the glyph outline bounds (`CTFontCreatePathForGlyph`; setting as text or using `CTLineGetImageBounds` shifts off-center because ligature advance exceeds ink width). Unknown ids against `Resources/sketchybar-app-font/icon_map.json` are non-fatal: stored in `invalidIcon` and shown as an `Invalid icon: <value>` caption note. VoiceOver reads the icon id in words (an id like `mail` represents multiple apps).
  - App notifications carry `bundleIdentifier` and draw `NSWorkspace.icon(forFile:)` via the `appIcon` environment value (hidden from VoiceOver because the sender text names the app). `InstalledApps.bundleIdentifier(named:)` maps NotificationCenter display names back by checking running apps' `localizedName` first, then installed apps two levels deep in application directories by Info.plist or Finder name (results cached per process, including misses).
  - `LeadingIconLayout` sizes the icon square to the one-line ideal height of the header plus the line below it (never derived from remaining column width, which would feed wrapping back into icon size). Every text line, note, and choice sits in the trailing column. Glyphs draw at `NotificationCard.iconArtwork` (824/1024) of the square and receive `IconShadow` (25% black, blur 15 and y-offset 8 per 1024 pt, scaled via `GeometryReader`, matching macOS app icon margins without tinting the shadow).
- **Switched-off badge (`SwitchedOffBadge`):** round push button under the icon (`underIcon()`) on cards whose app has notifications switched off in System Settings. Shares `CardActionLift` hover styling with `ChoiceButton`, calls `SidebarModel.allowAppNotifications(for:)`, and dismisses its tooltip on click (`SidebarTooltipHover.dismiss()`).
- **Tooltips (`SidebarTooltip`):** AppKit shows `.help(_:)` only while the app is active, which the sidebar never is. Sidebar views use `sidebarTooltip(_:)`, rendered above the list by `SidebarView`'s `sidebarTooltips()` (max 300 pt wide, smaller text, opposite-appearance material so it never reads as a card; clicking hides it until the pointer leaves and returns).
- **Web links (`NotificationLinks`, `LinkedText`, `TextCache`):** `NSDataDetector` restricted to `http`/`https` (never arbitrary URL schemes from untrusted text; bare names like `deploy.sh` are ignored), memoized in `NotificationLinks.found` (`TextCache`) so hover re-evaluations avoid repeated detection. Styled in `.tint(.primary)` with a faint underline (`NotificationCard.linkUnderline`) that fades to white under the pointer (`NotificationCard.hoveredLinkUnderline`) using `LinkedText.Link` `TextAttribute`, `onContinuousHover`, and `Text.LayoutKey` (a `TextRenderer` underline would not match `Text`'s point-snapped underline). Clicking invokes `SidebarModel.openLink` without triggering or dismissing the card.
- **Markdown (`NotificationMarkdown`):** enabled when `SidebarNotification.markdown` is true (`--markdown` / `markdown=1`). Parsed via `AttributedString(markdown:)` with `.inlineOnlyPreservingWhitespace` (bold, italic, code, strikethrough, `http`/`https` links; blocks/lists/headings/tables/HTML stay literal; non-`http`/`https` links keep text only). Bare web URLs outside markdown links and code are still linked by `NotificationLinks.linked`. Inline code uses an explicit `Font.monospaced()` run font derived from `[font]` rather than `.code` (which ignores configured font). VoiceOver, rules, and Rules pane matches read `displayedBody` (syntax stripped); field limits and stacking compare raw markdown text plus the flag.

## Card choices and reply composition (`CardChoices`, `ChoiceButton`)

Shown whenever `SidebarModel.cardChoices(of:)` returns choices (native offered choices take precedence over pushed choices, mapped via `PushedChoice.shown`).

- Rendered as capsule `ChoiceButton`s inside the card's `PressableButtonStyle` button, wrapping via `WrappingLayout`, capturing their own clicks.
- Destructive choices use `.destructive` role with `ChoiceButton.destructiveFill` (`.borderedProminent` + `appearsActive = true` because macOS 26 strips prominent tint in inactive windows) and white WCAG AA text.
- Hovering casts `CardButtonShadow.choice` via `CardButtonShadowEffect` from a cut-out capsule behind the button—applying a shadow or `compositingGroup` directly to a macOS glass push button isolates it into an offscreen layer and turns the glass black.
- Text-input choices reveal a text field (placeholder from app or choice title) and send button; Return sends, Escape or re-clicking the choice closes, empty replies are ignored. `ReplyDraft` holds the active choice and draft text. While composing (`NotificationCard.composingChanged` → `SidebarModel.setComposing(_:on:)`), nothing stacks onto the card and it does not stack onto another card.
- **VoiceOver:** each card is one button, so nested buttons cannot be pressed directly by VoiceOver. Label children are ignored, `NotificationCard.accessibilitySummary` supplies the label, choices/links/Dismiss are exposed via `accessibilityActions`, and nested choice buttons are hidden from accessibility. While composing (`NotificationCard.isComposing`), the card switches out of its button wrapper into a plain container with the same face so VoiceOver can reach the text field and send button.

## Scrolling and arrival scroll (`ScrollIndicator`, `ArrivalScroll`)

- System scroll indicators are disabled via `.scrollIndicators(.never)` (`.hidden` still shows legacy scrollbars with a mouse attached, taking width from cards). `ScrollIndicator` draws in the screen-edge margin (`SidebarView.screenEdge`) driven by `onScrollGeometryChange` and drags via `ScrollPosition`.
- Scroll geometry lives in a dedicated `ListScroll` observable read only by `ListEdgeFade` and `ListScrollIndicator`—storing it in `SidebarView` state would re-evaluate every visible card on every scroll frame.
- `EdgeFadeMask` fades the top and bottom 48 pt when cards extend past an edge; `contentMargins` keeps 16 pt below the last card.
- **Arrival scroll:** only `SidebarModel.add(_:)` updates `SidebarModel.arrivals` (restoring, rules, pruning, and dismissals never scroll). Multiple arrivals in one main-actor turn scroll to the top-most (most severe, newest) card.
  - Scrolls the arriving card fully clear of edge fades with minimal movement (`ArrivalScroll.offset(showing:isLast:from:visibleHeight:)`): first card scrolls to the top with room for its dismiss button; last card scrolls to the bottom with its margin (`ArrivalScroll.Step.end`).
  - Because the list is lazy and reports frames after `onChange`, an unmeasured card scrolls by `ForEach` identity first and refines to the exact offset once its frame reports. Omit `.scrollTargetLayout()` (it aligns the top edge flush with the first card and clips dismiss-button headroom).
  - Suppressed while `SidebarActivity.isUsingList` is true: pointer over the panel (`SidebarPanel.hasPointer` / `receivesClicks(at:)`, including gaps, excluding windows above, or active drag), composing a reply (`ComposingReplyKey`), or active user scroll (`ScrollPhase.isUserScrolling`, which also cancels pending frame waits).
  - Reduce Motion jumps instead of animating. Because card insertion animations grow content height (even with Reduce Motion), `ArrivalScroll.layoutMoved(_:isUsingList:)` re-applies the target offset once layout settles.

## Blackout panel and Escape hot key (`AnnoyancePanel`, `EscapeKey`)

- `AnnoyancePanel` owns the one-shot annoyance timer and displays a non-activating `SidebarPanel` over the main display (`collectionBehavior` includes `.fullScreenAuxiliary`) filled with `[background]` color at `max(opacity, minimumBackdropOpacity)` so it continues intercepting clicks.
- Centers the shared `NotificationCard` at the sidebar's width and typography, preserving dismiss, choices, and reply controls.
- While a blackout shows, `EscapeKey.system` registers plain Escape via `Magnet` (`RegisterEventHotKey`, no permissions needed, works across all apps, handlers on `ActionQueue.main`, unregisters when the returned owner is released; chosen over `soffes/HotKey` which drops registration status and is unmaintained, and `KeyboardShortcuts` which persists named shortcuts in `UserDefaults.standard`).
- Escape dismisses the blackout card unless the user is composing a reply on it (`isComposingOnAnnoyance` releases Escape back to the field). If another app holds Escape, `BlackoutEscape` displays `"Another app holds Esc"` under the card, logs once per blackout, and retries on refresh.

## Demo mode (`SidebarDemo`)

Launched with `--demo <directory>`, the app loads cards from `<directory>/notifications.json` (read-only, never saved back) and `<directory>/config.toml` with the model clock frozen at the newest card so timestamps stay fixed and nothing expires.

- Disables interception, database monitoring, control socket binding/removal, URL handling, and AeroSpace config edits; keeps identities in memory (`SidebarAppDelegate.isDemo`).
- Only opening Settings in demo mode reads real permission and `usernoted` state.
- `docs/screenshot/` holds the README screenshot fixture captured by `just screenshot`.

## UI and AppKit invariants

- **Never apply `scaleEffect` to views containing AppKit controls** (`ScrollView`, text fields, push buttons): SwiftUI scales the layer visually while leaving the AppKit frame unscaled, breaking hit testing and pointer tracking (measured on macOS 26.6). Lay controls out at the target size with scaled fonts, frames, and metrics instead.
- **Do not use SwiftPM `Bundle.module` in `SidebarKit`:** it looks for the bundle at `.app` root (rejected by `codesign`) and an absolute `.build` path, calling `fatalError` when missing. Ship assets via `Resources/` and `just bundle`, passing paths in (`AppIconFont.bundled(in:)`).
- **`NSColorWell(style:)` returns a plain `NSColorWell`** even when called on a subclass; construct `SettingsColorWell` with `init(frame:)` and assign `colorWellStyle` afterward.
- **SwiftUI text field borrowed height:** SwiftUI occasionally lays a newly created text field out at the height of a field recently measured in another font (~1 in 1500 views on macOS 26.6; `intrinsicContentSize` stays correct). The app uses one font across fields so it does not work around this; test suites changing fonts handle it via `misjudgedFields(in:)` (see [`Tests/AGENTS.md`](../../Tests/AGENTS.md)).
