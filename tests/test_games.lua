-- Tests for rmz/games.lua
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
return function(T)
  local games = dofile(T.root .. "/rmz/games.lua")
  local t = {}

  t["identifies all 12 ROM codes"] = function()
    local want = {
      [0x4A5A5241] = { "Z1", "JP" }, [0x45435A41] = { "Z1", "US" }, [0x50435A41] = { "Z1", "EU" },
      [0x4A323641] = { "Z2", "JP" }, [0x45323641] = { "Z2", "US" }, [0x50323641] = { "Z2", "EU" },
      [0x4A335A42] = { "Z3", "JP" }, [0x45335A42] = { "Z3", "US" }, [0x50335A42] = { "Z3", "EU" },
      [0x4A5A3442] = { "Z4", "JP" }, [0x455A3442] = { "Z4", "US" }, [0x505A3442] = { "Z4", "EU" },
    }
    local n = 0
    for code, w in pairs(want) do
      local g = games.identify(code)
      T.ok(g, string.format("code 0x%08X", code))
      T.eq(g.game, w[1], string.format("game of 0x%08X", code))
      T.eq(g.region, w[2], string.format("region of 0x%08X", code))
      T.ok(g.mute and g.music and g.stopcheck and g.ED, "addresses present")
      n = n + 1
    end
    T.eq(n, 12)
  end

  t["unknown codes give nil"] = function()
    T.eq(games.identify(0x12345678), nil)
    T.eq(games.identify(0), nil)
  end

  t["constants"] = function()
    T.eq(games.ROM_CODE_ADDR, 0x080000AC)
    T.eq(games.STOP_FLAG, 0xFF)
  end

  t["Z1 Z2 Z4 shared addresses"] = function()
    local z1 = games.identify(0x45435A41)
    T.eq(z1.mute, 0x0202F9D2); T.eq(z1.music, 0x0202F9B0); T.eq(z1.stopcheck, 0x02022CC4); T.eq(z1.ED, 0xE32C)
    local z2 = games.identify(0x4A323641)
    T.eq(z2.mute, 0x0203E972); T.eq(z2.music, 0x0203E950); T.eq(z2.stopcheck, 0x0202ED98)
    T.eq(z2.ED, 0xFEF8); T.eq(z2.Encounter, 0x759C)
    local z2u, z2e = games.identify(0x45323641), games.identify(0x50323641)
    T.eq(z2u.Encounter, 0x8354); T.eq(z2u.ED, 0x0CB0)
    T.eq(z2e.Encounter, 0x8354); T.eq(z2e.ED, 0x0CB0)
    local z4 = games.identify(0x505A3442)
    T.eq(z4.mute, 0x0203D542); T.eq(z4.music, 0x0203D520); T.eq(z4.stopcheck, 0x0202EA78)
    T.eq(z4.ED, 0x32B0); T.eq(z4.TITLE2, 0x0430); T.eq(z4.TITLE3, 0x7808)
  end

  t["Z3 region-specific addresses"] = function()
    local j = games.identify(0x4A335A42)
    T.eq(j.mute, 0x0203E892); T.eq(j.music, 0x0203E870); T.eq(j.stopcheck, 0x0202FFC8); T.eq(j.ED, 0x6A90)
    local u = games.identify(0x45335A42)
    T.eq(u.mute, 0x0203EBD2); T.eq(u.music, 0x0203EBB0); T.eq(u.stopcheck, 0x02030308); T.eq(u.ED, 0x3268)
    local e = games.identify(0x50335A42)
    T.eq(e.music, 0x0203EBB0); T.eq(e.ED, 0x3214)
  end

  t["identify returns a fresh table each time"] = function()
    local a = games.identify(0x4A335A42)
    a.music = 1
    T.eq(games.identify(0x4A335A42).music, 0x0203E870)
  end

  t["Z2 mapping keeps the ending over Guarder Room"] = function()
    local g = games.identify(0x4A323641)
    T.eq(g.mapping(0x759C, 0xFEF8), 0xFEF8)
    T.eq(g.mapping(0x759C, nil), 0x759C)
    T.eq(g.mapping(0x1234, 0xFEF8), 0x1234)
  end

  t["Z4 mapping sends TITLE3 to TITLE2"] = function()
    local g = games.identify(0x455A3442)
    T.eq(g.mapping(0x7858, nil), 0x0480)
    T.eq(g.mapping(0x5984, nil), 0x5984)
  end

  t["Z1 and Z3 mapping is identity"] = function()
    T.eq(games.identify(0x4A5A5241).mapping(0xE430, nil), 0xE430)
    T.eq(games.identify(0x4A335A42).mapping(0x2B88, 0x6A90), 0x2B88)
  end

  t["mute writes the v1 bytes"] = function()
    local w = {}
    local host = { write8 = function(a, v) w[#w + 1] = { a, v } end }
    games.mute(host, games.identify(0x4A335A42))
    T.eq(#w, 3)
    T.eq(w[1][1], 0x0203E894); T.eq(w[1][2], 0x06)
    T.eq(w[2][1], 0x0203E896); T.eq(w[2][2], 0x01)
    T.eq(w[3][1], 0x0203E898); T.eq(w[3][2], 0x00)
  end

  return t
end
