#!/bin/bash
# Deploy board/code.py to the connected macropad (the CIRCUITPY drive).
#
#   ./deploy.sh          copy code.py, installing any missing libraries first
#   ./deploy.sh --libs   reinstall all libraries from the bundle, then copy code.py
#   ./deploy.sh --watch  deploy now, then again every time board/code.py is saved
#
# Libraries come from the Adafruit CircuitPython bundle matching the board's
# CircuitPython major version; it's downloaded into firmware/ (gitignored) when missing.
set -euo pipefail
cd "$(dirname "$0")"

LIBS=(
  adafruit_macropad.mpy
  adafruit_hid
  adafruit_display_text
  adafruit_simple_text_display.mpy
  adafruit_debouncer.mpy
  adafruit_ticks.mpy
  adafruit_midi
  neopixel.mpy
)

die() { echo "deploy: $*" >&2; exit 1; }

find_drive() {
  findmnt -rn -S LABEL=CIRCUITPY -o TARGET 2>/dev/null | head -1
}

# CircuitPython major version running on the board, from boot_out.txt.
board_major() {
  sed -nE 's/^Adafruit CircuitPython ([0-9]+)\..*/\1/p' "$1/boot_out.txt"
}

# Path of a bundle zip for CircuitPython major $1, downloading the latest if none exists.
bundle_for() {
  local major=$1 zip tag
  zip=$(ls firmware/adafruit-circuitpython-bundle-"$major".x-mpy-*.zip 2>/dev/null | sort | tail -1 || true)
  if [[ -z $zip ]]; then
    tag=$(curl -fsSL https://api.github.com/repos/adafruit/Adafruit_CircuitPython_Bundle/releases/latest |
      sed -nE 's/.*"tag_name": *"([^"]+)".*/\1/p')
    [[ -n $tag ]] || die "couldn't look up the latest library bundle"
    zip="firmware/adafruit-circuitpython-bundle-$major.x-mpy-$tag.zip"
    echo "downloading library bundle $major.x ($tag)" >&2
    mkdir -p firmware
    curl -fsSL -o "$zip" \
      "https://github.com/adafruit/Adafruit_CircuitPython_Bundle/releases/download/$tag/adafruit-circuitpython-bundle-$major.x-mpy-$tag.zip"
  fi
  echo "$zip"
}

install_libs() {
  local drive=$1 force=$2 major zip tmp src missing=()
  for l in "${LIBS[@]}"; do
    [[ $force == 1 || ! -e $drive/lib/$l ]] && missing+=("$l")
  done
  ((${#missing[@]})) || return 0

  major=$(board_major "$drive")
  [[ -n $major ]] || die "can't read the CircuitPython version from $drive/boot_out.txt"
  zip=$(bundle_for "$major")

  tmp=$(mktemp -d)
  unzip -q "$zip" -d "$tmp"
  src=$(echo "$tmp"/*/lib)
  mkdir -p "$drive/lib"
  for l in "${missing[@]}"; do
    rm -rf "${drive:?}/lib/$l"
    cp -r "$src/$l" "$drive/lib/"
    echo "installed lib $l"
  done
  rm -rf "$tmp"
}

deploy() {
  local force=${1:-0} drive
  drive=$(find_drive)
  [[ -n $drive ]] || die "CIRCUITPY drive not mounted: is the macropad plugged in?"
  install_libs "$drive" "$force"
  cp board/code.py "$drive/code.py"
  sync "$drive/code.py"
  echo "$(date +%T) deployed code.py to $drive"
}

case "${1:-}" in
  "") deploy ;;
  --libs) deploy 1 ;;
  --watch)
    command -v inotifywait >/dev/null || die "--watch needs inotifywait (package inotify-tools)"
    deploy
    echo "watching board/code.py (Ctrl-C to stop)"
    # Watch the directory: editors often save by replacing the file.
    while inotifywait -qq -e close_write,moved_to,create board/; do
      sleep 0.2
      deploy || true
    done
    ;;
  -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown option $1 (try --help)" ;;
esac
