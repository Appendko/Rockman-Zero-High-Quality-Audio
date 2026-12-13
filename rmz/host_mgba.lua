-- rmz/host_mgba.lua: mGBA adapter (0.10.5+ and 0.11).
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- mGBA 0.10.x rejects its API inside coroutines: everything here runs at top level or in callbacks.
-- 0.11 adds `canvas` (on-screen text) and `input` (keyboard); 0.10.x falls back to the console.

local H = { name = "mgba" }

local KEYS = { pageup = "PAGE_UP", pagedown = "PAGE_DOWN", home = "HOME", ["end"] = "END" }
local COLORS = { yellow = 0xFFFFFF00, red = 0xFFFF0000, white = 0xFFFFFFFF }
local POS = { mark = { 2, 0 }, code = { 24, 0 }, msg = { 2, 146 } }
local MESSAGE_FRAMES = 120

local has_canvas = canvas ~= nil and image ~= nil
local has_keys = input ~= nil and C ~= nil and C.KEY ~= nil

local slots, dirty, msg_left = {}, false, 0
local layer, painter, buffer

-- `emu` is looked up when called: mGBA sets it only while a game is loaded.
function H.read8(a) return emu:read8(a) end
function H.read16(a) return emu:read16(a) end
function H.read32(a) return emu:read32(a) end
function H.write8(a, v) emu:write8(a, v) end

function H.log(s) console:log(s) end

local function set_slot(slot, s, color)
  local old = slots[slot]
  if s == nil then
    if old then slots[slot] = nil; dirty = true end
    return
  end
  if old and old[1] == s and old[2] == color then return end
  slots[slot] = { s, color }
  dirty = true
end

function H.text(slot, s, color) set_slot(slot, s, color or "white") end

function H.message(s)
  if has_canvas then
    set_slot("msg", s, "white")
    msg_left = MESSAGE_FRAMES
  else
    console:log(s)
  end
end

local function draw_canvas()
  local w, h = canvas:screenWidth(), canvas:screenHeight()
  if not layer then
    layer = canvas:newLayer(w, h)
    painter = image.newPainter(layer.image) -- default font: setFontSize only works after loadFont
  end
  painter:setBlend(false)
  painter:setFill(true)
  painter:setStrokeWidth(0)
  painter:setFillColor(0x00000000)
  painter:drawRectangle(0, 0, w, h)
  painter:setBlend(true)
  painter:setStrokeWidth(1)
  painter:setStrokeColor(0xFF000000)
  for slot, t in pairs(slots) do
    local p = POS[slot] or { 2, 20 }
    painter:setFillColor(COLORS[t[2]] or COLORS.white)
    painter:drawText(t[1], p[1], p[2])
  end
  layer:update()
end

local function redraw()
  if has_canvas then
    local ok, err = pcall(draw_canvas)
    if ok then return end
    console:log("HQAudio: on-screen text disabled: " .. (tostring(err):match("^[^\n]*")))
    has_canvas, layer, painter = false, nil, nil
  end
  if not buffer then buffer = console:createBuffer("HQAudio") end
  buffer:clear()
  for _, slot in ipairs({ "mark", "code" }) do
    if slots[slot] then buffer:print(slots[slot][1] .. "\n") end
  end
end

function H.key_down(name)
  if not has_keys then return nil end
  return input:isKeyActive(C.KEY[KEYS[name]])
end

function H.movie_playing() return false end -- mGBA has no movie API for scripts

function H.on_exit(fn) callbacks:add("shutdown", fn) end

function H.run(on_frame)
  callbacks:add("frame", function()
    on_frame()
    if msg_left > 0 then
      msg_left = msg_left - 1
      if msg_left == 0 then set_slot("msg", nil) end
    end
    if dirty then
      dirty = false
      redraw()
    end
  end)
end

return H
