-- rmz/games.lua: ROM codes, per-game/region RAM addresses and music-code mapping rules.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible.

local M = {}

M.ROM_CODE_ADDR = 0x080000AC -- u32 game code in the ROM header
M.STOP_FLAG = 0xFF           -- value at g.stopcheck when the game has no music

-- u32 ROM code (little-endian) -> game
local CODES = {
  [0x4A5A5241] = "Z1", [0x45435A41] = "Z1", [0x50435A41] = "Z1",
  [0x4A323641] = "Z2", [0x45323641] = "Z2", [0x50323641] = "Z2",
  [0x4A335A42] = "Z3", [0x45335A42] = "Z3", [0x50335A42] = "Z3",
  [0x4A5A3442] = "Z4", [0x455A3442] = "Z4", [0x505A3442] = "Z4",
}

-- the highest byte of the ROM code is the region letter
local REGIONS = { [0x4A] = "JP", [0x45] = "US", [0x50] = "EU" }

-- Addresses from v1 (common/Z1.lua - Z4.lua). `all` applies to every region; a region adds to it.
local DATA = {
  Z1 = { all = { mute = 0x0202F9D2, music = 0x0202F9B0, stopcheck = 0x02022CC4 },
         JP = { ED = 0xE430 }, US = { ED = 0xE32C },
         EU = { ED = 0xE32C } }, -- EU ending code was never confirmed in v1
  Z2 = { all = { mute = 0x0203E972, music = 0x0203E950, stopcheck = 0x0202ED98 },
         JP = { ED = 0xFEF8, Encounter = 0x759C },
         US = { ED = 0x0CB0, Encounter = 0x8354 },
         EU = { ED = 0x0CB0, Encounter = 0x8354 } },
  Z3 = { all = {},
         JP = { mute = 0x0203E892, music = 0x0203E870, stopcheck = 0x0202FFC8, ED = 0x6A90 },
         US = { mute = 0x0203EBD2, music = 0x0203EBB0, stopcheck = 0x02030308, ED = 0x3268 },
         EU = { mute = 0x0203EBD2, music = 0x0203EBB0, stopcheck = 0x02030308, ED = 0x3214 } },
  Z4 = { all = { mute = 0x0203D542, music = 0x0203D520, stopcheck = 0x0202EA78 },
         JP = { ED = 0x6844, TITLE1 = 0x8EC8, TITLE2 = 0x3804, TITLE3 = 0xAD9C },
         US = { ED = 0x3300, TITLE1 = 0x5984, TITLE2 = 0x0480, TITLE3 = 0x7858 },
         EU = { ED = 0x32B0, TITLE1 = 0x5934, TITLE2 = 0x0430, TITLE3 = 0x7808 } },
}

local function identity(code) return code end

local MAPPINGS = {
  -- Z2: after the ending song the game switches to the Guarder Room code; keep the ending playing.
  Z2 = function(g)
    return function(code, playing_code)
      if code == g.Encounter and playing_code == g.ED then return g.ED end
      return code
    end
  end,
  -- Z4: Title IV is split into several codes; TITLE3 continues TITLE2.
  Z4 = function(g)
    return function(code)
      if code == g.TITLE3 then return g.TITLE2 end
      return code
    end
  end,
}

-- identify(rom_code) -> g or nil
function M.identify(rom_code)
  local game = CODES[rom_code]
  if not game then return nil end
  local region = REGIONS[math.floor(rom_code / 0x1000000)]
  local g = { game = game, region = region }
  for k, v in pairs(DATA[game].all) do g[k] = v end
  for k, v in pairs(DATA[game][region]) do g[k] = v end
  if MAPPINGS[game] then g.mapping = MAPPINGS[game](g) else g.mapping = identity end
  return g
end

-- mute(host, g): silence the GBA music by mimicking the "dying" state (v1 technique; the
-- address was found by Fuunkao Sekai). Changes RAM, so TAS movies can desync (see TAS_SAFE).
function M.mute(host, g)
  host.write8(g.mute + 2, 0x06) -- 0x06 while dying
  host.write8(g.mute + 4, 0x01)
  host.write8(g.mute + 6, 0x00)
end

return M
