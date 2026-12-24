// How to photograph each entry of site/entries.js. `node refresh.mjs --help` lists the commands.
//
// Every picture is a scene of Tools/Glossary: the app's real windows with made-up notifications. They need a Mac; on
// another system, name one that SSH reaches in GLOSSARY_MAC (see Tools/Glossary/scenes.sh).

const kit = "Sources/SidebarKit";
const view = `${kit}/SidebarView.swift`;
const card = `${kit}/NotificationCard.swift`;
const settings = `${kit}/Settings`;
const grid = `${settings}/SettingsGrid.swift`;

/** Part of a scene, in points from its top left corner. */
const box = (x, y, width, height) => ({ x, y, width, height });
/** A part to pick out of its surroundings. */
const part = (...rect) => ({ target: box(...rect), spotlight: true });

/** Clips film real animations as they play, so a frame can land a moment earlier or later from run to run. */
const tolerance = 0.01;

export default {
  // The project. `source` paths start here.
  root: new URL("..", import.meta.url),

  scenes: { mac: ["Tools/Glossary/scenes.sh"] },

  // Media files hold this many pixels for each pixel of `size` in site/entries.js.
  scale: 2,
  fps: 30,

  captures: {
    S01: { source: [`${kit}/SidebarPanelController.swift`, `${kit}/SidebarLayout.swift`], scene: "mac/strip", ...part(502, 26, 296, 452) },
    S02: { source: `${kit}/SidebarBackground.swift`, scene: "mac/background" },
    S03: { source: view, scene: "mac/note", ...part(152, 14, 315, 87) },
    S04: { source: view, scene: "mac/empty" },
    S05: { source: view, scene: "mac/fade" },
    S06: { source: `${kit}/ScrollIndicator.swift`, scene: "mac/scroll-indicator", ...part(466, 50, 13, 52) },
    S07: { source: `${kit}/ExpandingIconButton.swift`, scene: "mac/corner-buttons", ...part(420, 259, 49, 25) },
    S08: { source: `${kit}/SidebarTooltip.swift`, scene: "mac/tooltip" },
    S09: { source: `${kit}/AnnoyancePanel.swift`, scene: "mac/blackout" },

    C01: { source: card, scene: "mac/card" },
    C02: { source: card, scene: "mac/critical", ...part(132, 68, 148, 17) },
    C03: { source: [`${kit}/LeadingIconLayout.swift`, `${kit}/AppIconFont.swift`, `${kit}/IconShadow.swift`], scene: "mac/icons", ...part(94, 67, 37, 118) },
    C04: { source: card, scene: "mac/low" },
    C05: { source: card, scene: "mac/high" },
    C06: { source: card, scene: "mac/critical" },
    C07: { source: card, scene: "mac/stack" },
    C08: { source: [`${kit}/CardChoices.swift`, `${kit}/ChoiceButton.swift`], scene: "mac/choices", ...part(132, 156, 208, 29) },
    C09: { source: `${kit}/ChoiceButton.swift`, scene: "mac/destructive", ...part(207, 156, 67, 29) },
    C10: { source: `${kit}/CardChoices.swift`, scene: "mac/reply", ...part(132, 174, 255, 31) },
    C11: { source: `${kit}/ExpandingIconButton.swift`, scene: "mac/dismiss", ...part(379, 80, 28, 27) },
    C12: { source: `${kit}/NotificationLinks.swift`, scene: "mac/link", ...part(132, 138, 210, 31) },
    C13: { source: `${kit}/NotificationMarkdown.swift`, scene: "mac/markdown" },
    C14: { source: card, scene: "mac/card-note", ...part(91, 155, 135, 17) },
    C15: { source: `${kit}/SwitchedOffBadge.swift`, scene: "mac/switched-off", ...part(100, 125, 25, 24) },

    M01: { source: view, scene: "mac/reveal", tolerance, seconds: 2 },
    M02: { source: view, scene: "mac/arrival", tolerance, seconds: 2, poster: 0.35 },
    M03: { source: view, scene: "mac/removal", tolerance, seconds: 2, poster: 0.35 },
    M04: { source: view, scene: "mac/restack", tolerance, seconds: 2, poster: 0.35 },
    M05: { source: `${kit}/PressableButtonStyle.swift`, scene: "mac/press", tolerance, seconds: 2, poster: 0.45 },
    M06: { source: card, scene: "mac/hover", tolerance, seconds: 2.5, poster: 0.5 },
    M07: { source: `${kit}/ExpandingIconButton.swift`, scene: "mac/expand", tolerance, seconds: 3, poster: 0.4 },
    M08: { source: view, scene: "mac/jiggle", tolerance, seconds: 2 },

    W01: { source: `${settings}/SettingsWindowController.swift`, scene: "mac/settings-notifications", target: box(276, 35, 748, 710) },
    W02: { source: `${settings}/SettingsSidebar.swift`, scene: "mac/settings-general", ...part(284, 67, 180, 238) },
    W03: { source: grid, scene: "mac/settings-appearance", ...part(522, 138, 204, 55) },
    W04: { source: [`${settings}/SetupPanes.swift`, grid], scene: "mac/settings-permissions", ...part(480, 138, 402, 54) },
    W05: { source: grid, scene: "mac/settings-problem", ...part(464, 697, 559, 47) },
    W06: { source: grid, scene: "mac/settings-sidebar", ...part(480, 164, 502, 31) },
    W07: { source: grid, scene: "mac/settings-sidebar", ...part(600, 109, 155, 32) },
    W08: { source: [`${settings}/ColorWell.swift`, `${settings}/SettingsPanes.swift`], scene: "mac/settings-appearance", ...part(480, 193, 478, 78) },
    W09: { source: `${settings}/RulesPane.swift`, scene: "mac/settings-rules", ...part(482, 85, 524, 148) },
    W10: { source: `${settings}/RulesPane.swift`, scene: "mac/settings-rules", ...part(484, 276, 520, 399) },
    W11: { source: `${settings}/RulesPane.swift`, scene: "mac/settings-rules", ...part(490, 596, 248, 38) },
    W12: { source: `${settings}/SettingsPanes.swift`, scene: "mac/settings-notifications", ...part(550, 277, 374, 130) },
  },
};
