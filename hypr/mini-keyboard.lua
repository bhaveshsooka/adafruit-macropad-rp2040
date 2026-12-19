-- Hyprland bindings for the mini-keyboard (Adafruit Macropad RP2040).
-- Loaded from ~/.config/hypr/bindings.lua with:
--   dofile("/path/to/mini-keyboard/hypr/mini-keyboard.lua")
--
-- The macropad sends F13–F24, which nothing else uses (see board/code.py).
-- Knob press sends the USB Power key, which Omarchy already maps to the power menu.

local here = debug.getinfo(1, "S").source:sub(2):match("(.*/)")
local mk = here .. "../host/mk-workspace"

o.bind("F13", "Macropad: next workspace", hl.dsp.focus({ workspace = "m+1" }))
o.bind("F14", "Macropad: previous workspace", hl.dsp.focus({ workspace = "m-1" }))
o.bind("F15", "Macropad: browser (ws1)", mk .. " browser")
o.bind("F16", "Macropad: herdr (ws3)", mk .. " herdr")
o.bind("F17", "Macropad: Vesktop + WhatsApp (ws10)", mk .. " chat")
