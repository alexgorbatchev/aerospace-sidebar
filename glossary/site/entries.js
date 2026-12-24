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
      ["Width", "300 points now, set in Settings; a narrower one leaves tiled windows more room."],
      ["Side", "The right edge now; Settings can move it to the left."],
    ],
    keywords: "panel column dock bar gap notification list right edge",
    note: "Simplified desktop",
  },
  {
    code: "S02",
    name: "Strip background",
    description: "A plain color behind the cards that fills the strip from the top of the screen to the bottom. It shows only when its opacity in Settings is above 0%.",
    adjustments: [
      ["Reach", "From the top of the screen to the bottom now; it could start under the menu bar."],
      ["Edge", "It ends in a hard line now; it could fade into the desktop."],
    ],
    keywords: "backdrop fill wallpaper tint",
    note: "Simplified desktop",
  },
  {
    code: "S03",
    name: "Sidebar note",
    description: "A darker box above the cards that reports a problem or a missing permission, with a button that leads to the fix.",
    adjustments: [
      ["Buttons", "Under the text now; they could sit beside it."],
      ["Prominence", "Gray like the cards now; it could take a warning color."],
    ],
    keywords: "warning banner message set up accessibility full disk access error status",
  },
  {
    code: "S04",
    name: "Empty list",
    description: "The “No notifications” label in the middle of the strip when there are no cards. Clear All is dimmed.",
    adjustments: [
      ["Position", "In the middle of the strip now; it could sit at the top, where cards arrive."],
      ["Clear All", "Dimmed now; it could disappear while there is nothing to clear."],
    ],
    keywords: "blank placeholder nothing zero state",
  },
  {
    code: "S05",
    name: "Edge fade",
    description: "The top or bottom of the list fades out while more cards are hidden past that edge.",
    adjustments: [
      ["Height", "About the height of a card’s title and text now; a shorter one would keep more of the last card readable."],
      ["Ending", "The cards vanish completely now; they could stay faintly visible."],
    ],
    keywords: "gradient mask scroll overflow",
  },
  {
    code: "S06",
    name: "Scroll indicator",
    description: "A thin bar in the margin beside the cards that shows how far the list is scrolled. Drag it to scroll.",
    adjustments: [
      ["When it shows", "Only while you scroll or point at the margin now; it could always show."],
      ["Thickness", "A thin line now; a thicker one is easier to grab."],
    ],
    keywords: "scrollbar scroller thumb knob",
  },
  {
    code: "S07",
    name: "Corner buttons",
    description: "Two small round buttons in the bottom corner at the screen edge: a gear for Settings and a cross for Clear All.",
    adjustments: [
      ["Titles", "Icons alone until you point at one now; the titles could always show."],
      ["Position", "The bottom corner now; they could sit above the cards."],
    ],
    keywords: "gear cog settings clear all toolbar footer icon buttons",
  },
  {
    code: "S08",
    name: "Tooltip",
    description: "A light box of help text that appears once the pointer has rested on a part that has one, here the switched-off badge.",
    adjustments: [
      ["Delay", "It waits as long as other Mac tooltips now; it could appear at once."],
      ["Contrast", "Light over the dark cards now; it could match them."],
    ],
    keywords: "hint help popover hover text",
  },
  {
    code: "S09",
    name: "Blocked screen",
    description: "One card in the middle of a darkened screen. A rule set to “Block screen” shows it, and it stays until you act on the card, dismiss it or press Esc.",
    adjustments: [
      ["Darkness", "It follows the strip background’s opacity now; it could always be black."],
      ["Card size", "As wide as in the sidebar now; it could be larger."],
    ],
    keywords: "blackout overlay fullscreen interruption annoyance modal nag esc",
    note: "Covers the whole display",
  },

  {
    code: "C01",
    name: "Card",
    description: "One notification: an icon at the left, then the sender and time, a bold title, an optional subtitle, and the text.",
    adjustments: [
      ["Text length", "The text stops after eight lines now; it could stop after three."],
      ["Spacing", "A narrow gap between cards now; they could touch, like rows of a list."],
    ],
    keywords: "notification banner tile item row bubble",
  },
  {
    code: "C02",
    name: "Card header",
    description: "The small top line of a card: a symbol for high and critical cards, a link symbol when a click opens a link, the sender, and the time.",
    adjustments: [
      ["Time", "The time of arrival now; it could be an age, such as “5 min”."],
      ["Order", "The sender, then the time now; the time could sit at the right edge."],
    ],
    keywords: "source sender app name timestamp date clock severity symbol",
  },
  {
    code: "C03",
    name: "Card icon",
    description: "The square at a card’s top left: the icon of the app that sent it, or a white symbol that the sender chose.",
    adjustments: [
      ["Size", "As tall as the header and title now; it could shrink to the header line."],
      ["Sender’s symbols", "Plain white now; they could sit on a colored square, like app icons."],
    ],
    keywords: "app icon logo glyph symbol avatar picture",
  },
  {
    code: "C04",
    name: "Low card",
    description: "A card of low severity. The whole card is dimmed, and it sits under all others.",
    adjustments: [
      ["Dimming", "The whole card now; it could be the text alone."],
      ["Place", "Under all other cards now; it could stay in order of time."],
    ],
    keywords: "severity priority faded quiet muted unimportant",
  },
  {
    code: "C05",
    name: "High card",
    description: "A card of high severity: an orange outline, a faint orange tint, and a warning triangle.",
    adjustments: [
      ["Outline", "One thin line all around now; it could be a bar at the left edge."],
      ["Tint", "Faint now; without it only the outline and the triangle would mark the card."],
    ],
    keywords: "severity priority orange warning important attention",
  },
  {
    code: "C06",
    name: "Critical card",
    description: "A card of critical severity: a red outline, a red tint, and an exclamation mark. It sits at the top of the list.",
    adjustments: [
      ["Outline", "One thin line all around now; it could be thicker than a high card’s."],
      ["Tint", "Stronger than a high card’s now; it could fill the card with solid red."],
    ],
    keywords: "severity priority red error alarm urgent failed",
  },
  {
    code: "C07",
    name: "Stacked card",
    description: "One card for a notification that arrived more than once: a count beside the time, and up to two edges showing under the card.",
    adjustments: [
      ["Edges", "Two at most now; one would do, since the count gives the number."],
      ["Count", "After the time now; it could be a badge on the corner."],
    ],
    keywords: "group pile repeat duplicate times badge x3 collapsed",
  },
  {
    code: "C08",
    name: "Choice buttons",
    description: "The row of rounded buttons under a card’s text. Each answers the notification, and they wrap onto another row when they don’t fit.",
    adjustments: [
      ["Arrangement", "Each as wide as its title now; they could share the card’s width equally."],
      ["When they show", "Always now; they could wait for the pointer."],
    ],
    keywords: "actions options pills answer ask approve",
  },
  {
    code: "C09",
    name: "Destructive button",
    description: "A choice that deletes or rejects something, filled red with a white title.",
    adjustments: [
      ["Fill", "Solid red now; it could be a red title on a gray button."],
      ["Place", "Where the sender put it now; it could always come last."],
    ],
    keywords: "delete reject remove danger red button",
  },
  {
    code: "C10",
    name: "Reply field",
    description: "The text field and send button that open under a card’s choices after you press one that asks for text, such as Reply.",
    adjustments: [
      ["Lines", "One line now; it could grow with a longer message."],
      ["Choices above it", "They stay visible now; the field could replace them."],
    ],
    keywords: "input text box answer message compose type send",
  },
  {
    code: "C11",
    name: "Dismiss button",
    description: "A small round cross on a card’s top right corner. It shows only while the pointer is on the card.",
    adjustments: [
      ["When it shows", "Only under the pointer now; it could always show."],
      ["Place", "Over the corner now; it could sit inside the card."],
    ],
    keywords: "close x cross remove clear hover",
  },
  {
    code: "C12",
    name: "Body link",
    description: "A web address in a card’s text. It keeps the text’s color and has a faint underline, which turns white under the pointer.",
    adjustments: [
      ["Color", "The same as the text now; it could be blue, like links in a browser."],
      ["Address", "Written out in full now; it could be cut to the site’s name."],
    ],
    keywords: "url hyperlink web address underline",
  },
  {
    code: "C13",
    name: "Formatted body",
    description: "Card text with bold, italic, code or named links, for notifications sent with formatting on.",
    adjustments: [
      ["Code", "A different font alone now; it could have a box behind it."],
      ["Lists", "They show as written now; they could get bullets."],
    ],
    keywords: "markdown rich text bold italic monospace code",
  },
  {
    code: "C14",
    name: "Card note",
    description: "A small line under a card’s text in which the sidebar itself says something about the card, such as an icon name it doesn’t know.",
    adjustments: [
      ["Place", "Under the text now; it could move to a tooltip."],
      ["Symbol", "Text alone now; a small warning sign could lead it."],
    ],
    keywords: "caption footnote invalid icon shown by macos buttons no longer available",
  },
  {
    code: "C15",
    name: "Switched-off badge",
    description: "A small round button with a crossed-out bell under a card’s icon. The app’s notifications are off in System Settings, and a click switches them on.",
    adjustments: [
      ["Place", "Under the icon now; it could sit on the icon’s corner."],
      ["Label", "A symbol alone now; it could be a button that says “Allow”."],
    ],
    keywords: "muted bell slash silenced allow notifications disabled",
  },

  {
    code: "M01",
    name: "Launch reveal",
    description: "When the sidebar starts, its cards and buttons grow out of the corners at the screen edge.",
    adjustments: [
      ["Speed", "Under half a second now; it could be slower to draw the eye."],
      ["Movement", "It grows out of the corner now; it could slide in from the screen edge."],
    ],
    keywords: "animation appear intro startup open grow",
    clip: true,
  },
  {
    code: "M02",
    name: "Card arrival",
    description: "A new card fades in at its place while the cards under it slide down.",
    adjustments: [
      ["Direction", "From above now; it could come in from the screen edge."],
      ["Emphasis", "It only fades and slides now; it could flash once in place."],
    ],
    keywords: "animation new notification appear insert slide in",
    clip: true,
  },
  {
    code: "M03",
    name: "Card removal",
    description: "A dismissed card fades out while the cards under it slide up to close the gap.",
    adjustments: [
      ["Direction", "The card fades where it is now; it could slide off to the screen edge."],
      ["Order", "Fading and closing the gap happen together now; the gap could wait."],
    ],
    keywords: "animation dismiss delete disappear clear slide up",
    clip: true,
  },
  {
    code: "M04",
    name: "Restack",
    description: "A repeated notification fades out at its old place and in at its new one, with its count raised.",
    adjustments: [
      ["Movement", "It fades between places now; it could slide from one to the other."],
      ["Count", "It changes with the new card now; it could pop to show the repeat."],
    ],
    keywords: "animation repeat duplicate stack count reorder move",
    clip: true,
  },
  {
    code: "M05",
    name: "Card press",
    description: "A card shrinks slightly while the mouse button is down and returns when it is released.",
    adjustments: [
      ["Depth", "Just enough to notice now; it could shrink further."],
      ["Shade", "The card keeps its color now; it could darken while pressed."],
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
      ["Growth", "Slight now; without it only the dismiss button would respond."],
      ["Brightness", "The card keeps its color now; it could light up."],
    ],
    keywords: "animation mouse over highlight lift scale zoom",
    clip: true,
  },
  {
    code: "M07",
    name: "Button expansion",
    description: "Under the pointer a round button widens to show its title: here Settings, then Clear All. The icon stays where it is.",
    adjustments: [
      ["Direction", "Away from the screen edge now, so the icon stays put; the title could open above it."],
      ["Delay", "It opens at once now; it could wait for the pointer to rest."],
    ],
    keywords: "animation hover widen label capsule settings clear all",
    clip: true,
  },
  {
    code: "M08",
    name: "Jiggle",
    description: "A card shakes from side to side to get attention, at the interval set by a rule with “Jiggle periodically”.",
    adjustments: [
      ["Distance", "A few points to each side now; it could move further."],
      ["Movement", "Sideways now; it could hop or pulse."],
    ],
    keywords: "animation shake wiggle nag remind interruption annoyance",
    clip: true,
  },

  {
    code: "W01",
    name: "Settings window",
    description: "The window that the gear opens: groups at the left, the selected group’s settings at the right. It keeps one size for all groups.",
    adjustments: [
      ["Size", "As large as the largest group needs now; it could resize for each."],
      ["Groups", "A list at the left now; they could be icons along the top."],
    ],
    keywords: "preferences options dialog configuration pane",
  },
  {
    code: "W02",
    name: "Settings groups",
    description: "The list at the left of Settings with an icon and a name for each group. The shown group is highlighted.",
    adjustments: [
      ["Order", "General first and History last now; Permissions could move up."],
      ["Icons", "One for each group now; names alone would be plainer."],
    ],
    keywords: "navigation tabs categories sections menu sidebar general appearance",
  },
  {
    code: "W03",
    name: "Setting row",
    description: "One setting: its label aligned right, the control beside it, and a small gray hint under the control.",
    adjustments: [
      ["Label", "Right-aligned beside the control now; it could sit above it."],
      ["Hint", "Always visible now; it could be a tooltip."],
    ],
    keywords: "option field label form help text",
  },
  {
    code: "W04",
    name: "Setup step",
    description: "A setting that needs something done once, such as a permission. An empty circle and a button show that it is still to do; a green check shows that it is done.",
    adjustments: [
      ["Status mark", "A circle before the button now; it could be a word, such as “Granted”."],
      ["Remove", "Always beside the step now; it could show only once the step is done."],
    ],
    keywords: "permission accessibility full disk access login checkmark onboarding circle",
  },
  {
    code: "W05",
    name: "Save bar",
    description: "The bar along the bottom of Settings with Cancel and Save. Problems and warnings appear at its left.",
    adjustments: [
      ["Saving", "Only when you press Save now; changes could apply at once."],
      ["Message", "Plain text now; it could be red with a warning sign."],
    ],
    keywords: "footer status line buttons apply error validation cancel",
  },
  {
    code: "W06",
    name: "File row",
    description: "The path of a settings file with a button that shows it in Finder.",
    adjustments: [
      ["Path", "Cut in the middle when it is long now; it could wrap."],
      ["Button", "It shows the file in Finder now; it could open the file."],
    ],
    keywords: "config path location show in finder toml",
  },
  {
    code: "W07",
    name: "Number field",
    description: "A short field for a number, with up and down arrows and the unit after it.",
    adjustments: [
      ["Unit", "After the arrows now; it could be inside the field."],
      ["Control", "A field with arrows now; it could be a slider."],
    ],
    keywords: "stepper spinner input points hours minutes width size",
  },
  {
    code: "W08",
    name: "Background controls",
    description: "The color button and opacity slider for the strip background. Changes show in the sidebar at once, before you save.",
    adjustments: [
      ["Rows", "Color and opacity on two rows now; they could share one."],
      ["Opacity", "A slider with a percentage now; it could be a number field."],
    ],
    keywords: "color well picker swatch opacity transparency slider appearance",
  },
  {
    code: "W09",
    name: "Rule list",
    description: "The rules in the order they are tried, each written as what it matches and what happens. The buttons under them add, remove and move the selected rule.",
    adjustments: [
      ["Summary", "The patterns as typed now; it could be a sentence, such as “Slack asks to sign off”."],
      ["Reordering", "With the arrow buttons now; rows could also be dragged."],
    ],
    keywords: "filters table plus minus arrows reorder order",
  },
  {
    code: "W10",
    name: "Rule editor",
    description: "The box under the rule list with the selected rule’s patterns, what happens to a match, and how the card interrupts you.",
    adjustments: [
      ["Order", "The patterns first now; what happens to a match could come first."],
      ["Help text", "Two paragraphs always show now; they could move behind a help button."],
    ],
    keywords: "filter form pattern regex source title then display interval",
  },
  {
    code: "W11",
    name: "Rule matches",
    description: "The last line of the rule editor: how many recent notifications the selected rule matches, and which.",
    adjustments: [
      ["Examples", "Up to three matches now; it could list all of them."],
      ["Place", "Last in the editor now; it could sit right under the patterns."],
    ],
    keywords: "preview test count recent results",
  },
  {
    code: "W12",
    name: "Switched-off apps",
    description: "Apps that sent notifications while theirs were off in System Settings. Allow switches an app’s notifications on.",
    adjustments: [
      ["Help text", "Three lines under the apps now; one would do."],
      ["Button", "One Allow for each app now; there could also be one for all."],
    ],
    keywords: "allow disabled muted blocked denied system settings apps list",
  },
];
