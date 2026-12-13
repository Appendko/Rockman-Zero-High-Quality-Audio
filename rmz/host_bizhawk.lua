-- rmz/host_bizhawk.lua: BizHawk (EmuHawk 2.11.x) adapter.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.

local H = { name = "bizhawk" }

local DOMAIN = "System Bus"
local KEYS = { pageup = { "PageUp", "Prior" }, pagedown = { "PageDown", "Next" }, home = { "Home" }, ["end"] = { "End" } }
local POS = { mark = { 2, 2 }, code = { 30, 2 } }
local pressed_cache = {} -- input.get() result of the current frame
local slots = {} -- slot -> { text, color }; gui.text lasts one frame, so run() redraws every frame

function H.read8(a) return memory.read_u8(a, DOMAIN) end
function H.read16(a) return memory.read_u16_le(a, DOMAIN) end
function H.read32(a) return memory.read_u32_le(a, DOMAIN) end
function H.write8(a, v) memory.write_u8(a, v, DOMAIN) end

function H.log(s) print(s) end
function H.message(s) gui.addmessage(s) end

function H.text(slot, s, color)
  if s then slots[slot] = { s, color or "white" } else slots[slot] = nil end
end

function H.key_down(name)
  for _, k in ipairs(KEYS[name] or {}) do
    if pressed_cache[k] then return true end
  end
  return false
end

function H.movie_playing() -- RECORD too: no RAM writes while a movie is active
  local m = movie.mode()
  return m == "PLAY" or m == "RECORD"
end

function H.on_exit(fn) event.onexit(fn) end

function H.run(on_frame)
  while true do
    pressed_cache = input.get() or {}
    on_frame()
    for slot, t in pairs(slots) do
      local p = POS[slot] or { 2, 20 }
      gui.text(p[1], p[2], t[1], t[2])
    end
    emu.frameadvance()
  end
end

return H
