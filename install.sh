#!/bin/bash
# Set up this machine for the macropad.
#
#   ./install.sh              check dependencies and load the bindings in Hyprland
#   ./install.sh --uninstall  stop loading the bindings
#
# Checks what each key needs and offers to install anything missing (one
# question per item). Then adds a dofile() block for hypr/mini-keyboard.lua to
# ~/.config/hypr/bindings.lua, replacing an older block from this script, and
# reloads Hyprland. The board itself needs nothing: see deploy.sh for that.
set -uo pipefail
cd "$(dirname "$0")"

BINDINGS="$HOME/.config/hypr/bindings.lua"
LUA="$PWD/hypr/mini-keyboard.lua"
BEGIN="-- BEGIN mini-keyboard"
END="-- END mini-keyboard"

die() { echo "install: $*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
interactive() { [[ -t 0 ]]; }

# ask "question" -> true on y/yes. Without a terminal, always no.
ask() {
  interactive || return 1
  local reply
  read -rp "  $1 [y/N] " reply
  [[ $reply =~ ^[Yy] ]]
}

# The block this script owns in bindings.lua: drop it (and any copy from an
# older version), so it can be appended fresh or removed.
strip_block() {
  awk -v b="$BEGIN" -v e="$END" '
    index($0, b) == 1 { skip = 1; next }
    skip && index($0, e) == 1 { skip = 0; next }
    !skip
  ' "$BINDINGS" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'  # and trailing blank lines
}

reload_hyprland() {
  [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] || { echo "Hyprland isn't running here: the bindings load next time it starts."; return; }
  hyprctl reload >/dev/null
  local errors
  errors=$(hyprctl configerrors)
  if [[ -n $errors && $errors != "no errors" ]]; then
    echo "Hyprland reports config errors:" >&2
    echo "$errors" >&2
    exit 1
  fi
  echo "Hyprland reloaded with no config errors."
}

# Backups go outside ~/.config/hypr: bindings.lua may be a symlink into a
# dotfiles repo, and a copy next to it would land in that repo.
BACKUPS="${XDG_STATE_HOME:-$HOME/.local/state}/mini-keyboard"

backup() {
  mkdir -p "$BACKUPS"
  local copy="$BACKUPS/bindings.lua.$(date +%s%N)"
  cp "$BINDINGS" "$copy"
  echo "Backed up bindings.lua to $copy"
}

# Replace bindings.lua's contents with stdin. Writes through a symlink instead
# of replacing it, so a dotfiles link stays a link.
write_bindings() {
  local tmp
  tmp=$(mktemp) || die "can't create a temporary file"
  cat >"$tmp" && cat "$tmp" >"$BINDINGS"
  local rc=$?
  rm -f "$tmp"
  return $rc
}

case "${1:-}" in
  -h | --help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  --uninstall)
    [[ -f $BINDINGS ]] || die "$BINDINGS not found"
    grep -q "^$BEGIN" "$BINDINGS" || { echo "Nothing to remove: bindings.lua doesn't load the macropad."; exit 0; }
    backup
    strip_block | write_bindings
    echo "Removed the macropad block from bindings.lua."
    reload_hyprland
    exit 0
    ;;
  "") ;;
  *) die "unknown option: $1 (see --help)" ;;
esac

# Requirements
# ------------
[[ -f $BINDINGS ]] || die "$BINDINGS not found. This needs an Omarchy version with a Lua Hyprland config."
have omarchy || die "the omarchy command isn't available: this is written for Omarchy."
for cmd in hyprctl jq; do
  have "$cmd" || die "$cmd is missing (it ships with Omarchy)."
done

missing=0

# check "what it's for" test-command "install command or hint" [installable]
# Prints the result; when the item is missing and installable, offers to
# install it.
check() {
  local what=$1 test=$2 fix=$3 installable=${4:-}
  if eval "$test"; then
    printf '  ok       %s\n' "$what"
    return
  fi
  printf '  missing  %s\n' "$what"
  if [[ -n $installable ]] && ask "Install it now ($fix)?"; then
    eval "$fix" && return
    echo "  that didn't work; run it yourself: $fix"
  else
    echo "           fix: $fix"
  fi
  missing=1
}

dictation_ready() {
  local backend
  backend=$(head -1 "$HOME/.config/omarchy/defaults/dictation" 2>/dev/null)
  [[ -n $backend ]] && have "$backend"
}

echo "Checking what the keys need:"
check "playerctl (tap Prev / Next to seek 10 s)" "have playerctl" "omarchy pkg add playerctl" yes
check "herdr (herdr key)" "have herdr" "omarchy pkg add herdr" yes
check "Vesktop (chat key)" "have vesktop" "omarchy pkg aur add vesktop-bin" yes
check "Chrome or Chromium (WhatsApp web app on the chat key)" \
  "have google-chrome-stable || have chromium" "omarchy install browser chrome" yes
check "a dictation backend (dictate key)" "dictation_ready" \
  "omarchy install dictation <superwhisper|voxtype|hex>"
check "Steam (gaming key)" "have steam" "omarchy install gaming steam" yes
check "gamescope (gaming key)" "have gamescope" "omarchy install gaming tools" yes
check "switch-to-gaming on your PATH (gaming key)" "have switch-to-gaming" \
  "put your gaming-mode script on your PATH (e.g. ~/.local/bin), or point the code:202 binding in hypr/mini-keyboard.lua elsewhere"
echo

# Hyprland bindings
# -----------------
block="$BEGIN (Adafruit Macropad RP2040)
-- Added by $PWD/install.sh; remove with ./install.sh --uninstall.
dofile(\"$LUA\")
$END"

if grep -qF "dofile(\"$LUA\")" "$BINDINGS" && grep -q "^$BEGIN" "$BINDINGS" &&
  [[ $(strip_block | grep -c 'hypr/mini-keyboard.lua') == 0 ]]; then
  # Already loading this copy: rewrite the block only if it isn't the current one.
  if grep -qF -- "-- Added by $PWD/install.sh" "$BINDINGS"; then
    echo "bindings.lua already loads $LUA"
  else
    backup
    { strip_block; echo; echo "$block"; } | write_bindings
    echo "Updated the macropad block in bindings.lua"
  fi
elif strip_block | grep -q 'hypr/mini-keyboard.lua'; then
  die "bindings.lua loads mini-keyboard.lua outside the '$BEGIN' block. Remove that line, then run this again."
else
  backup
  { strip_block; echo; echo "$block"; } | write_bindings
  echo "Added the macropad block to bindings.lua"
fi

reload_hyprland

if ((missing)); then
  echo
  echo "Done. The keys marked missing above won't work until that's fixed."
else
  echo "Done. Every key is ready."
fi
