# Mini-keyboard: Adafruit Macropad RP2040, CircuitPython 11.
#
# The board only sends keys; Hyprland decides what they do
# (see ~/.config/hypr/bindings.lua, "mini-keyboard" section).
#
#   Knob turn   -> F13 (clockwise) / F14 (counter-clockwise): next/previous workspace
#   Knob press  -> USB Power key: Omarchy power menu
#   Key 1..3    -> F15..F17: browser ws1, herdr ws3, Vesktop+WhatsApp ws10
#   Key 4..12   -> unassigned (fill in KEYS below)
#
# Edit this copy in the project folder, then run ./deploy.sh from the repo root to copy it to the board.

import time

from adafruit_hid.keycode import Keycode
from adafruit_macropad import MacroPad

CONSUMER_POWER = 0x30  # HID Consumer "Power"; Linux maps it to KEY_POWER

# (label, colour, keycode or None). Key order: row by row, top-left first.
KEYS = [
    ("Web", 0xFF6A00, Keycode.F15),
    ("herdr", 0x00C060, Keycode.F16),
    ("Chat", 0x7A3CFF, Keycode.F17),
    ("", 0, None), ("", 0, None), ("", 0, None),
    ("", 0, None), ("", 0, None), ("", 0, None),
    ("", 0, None), ("", 0, None), ("", 0, None),
]

IDLE_BRIGHTNESS = 0.15
PRESS_BRIGHTNESS = 0.6

macropad = MacroPad()
macropad.pixels.auto_write = False
macropad.pixels.brightness = 1.0


def scale(colour, factor):
    r, g, b = (colour >> 16) & 0xFF, (colour >> 8) & 0xFF, colour & 0xFF
    return (int(r * factor), int(g * factor), int(b * factor))


def paint(pressed=None):
    for i, (_, colour, _) in enumerate(KEYS):
        level = PRESS_BRIGHTNESS if i == pressed else IDLE_BRIGHTNESS
        macropad.pixels[i] = scale(colour, level)
    macropad.pixels.show()


# OLED: one line per key row, three labels each.
screen = macropad.display_text(title="Mini-keyboard")
for row in range(4):
    labels = [KEYS[row * 3 + col][0] or "-" for col in range(3)]
    screen[row].text = "{:<7}{:<7}{}".format(*labels)
screen.show()
paint()

last_position = macropad.encoder

while True:
    # Keys
    event = macropad.keys.events.get()
    if event:
        _, _, code = KEYS[event.key_number]
        if event.pressed:
            paint(pressed=event.key_number)
            if code is not None:
                macropad.keyboard.send(code)
        else:
            paint()

    # Knob rotation: one workspace step per detent
    position = macropad.encoder
    while position > last_position:
        macropad.keyboard.send(Keycode.F13)
        last_position += 1
    while position < last_position:
        macropad.keyboard.send(Keycode.F14)
        last_position -= 1

    # Knob press: act on the press, not the release
    macropad.encoder_switch_debounced.update()
    if macropad.encoder_switch_debounced.pressed:
        macropad.consumer_control.send(CONSUMER_POWER)

    time.sleep(0.005)
