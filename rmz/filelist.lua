-- rmz/filelist.lua: parse music/<Zn>/FileList.txt and find the audio files.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible.
--
-- Format (one track per line, tab-separated; lines starting with -- are comments):
--   JP <TAB> US <TAB> EU <TAB> file <TAB> title [<TAB> key=value ...] [<TAB> --comment]
-- Options: loopstart=N, loopend=N, looplength=N (sample frames of that exact file; loopend exclusive).

local M = {}

M.NAME = "FileList.txt"
M.EXTENSIONS = { ".ogg", ".flac", ".wav", ".mp3" } -- probe order for names without an extension

local KNOWN_EXT = { ogg = true, flac = true, wav = true, mp3 = true }
local COLUMN = { JP = 1, US = 2, EU = 3 }
local LOOP_KEYS = { loopstart = true, loopend = true, looplength = true }
local MAX_DIGITS = 15 -- keeps values exact integers in every Lua version

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split_tabs(line)
  local fields = {}
  for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = field end
  return fields
end

-- true when name ends in a supported audio extension (case-insensitive)
function M.has_extension(name)
  local ext = name:match("%.(%w+)$")
  return ext ~= nil and KNOWN_EXT[ext:lower()] == true
end

-- reads the key=value options in fields[first..]; returns loop_start, loop_end (nil when unset or bad)
local function read_options(fields, first, warn)
  local opts, bad = {}, false
  for i = first, #fields do
    local item = trim(fields[i])
    if item:match("^%-%-") then break end
    if item ~= "" then
      local key, value = item:match("^([%w_]+)%s*=%s*(.-)$")
      key = key and key:lower()
      if not key then
        warn("cannot read option '" .. item .. "' (expected key=value)")
      elseif not LOOP_KEYS[key] then
        warn("unknown option '" .. key .. "' ignored")
      elseif not value:match("^%d+$") or #value > MAX_DIGITS then
        warn("bad value for " .. key .. ": '" .. value .. "' (expected a whole number of sample frames)")
        bad = true
      else
        opts[key] = tonumber(value)
      end
    end
  end
  local s, e, len = opts.loopstart, opts.loopend, opts.looplength
  if not bad and len then
    if e then warn("use loopend or looplength, not both"); bad = true
    elseif not s then warn("looplength needs loopstart"); bad = true
    else e = s + len end
  end
  if not bad and s and e and s >= e then
    warn("loopstart must be smaller than loopend"); bad = true
  end
  if bad then
    warn("loop points ignored; the whole file loops")
    return nil, nil
  end
  return s, e
end

-- parse(text, region) -> entries, warnings
-- entries[code] = { code = n, file = "08", title = "Crash", loop_start = n|nil, loop_end = n|nil, line = n }
function M.parse(text, region)
  local col = COLUMN[region]
  local entries, warnings = {}, {}
  text = text:gsub("^\239\187\191", "")
  local lineno = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    lineno = lineno + 1
    local function warn(msg)
      warnings[#warnings + 1] = string.format("%s line %d: %s", M.NAME, lineno, msg)
    end
    line = line:gsub("\r$", "")
    if not (line:match("^%s*$") or line:match("^%s*%-%-")) then
      local f = split_tabs(line)
      if #f < 4 then
        warn("expected JP, US, EU codes, file and title separated by tabs")
      else
        local code = tonumber(trim(f[col]))
        local file = trim(f[4])
        if code and file == "" then
          warn("missing file name")
        elseif code then
          local e = { code = code, file = file, title = "", line = lineno }
          local first_option = 5
          if f[5] and not trim(f[5]):match("^%-%-") then
            e.title = trim(f[5])
            first_option = 6
          end
          e.loop_start, e.loop_end = read_options(f, first_option, warn)
          if entries[code] then
            warn(string.format("code 0x%04X already listed on line %d; using this line", code, entries[code].line))
          end
          entries[code] = e
        end
      end
    end
  end
  return entries, warnings
end

local function file_exists(path)
  local fh = io.open(path, "rb")
  if fh then fh:close(); return true end
  return false
end

-- resolve(entries, dir, exists) -> missing
-- Sets entry.path; removes entries whose file is not found and returns them sorted by code.
function M.resolve(entries, dir, exists)
  exists = exists or file_exists
  local missing = {}
  for _, e in pairs(entries) do
    local base = dir .. "/" .. e.file
    if M.has_extension(e.file) then
      if exists(base) then e.path = base end
    else
      for _, ext in ipairs(M.EXTENSIONS) do
        if exists(base .. ext) then e.path = base .. ext; break end
      end
    end
    if not e.path then missing[#missing + 1] = e end
  end
  table.sort(missing, function(a, b) return a.code < b.code end)
  for _, e in ipairs(missing) do entries[e.code] = nil end
  return missing
end

-- load(dir, region, exists) -> entries|nil, warnings
function M.load(dir, region, exists)
  local path = dir .. "/" .. M.NAME
  local fh = io.open(path, "rb")
  if not fh then return nil, { "cannot open " .. path } end
  local text = fh:read("*a")
  fh:close()
  local entries, warnings = M.parse(text, region)
  local missing = M.resolve(entries, dir, exists)
  if #missing > 0 then
    local names = {}
    for i, e in ipairs(missing) do names[i] = string.format("0x%04X (%s)", e.code, e.file) end
    warnings[#warnings + 1] = string.format("%d track(s) not found in %s, the GBA music plays for them: %s",
      #missing, dir, table.concat(names, ", "))
  end
  return entries, warnings
end

return M
