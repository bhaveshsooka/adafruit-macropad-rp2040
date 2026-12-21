# Adafruit Macropad RP2040

This is my opinionated customization for an Adafruit Macropad RP2040 running CircuitPython 11, set up as a media and
launcher pad for Omarchy (Hyprland). The board only sends keys, and Hyprland
decides what they do, so most changes never touch the board.

## Layout

|       | Left                                  | Centre                  | Right                                |
| ----- | ------------------------------------- | ----------------------- | ------------------------------------ |
| Row 1 | Tap: back 10 s · Hold: previous track | Play / pause            | Tap: forward 10 s · Hold: next track |
| Row 2 | Volume down                           | Mute                    | Volume up                            |
| Row 3 | Browser (ws1)                         | herdr (ws3)             | Vesktop + WhatsApp group (ws10)      |
| Row 4 | Dictation on / off                    | Hold: gaming mode (ws2) | Screen recording start / stop        |

- **Knob:** turn to switch workspace; press for the power menu.
- **Holds:** a hold is a press longer than 0.4 s. It fires once per press.

## Setup

Clone the repo, then run:

```bash
./install.sh
```

It checks what each key needs and offers to install anything missing. It also
adds the bindings to `~/.config/hypr/bindings.lua` (backed up first) and
reloads Hyprland. Run it again after moving the repo. To undo it, run
`./install.sh --uninstall`.

It can't install two things for you: a dictation backend
(`omarchy install dictation ...`) and your own
`switch-to-gaming` script on your PATH for gaming mode.

The browser key opens Omarchy's default browser. To use Zen, run
`omarchy default browser zen`.

The WhatsApp web app needs Chrome or Chromium. Chrome comes with Omarchy.

## Deploying board changes

With the macropad plugged in (it mounts as `CIRCUITPY`):

```bash
./deploy.sh          # copy board/code.py, installing missing libraries
./deploy.sh --watch  # redeploy on every save
./deploy.sh --libs   # reinstall all libraries
```

The script needs `curl`, `unzip` and `inotify-tools`, which all come with
Omarchy. To see errors from the board, open its serial console with
`tio /dev/ttyACM0`; install tio with `omarchy pkg add tio`.

## Adding a key

1. In `board/code.py`, add the key's label, colour and keycode to `KEYS`.
2. In `hypr/mini-keyboard.lua`, bind it **by keycode**: F13 is `code:191` and
   F24 is `code:202`. A bind on a name such as `"F18"` never fires.

F13–F19 and F24 are taken. Don't use F20–F23: Omarchy already uses them for
mic mute and the touchpad. For more keys, combine a modifier with an F-key,
for example Shift+F13, bound as `"SHIFT + code:191"`.

## Updating CircuitPython

Download the `.uf2` from
[circuitpython.org](https://circuitpython.org/board/adafruit_macropad_rp2040/).
Hold the knob down and tap reset; the board mounts as `RPI-RP2`. Copy the
`.uf2` onto it. After a major version change, run `./deploy.sh --libs`.

## Licence

MIT, see [LICENSE](LICENSE).
