-- rmz/host_mgba.lua: mGBA adapter (0.10.5+ and 0.11).
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- mGBA 0.10.x rejects its API inside coroutines: everything here runs at top level or in callbacks.
-- 0.11 adds `canvas` (on-screen text) and `input` (keyboard); 0.10.x falls back to the console.
-- Some 0.11 builds have a broken painter ("Invalid key" on every method): then only the HQ/LQ mark is
-- drawn, from the small bitmap font below, and the other text goes to the console.

local H = { name = "mgba" }

local KEYS = { pageup = "PAGE_UP", pagedown = "PAGE_DOWN", home = "HOME", ["end"] = "END" }
local COLORS = { yellow = 0xFFFFFF00, red = 0xFFFF0000, white = 0xFFFFFFFF }
local POS = { mark = { 2, 0 }, code = { 24, 0 }, msg = { 2, 146 } }
local MESSAGE_FRAMES = 120
local OUTLINE = 0xFF000000

-- 5x7 glyphs for the mark only; "#" is a pixel.
local MARK_FONT = {
  H = { "#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#" },
  L = { "#....", "#....", "#....", "#....", "#....", "#....", "#####" },
  Q = { ".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#" },
}

local has_canvas = canvas ~= nil and image ~= nil
local has_keys = input ~= nil and C ~= nil and C.KEY ~= nil

local slots, dirty, msg_left = {}, false, 0
local mode = has_canvas and "painter" or "console" -- "painter", "bitmap" or "console"
local layer, painter, buffer, blank
local mark_cache = {}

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
  if mode == "painter" then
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

-- Builds an image of `s` (letters from MARK_FONT) in `argb`, with a 1-pixel outline.
function H.mark_image(s, argb)
  local n = #s
  local img = image.new(n * 6 + 1, 9)
  for pass = 1, 2 do
    for i = 1, n do
      local rows = MARK_FONT[s:sub(i, i)]
      if rows then
        for y = 1, 7 do
          for x = 1, 5 do
            if rows[y]:sub(x, x) == "#" then
              local px, py = (i - 1) * 6 + x, y -- +1 margin for the outline
              if pass == 1 then
                for dx = -1, 1 do for dy = -1, 1 do img:setPixel(px + dx, py + dy, OUTLINE) end end
              else
                img:setPixel(px, py, argb)
              end
            end
          end
        end
      end
    end
  end
  return img
end

local function draw_bitmap()
  if not blank then blank = image.new(layer.image.width, layer.image.height) end
  layer.image:drawImageOpaque(blank, 0, 0)
  local m = slots.mark
  if m then
    local key = m[1] .. "/" .. m[2]
    if not mark_cache[key] then mark_cache[key] = H.mark_image(m[1], COLORS[m[2]] or COLORS.white) end
    layer.image:drawImage(mark_cache[key], POS.mark[1], POS.mark[2])
  end
  layer:update()
end

local function first_line(err) return (tostring(err):match("^[^\n]*")) end

local function redraw()
  if mode == "painter" then
    local ok, err = pcall(draw_canvas)
    if ok then return end
    console:log("HQAudio: on-screen text disabled: " .. first_line(err))
    mode, painter = layer and "bitmap" or "console", nil
    if mode == "bitmap" then console:log("HQAudio: showing only the HQ/LQ mark on screen; other text goes to the console") end
    if slots.msg then console:log(slots.msg[1]) end
  end
  if mode == "bitmap" then
    local ok, err = pcall(draw_bitmap)
    if not ok then
      console:log("HQAudio: on-screen mark disabled: " .. first_line(err))
      mode, layer = "console", nil
    end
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
