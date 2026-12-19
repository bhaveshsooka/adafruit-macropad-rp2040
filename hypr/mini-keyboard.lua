-- Hyprland bindings for the mini-keyboard (Adafruit Macropad RP2040).
-- Loaded from ~/.config/hypr/bindings.lua with:
--   dofile("/path/to/mini-keyboard/hypr/mini-keyboard.lua")
--
-- The macropad sends F13–F19 and F24, which nothing else uses, plus Shift+F13
-- and Shift+F14 (see board/code.py).
-- F20–F23 are taken: xkb maps them to mic mute and touchpad keys Omarchy binds.
-- Bind them by keycode: xkb names them XF86Tools, XF86Launch5..9 etc., not F13+,
-- so a bind on "F13" never fires. Keycode = evdev code + 8: F13=191 ... F24=202.
-- Knob press sends the USB Power key, which Omarchy already maps to the power menu.

local here = debug.getinfo(1, "S").source:sub(2):match("(.*/)")
local mk = here .. "../host/mk-workspace"

o.bind("code:191", "Macropad: next workspace", hl.dsp.focus({ workspace = "m+1" }))
o.bind("code:192", "Macropad: previous workspace", hl.dsp.focus({ workspace = "m-1" }))
o.bind("code:193", "Macropad: browser (ws1)", mk .. " browser")
o.bind("code:194", "Macropad: herdr (ws3)", mk .. " herdr")
o.bind("code:195", "Macropad: Vesktop + WhatsApp (ws10)", mk .. " chat")

-- Tapping the Prev / Next keys (keys 1 and 3) seeks 10 s; holding them sends
-- the normal media keys, which Omarchy handles.
local seek = here .. "../host/mk-seek"
o.bind("code:196", "Macropad: seek back 10s", seek .. " -10")
o.bind("code:197", "Macropad: seek forward 10s", seek .. " +10")

-- Holding the bottom-centre key (key 11) starts gaming mode, same as SUPER+F2.
-- switch-to-gaming itself moves to workspace 2 before launching gamescope.
o.bind("code:202", "Macropad: gaming mode (ws2)", "/usr/local/bin/switch-to-gaming")

-- Bottom-left: dictation on / off, with the configured backend (same as Alt+Space).
o.bind("SHIFT + code:191", "Macropad: toggle dictation", "omarchy-dictation toggle")
-- Bottom-right: stop a running screen recording, otherwise open the recording
-- menu (same as Alt+Print).
o.bind("SHIFT + code:192", "Macropad: screen recording start / stop",
  "omarchy-capture-screenrecording --stop-recording || omarchy-menu toggle trigger.capture.screenrecord")
