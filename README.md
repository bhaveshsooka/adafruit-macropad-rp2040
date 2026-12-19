# mini-keyboard

Adafruit Macropad RP2040 (12 keys, rotary encoder, OLED, RGB LEDs) running
CircuitPython 11, used as a workspace launcher for Omarchy / Hyprland.

The board only sends keys: unused F13–F24 plus the USB Power key. Hyprland
decides what they do, so most changes never touch the board.

## Layout

| Input | Sends | Does |
|---|---|---|
| Knob turn | F13 / F14 | Next / previous workspace |
| Knob press | USB Power | Omarchy power menu (existing `XF86PowerOff` binding) |
| Key 1 (blue), tap | F18 | Seek back 10 s (`host/mk-seek`) |
| Key 1 (blue), hold | Media: previous track | Previous track (Omarchy's `XF86AudioPrev` binding) |
| Key 2 (blue) | Media: play/pause | Play/pause (`XF86AudioPlay`) |
| Key 3 (blue), tap | F19 | Seek forward 10 s (`host/mk-seek`) |
| Key 3 (blue), hold | Media: next track | Next track (`XF86AudioNext`) |
| Key 4 (teal) | Media: volume down | Volume down; repeats while held (`XF86AudioLowerVolume`) |
| Key 5 (teal) | Media: mute | Mute (`XF86AudioMute`) |
| Key 6 (teal) | Media: volume up | Volume up; repeats while held (`XF86AudioRaiseVolume`) |
| Key 7 (orange) | F15 | Workspace 1, open browser if none there |
| Key 8 (green) | F16 | Workspace 3, focus or launch herdr |
| Key 9 (purple) | F17 | Workspace 10, Vesktop + WhatsApp in one window group |
| Key 10 (yellow) | Shift+F13 | Dictation on / off (`omarchy-dictation toggle`, same as Alt+Space) |
| Key 11 (red), hold | F24 | Gaming mode (`/usr/local/bin/switch-to-gaming`, same as SUPER+F2; it opens on workspace 2) |
| Key 12 (red) | Shift+F14 | Stop screen recording, or open the recording menu (same as Alt+Print) |

A hold is a press longer than `HOLD_NS` (0.4 s) and fires once per press.
Browsers (Zen/Firefox) snap seeks to keyframes, so a 10 s seek there can land
a few seconds off.

## Files

```
board/code.py          what runs on the macropad (key layout, labels, LED colours)
hypr/mini-keyboard.lua Hyprland bindings for the keys the board sends
host/mk-workspace      launcher script used by the key 7–9 bindings
host/mk-seek           seeks the playing media player (keys 1 and 3)
deploy.sh              copies board/code.py (and libraries) to the board
```

## Deploying board changes

Plug in the macropad (it mounts as the `CIRCUITPY` drive), then:

```bash
./deploy.sh            # copy code.py, installing missing libraries first
./deploy.sh --watch    # redeploy every time board/code.py is saved
./deploy.sh --libs     # reinstall all libraries
```

The board restarts and runs the new code as soon as `code.py` is written.
Libraries come from the Adafruit bundle matching the board's CircuitPython
version, downloaded into `firmware/` (gitignored) on first use.

To see errors from the board, open its serial console:
`tio /dev/ttyACM0` (needs your user in the `uucp` group).

## Hyprland setup

Requires an Omarchy version whose Hyprland config is in Lua
(`~/.config/hypr/bindings.lua`). Clone the repo anywhere, then add this to the
end of `~/.config/hypr/bindings.lua`, with the path to your clone:

```lua
dofile("/path/to/mini-keyboard/hypr/mini-keyboard.lua")
```

What each key needs on the machine:

- Knob, media and volume keys: nothing beyond a stock Omarchy install.
- Web: the default browser. Chat: Vesktop, plus Google Chrome or Chromium
  for the WhatsApp web app. herdr: herdr.
- Dictate: a dictation backend (`omarchy install dictation ...`).
- Game: Steam, gamescope and your own `/usr/local/bin/switch-to-gaming`,
  which isn't part of this repo. Point the `code:202` binding at whatever
  starts your gaming mode.

Edits to `hypr/mini-keyboard.lua` or `host/mk-workspace` apply on save
(or `hyprctl reload`). Check with `hyprctl configerrors`.
If the repo moves, update that `dofile` path.

## Adding a key

1. In `board/code.py`, give the key a label, colour and keycode in `KEYS`.
   F13–F19 and F24 are in use. **Don't use F20–F23**: xkb maps them to
   `XF86AudioMicMute` and the touchpad keys, which Omarchy binds, so they'd
   mute the mic or toggle the touchpad as well. For more keys, send a modifier
   plus one of the F-keys (e.g. `Keycode.SHIFT, Keycode.F13`) and bind
   `"SHIFT + code:191"`. Run `./deploy.sh`.
2. In `hypr/mini-keyboard.lua`, bind it **by keycode**, not by name:
   `o.bind("code:202", ...)` for F24. Keycodes run F13=191 … F24=202.
   Binding `"F18"` silently never fires, because xkb names these keys
   `XF86Tools`, `XF86Launch5` and so on.

Media keys (play/pause, volume) can be sent directly from the board with
`macropad.consumer_control.send(ConsumerControlCode.PLAY_PAUSE)` and need no
Hyprland binding.

## Knob decoding

The encoder's contacts bounce heavily (a raw capture showed ~80 sub-millisecond
glitches per click), so Adafruit's default `rotaryio` decoding gives extra and
reversed steps. `board/code.py` instead samples both contacts in a tight loop
(~45 µs per pass), debounces each for `KNOB_DEBOUNCE_NS` (1.2 ms), and counts a
click only when the knob returns to its rest state after a full cycle. When both
contacts finish debouncing in the same pass, their changes are applied one at a
time, oldest first; decoding them together made an ambiguous jump that dropped
the click. Set `DEBUG = True` to print clicks, jumps and loop stalls to the
serial console.

Tuned by replaying the capture: 1.0–1.5 ms is the clean window. Lower lets
bounces through; higher starts missing fast flicks. Keep the main loop fast:
the display's auto-refresh is off and the loop lives inside `main()` (module
globals made it ~10x slower).

## Updating CircuitPython

1. Download the `.uf2` for `adafruit_macropad_rp2040` from
   https://circuitpython.org/board/adafruit_macropad_rp2040/ into `firmware/`.
2. Hold the knob down, tap the reset button (left side), let go: the board
   mounts as `RPI-RP2`.
3. Copy the `.uf2` onto `RPI-RP2`; the board reboots as `CIRCUITPY`.
4. On a new major version, run `./deploy.sh --libs` to install matching libraries.

## Licence

MIT, see [LICENSE](LICENSE).
