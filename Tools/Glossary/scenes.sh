#!/usr/bin/env bash
# Builds GlossaryScenes and runs it with a made-up home folder: scenes.sh list | capture <directory> [scene…]
#
# The scenes need a Mac with an unlocked 2x display. On another system, name one that SSH reaches in GLOSSARY_MAC: the
# checkout is copied to a temporary directory there, and the pictures are copied back.
set -euo pipefail
cd "$(dirname "$0")/../.."

command="${1:-list}"
[[ "$command" == capture ]] && { output="${2:?usage: scenes.sh capture <directory> [scene…]}"; shift 2; }

if [[ "$(uname)" == Darwin ]]; then
  just="${JUST:-just}"
  "$just" _scratch-tmpdir swift build --product GlossaryScenes >&2
  binary="$("$just" _scratch-tmpdir swift build --show-bin-path)/GlossaryScenes"
  # Without the real SDK version AppKit draws in its macOS 15 compatibility mode (see bundle).
  "$just" _stamp-sdk "$binary" >&2
  codesign --force --sign - "$binary" 2>/dev/null
  home="$(mktemp -d "${TMPDIR:-/tmp}/glossary-home.XXXXXX")"
  trap 'rm -rf "$home"' EXIT
  export CFFIXED_USER_HOME="$home" TZ=UTC
  if [[ "$command" == capture ]]; then
    "$binary" capture "$output" "$@"
  else
    "$binary" list
  fi
  exit
fi

mac="${GLOSSARY_MAC:?set GLOSSARY_MAC to a Mac that SSH reaches; the scenes only run on macOS}"
# One directory per checkout, kept so that the next run compiles only what changed.
remote="/private/tmp/aerospace-sidebar-glossary-$(pwd -P | cksum | cut -d ' ' -f 1)"
ssh "$mac" mkdir -p "$remote/.tmp"
rsync -a --delete --exclude /.git --exclude /.build --exclude /.tmp --exclude /.state --exclude /.workspaces --exclude /glossary ./ "$mac:$remote/"
if [[ "$command" != capture ]]; then
  # shellcheck disable=SC2029
  ssh "$mac" "cd $remote && bash -lc 'Tools/Glossary/scenes.sh list'"
  exit
fi
run="$(ssh "$mac" mktemp -d "$remote/.tmp/scenes.XXXXXX")"
trap 'ssh "$mac" rm -rf "$run"' EXIT
frames=""
[[ -z "${GLOSSARY_FRAMES:-}" ]] || frames="GLOSSARY_FRAMES=$run/frames GLOSSARY_FPS=${GLOSSARY_FPS:-30}"
printf -v scenes ' %q' "$@"
# shellcheck disable=SC2029
ssh "$mac" "cd $remote && mkdir -p $run/frames && bash -lc '$frames Tools/Glossary/scenes.sh capture $run$scenes'"
mkdir -p "$output"
rsync -a --exclude /frames "$mac:$run/" "$output/"
[[ -z "$frames" ]] || { mkdir -p "$GLOSSARY_FRAMES" && rsync -a "$mac:$run/frames/" "$GLOSSARY_FRAMES/"; }
# The manifest names the pictures where they were made.
sed -i "s|$run|$(cd "$output" && pwd -P)|g; s|${run//\//\\\\/}|$(cd "$output" && pwd -P)|g" "$output/manifest.json"
