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
    T.contains(env.prints, "HQAudio 2.0.1 on bizhawk | luacousma fake")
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

  t["non-English script folder: one clear message, nothing loaded"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    _G.script = { dir = "C:/Emu/\230\180\155\229\133\139\228\186\186/RMZ_HQAudio" } -- UTF-8 for a CJK folder name
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "the script folder has non-English characters")
    T.contains(env.prints, "only English letters and numbers")
    for _, s in ipairs(env.prints) do T.eq(tostring(s):find("cannot load", 1, true), nil) end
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
    T.contains(env.prints, "HQAudio 2.0.1 on mgba")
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
