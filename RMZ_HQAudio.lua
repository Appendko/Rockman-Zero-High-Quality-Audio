-- Rockman Zero High Quality Audio v2 for mGBA and BizHawk
-- Plays the Remastered Tracks in place of the GBA music of Rockman Zero 1-4 / Mega Man Zero 1-4.
-- https://github.com/Appendko/Rockman-Zero-High-Quality-Audio
-- Copyright (c) 2026 Append (https://github.com/Appendko). zlib license, see LICENSE.

-------------------------------- Settings --------------------------------
-- Folder of this script. mGBA finds it by itself. BizHawk: REQUIRED, an absolute path such as
--   local RMZ_DIR         = [[C:\path\to\RMZ_HQAudio]]
local RMZ_DIR         = nil
local MUSIC_DIR       = nil    -- default: RMZ_DIR .. "/music"
local VOLUME          = 50     -- 0-100; 50 = original loudness. PageUp/PageDown change it while playing.
local NOWPLAYING      = true   -- write the current title to a text file (e.g. for an OBS text source)
local NOWPLAYING_FILE = nil    -- default: RMZ_DIR .. "/NowPlaying.txt"
local SHOW_MARK       = true   -- show HQ (HD track playing) / LQ (GBA music) on screen
local TAS_SAFE        = true   -- BizHawk: do not write the mute bytes while a movie plays back
local LOG_FILE        = nil    -- also append messages to this file (useful for bug reports)
--------------------------------------------------------------------------

local VERSION = "2.0.1"

local host_name
if callbacks ~= nil and console ~= nil then
  host_name = "mgba"
elseif client ~= nil and event ~= nil and emu ~= nil and emu.frameadvance ~= nil then
  host_name = "bizhawk"
end

local logfile = LOG_FILE and io.open(LOG_FILE, "a")
local function log(s)
  if host_name == "mgba" then console:log(s) else print(s) end
  if logfile then logfile:write(s, "\n"); logfile:flush() end
end

if not host_name then
  log("HQAudio: unsupported emulator. Run this script in mGBA (0.10.5 or later) or BizHawk (2.11 or later).")
  return
end

if LOG_FILE and not logfile then log("HQAudio: cannot open LOG_FILE " .. tostring(LOG_FILE)) end

local function dirname(p) return p and p:match("^(.*)[/\\][^/\\]*$") end

local function is_absolute(p)
  return p ~= nil and (p:match("^%a:[/\\]") ~= nil or p:match("^[/\\]") ~= nil)
end

local function find_dir()
  if RMZ_DIR then return (RMZ_DIR:gsub("[/\\]+$", "")) end
  local ok, d = pcall(function() return script.dir end) -- mGBA 0.11
  if ok and type(d) == "string" and d ~= "" then return d end
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then return dirname(src:sub(2)) end
  return nil
end

local dir = find_dir()
if not is_absolute(dir) then
  log("HQAudio: cannot find the script folder. Open RMZ_HQAudio.lua in a text editor and set RMZ_DIR "
    .. "to the absolute folder of the script, e.g. local RMZ_DIR = [[C:\\path\\to\\RMZ_HQAudio]]")
  return
end
dir = dir:gsub("\\", "/")

-- The emulators pass paths as UTF-8, but Lua opens files through the Windows code page, so a path
-- with any non-English character cannot be opened. Stop with a clear message instead.
local function non_ascii(name, p)
  if type(p) == "string" and p:find("[\128-\255]") then
    log("HQAudio: " .. name .. " has non-English characters, which Lua cannot open: " .. p
      .. " -- move it to a path with only English letters and numbers, e.g. C:\\Emu\\RMZ_HQAudio")
    return true
  end
  return false
end
if non_ascii("the script folder", dir) or non_ascii("MUSIC_DIR", MUSIC_DIR)
  or non_ascii("NOWPLAYING_FILE", NOWPLAYING and NOWPLAYING_FILE) or non_ascii("LOG_FILE", LOG_FILE) then
  return
end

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

-- BizHawk needs an absolute folder here (it changes the DLL search path).
local cpath_entry = (dir .. "/lib/" .. host_name):gsub("/", "\\") .. "\\?.dll;"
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
  music_dir = MUSIC_DIR and MUSIC_DIR:gsub("\\", "/") or (dir .. "/music"),
  volume = VOLUME,
  nowplaying_file = NOWPLAYING and (NOWPLAYING_FILE or (dir .. "/NowPlaying.txt")) or nil,
  show_mark = SHOW_MARK,
  tas_safe = TAS_SAFE,
  log = log,
})

host.on_exit(function()
  player.shutdown() -- stops our sounds only; scripts share one Lua state, so no lcm.stop_all()
end)

log("HQAudio " .. VERSION .. " on " .. host_name .. " | " .. lcm.version())
host.run(player.frame)
