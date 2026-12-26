# UI Glossary (`glossary`)

Visual glossary naming and photographing every part of the `aerospace-sidebar` interface.

## Reference routing

- For the Swift scene renderer that generates these captures: read [`Tools/AGENTS.md`](../Tools/AGENTS.md).

## Commands

- Re-capture all or selected entries: `just glossary [CODE...]`
- Offline consistency check (also run in CI on Linux): `just glossary-check` (runs `node glossary/refresh.mjs --offline`)
- Serve the glossary site locally: `devhost start --detach` (`devhost.toml`)

Both commands require Node 22+ and `ffprobe`; `just glossary` also requires `ffmpeg` with `libwebp` and `libvpx-vp9`. Scenes render only on a Mac with an unlocked 2x main display of at least 1300×780 points. From Linux (or a Mac whose Homebrew `ffmpeg` lacks `libwebp`), run `GLOSSARY_MAC=<SSH host of a Mac> just glossary [CODE...]` to copy the checkout to the Mac and retrieve rendered assets.

## Layout and maintenance rules

- `site/entries.js` — glossary entry definitions (codes such as `C07`).
- `captures.mjs` — maps each code to its `Tools/Glossary` scene, target crop/spotlight, source code anchors, and Screens tab definitions.
- `site/theme.css` — glossary page styling; `site/media/` and `site/screens/` — generated images and clips; `site/screens.js` — overlay coordinates; `seen.json` — tracked source snapshots per capture.
- **`tool.json` boundary:** never edit files listed in `glossary/tool.json` here; they belong to the `ui-glossary` skill and are overwritten by its installer.
- **Same-commit obligation:** whenever an interface change affects cataloged UI parts, run `just glossary CODE...` in the same commit, inspect the rendered pictures, and update entry text as needed. Add an entry and capture for new parts; for removed parts, delete entry, capture, and media and add the code to `retired`. Never renumber or reuse a code.
