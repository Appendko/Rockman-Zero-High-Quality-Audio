-- Rockman Zero High Quality Audio v2 for mGBA and BizHawk
-- Plays the Remastered Tracks in place of the GBA music of Rockman Zero 1-4 / Mega Man Zero 1-4.
-- https://github.com/Appendko/Rockman-Zero-High-Quality-Audio
-- Copyright (c) 2026 Append (https://github.com/Appendko). zlib license, see LICENSE.

-------------------------------- Settings --------------------------------
-- Folder of this script. Usually found by itself; set it only if the script says it cannot find it:
--   local RMZ_DIR         = [[C:\path\to\RMZ_HQAudio]]
-- In BizHawk, setting it also skips a short wait at start (the script asks Windows for the folder).
local RMZ_DIR         = nil
local MUSIC_DIR       = nil    -- default: the "music" folder next to this script
local VOLUME          = 50     -- 0-100; 50 = original loudness. PageUp/PageDown change it while playing.
local NOWPLAYING      = true   -- write the current title to a text file (e.g. for an OBS text source)
local NOWPLAYING_FILE = nil    -- default: "NowPlaying.txt" next to this script
local SHOW_MARK       = true   -- show HQ (HD track playing) / LQ (GBA music) on screen
local TAS_SAFE        = true   -- BizHawk: do not write the mute bytes while a movie plays back
local LOG_FILE        = nil    -- also append messages to this file (useful for bug reports)
-- MUSIC_DIR, NOWPLAYING_FILE and LOG_FILE may be relative, e.g. [[music]]: they start from this script's folder.
--------------------------------------------------------------------------

local VERSION = "2.1.0"

local host_name
if callbacks ~= nil and console ~= nil then
  host_name = "mgba"
elseif client ~= nil and event ~= nil and emu ~= nil and emu.frameadvance ~= nil then
  host_name = "bizhawk"
end

local function is_absolute(p)
  return p ~= nil and (p:match("^%a:[/\\]") ~= nil or p:match("^[/\\]") ~= nil)
end
local function non_ascii(p) return type(p) == "string" and p:find("[\128-\255]") ~= nil end

-- an absolute LOG_FILE opens now, so it also records a failed start; a relative one once the folder is known
local logfile = LOG_FILE and is_absolute(LOG_FILE) and not non_ascii(LOG_FILE) and io.open(LOG_FILE, "a") or nil
local function log(s)
  if host_name == "mgba" then console:log(s) else print(s) end
  if logfile then logfile:write(s, "\n"); logfile:flush() end
end

if not host_name then
  log("HQAudio: unsupported emulator. Run this script in mGBA (0.10.5 or later) or BizHawk (2.11 or later).")
  return
end

local function exists(p)
  local fh = io.open(p, "rb")
  if fh then fh:close(); return true end
  return false
end
local function dirname(p) return p and p:match("^(.*)[/\\][^/\\]*$") end
local function slashes(p) return (p:gsub("\\", "/"):gsub("/+$", "")) end

local ENGLISH_ONLY = "move it to a folder with only English letters and numbers, e.g. C:\\Emu\\RMZ_HQAudio"

-- The emulators give paths as UTF-8, but Lua opens files through the Windows code page, so an absolute path
-- with non-English characters cannot be opened. A relative path can: Windows joins it to the working folder
-- itself. Returns the script folder (absolute, or relative to the working folder) and a note, or nil and why.
local function find_dir()
  local rel, auto
  if RMZ_DIR then
    local d = slashes(RMZ_DIR)
    if non_ascii(d) then
      return nil, "RMZ_DIR has non-English characters, which Lua cannot open: " .. d .. " -- " .. ENGLISH_ONLY
    end
    if is_absolute(d) then return d end
    rel = d
  else
    local ok, d = pcall(function() return script.dir end) -- mGBA 0.11
    if not (ok and type(d) == "string" and d ~= "") then
      local src = debug.getinfo(1, "S").source              -- mGBA 0.10; BizHawk gives no file name
      d = src:sub(1, 1) == "@" and dirname(src:sub(2)) or nil
    end
    if d then
      auto = slashes(d)
      if is_absolute(auto) and not non_ascii(auto) and exists(auto .. "/rmz/core.lua") then return auto end
      -- mGBA starts in its own folder (when opened from Explorer): try the ending parts of the script's path
      local parts = {}
      for p in auto:gmatch("[^/]+") do parts[#parts + 1] = p end
      for n = 1, #parts - 1 do
        local cand = table.concat(parts, "/", #parts - n + 1)
        if not non_ascii(cand) and exists(cand .. "/rmz/core.lua") then rel = cand; break end
      end
    end
    if not rel and exists("rmz/core.lua") then rel = "." end -- BizHawk starts the script in its own folder
  end
  if not rel then
    if non_ascii(auto) then
      return nil, "the script folder has non-English characters, which Lua cannot open: " .. auto .. " -- "
        .. (host_name == "mgba" and "put the RMZ_HQAudio folder inside the mGBA folder and start mGBA from "
        .. "mGBA.exe, or " or "") .. ENGLISH_ONLY
    end
    return nil
  end
  if host_name ~= "bizhawk" then return rel end
  -- BizHawk loads DLLs only from absolute folders. Ask Windows for the working folder: the answer is in the
  -- code page, so Lua can open it even with non-English characters. This can take a few seconds in BizHawk.
  local t0 = os.clock()
  local ok, fh = pcall(function() return io.popen("cd") end)
  local cwd = ok and fh and fh:read("*l")
  if ok and fh then fh:close() end
  if not cwd or cwd == "" then return nil end
  local d = slashes(cwd)
  if rel ~= "." then d = d .. "/" .. rel end
  if not exists(d .. "/rmz/core.lua") then
    return nil, "the script folder has characters Windows cannot pass to Lua: " .. d .. " -- " .. ENGLISH_ONLY
  end
  local note = string.format("found the script folder by asking Windows (%.1f s). Set RMZ_DIR to start faster.",
    os.clock() - t0)
  -- Luacousma reads paths as UTF-8, and this one is in the code page: with non-English characters, give
  -- files the relative path (it suits both) and keep the absolute one for the DLL only.
  if non_ascii(d) then return rel, note, d end
  return d, note
end

-- dir: for files (absolute, or relative to the working folder); dll_dir: for the DLL (BizHawk: absolute)
local dir, note, dll_dir = find_dir()
if not dir then
  log("HQAudio: " .. (note or ("cannot find the script folder. Open RMZ_HQAudio.lua in a text editor and set "
    .. "RMZ_DIR to the full path of the script's folder, e.g. local RMZ_DIR = [[C:\\path\\to\\RMZ_HQAudio]]")))
  return
end
dll_dir = dll_dir or dir

-- typed settings are UTF-8 too: stop with a clear message instead of failing later
for _, s in ipairs({ { "MUSIC_DIR", MUSIC_DIR }, { "NOWPLAYING_FILE", NOWPLAYING and NOWPLAYING_FILE },
                     { "LOG_FILE", LOG_FILE } }) do
  if non_ascii(s[2]) then
    log("HQAudio: " .. s[1] .. " has non-English characters, which Lua cannot open: " .. s[2] .. " -- "
      .. "use a path with only English letters and numbers, or a relative path such as [[music]]")
    return
  end
end

-- a setting's path: absolute as given, relative from the script folder
local function here(p) return is_absolute(p) and slashes(p) or (dir .. "/" .. slashes(p)) end

if LOG_FILE and not logfile then
  logfile = io.open(here(LOG_FILE), "a")
  if not logfile then log("HQAudio: cannot open LOG_FILE " .. here(LOG_FILE)) end
end
if note then log("HQAudio: " .. note) end

local function load_module(name)
  local ok, m = pcall(dofile, dir .. "/rmz/" .. name .. ".lua")
  if not ok then
    log("HQAudio: cannot load rmz/" .. name .. ".lua: " .. tostring(m))
    return nil
  end
  return m
end

local host = load_module("host_" .. host_name)
local games = host and load_module("games")
local filelist = games and load_module("filelist")
local core = filelist and load_module("core")
if not core then return end

-- BizHawk needs an absolute folder here (it leaves the working folder out of the DLL search); mGBA takes either.
local cpath_entry = (dll_dir .. "/lib/" .. host_name):gsub("/", "\\") .. "\\?.dll;"
if not package.cpath:find(cpath_entry, 1, true) then
  package.cpath = cpath_entry .. package.cpath
end
local ok, lcm = pcall(require, "luacousma")
if not ok then
  log("HQAudio: cannot load Luacousma (lib/" .. host_name .. "/luacousma.dll): " .. tostring(lcm))
  return
end

local player = core.new({
  host = host, lcm = lcm, games = games, filelist = filelist,
  music_dir = here(MUSIC_DIR or "music"),
  volume = VOLUME,
  nowplaying_file = NOWPLAYING and here(NOWPLAYING_FILE or "NowPlaying.txt") or nil,
  show_mark = SHOW_MARK,
  tas_safe = TAS_SAFE,
  log = log,
})

host.on_exit(function()
  player.shutdown() -- stops our sounds only; scripts share one Lua state, so no lcm.stop_all()
end)

log("HQAudio " .. VERSION .. " on " .. host_name .. " | " .. lcm.version())
host.run(player.frame)
