// Codes are permanent. Requests, links and media files all refer to them.
export const title = "Aerospace Sidebar Glossary";
export const intro =
  "Use a name or code to ask for changes, like “Make C01 narrower.” Each example lists what you can adjust.";
export const app = { name: "Aerospace Sidebar", href: "https://github.com/alexgorbatchev/aerospace-sidebar" };

// The part of the interface each example shows, in CSS pixels.
export const size = { width: 480, height: 288 };

// The first letter of each code selects its group.
export const groups = { S: "Sidebar", C: "Cards", M: "Motions", W: "Settings window" };

// Codes of removed entries. Never give one to something else.
export const retired = [];

export const entries = [
  {
    code: "S01",
    name: "Sidebar strip",
    description: "The column at one edge of the main display that tiled windows never cover. It has no frame of its own: only its cards and buttons show.",
    adjustments: [
      ["Width", "How much room the cards get, and how much AeroSpace takes from tiled windows."],
      ["Side", "Which edge of the display it sits on, left or right."],
    ],
    keywords: "panel column dock bar gap notification list right edge",
    note: "Simplified desktop",
  },
  {
    code: "S02",
    name: "Strip background",
    description: "A plain color behind the cards that fills the strip from the top of the screen to the bottom. It shows only when its opacity in Settings is above 0%.",
    adjustments: [
      ["Color", "What the cards sit on."],
      ["Opacity", "How much of the desktop shows through."],
    ],
    keywords: "backdrop fill wallpaper tint",
    note: "Simplified desktop",
  },
  {
    code: "S03",
    name: "Sidebar note",
    description: "A darker box above the cards that reports a problem or a missing permission, with a button that leads to the fix.",
    adjustments: [
      ["Wording", "How it names the problem and what to do."],
      ["Prominence", "How much it stands out from the cards under it."],
    ],
    keywords: "warning banner message set up accessibility full disk access error status",
  },
  {
    code: "S04",
    name: "Empty list",
    description: "The “No notifications” label in the middle of the strip when there are no cards. Clear All is dimmed.",
    adjustments: [
      ["Wording", "What the label says."],
      ["Position", "Where in the strip it sits."],
    ],
    keywords: "blank placeholder nothing zero state",
  },
  {
    code: "S05",
    name: "Edge fade",
    description: "The top or bottom of the list fades out while more cards are hidden past that edge.",
    adjustments: [
      ["Height", "How far into the list the fade reaches."],
      ["Strength", "How quickly the cards disappear."],
    ],
    keywords: "gradient mask scroll overflow",
  },
  {
    code: "S06",
    name: "Scroll indicator",
    description: "A thin bar in the margin beside the cards that shows how far the list is scrolled. Drag it to scroll.",
    adjustments: [
      ["Thickness", "How easy it is to see and grab."],
      ["Brightness", "How much it stands out against the desktop."],
    ],
    keywords: "scrollbar scroller thumb knob",
  },
  {
    code: "S07",
    name: "Corner buttons",
    description: "Two small round buttons in the bottom corner at the screen edge: a gear for Settings and a cross for Clear All.",
    adjustments: [
      ["Size", "How large the circles are."],
      ["Order", "Which button sits closest to the corner."],
    ],
    keywords: "gear cog settings clear all toolbar footer icon buttons",
  },
  {
    code: "S08",
    name: "Tooltip",
    description: "A light box of help text that appears once the pointer has rested on a part that has one, here the switched-off badge.",
    adjustments: [
      ["Delay", "How long the pointer rests before it appears."],
      ["Width", "Where its text wraps."],
    ],
    keywords: "hint help popover hover text",
  },
  {
    code: "S09",
    name: "Blocked screen",
    description: "One card in the middle of a darkened screen. A rule set to “Block screen” shows it, and it stays until you act on the card, dismiss it or press Esc.",
    adjustments: [
      ["Darkness", "How much of the desktop shows behind the card."],
      ["Escape line", "The wording under the card that says how to leave."],
    ],
    keywords: "blackout overlay fullscreen interruption annoyance modal nag esc",
    note: "Covers the whole display",
  },

  {
    code: "C01",
    name: "Card",
    description: "One notification: an icon at the left, then the sender and time, a bold title, an optional subtitle, and the text.",
    adjustments: [
      ["Padding", "The space between its edge and its text."],
      ["Text lines", "How much of a long title or text shows."],
    ],
    keywords: "notification banner tile item row bubble",
  },
  {
    code: "C02",
    name: "Card header",
    description: "The small top line of a card: a symbol for high and critical cards, a link symbol when a click opens a link, the sender, and the time.",
    adjustments: [
      ["Order", "What comes first on the line."],
      ["Time format", "How the time and older dates are written."],
    ],
    keywords: "source sender app name timestamp date clock severity symbol",
  },
  {
    code: "C03",
    name: "Card icon",
    description: "The square at a card’s top left: the icon of the app that sent it, or a white symbol that the sender chose.",
    adjustments: [
      ["Size", "How many lines of text it spans."],
      ["Spacing", "The gap between it and the text."],
    ],
    keywords: "app icon logo glyph symbol avatar picture",
  },
  {
    code: "C04",
    name: "Low card",
    description: "A card of low severity, the lower one here. The whole card is dimmed, and it sits under all others.",
    adjustments: [
      ["Dimming", "How far it recedes behind normal cards."],
      ["Text contrast", "How readable it stays."],
    ],
    keywords: "severity priority faded quiet muted unimportant",
  },
  {
    code: "C05",
    name: "High card",
    description: "A card of high severity, the upper one here: an orange outline, a faint orange tint, and a warning triangle.",
    adjustments: [
      ["Outline", "How thick and bright the orange edge is."],
      ["Tint", "How much orange fills the card."],
    ],
    keywords: "severity priority orange warning important attention",
  },
  {
    code: "C06",
    name: "Critical card",
    description: "A card of critical severity: a red outline, a red tint, and an exclamation mark. It sits at the top of the list.",
    adjustments: [
      ["Outline", "How thick and bright the red edge is."],
      ["Tint", "How much red fills the card."],
    ],
    keywords: "severity priority red error alarm urgent failed",
  },
  {
    code: "C07",
    name: "Stacked card",
    description: "One card for a notification that arrived more than once: a count beside the time, and up to two edges showing under the card.",
    adjustments: [
      ["Count", "How the number of repeats is shown."],
      ["Edges", "How far they stick out under the card."],
    ],
    keywords: "group pile repeat duplicate times badge x3 collapsed",
  },
  {
    code: "C08",
    name: "Choice buttons",
    description: "The row of rounded buttons under a card’s text. Each answers the notification, and they wrap onto another row when they don’t fit.",
    adjustments: [
      ["Spacing", "The gap between the buttons."],
      ["Fill", "How much they stand out from the card."],
    ],
    keywords: "actions options pills answer ask approve",
  },
  {
    code: "C09",
    name: "Destructive button",
    description: "A choice that deletes or rejects something, filled red with a white title.",
    adjustments: [
      ["Color", "How strong the red is."],
      ["Contrast", "How clearly the title reads on it."],
    ],
    keywords: "delete reject remove danger red button",
  },
  {
    code: "C10",
    name: "Reply field",
    description: "The text field and send button that open under a card’s choices after you press one that asks for text, such as Reply.",
    adjustments: [
      ["Field width", "How much of the message is visible while you type."],
      ["Send button", "Its title, and where it sits."],
    ],
    keywords: "input text box answer message compose type send",
  },
  {
    code: "C11",
    name: "Dismiss button",
    description: "A small round cross on a card’s top right corner. It shows only while the pointer is on the card.",
    adjustments: [
      ["Size", "How easy it is to hit."],
      ["Overhang", "How far it sticks out past the corner."],
    ],
    keywords: "close x cross remove clear hover",
  },
  {
    code: "C12",
    name: "Body link",
    description: "A web address in a card’s text. It keeps the text’s color and has a faint underline, which turns white under the pointer.",
    adjustments: [
      ["Underline", "How visible it is before you point at it."],
      ["Color", "Whether links differ from the text around them."],
    ],
    keywords: "url hyperlink web address underline",
  },
  {
    code: "C13",
    name: "Formatted body",
    description: "Card text with bold, italic, code or named links, for notifications sent with formatting on.",
    adjustments: [
      ["Code style", "The font that marks code."],
      ["Supported formatting", "Which markup is styled and which shows as written."],
    ],
    keywords: "markdown rich text bold italic monospace code",
  },
  {
    code: "C14",
    name: "Card note",
    description: "A small line under a card’s text in which the sidebar itself says something about the card, such as an icon name it doesn’t know.",
    adjustments: [
      ["Wording", "What it says."],
      ["Text size", "How far it stays behind the card’s own text."],
    ],
    keywords: "caption footnote invalid icon shown by macos buttons no longer available",
  },
  {
    code: "C15",
    name: "Switched-off badge",
    description: "A small round button with a crossed-out bell under a card’s icon. The app’s notifications are off in System Settings, and a click switches them on.",
    adjustments: [
      ["Size", "How large it is beside the icon."],
      ["Symbol", "What tells you that notifications are off."],
    ],
    keywords: "muted bell slash silenced allow notifications disabled",
  },

  {
    code: "M01",
    name: "Launch reveal",
    description: "When the sidebar starts, its cards and buttons grow out of the corners at the screen edge.",
    adjustments: [
      ["Speed", "How long they take to reach full size."],
      ["Starting size", "How small they begin."],
    ],
    keywords: "animation appear intro startup open grow",
    clip: true,
  },
  {
    code: "M02",
    name: "Card arrival",
    description: "A new card fades in at its place while the cards under it slide down.",
    adjustments: [
      ["Speed", "How long the cards take to settle."],
      ["Easing", "How the movement starts and stops."],
    ],
    keywords: "animation new notification appear insert slide in",
    clip: true,
  },
  {
    code: "M03",
    name: "Card removal",
    description: "A dismissed card fades out while the cards under it slide up to close the gap.",
    adjustments: [
      ["Speed", "How long the gap takes to close."],
      ["Fade", "How soon the card is gone."],
    ],
    keywords: "animation dismiss delete disappear clear slide up",
    clip: true,
  },
  {
    code: "M04",
    name: "Restack",
    description: "A repeated notification fades out at its old place and in at its new one, with its count raised.",
    adjustments: [
      ["Speed", "How long the swap takes."],
      ["Movement", "Whether the card fades or slides to its new place."],
    ],
    keywords: "animation repeat duplicate stack count reorder move",
    clip: true,
  },
  {
    code: "M05",
    name: "Card press",
    description: "A card shrinks slightly while the mouse button is down and returns when it is released.",
    adjustments: [
      ["Depth", "How much smaller it gets."],
      ["Speed", "How quickly it goes in and comes back."],
    ],
    keywords: "animation click push tap feedback pressed",
    clip: true,
    note: "Held longer than a click",
  },
  {
    code: "M06",
    name: "Card hover",
    description: "Under the pointer a card grows slightly and its dismiss button fades in.",
    adjustments: [
      ["Growth", "How much larger the card gets."],
      ["Speed", "How quickly it responds."],
    ],
    keywords: "animation mouse over highlight lift scale zoom",
    clip: true,
  },
  {
    code: "M07",
    name: "Button expansion",
    description: "Under the pointer a round button widens to show its title: here Settings, then Clear All. The icon stays where it is.",
    adjustments: [
      ["Speed", "How quickly the title is revealed."],
      ["Direction", "Which way the button grows."],
    ],
    keywords: "animation hover widen label capsule settings clear all",
    clip: true,
  },
  {
    code: "M08",
    name: "Jiggle",
    description: "A card shakes from side to side to get attention, at the interval set by a rule with “Jiggle periodically”.",
    adjustments: [
      ["Distance", "How far it moves to each side."],
      ["Length", "How many times it shakes."],
    ],
    keywords: "animation shake wiggle nag remind interruption annoyance",
    clip: true,
  },

  {
    code: "W01",
    name: "Settings window",
    description: "The window that the gear opens: groups at the left, the selected group’s settings at the right. It keeps one size for all groups.",
    adjustments: [
      ["Size", "How much room the largest group gets."],
      ["Margins", "The space around the settings."],
    ],
    keywords: "preferences options dialog configuration pane",
  },
  {
    code: "W02",
    name: "Settings groups",
    description: "The list at the left of Settings with an icon and a name for each group. The shown group is highlighted.",
    adjustments: [
      ["Order", "Which group comes first."],
      ["Width", "How much room the names get."],
    ],
    keywords: "navigation tabs categories sections menu sidebar general appearance",
  },
  {
    code: "W03",
    name: "Setting row",
    description: "One setting: its label aligned right, the control beside it, and a small gray hint under the control.",
    adjustments: [
      ["Hint", "Its wording, or whether there is one."],
      ["Row spacing", "How closely the settings are packed."],
    ],
    keywords: "option field label form help text",
  },
  {
    code: "W04",
    name: "Setup step",
    description: "A setting that needs something done once, such as a permission. An empty circle and a button show that it is still to do; a green check shows that it is done.",
    adjustments: [
      ["Status mark", "How done and not done look."],
      ["Button title", "What the step is called."],
    ],
    keywords: "permission accessibility full disk access login checkmark onboarding circle",
  },
  {
    code: "W05",
    name: "Save bar",
    description: "The bar along the bottom of Settings with Cancel and Save. Problems and warnings appear at its left.",
    adjustments: [
      ["Message", "How a problem is worded."],
      ["Emphasis", "How much the message stands out."],
    ],
    keywords: "footer status line buttons apply error validation cancel",
  },
  {
    code: "W06",
    name: "File row",
    description: "The path of a settings file with a button that shows it in Finder.",
    adjustments: [
      ["Path length", "How much shows before the middle is cut."],
      ["Button", "Its title, and what it does."],
    ],
    keywords: "config path location show in finder toml",
  },
  {
    code: "W07",
    name: "Number field",
    description: "A short field for a number, with up and down arrows and the unit after it.",
    adjustments: [
      ["Step", "How much one press of an arrow changes."],
      ["Limits", "The smallest and largest numbers accepted."],
    ],
    keywords: "stepper spinner input points hours minutes width size",
  },
  {
    code: "W08",
    name: "Background controls",
    description: "The color button and opacity slider for the strip background. Changes show in the sidebar at once, before you save.",
    adjustments: [
      ["Slider length", "How finely the opacity can be set."],
      ["Layout", "Whether the color and opacity share a row."],
    ],
    keywords: "color well picker swatch opacity transparency slider appearance",
  },
  {
    code: "W09",
    name: "Rule list",
    description: "The rules in the order they are tried, each written as what it matches and what happens. The buttons under them add, remove and move the selected rule.",
    adjustments: [
      ["Summary", "How a rule is written on one line."],
      ["Height", "How many rules show without scrolling."],
    ],
    keywords: "filters table plus minus arrows reorder order",
  },
  {
    code: "W10",
    name: "Rule editor",
    description: "The box under the rule list with the selected rule’s patterns, what happens to a match, and how the card interrupts you.",
    adjustments: [
      ["Field order", "Which part of a rule comes first."],
      ["Help text", "How the patterns are explained."],
    ],
    keywords: "filter form pattern regex source title then display interval",
  },
  {
    code: "W11",
    name: "Rule matches",
    description: "The last line of the rule editor: how many recent notifications the selected rule matches, and which.",
    adjustments: [
      ["Examples", "How many matches are named."],
      ["Wording", "How the count is written."],
    ],
    keywords: "preview test count recent results",
  },
  {
    code: "W12",
    name: "Switched-off apps",
    description: "Apps that sent notifications while theirs were off in System Settings. Allow switches an app’s notifications on.",
    adjustments: [
      ["Help text", "How the consequence is explained."],
      ["Button", "Its title and place beside the app."],
    ],
    keywords: "allow disabled muted blocked denied system settings apps list",
  },
];

export function matches(entry, query, group = "") {
  if (!entry.code.startsWith(group)) return false;
  const { code, name, description, adjustments, keywords = "" } = entry;
  const text = normalize([code, groups[code[0]], name, description, ...adjustments.flat(), keywords].join(" "));
  return normalize(query)
    .split(/\s+/)
    .every((word) => text.includes(word));
}

function normalize(text) {
  return text.toLowerCase().replaceAll(/[#-]/g, " ").trim();
}
