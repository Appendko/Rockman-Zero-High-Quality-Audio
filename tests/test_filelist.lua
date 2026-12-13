-- Tests for rmz/filelist.lua
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
return function(T)
  local fl = dofile(T.root .. "/rmz/filelist.lua")
  local t = {}

  local function read(path)
    local fh = assert(io.open(path, "rb"))
    local s = fh:read("*a")
    fh:close()
    return s
  end
  local function count(tbl) local n = 0 for _ in pairs(tbl) do n = n + 1 end return n end

  t["v1 FileLists parse completely for every region"] = function()
    local want = { Z1 = 26, Z2 = 38, Z3 = 40, Z4 = 33 }
    for game, n in pairs(want) do
      local text = read(T.root .. "/music/" .. game .. "/FileList.txt")
      for _, region in ipairs({ "JP", "US", "EU" }) do
        local e, w = fl.parse(text, region)
        T.eq(count(e), n, game .. " " .. region .. " entries")
        T.eq(#w, 0, game .. " " .. region .. " warnings: " .. table.concat(w, " | "))
      end
    end
  end

  t["v1 FileList spot checks"] = function()
    local z1 = read(T.root .. "/music/Z1/FileList.txt")
    local e = fl.parse(z1, "JP")
    T.eq(e[0xF198].file, "01"); T.eq(e[0xF198].title, "Title"); T.eq(e[0xF198].code, 0xF198)
    T.eq(fl.parse(z1, "US")[0x0B88].file, "02")
    local z3 = fl.parse(read(T.root .. "/music/Z3/FileList.txt"), "JP")
    T.eq(z3[0x2B88].title, "Title III")
    T.eq(z3[0x2B88].loop_start, nil); T.eq(z3[0x2B88].loop_end, nil)
    T.eq(fl.parse(read(T.root .. "/music/Z2/FileList.txt"), "JP")[0xFEF8].title, "Clover")
    T.eq(fl.parse(read(T.root .. "/music/Z4/FileList.txt"), "EU")[0x32B0].file, "32")
  end

  t["BOM, CRLF, blanks and comments"] = function()
    local text = "\239\187\191--comment\r\n\r\n0x0010\t0x0011\t0x0012\t07\tSeven\t--c\r\n"
    local e, w = fl.parse(text, "US")
    T.eq(#w, 0)
    T.eq(e[0x0011].file, "07"); T.eq(e[0x0011].title, "Seven")
  end

  t["non-numeric code means no track for that region"] = function()
    local e, w = fl.parse("0x0010\t----\t0x0012\t07\tSeven\n", "US")
    T.eq(count(e), 0); T.eq(#w, 0)
  end

  t["missing title and no comment"] = function()
    local e = fl.parse("0x0010\t0x0011\t0x0012\t07\n", "JP")
    T.eq(e[0x0010].title, "")
    e = fl.parse("0x0010\t0x0011\t0x0012\t07\t--only a comment\n", "JP")
    T.eq(e[0x0010].title, "")
  end

  t["too few columns warns"] = function()
    local e, w = fl.parse("0x0010\t0x0011\n", "JP")
    T.eq(count(e), 0)
    T.contains(w, "line 1")
  end

  t["empty file name warns"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t \tTitle\n", "JP")
    T.eq(count(e), 0)
    T.contains(w, "missing file name")
  end

  t["loopstart and loopend"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t08\tCrash\tloopstart=88200\tloopend=5292000\t--Boss\n", "JP")
    T.eq(#w, 0)
    T.eq(e[0x0010].loop_start, 88200); T.eq(e[0x0010].loop_end, 5292000)
    T.eq(e[0x0010].title, "Crash")
  end

  t["looplength and case-insensitive keys"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tResistance\tLoopStart=441000\tLOOPLENGTH=4410000\n", "JP")
    T.eq(#w, 0)
    T.eq(e[0x0010].loop_start, 441000); T.eq(e[0x0010].loop_end, 4851000)
  end

  t["only loopstart is passed alone"] = function()
    local e = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\tloopstart=5\n", "JP")
    T.eq(e[0x0010].loop_start, 5); T.eq(e[0x0010].loop_end, nil)
  end

  t["loopend without loopstart is passed alone"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\tloopend=20\n", "JP")
    T.eq(e[0x0010].loop_start, nil); T.eq(e[0x0010].loop_end, 20)
    T.eq(#w, 0)
  end

  t["bad loop values are ignored with warnings"] = function()
    local cases = {
      { "loopstart=abc", "bad value for loopstart" },
      { "loopstart=-5", "bad value for loopstart" },
      { "loopstart=1234567890123456", "bad value for loopstart" },
      { "loopstart=10\tloopend=10", "loopstart must be smaller" },
      { "loopstart=10\tloopend=20\tlooplength=5", "not both" },
      { "looplength=5", "needs loopstart" },
    }
    for _, c in ipairs(cases) do
      local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\t" .. c[1] .. "\n", "JP")
      T.ok(e[0x0010], c[1] .. ": entry kept")
      T.eq(e[0x0010].loop_start, nil, c[1]); T.eq(e[0x0010].loop_end, nil, c[1])
      T.contains(w, c[2], c[1])
      T.contains(w, "whole file loops", c[1])
    end
  end

  t["unknown option and malformed option warn but keep loop points"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\tvolume=0.8\tjunk\tloopstart=1\n", "JP")
    T.contains(w, "unknown option 'volume'")
    T.contains(w, "cannot read option 'junk'")
    T.eq(e[0x0010].loop_start, 1)
  end

  t["options after the comment are ignored"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\t--c\tloopstart=1\n", "JP")
    T.eq(#w, 0); T.eq(e[0x0010].loop_start, nil)
  end

  t["duplicate code warns and the later line wins"] = function()
    local e, w = fl.parse("0x0010\t0\t0\t01\tA\n0x0010\t0\t0\t02\tB\n", "JP")
    T.eq(e[0x0010].file, "02")
    T.contains(w, "already listed on line 1")
  end

  t["has_extension"] = function()
    T.eq(fl.has_extension("01.ogg"), true); T.eq(fl.has_extension("A.FLAC"), true)
    T.eq(fl.has_extension("01"), false); T.eq(fl.has_extension("Mr. X"), false)
    T.eq(fl.has_extension("01. Title"), false); T.eq(fl.has_extension("track.txt"), false)
  end

  t["resolve probes extensions in order with an injected exists"] = function()
    local present = { ["D/01.flac"] = true, ["D/01.wav"] = true, ["D/02.ogg"] = true, ["D/x.mp3"] = true }
    local exists = function(p) return present[p] == true end
    local e = fl.parse("1\t1\t1\t01\tA\n2\t2\t2\t02\tB\n3\t3\t3\t03\tC\n4\t4\t4\tx.mp3\tD\n5\t5\t5\ty.ogg\tE\n", "JP")
    local missing = fl.resolve(e, "D", exists)
    T.eq(e[1].path, "D/01.flac"); T.eq(e[2].path, "D/02.ogg"); T.eq(e[4].path, "D/x.mp3")
    T.eq(e[3], nil); T.eq(e[5], nil)
    T.eq(#missing, 2); T.eq(missing[1].code, 3); T.eq(missing[2].code, 5)
  end

  t["load reads fixtures from disk"] = function()
    local dir = T.root .. "/tests/fixtures/music/Z9"
    local e, w = fl.load(dir, "US")
    T.ok(e, "entries")
    T.eq(e[0x0101].path, dir .. "/01.ogg")
    T.eq(e[0x0102].path, dir .. "/02.flac")
    T.eq(e[0x0103].path, dir .. "/03.wav")
    T.eq(e[0x0104], nil)
    T.eq(e[0x0105].path, dir .. "/05.mp3")
    T.contains(w, "1 track(s) not found")
    T.contains(w, "0x0104 (04)")
  end

  t["load without a FileList"] = function()
    local e, w = fl.load(T.root .. "/tests/fixtures/music/none", "JP")
    T.eq(e, nil)
    T.contains(w, "cannot open")
  end

  return t
end
