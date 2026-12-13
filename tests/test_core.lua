-- Tests for rmz/core.lua with a fake host, fake Luacousma and fake FileList loader.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
return function(T)
  local core = dofile(T.root .. "/rmz/core.lua")
  local games = dofile(T.root .. "/rmz/games.lua")
  local t = {}

  local ROM = 0x080000AC
  local Z3J, Z2J, Z4J = 0x4A335A42, 0x4A323641, 0x4A5A3442
  local Z3_MUSIC, Z3_STOP, Z3_MUTE = 0x0203E870, 0x0202FFC8, 0x0203E892
  local Z2_MUSIC = 0x0203E950
  local Z4_MUSIC = 0x0203D520

  local function env(opts)
    opts = opts or {}
    local ram = {}
    local host = { writes = {}, messages = {}, texts = {}, keys = {}, movie = false }
    function host.read8(a) return ram[a] or 0 end
    function host.read16(a)
      if host.explode then error("boom") end
      return ram[a] or 0
    end
    function host.read32(a) return ram[a] or 0 end
    function host.write8(a, v) host.writes[#host.writes + 1] = a end
    function host.key_down(k) return host.keys[k] end
    function host.text(slot, s) host.texts[slot] = s end
    function host.message(s) host.messages[#host.messages + 1] = s end
    function host.movie_playing() return host.movie end

    local lcm = { plays = {}, attempts = 0, fail = {}, raise = {} }
    function lcm.play(path, args)
      lcm.attempts = lcm.attempts + 1
      if lcm.raise[path] then error("bad argument") end
      if lcm.fail[path] then return nil, "cannot open file" end
      local snd = { path = path, args = args, st = "playing", vol = args.volume }
      function snd:stop() self.st = "stopped" end
      function snd:state() return self.st end
      function snd:set_volume(v) self.vol = v end
      lcm.plays[#lcm.plays + 1] = snd
      return snd
    end

    local loaded = {}
    local filelist = {}
    function filelist.load(dir, region)
      loaded[#loaded + 1] = dir .. "|" .. region
      if opts.no_filelist then return nil, { "cannot open " .. dir .. "/FileList.txt" } end
      local function e(code, file, title, ls, le)
        return { code = code, file = file, title = title, path = dir .. "/" .. file .. ".ogg", loop_start = ls, loop_end = le }
      end
      return {
        [0x2B88] = e(0x2B88, "01", "Title III"),
        [0x3804] = e(0x3804, "03", "Title II"),
        [0x56BC] = e(0x56BC, "02", "Neo Arcadia March", 10, 20),
        [0x6A90] = e(0x6A90, "40", "Ending"),
        [0xFEF8] = e(0xFEF8, "37", "Clover"),
        [0x759C] = e(0x759C, "04", "Guarder Room"),
      }, { "a warning" }
    end

    local logs = {}
    local player = core.new({
      host = host, lcm = lcm, games = games, filelist = filelist, music_dir = "M",
      volume = opts.volume or 50, nowplaying_file = opts.nowplaying_file,
      show_mark = true, tas_safe = opts.tas_safe ~= false,
      log = function(s) logs[#logs + 1] = s end,
    })
    return { ram = ram, host = host, lcm = lcm, player = player, logs = logs, loaded = loaded }
  end

  local function z3(e, code)
    e.ram[ROM] = Z3J
    e.ram[Z3_MUSIC] = code
    e.ram[Z3_STOP] = 0
  end

  local function frames(e, n) for _ = 1, n do e.player.frame() end end

  t["plays the listed track and mutes"] = function()
    local e = env()
    z3(e, 0x2B88)
    frames(e, 1)
    T.eq(e.loaded[1], "M/Z3|JP")
    T.eq(#e.lcm.plays, 1)
    local s = e.lcm.plays[1]
    T.eq(s.path, "M/Z3/01.ogg"); T.eq(s.args.loop, true); T.eq(s.args.volume, 1)
    T.eq(#e.host.writes, 3); T.eq(e.host.writes[1], Z3_MUTE + 2)
    T.contains(e.host.messages, "Title III")
    T.eq(e.host.texts.mark, "HQ")
    T.contains(e.logs, "a warning")
    T.contains(e.logs, "Z3 (JP), 6 tracks")
    T.contains(e.logs, "play 0x2B88 01")
  end

  t["keeps playing without restarting and mutes every frame"] = function()
    local e = env()
    z3(e, 0x2B88)
    frames(e, 3)
    T.eq(#e.lcm.plays, 1)
    T.eq(#e.host.writes, 9)
  end

  t["switches tracks and passes loop points"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_MUSIC] = 0x56BC; frames(e, 1)
    T.eq(#e.lcm.plays, 2)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(e.lcm.plays[2].args.loop_start, 10); T.eq(e.lcm.plays[2].args.loop_end, 20)
  end

  t["stop flag stops music but not the ending"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_STOP] = 0xFF; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(#e.host.writes, 3)
    T.eq(e.host.texts.mark, nil)
    e.ram[Z3_MUSIC] = 0x6A90; frames(e, 1)
    T.eq(#e.lcm.plays, 2); T.eq(e.lcm.plays[2].path, "M/Z3/40.ogg")
  end

  t["code 0 stops"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_MUSIC] = 0; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
  end

  t["unlisted code: GBA music, LQ mark, no mute"] = function()
    local e = env()
    z3(e, 0x1111); frames(e, 2)
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0)
    T.eq(e.host.texts.mark, "LQ")
  end

  t["play failure: warn once, no retry, no mute"] = function()
    local e = env()
    e.lcm.fail["M/Z3/01.ogg"] = true
    z3(e, 0x2B88); frames(e, 3)
    T.eq(e.lcm.attempts, 1); T.eq(#e.host.writes, 0)
    T.contains(e.logs, "cannot play M/Z3/01.ogg")
    T.eq(e.host.texts.mark, "LQ")
  end

  t["lcm.play raising an error is contained: warn once, frame keeps running"] = function()
    local e = env()
    e.lcm.raise["M/Z3/01.ogg"] = true
    z3(e, 0x2B88); frames(e, 3)
    T.eq(e.lcm.attempts, 1); T.eq(#e.host.writes, 0)
    T.contains(e.logs, "cannot play M/Z3/01.ogg")
    T.contains(e.logs, "bad argument")
    T.eq(e.player.state.dead, false)
    e.ram[Z3_MUSIC] = 0x56BC; frames(e, 1)
    T.eq(#e.lcm.plays, 1); T.eq(e.lcm.plays[1].path, "M/Z3/02.ogg")
  end

  t["Z4 TITLE3 maps to TITLE2: one play"] = function()
    local e = env()
    e.ram[ROM] = Z4J
    e.ram[Z4_MUSIC] = 0x3804; frames(e, 1)
    e.ram[Z4_MUSIC] = 0xAD9C; frames(e, 2)
    T.eq(#e.lcm.plays, 1); T.eq(e.lcm.plays[1].path, "M/Z4/03.ogg")
    T.eq(e.lcm.plays[1].st, "playing")
  end

  t["failed tracks are retried after a ROM swap"] = function()
    local e = env()
    e.lcm.fail["M/Z3/01.ogg"] = true
    z3(e, 0x2B88); frames(e, 2)
    T.eq(e.lcm.attempts, 1)
    e.ram[ROM] = Z2J; frames(e, 1)
    e.ram[ROM] = Z3J; frames(e, 1)
    T.eq(e.lcm.attempts, 2)
  end

  t["movie playback: no mute writes when TAS_SAFE"] = function()
    local e = env()
    e.host.movie = true
    z3(e, 0x2B88); frames(e, 2)
    T.eq(#e.lcm.plays, 1); T.eq(#e.host.writes, 0)
    local e2 = env({ tas_safe = false })
    e2.host.movie = true
    z3(e2, 0x2B88); frames(e2, 1)
    T.eq(#e2.host.writes, 3)
  end

  t["volume keys change the sound volume every 5 frames"] = function()
    local e = env()
    z3(e, 0x2B88)
    e.host.keys.pageup = true
    frames(e, 10)
    T.eq(e.player.state.volume, 52)
    T.eq(e.lcm.plays[1].vol, 52 / 50)
    T.contains(e.host.messages, "HQAudio Volume: 52/100")
    e.host.keys.pageup = nil; e.host.keys.pagedown = true
    frames(e, 5)
    T.eq(e.player.state.volume, 51)
  end

  t["volume clamps at 0 and 100"] = function()
    local e = env({ volume = 100 })
    z3(e, 0x2B88)
    e.host.keys.pageup = true
    frames(e, 10)
    T.eq(e.player.state.volume, 100)
    local e2 = env({ volume = -7 })
    T.eq(e2.player.state.volume, 0)
    z3(e2, 0x2B88); e2.host.keys.pagedown = true; frames(e2, 5)
    T.eq(e2.player.state.volume, 0)
    T.eq(env({ volume = 250 }).player.state.volume, 100)
  end

  t["home and end toggle the music code display"] = function()
    local e = env()
    z3(e, 0x2B88)
    e.host.keys.home = true; frames(e, 1)
    T.eq(e.host.texts.code, "0x2B88")
    e.host.keys.home = nil; e.host.keys["end"] = true; frames(e, 1)
    T.eq(e.host.texts.code, nil)
  end

  t["ROM change reloads"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[ROM] = Z4J; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(e.loaded[2], "M/Z4|JP")
  end

  t["unsupported ROM is reported once"] = function()
    local e = env()
    e.ram[ROM] = 0x11111111
    frames(e, 3)
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0); T.eq(e.host.texts.mark, nil)
    local n = 0
    for _, s in ipairs(e.logs) do if s:find("not a supported", 1, true) then n = n + 1 end end
    T.eq(n, 1)
  end

  t["missing FileList: warning, GBA music"] = function()
    local e = env({ no_filelist = true })
    z3(e, 0x2B88); frames(e, 2)
    T.contains(e.logs, "cannot open M/Z3/FileList.txt")
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0)
  end

  t["Z2 ending survives the Guarder Room code"] = function()
    local e = env()
    e.ram[ROM] = Z2J
    e.ram[Z2_MUSIC] = 0xFEF8; frames(e, 1)
    e.ram[Z2_MUSIC] = 0x759C; frames(e, 2)
    T.eq(#e.lcm.plays, 1); T.eq(e.lcm.plays[1].st, "playing")
    local e2 = env()
    e2.ram[ROM] = Z2J; e2.ram[Z2_MUSIC] = 0x759C; frames(e2, 1)
    T.eq(e2.lcm.plays[1].path, "M/Z2/04.ogg")
  end

  t["replays when the sound was stopped from outside"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.lcm.plays[1].st = "stopped"
    frames(e, 1)
    T.eq(#e.lcm.plays, 2)
  end

  t["internal error: report once, stop music, stop muting"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.host.explode = true
    frames(e, 3)
    T.contains(e.logs, "internal error")
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(#e.host.writes, 3)
    local n = 0
    for _, s in ipairs(e.logs) do if s:find("internal error", 1, true) then n = n + 1 end end
    T.eq(n, 1)
  end

  t["NowPlaying file follows the title"] = function()
    local path = T.root .. "/tests/tmp_nowplaying.txt"
    local function read()
      local fh = io.open(path, "rb"); local s = fh:read("*a"); fh:close(); return s
    end
    local ok, err = pcall(function()
      local e = env({ nowplaying_file = path })
      z3(e, 0x2B88); frames(e, 1)
      T.eq(read(), "Title III")
      e.ram[Z3_MUSIC] = 0; frames(e, 1)
      T.eq(read(), "")
    end)
    os.remove(path)
    if not ok then error(err, 0) end
  end

  t["NowPlaying: direct track switch never writes an empty title"] = function()
    local path = T.root .. "/tests/tmp_nowplaying.txt"
    local real_open, seq = io.open, {}
    io.open = function(name, mode)
      local fh = real_open(name, mode)
      if name == path and mode == "w" and fh then
        return { write = function(_, s) seq[#seq + 1] = s; return fh:write(s) end,
                 close = function() return fh:close() end }
      end
      return fh
    end
    local ok, err = pcall(function()
      local e = env({ nowplaying_file = path })
      z3(e, 0x2B88); frames(e, 1)
      seq = {}
      e.ram[Z3_MUSIC] = 0x56BC; frames(e, 1)
      T.eq(table.concat(seq, "|"), "Neo Arcadia March")
      e.lcm.fail["M/Z3/01.ogg"] = true
      e.ram[Z3_MUSIC] = 0x2B88; frames(e, 1)
      T.eq(seq[#seq], "")
    end)
    io.open = real_open
    os.remove(path)
    if not ok then error(err, 0) end
  end

  t["shutdown stops the music"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.player.shutdown()
    T.eq(e.lcm.plays[1].st, "stopped")
  end

  return t
end
