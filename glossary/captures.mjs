// How to photograph each entry of site/entries.js. `node refresh.mjs --help` lists the commands.
//
// Every picture is a scene of Tools/Glossary: the app's real windows with made-up notifications. They need a Mac; on
// another system, name one that SSH reaches in GLOSSARY_MAC (see Tools/Glossary/scenes.sh).
import { mkdir } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { run } from "./media.mjs";

const root = new URL("..", import.meta.url);
const fps = 30;
const scenes = "Tools/Glossary/scenes.sh";

const kit = "Sources/SidebarKit";
const view = `${kit}/SidebarView.swift`;
const card = `${kit}/NotificationCard.swift`;
const settings = `${kit}/Settings`;
const grid = `${settings}/SettingsGrid.swift`;
const panes = `${settings}/SettingsPanes.swift`;
const rules = `${settings}/RulesPane.swift`;

/** Part of a scene, in points from its top left corner. */
const box = (x, y, width, height) => ({ x, y, width, height });
/** A part to pick out of its surroundings. */
const part = (...rect) => ({ target: box(...rect), spotlight: true });
/** A part marked on its screen, whose own picture shows the whole scene. */
const whole = (...rect) => ({ target: box(...rect), padding: 1000 });

/**
 * A clip of a scene that films a real animation as it plays. Two recordings never hold the same frames, so it is made
 * by `produce`, whose clips are lined up in time before they are compared.
 */
const clip = (scene, seconds, poster) => ({
  seconds,
  poster,
  async produce(directory) {
    const frames = join(directory, "frames");
    await mkdir(frames);
    await run(scenes, ["capture", directory, scene], {
      cwd: fileURLToPath(root),
      env: { ...process.env, GLOSSARY_FRAMES: frames, GLOSSARY_FPS: String(fps) },
    });
    const movie = join(directory, `${scene}.mkv`);
    const pictures = ["-framerate", String(fps), "-i", join(frames, scene, "%04d.png")];
    await run("ffmpeg", ["-v", "error", ...pictures, "-c:v", "ffv1", "-pix_fmt", "bgr0", movie]);
    return movie;
  },
});

export default {
  // The project. `source` paths start here.
  root,

  scenes: { mac: [scenes] },

  // Media files hold this many pixels for each pixel of `size` in site/entries.js.
  scale: 2,
  fps,

  // Code that every picture depends on: the text styles, and the desktop painted behind the windows.
  shared: [`${kit}/Typography.swift`, "Tools/Glossary/Stage.swift#struct Backdrop: View {"],

  // Whole scenes for the Screens tab. A scene marks every capture below that names it and has a `target`.
  screens: {
    Sidebar: { scene: "mac/sidebar" },
    "Other cards": { scene: "mac/other-cards" },
    "Sidebar in use": { scene: "mac/in-use" },
    "Empty sidebar": { scene: "mac/empty" },
    "Strip with a background": { scene: "mac/background" },
    "Blocked screen": { scene: "mac/blackout" },
    "Settings: General": { scene: "mac/settings-general" },
    "Settings: Appearance": { scene: "mac/settings-appearance" },
    "Settings: Sidebar": { scene: "mac/settings-sidebar" },
    "Settings: Permissions": { scene: "mac/settings-permissions" },
    "Settings: Notifications": { scene: "mac/settings-notifications" },
    "Settings: Rules": { scene: "mac/settings-rules" },
    "Settings: History": { scene: "mac/settings-problem" },
  },

  captures: {
    S01: { source: [`${kit}/SidebarPanelController.swift#private static func makePanel(`, `${kit}/SidebarLayout.swift`], scene: "mac/sidebar", ...whole(500, 24, 300, 456) },
    S02: { source: `${kit}/SidebarBackground.swift`, scene: "mac/background", ...whole(500, 0, 300, 480) },
    S03: { source: `${view}#struct StatusNote<`, scene: "mac/in-use", ...part(516, 26, 268, 80) },
    S04: { source: `${view}#if model.notifications.isEmpty {`, scene: "mac/empty", target: box(250, 113, 120, 32) },
    S05: { source: `${view}#struct EdgeFadeMask: View {`, scene: "mac/sidebar", ...part(516, 404, 268, 40) },
    S06: { source: `${kit}/ScrollIndicator.swift#struct ScrollIndicator: View {`, scene: "mac/sidebar", ...part(792, 40, 2, 251) },
    S07: { source: [`${view}#private var controls: some View {`, `${kit}/ExpandingIconButton.swift#struct ExpandingIconButtonBody: View {`], scene: "mac/sidebar", ...part(744, 454, 40, 18) },
    S08: { source: `${kit}/SidebarTooltip.swift`, scene: "mac/in-use", ...part(519, 345, 262, 79) },
    S09: { source: [`${kit}/AnnoyancePanel.swift#struct AnnoyanceContent: View {`, `${kit}/AnnoyancePanel.swift#struct BlackoutHint: View {`], scene: "mac/blackout", ...whole(266, 153, 268, 174) },

    C01: { source: `${card}#private var face: some View {`, scene: "mac/sidebar", ...part(516, 269, 268, 72) },
    C02: { source: `${card}#private var header: some View {`, scene: "mac/sidebar", ...part(567, 41, 140, 10) },
    C03: { source: [`${kit}/LeadingIconLayout.swift`, `${kit}/AppIconFont.swift#static func image(for icon`, `${kit}/IconShadow.swift`], scene: "mac/other-cards", ...part(531, 370, 23, 25) },
    C04: { source: `${card}#private var face: some View {`, scene: "mac/other-cards", ...part(516, 592, 268, 87) },
    C05: { source: [`${card}#private var accent: Color? {`, `${card}#var cardFill: AnyShapeStyle {`], scene: "mac/sidebar", ...part(516, 174, 268, 87) },
    C06: { source: [`${card}#private var accent: Color? {`, `${card}#var cardFill: AnyShapeStyle {`], scene: "mac/sidebar", ...part(516, 31, 268, 135) },
    C07: { source: [`${card}#private var stackLayers: Int {`, `${card}#struct CardSilhouette: Shape {`], scene: "mac/other-cards", ...part(516, 31, 268, 97) },
    C08: { source: [`${kit}/CardChoices.swift#struct WrappingLayout: Layout {`, `${kit}/ChoiceButton.swift#struct ChoiceButton: View {`], scene: "mac/sidebar", ...part(567, 135, 112, 20) },
    C09: { source: `${kit}/ChoiceButton.swift#static let destructiveFill`, scene: "mac/other-cards", ...part(641, 440, 58, 21) },
    C10: { source: `${kit}/CardChoices.swift#if let replying = draft.choice`, scene: "mac/in-use", ...part(566, 232, 207, 18) },
    C11: { source: [`${card}#static func dismissOffset(`, `${kit}/ExpandingIconButton.swift#struct ExpandingIconButtonBody: View {`], scene: "mac/in-use", ...part(775, 267, 15, 14) },
    C12: { source: `${kit}/NotificationLinks.swift`, scene: "mac/other-cards", ...part(526, 531, 227, 23) },
    C13: { source: `${kit}/NotificationMarkdown.swift`, scene: "mac/other-cards", ...part(567, 187, 204, 55) },
    C14: { source: `${card}#var notes: [String] {`, scene: "mac/other-cards", ...part(526, 565, 125, 8) },
    C15: { source: `${kit}/SwitchedOffBadge.swift`, scene: "mac/other-cards", ...part(535, 311, 15, 14) },

    M01: { source: [`${view}#struct RevealEffect: ViewModifier {`, `${view}#struct SidebarReveal: Equatable {`], ...clip("reveal", 2) },
    M02: { source: [`${view}#static let motion: Animation`, `${view}#private var cardTransition: AnyTransition {`], ...clip("arrival", 2, 0.35) },
    M03: { source: [`${view}#static let motion: Animation`, `${view}#private var cardTransition: AnyTransition {`], ...clip("removal", 2, 0.35) },
    M04: { source: [`${view}#struct ViewIdentity: Hashable {`, `${view}#private var cardTransition: AnyTransition {`], ...clip("restack", 2, 0.35) },
    M05: { source: `${kit}/PressableButtonStyle.swift`, ...clip("press", 2, 0.45) },
    M06: { source: [`${card}#nonisolated static let hoverScale`, `${card}#private var scale: CGFloat {`], ...clip("hover", 2.5, 0.5) },
    M07: { source: `${kit}/ExpandingIconButton.swift`, ...clip("expand", 3, 0.4) },
    M08: { source: `${view}#.phaseAnimator(`, ...clip("jiggle", 2) },

    W01: { source: `${settings}/SettingsWindowController.swift`, scene: "mac/settings-notifications", target: box(276, 35, 748, 710) },
    W02: { source: `${settings}/SettingsSidebar.swift`, scene: "mac/settings-general", ...part(294, 77, 160, 224) },
    W03: { source: [`${grid}#struct SettingsRow<`, `${grid}#struct SettingsHint: View {`], scene: "mac/settings-appearance", ...part(531, 146, 186, 40) },
    W04: { source: [`${settings}/SetupPanes.swift#struct RemovableStep<`, `${grid}#struct SetupStep: View {`], scene: "mac/settings-permissions", ...part(484, 146, 379, 41) },
    W05: { source: `${grid}#struct SettingsButtonBar: View {`, scene: "mac/settings-problem", ...part(473, 705, 541, 32) },
    W06: { source: `${panes}#struct SettingsFileRow: View {`, scene: "mac/settings-sidebar", ...part(484, 171, 493, 17) },
    W07: { source: `${panes}#struct NumberField<`, scene: "mac/settings-sidebar", ...part(607, 114, 143, 21) },
    W08: { source: [`${settings}/ColorWell.swift`, `${panes}#SettingsRow(label: "Background"`, `${panes}#SettingsRow(label: "Opacity"`], scene: "mac/settings-appearance", ...part(484, 201, 467, 66) },
    W09: { source: [`${rules}#private var ruleList: some View {`, `${rules}#private var listButtons: some View {`, `${rules}#static func summary(`], scene: "mac/settings-rules", ...part(484, 87, 520, 144) },
    W10: { source: `${rules}#private var ruleEditor: some View {`, scene: "mac/settings-rules", ...part(484, 276, 520, 399) },
    W11: { source: [`${rules}#var matches: String {`, `${rules}#private var matchesText: Text {`], scene: "mac/settings-rules", ...part(497, 602, 232, 28) },
    W12: { source: `${panes}#struct SwitchedOffAppsRows: View {`, scene: "mac/settings-notifications", ...part(558, 285, 358, 114) },
  },
};
