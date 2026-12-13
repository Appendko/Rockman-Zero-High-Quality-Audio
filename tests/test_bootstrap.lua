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
    _G.input = { get = function() return {} end }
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
    T.contains(env.prints, "HQAudio 2.0.0 on bizhawk | luacousma fake")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.prints, "track(s) not found") -- repo has FileLists but no audio
    T.contains(env.texts, "LQ")
    T.eq(#env.writes, 0)
    T.ok(cpath_after:find("\\lib\\bizhawk\\?.dll;", 1, true), "cpath has lib\\bizhawk: " .. cpath_after)
    T.eq(#env.exits, 1)
    env.exits[1]()
    T.eq(env.stopped, true)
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
    T.contains(env.prints, "HQAudio 2.0.0 on mgba")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.buffer, "LQ")
  end

  t["Luacousma missing: one clear message, no loop"] = function()
    local staged = io.open(T.root .. "/lib/mgba/luacousma.dll", "rb")
    if staged then staged:close(); return end -- a real DLL is staged; this case needs an empty lib/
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
