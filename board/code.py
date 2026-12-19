# Mini-keyboard: Adafruit Macropad RP2040, CircuitPython 11.
#
# The board only sends keys; Hyprland decides what they do
# (see hypr/mini-keyboard.lua in this repo).
#
#   Knob turn   -> F13 (clockwise) / F14 (counter-clockwise): next/previous workspace
#   Knob press  -> USB Power key: Omarchy power menu
#   Key 1..3    -> media keys: previous track, play/pause, next track
#                  Prev / Next: tap -> F18 / F19 (seek back / forward 10 s),
#                  hold -> previous / next track
#   Key 4..6    -> volume down, mute, volume up (held volume keys repeat)
#   Key 7..9    -> F15..F17: browser ws1, herdr ws3, Vesktop+WhatsApp ws10
#   Key 10      -> Shift+F13: dictation start / stop
#   Key 11      -> hold: F24, gaming mode on ws2 (Steam Big Picture in gamescope)
#   Key 12      -> Shift+F14: screen recording start (capture menu) / stop
#
# Edit this copy in the project folder, then run ./deploy.sh from the repo root to copy it to the board.

import time

import board
import digitalio
import keypad
from adafruit_hid.consumer_control_code import ConsumerControlCode
from adafruit_hid.keycode import Keycode
from adafruit_macropad import MacroPad

CONSUMER_POWER = 0x30  # HID Consumer "Power"; Linux maps it to KEY_POWER

class Media:
    """A media (HID Consumer Control) code. On its own key it stays pressed
    while the key is held, so the desktop can repeat it (volume)."""

    def __init__(self, code):
        self.code = code


class TapHold:
    """Tap sends `tap`; holding for HOLD_NS sends `hold`, once per press."""

    def __init__(self, tap, hold):
        self.tap = tap
        self.hold = hold


HOLD_NS = 400_000_000  # how long a press must last to count as a hold

MEDIA = 0x0090FF
VOLUME = 0x00C8C8

# (label, colour, action). Action is a Keycode, a tuple of Keycodes (a chord),
# Media(code), TapHold or None.
# Key order: row by row, top-left first.
KEYS = [
    # Media. Omarchy already binds these (XF86AudioPrev/Play/Next) to playerctl.
    # Tapping Prev / Next sends F18 / F19, bound in Hyprland to a 10 s seek;
    # holding them skips the track.
    ("Prev", MEDIA, TapHold(Keycode.F18, Media(ConsumerControlCode.SCAN_PREVIOUS_TRACK))),
    ("Play", MEDIA, Media(ConsumerControlCode.PLAY_PAUSE)),
    ("Next", MEDIA, TapHold(Keycode.F19, Media(ConsumerControlCode.SCAN_NEXT_TRACK))),
    # Volume. Omarchy binds these and repeats volume up / down while held.
    ("Vol-", VOLUME, Media(ConsumerControlCode.VOLUME_DECREMENT)),
    ("Mute", VOLUME, Media(ConsumerControlCode.MUTE)),
    ("Vol+", VOLUME, Media(ConsumerControlCode.VOLUME_INCREMENT)),
    # Apps and workspaces
    ("Web", 0xFF6A00, Keycode.F15),
    ("herdr", 0x00C060, Keycode.F16),
    ("Chat", 0x7A3CFF, Keycode.F17),
    # Modes. F13-F19 and F24 are all used, so these send Shift + an F-key.
    # Gaming mode closes Steam and takes over the screen: hold to launch, so
    # brushing the key does nothing.
    ("Dict", 0xFFC000, (Keycode.SHIFT, Keycode.F13)),
    ("Game", 0xFF2040, TapHold(None, Keycode.F24)),
    ("Rec", 0xFF0000, (Keycode.SHIFT, Keycode.F14)),
]

IDLE_BRIGHTNESS = 0.15
PRESS_BRIGHTNESS = 0.6

# Knob decoding
# -------------
# A capture of this knob's contacts (sampled every 41 us) showed heavy bounce:
# ~80 glitches per click, most under 0.1 ms, and both contacts sometimes
# flipping within one sample. Decoding every edge (rotaryio) turns that into
# extra and reversed steps. So the contacts are sampled in a tight loop and a
# contact's new level only counts once it has held for KNOB_DEBOUNCE_NS.
# Replaying the capture: 1.0-1.5 ms decodes every click cleanly when sampled
# every <=200 us; below ~0.7 ms bounces leak through as wrong steps, and from
# ~1.5 ms up very fast flicks start to be missed. The loop below runs a pass
# every ~45 us.
KNOB_DEBOUNCE_NS = 1_200_000
KNOB_REVERSED = False  # flip if clockwise goes to the previous workspace
DEBUG = False  # print knob decoding details to the serial console (tio /dev/ttyACM0)

# Quadrature state = (A << 1) | B, 1 = contact open (pulled up). The knob rests
# with both open (3). One click runs 3 -> 2 -> 0 -> 1 -> 3 one way and
# 3 -> 1 -> 0 -> 2 -> 3 the other: a step counts when it gets back to 3.
QUAD_NEXT = (1, 3, 0, 2)  # QUAD_NEXT[state] = next state going "forward"


def scale(colour, factor):
    r, g, b = (colour >> 16) & 0xFF, (colour >> 8) & 0xFF, colour & 0xFF
    return (int(r * factor), int(g * factor), int(b * factor))


def main():
    macropad = MacroPad()
    pixels = macropad.pixels
    pixels.auto_write = False
    pixels.brightness = 1.0

    # The display only changes at start-up; background refreshes would slow
    # the loop that samples the knob.
    macropad.display.auto_refresh = False

    # Take the knob pins back from the library: its rotaryio decoder and its
    # debounced push button are both replaced below.
    macropad._encoder.deinit()
    macropad._encoder_switch.deinit()
    pin_a = digitalio.DigitalInOut(board.ROTA)
    pin_a.switch_to_input(pull=digitalio.Pull.UP)
    pin_b = digitalio.DigitalInOut(board.ROTB)
    pin_b.switch_to_input(pull=digitalio.Pull.UP)
    knob_button = keypad.Keys((board.ENCODER_SWITCH,), value_when_pressed=False, pull=True)

    keyboard = macropad.keyboard
    consumer = macropad.consumer_control
    key_events = macropad.keys.events
    button_events = knob_button.events
    event = keypad.Event()
    monotonic_ns = time.monotonic_ns
    step_forward = Keycode.F14 if KNOB_REVERSED else Keycode.F13
    step_back = Keycode.F13 if KNOB_REVERSED else Keycode.F14

    def fire(action):
        if isinstance(action, Media):
            consumer.send(action.code)
        elif isinstance(action, tuple):
            keyboard.send(*action)
        elif action is not None:
            keyboard.send(action)

    def paint(pressed=None):
        for i, (_, colour, _) in enumerate(KEYS):
            level = PRESS_BRIGHTNESS if i == pressed else IDLE_BRIGHTNESS
            pixels[i] = scale(colour, level)
        pixels.show()

    # OLED: one line per key row, three labels each.
    screen = macropad.display_text(title="Mini-keyboard")
    for row in range(4):
        labels = [KEYS[row * 3 + col][0] or "-" for col in range(3)]
        screen[row].text = "{:<7}{:<7}{}".format(*labels)
    screen.show()
    macropad.display.refresh()
    paint()

    # Debounced knob state, per contact: stable level, and when the raw level
    # started to differ from it (0 = it doesn't).
    stable_a = pin_a.value
    stable_b = pin_b.value
    since_a = since_b = 0
    state = (stable_a << 1) | stable_b
    rest = 3
    travel = 0  # net quarter-steps since the knob left its rest state
    last_pass = monotonic_ns()

    # Tap-or-hold key being pressed: its action, when it becomes a hold, and
    # whether the hold action has been sent (then release sends nothing).
    holding = None
    hold_due = 0
    held = False

    while True:
        # Keys
        if key_events.get_into(event):
            action = KEYS[event.key_number][2]
            if event.pressed:
                paint(event.key_number)
                if isinstance(action, TapHold):
                    holding, hold_due, held = action, monotonic_ns() + HOLD_NS, False
                elif isinstance(action, Media):
                    consumer.press(action.code)
                else:
                    fire(action)
            else:
                paint()
                if isinstance(action, Media):
                    consumer.release()
                if holding is not None and action is holding:
                    if not held:
                        fire(holding.tap)
                    holding = None

        # Held long enough: send the hold action, once per press
        if holding is not None and not held and monotonic_ns() >= hold_due:
            fire(holding.hold)
            held = True

        # Knob press: act on the press, not the release
        if button_events.get_into(event) and event.pressed:
            consumer.send(CONSUMER_POWER)

        # Knob contacts: debounce each one. A contact that has held its new
        # level long enough is "due"; its start time orders it against the
        # other contact if both come due in the same pass.
        due_a = due_b = 0
        raw = pin_a.value
        if raw == stable_a:
            since_a = 0
        else:
            now = monotonic_ns()
            if not since_a:
                since_a = now
            elif now - since_a >= KNOB_DEBOUNCE_NS:
                due_a = since_a
        raw = pin_b.value
        if raw == stable_b:
            since_b = 0
        else:
            now = monotonic_ns()
            if not since_b:
                since_b = now
            elif now - since_b >= KNOB_DEBOUNCE_NS:
                due_b = since_b
        if not (due_a or due_b):
            if DEBUG:
                now = monotonic_ns()
                if now - last_pass > 2_000_000:
                    print("stall %d us" % ((now - last_pass) // 1000))
                    now = monotonic_ns()  # don't count the print itself
                last_pass = now
            continue

        # Apply the changes one contact at a time, oldest first, so each is a
        # single quadrature step and its direction is known.
        order = ("a", "b") if (due_a and (not due_b or due_a <= due_b)) else ("b", "a")
        for contact in order:
            if contact == "a":
                if not due_a:
                    continue
                stable_a = not stable_a
                since_a = 0
            else:
                if not due_b:
                    continue
                stable_b = not stable_b
                since_b = 0

            new_state = (stable_a << 1) | stable_b
            if QUAD_NEXT[state] == new_state:
                travel += 1
            elif QUAD_NEXT[new_state] == state:
                travel -= 1
            elif DEBUG:
                print("jump %d->%d" % (state, new_state))
            state = new_state

            if state == rest:
                # Back at rest: a full cycle (+-4) is a click; a wobble that
                # went out and came back nets to zero and sends nothing.
                if DEBUG and travel:
                    print("click travel=%d" % travel)
                    sent_at = monotonic_ns()
                    clicked = True
                else:
                    clicked = False
                while travel >= 4:
                    keyboard.send(step_forward)
                    travel -= 4
                while travel <= -4:
                    keyboard.send(step_back)
                    travel += 4
                if DEBUG and clicked:
                    print("  send took %d us" % ((monotonic_ns() - sent_at) // 1000))
                travel = 0

        if DEBUG:
            last_pass = monotonic_ns()


main()
