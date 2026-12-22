-- Runs RMZ_HQAudio.lua on the host with fake BizHawk / mGBA globals and a fake Luacousma.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
return function(T)
  local t = {}
  local GLOBALS = { "callbacks", "console", "client", "event", "emu", "memory", "gui", "input", "movie",
                    "canvas", "image", "C", "script" }
  local real_print = print

  local function reset()
    for _, k in ipairs(GLOBALS) do _G[k] = nil end
    _G.print = real_print
    package.loaded["luacousma"] = nil
    package.preload["luacousma"] = nil
  end

  local function fake_lcm(env)
    package.preload["luacousma"] = function()
      return {
        version = function() return "luacousma fake" end,
        stop_all = function() env.stopped = true end,
        play = function(path) env.played[#env.played + 1] = path; return nil, "fake" end,
      }
    end
  end

  local function z3_ram()
    return { [0x080000AC] = 0x4A335A42, [0x0203E870] = 0x2B88, [0x0202FFC8] = 0 }
  end

  local function new_env()
    return { prints = {}, texts = {}, exits = {}, writes = {}, frames = 0, played = {}, buffer = {}, cb = {} }
  end

  local function fake_bizhawk(env, ram, max_frames)
    local function rd(a, d) assert(d == "System Bus", "domain"); return ram[a] or 0 end
    _G.client = {}
    _G.event = { onexit = function(fn) env.exits[#env.exits + 1] = fn end }
    _G.emu = { frameadvance = function()
      env.frames = env.frames + 1
      if env.frames >= max_frames then error("STOP_TEST", 0) end
    end }
    _G.memory = { read_u8 = rd, read_u16_le = rd, read_u32_le = rd,
                  write_u8 = function(a, v, d) env.writes[#env.writes + 1] = a end }
    _G.gui = { text = function(x, y, s) env.texts[#env.texts + 1] = s end,
               addmessage = function(s) env.prints[#env.prints + 1] = "msg:" .. s end }
    env.input_calls = 0
    _G.input = { get = function() env.input_calls = env.input_calls + 1; return {} end }
    _G.movie = { mode = function() return "INACTIVE" end }
    _G.print = function(s) env.prints[#env.prints + 1] = tostring(s) end
  end

  local function fake_mgba(env, ram)
    _G.callbacks = { add = function(self, name, fn) env.cb[name] = fn; return 1 end }
    _G.console = {
      log = function(self, s) env.prints[#env.prints + 1] = s end,
      createBuffer = function(self, name)
        return { clear = function(b) env.buffer = {} end,
                 print = function(b, s) env.buffer[#env.buffer + 1] = s end }
      end,
    }
    local function rd(self, a) return ram[a] or 0 end
    _G.emu = { read8 = rd, read16 = rd, read32 = rd,
               write8 = function(self, a, v) env.writes[#env.writes + 1] = a end }
  end

  t["BizHawk: loads modules and Luacousma, recognizes Z3 JP, draws LQ, registers exit"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 3)
    local cpath_before = package.cpath
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    local cpath_after = package.cpath
    package.cpath = cpath_before
    reset()
    T.eq(ok, false); T.eq(err, "STOP_TEST")
    T.contains(env.prints, "HQAudio 2.1.0 on bizhawk | luacousma fake")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.prints, "track(s) not found") -- repo has FileLists but no audio
    T.contains(env.texts, "LQ")
    T.eq(#env.writes, 0)
    T.ok(cpath_after:find("\\lib\\bizhawk\\?.dll;", 1, true), "cpath has lib\\bizhawk: " .. cpath_after)
    T.eq(#env.exits, 1)
    local eok, eerr = pcall(env.exits[1])
    T.ok(eok, tostring(eerr))
    T.eq(env.stopped, nil) -- scripts share one Lua state: never stop other scripts' sounds
    T.ok(env.input_calls <= env.frames, "input.get at most once per frame: " .. env.input_calls .. " calls, " .. env.frames .. " frames")
  end

  -- These tests run with the repo root as the working folder (see tests/run.lua).
  local CJK = "C:/Emu/\230\180\155\229\133\139\228\186\186" -- UTF-8 for a CJK folder name
  local real_open, real_popen, real_getinfo = io.open, io.popen, debug.getinfo

  -- runs the script with some settings lines replaced: subs = { ["local MUSIC_DIR       = nil"] = "..." }
  local function run_script(subs)
    local fh = real_open(T.root .. "/RMZ_HQAudio.lua", "rb")
    local src = fh:read("*a"); fh:close()
    for from, to in pairs(subs or {}) do
      local a, b = src:find(from, 1, true)
      assert(a, "settings line not found: " .. from)
      src = src:sub(1, a - 1) .. to .. src:sub(b + 1)
    end
    local chunk = assert((loadstring or load)(src, "@" .. T.root .. "/RMZ_HQAudio.lua"))
    return pcall(chunk)
  end

  local function restore_io()
    io.open, io.popen, debug.getinfo = real_open, real_popen, real_getinfo
  end

  -- BizHawk gives no file name for the script; its working folder is the script's folder
  local function bizhawk_no_name(cwd_answer)
    debug.getinfo = function(...)
      local i = real_getinfo(...)
      if i and i.source and i.source:find("RMZ_HQAudio.lua", 1, true) then i.source = "main" end
      return i
    end
    io.popen = cwd_answer and function(cmd)
      assert(cmd == "cd", cmd)
      return { read = function() return cwd_answer end, close = function() end }
    end or nil
  end

  t["mGBA, non-English folder, nothing found from the working folder: one clear message"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    _G.script = { dir = CJK .. "/RMZ_HQAudio" }
    io.open = function(p, m) if p == "rmz/core.lua" then return nil end return real_open(p, m) end
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    restore_io(); reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "the script folder has non-English characters")
    T.contains(env.prints, "inside the mGBA folder")
    T.contains(env.prints, "only English letters and numbers")
    for _, s in ipairs(env.prints) do T.eq(tostring(s):find("cannot load", 1, true), nil) end
    T.eq(env.cb.frame, nil)
  end

  t["mGBA, non-English folder, started in the script folder: runs with relative paths"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    _G.script = { dir = CJK .. "/RMZ_HQAudio" }
    local before = package.cpath
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    local after = package.cpath
    package.cpath = before
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, "HQAudio 2.1.0 on mgba")
    T.contains(env.prints, "Z3 (JP)")
    T.ok(after:find(".\\lib\\mgba\\?.dll;", 1, true) == 1, "relative cpath first: " .. after)
  end

  t["mGBA, non-English folder: finds the ending part of the path under the working folder"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    _G.script = { dir = CJK .. "/tests/fixtures/relroot/RMZ_HQAudio" } -- only rmz/core.lua exists there
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "cannot open tests/fixtures/relroot/RMZ_HQAudio/rmz/host_mgba.lua")
  end

  t["relative RMZ_DIR starts from the working folder"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = run_script({ ["local RMZ_DIR         = nil"] =
      "local RMZ_DIR         = [[tests\\fixtures\\relroot\\RMZ_HQAudio\\]]" })
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "cannot open tests/fixtures/relroot/RMZ_HQAudio/rmz/host_mgba.lua")
  end

  t["non-English RMZ_DIR: one clear message"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = run_script({ ["local RMZ_DIR         = nil"] = "local RMZ_DIR         = [[" .. CJK .. "]]" })
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "RMZ_DIR has non-English characters")
    T.eq(env.cb.frame, nil)
  end

  t["BizHawk without RMZ_DIR: asks Windows for the folder, absolute cpath"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 2)
    bizhawk_no_name((T.root:gsub("/", "\\")))
    local before = package.cpath
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    local after = package.cpath
    package.cpath = before
    restore_io(); reset()
    T.eq(ok, false); T.eq(err, "STOP_TEST")
    T.contains(env.prints, "found the script folder by asking Windows")
    T.contains(env.prints, "Set RMZ_DIR to start faster")
    T.contains(env.prints, "HQAudio 2.1.0 on bizhawk")
    T.ok(after:find(T.root:gsub("/", "\\") .. "\\lib\\bizhawk\\?.dll;", 1, true) == 1, "absolute cpath: " .. after)
  end

  t["BizHawk, folder from Windows has non-English characters: files relative, DLL absolute"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 2)
    local BIG5 = "C:\\Emu\\\172\195\167\74\164\72" -- a CJK folder name in the Big5 code page, as `cd` gives it
    bizhawk_no_name(BIG5)
    -- Lua opens code-page paths: let the fake folder stand for the repo root
    io.open = function(p, m)
      local pre = BIG5:gsub("\\", "/")
      if p:sub(1, #pre) == pre then p = T.root .. p:sub(#pre + 1) end
      return real_open(p, m)
    end
    local before = package.cpath
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    local after = package.cpath
    package.cpath = before
    restore_io(); reset()
    T.eq(ok, false); T.eq(err, "STOP_TEST")
    T.contains(env.prints, "found the script folder by asking Windows")
    T.contains(env.prints, "tracks from ./music/Z3")
    T.ok(after:find(BIG5 .. "\\lib\\bizhawk\\?.dll;", 1, true) == 1, "absolute cpath: " .. after)
  end

  t["BizHawk without RMZ_DIR and without io.popen: one clear message"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 2)
    bizhawk_no_name(nil)
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    restore_io(); reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "cannot find the script folder")
    T.contains(env.prints, "set RMZ_DIR")
    T.eq(#env.exits, 0)
  end

  t["BizHawk: folder from Windows cannot be opened: one clear message"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 2)
    bizhawk_no_name("C:\\Emu\\??\\RMZ_HQAudio") -- characters missing from the code page come back as '?'
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    restore_io(); reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "characters Windows cannot pass to Lua")
    T.eq(#env.exits, 0)
  end

  t["relative MUSIC_DIR and NOWPLAYING_FILE start from the script folder"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = run_script({
      ["local MUSIC_DIR       = nil"] = "local MUSIC_DIR       = [[tests\\fixtures\\music]]",
      ["local NOWPLAYING_FILE = nil"] = "local NOWPLAYING_FILE = [[build\\test_nowplaying.txt]]",
    })
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, T.root .. "/tests/fixtures/music/Z3")
  end

  t["non-English MUSIC_DIR: one clear message"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = run_script({ ["local MUSIC_DIR       = nil"] = "local MUSIC_DIR       = [[" .. CJK .. "]]" })
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "MUSIC_DIR has non-English characters")
    T.eq(env.cb.frame, nil)
  end

  t["BizHawk: running twice puts the lib folder in cpath once"] = function()
    reset()
    local before = package.cpath
    local entry
    for i = 1, 2 do
      local env = new_env()
      fake_lcm(env)
      fake_bizhawk(env, z3_ram(), 2)
      pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
      reset()
    end
    local after = package.cpath
    package.cpath = before
    local pat = "\\lib\\bizhawk\\?.dll;"
    local n, init = 0, 1
    while true do
      local a, b = after:find(pat, init, true)
      if not a then break end
      n = n + 1; init = b + 1
    end
    T.eq(n, 1)
  end

  t["mGBA 0.10 style: frame callback, console buffer marks"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    T.ok(env.cb.frame, "frame callback registered")
    T.ok(env.cb.shutdown, "shutdown callback registered")
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, "HQAudio 2.1.0 on mgba")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.buffer, "LQ")
  end

  -- Fake mImage: records pixels and images drawn onto it.
  local function fake_image(w, h)
    local img = { width = w, height = h, px = {}, drawn = {} }
    function img:setPixel(x, y, c) self.px[x .. "," .. y] = c end
    function img:drawImage(src, x, y) self.drawn[#self.drawn + 1] = src end
    function img:drawImageOpaque(src) self.drawn = {} end
    return img
  end

  local function fake_canvas(env, draw_fails, no_bitmap)
    _G.C = nil
    _G.canvas = {
      screenWidth = function() return 240 end, screenHeight = function() return 160 end,
      newLayer = function(_, w, h)
        local layer = { image = fake_image(w, h) }
        env.layer = layer
        layer.update = function() env.updates = (env.updates or 0) + 1 end
        return layer
      end,
    }
    local painter = setmetatable({}, { __index = function() return function() end end })
    -- real mGBA: setFontSize on the built-in default font fails with "Invalid key"
    painter.loadFont = function(self) self.font_loaded = true end
    painter.setFontSize = function(self)
      if not rawget(self, "font_loaded") then error("Invalid key\nstack traceback:\n\t[C]: in ?") end
    end
    painter.drawText = function(self, s)
      if draw_fails then error("no font") end
      env.drawn = env.drawn or {}
      env.drawn[#env.drawn + 1] = s
    end
    _G.image = { newPainter = function() return painter end }
    if not no_bitmap then _G.image.new = fake_image end
  end

  local function count_color(img, c)
    local n = 0
    for _, v in pairs(img.px) do if v == c then n = n + 1 end end
    return n
  end

  t["mGBA 0.11 broken painter: HQ/LQ mark drawn as bitmap"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    fake_canvas(env, true)
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, "showing only the HQ/LQ mark")
    local drawn = env.layer.image.drawn
    T.eq(#drawn, 1)
    -- "LQ" in red: L has 11 pixels, Q has 17
    T.eq(count_color(drawn[1], 0xFFFF0000), 28)
    T.ok(count_color(drawn[1], 0xFF000000) > 0, "outline drawn")
    T.contains(env.buffer, "LQ")
  end

  t["mGBA 0.11 canvas failure falls back to console buffer"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    fake_canvas(env, true, true)
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, "on-screen mark disabled")
    local n = 0
    for _, s in ipairs(env.prints) do if tostring(s):find("on-screen text disabled", 1, true) then n = n + 1 end end
    T.eq(n, 1)
    T.contains(env.buffer, "LQ")
  end

  t["mGBA 0.11 fallback message is one line"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    fake_canvas(env, true)
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    for _, s in ipairs(env.prints) do
      if tostring(s):find("on-screen text disabled", 1, true) then T.eq(tostring(s):find("\n", 1, true), nil) end
    end
  end

  t["mGBA 0.11 canvas draws marks"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    fake_canvas(env, false)
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.drawn or {}, "LQ")
    T.ok((env.updates or 0) >= 1, "layer:update called")
  end

  t["Luacousma missing: one clear message, no loop"] = function()
    local staged = io.open(T.root .. "/lib/mgba/luacousma.dll", "rb")
    if staged then staged:close(); return "skip" end -- a real DLL is staged; this case needs an empty lib/
    reset()
    local env = new_env()
    fake_mgba(env, z3_ram())
    local saved = package.cpath
    package.cpath = ""
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    package.cpath = saved
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "cannot load Luacousma")
    T.eq(env.cb.frame, nil)
  end

  t["unknown emulator: message and return"] = function()
    reset()
    local env = new_env()
    _G.print = function(s) env.prints[#env.prints + 1] = tostring(s) end
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "unsupported emulator")
  end

  return t
end
