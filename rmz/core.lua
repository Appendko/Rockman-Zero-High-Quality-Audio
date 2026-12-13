-- rmz/core.lua: per-frame logic of Rockman Zero High Quality Audio.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible. Talks to the emulator only through the host adapter.

local M = {}

local function clamp_volume(v)
  v = math.floor(tonumber(v) or 50)
  if v < 0 then v = 0 elseif v > 100 then v = 100 end
  return v
end

-- new(o) -> player { frame = function(), shutdown = function(), state = table }
-- o: host, lcm, games, filelist, music_dir, volume, nowplaying_file, show_mark, tas_safe, log
function M.new(o)
  local host, lcm, games, filelist = o.host, o.lcm, o.games, o.filelist
  local log = o.log or print
  local st = {
    rom = nil, g = nil, tracks = nil, failed = {},
    playing = nil, sound = nil, title = nil,
    volume = clamp_volume(o.volume), frame = 0, show_code = false, dead = false,
  }

  local function set_title(title)
    if title == st.title then return end
    st.title = title
    if o.nowplaying_file then
      local fh = io.open(o.nowplaying_file, "w")
      if fh then
        fh:write(title)
        fh:close()
      elseif not st.nowplaying_warned then
        st.nowplaying_warned = true
        log("HQAudio: cannot write " .. o.nowplaying_file)
      end
    end
  end

  -- keep_title: a direct switch to another track must not blank NowPlaying in between.
  local function stop(keep_title)
    if st.sound then st.sound:stop() end
    st.sound, st.playing = nil, nil
    if not keep_title then set_title("") end
  end

  local function play(code)
    local t = st.tracks[code]
    local ok, sound, msg = pcall(lcm.play, t.path, {
      loop = true, loop_start = t.loop_start, loop_end = t.loop_end, volume = st.volume / 50,
    })
    if not ok then sound, msg = nil, sound end
    if not sound then
      st.failed[code] = true
      set_title("")
      log(string.format("HQAudio: cannot play %s, the GBA music plays instead: %s", t.path, tostring(msg)))
      return
    end
    if msg then log("HQAudio: " .. t.path .. ": " .. tostring(msg)) end
    st.sound, st.playing = sound, code
    log(string.format("HQAudio: play 0x%04X %s", code, t.file))
    if t.title ~= "" then host.message(t.title) end
    set_title(t.title)
  end

  local function load_game(rom)
    stop()
    st.g, st.tracks, st.failed = nil, nil, {}
    local g = games.identify(rom)
    if not g then
      log(string.format("HQAudio: ROM code 0x%08X is not a supported Rockman Zero game", rom))
      return
    end
    local dir = o.music_dir .. "/" .. g.game
    local tracks, warnings = filelist.load(dir, g.region)
    for _, w in ipairs(warnings or {}) do log("HQAudio: " .. w) end
    if not tracks then return end
    local n = 0
    for _ in pairs(tracks) do n = n + 1 end
    log(string.format("HQAudio: %s (%s), %d tracks from %s", g.game, g.region, n, dir))
    st.g, st.tracks = g, tracks
  end

  local function handle_keys()
    if st.frame % 5 == 0 then
      local v = st.volume
      if host.key_down("pageup") and v < 100 then v = v + 1
      elseif host.key_down("pagedown") and v > 0 then v = v - 1 end
      if v ~= st.volume then
        st.volume = v
        if st.sound then st.sound:set_volume(v / 50) end
        host.message(string.format("HQAudio Volume: %d/100", v))
      end
    end
    if host.key_down("home") then st.show_code = true end
    if host.key_down("end") then st.show_code = false end
  end

  local function draw(code, stopflag)
    if o.show_mark then
      if st.playing then host.text("mark", "HQ", "yellow")
      elseif st.g and not stopflag then host.text("mark", "LQ", "red")
      else host.text("mark", nil) end
    end
    if st.show_code and code then host.text("code", string.format("0x%04X", code), "yellow")
    else host.text("code", nil) end
  end

  local function step()
    st.frame = st.frame + 1
    local rom = host.read32(games.ROM_CODE_ADDR)
    if rom ~= st.rom then
      st.rom = rom
      load_game(rom)
    end
    handle_keys()
    local g = st.g
    if not g then
      draw(nil, true)
      return
    end
    local raw = host.read16(g.music)
    local code = g.mapping(raw, st.playing)
    local stopflag = host.read8(g.stopcheck) == games.STOP_FLAG
    if (stopflag and code ~= g.ED) or code == 0 then
      stop()
    elseif st.tracks[code] and not st.failed[code] then
      if st.playing ~= code then
        stop(true)
        play(code)
      elseif st.sound:state() == "stopped" then
        st.sound, st.playing = nil, nil
        play(code)
      end
      if st.playing == code and not (o.tas_safe and host.movie_playing()) then games.mute(host, g) end
    else
      stop()
    end
    draw(raw, stopflag)
  end

  local player = { state = st }

  function player.frame()
    if st.dead then return end
    local ok, err = pcall(step)
    if not ok then
      st.dead = true
      log("HQAudio: internal error, HD audio is off until the script is restarted: " .. tostring(err))
      pcall(stop)
      pcall(host.text, "mark", nil)
      pcall(host.text, "code", nil)
    end
  end

  function player.shutdown()
    pcall(stop)
  end

  return player
end

return M
