-- Host test runner for Rockman Zero High Quality Audio v2.
-- From the repo root (Git Bash):
--   RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua
--   RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua
-- Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.

local root = os.getenv("RMZ_TEST_ROOT")
if not root or root == "" then
  io.stderr:write("set RMZ_TEST_ROOT to the absolute repo root, e.g. RMZ_TEST_ROOT=\"$(pwd -W)\"\n")
  os.exit(2)
end
root = root:gsub("\\", "/")

local T = { root = root }

local function fmt(v)
  if type(v) == "number" and v == math.floor(v) and v >= 0 and v < 2 ^ 53 then
    return string.format("%d (0x%X)", v, v)
  end
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

function T.eq(got, want, msg)
  if got ~= want then
    error((msg and (msg .. ": ") or "") .. "expected " .. fmt(want) .. ", got " .. fmt(got), 2)
  end
end

function T.ok(cond, msg)
  if not cond then error(msg or "expected a true value", 2) end
  return cond
end

-- passes when some string in list contains needle (plain search)
function T.contains(list, needle, msg)
  for _, s in ipairs(list) do
    if tostring(s):find(needle, 1, true) then return end
  end
  error((msg and (msg .. ": ") or "") .. "no entry contains '" .. needle .. "' in: "
    .. table.concat(list, " | "), 2)
end

local FILES = { "test_games.lua", "test_filelist.lua", "test_core.lua", "test_bootstrap.lua" }
local passed, failed, skipped = 0, 0, 0
print(_VERSION)
for _, f in ipairs(FILES) do
  local path = root .. "/tests/" .. f
  local fh = io.open(path, "r")
  if not fh then
    print("skip " .. f .. " (not written yet)")
  else
    fh:close()
    local cases = dofile(path)(T)
    local names = {}
    for name in pairs(cases) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local ok, err = pcall(cases[name])
      if ok and err == "skip" then
        skipped = skipped + 1
        print("skip " .. f .. " :: " .. name)
      elseif ok then
        passed = passed + 1
      else
        failed = failed + 1
        print("FAIL " .. f .. " :: " .. name .. "\n     " .. tostring(err))
      end
    end
  end
end
print(string.format("%d passed, %d failed, %d skipped", passed, failed, skipped))
os.exit(failed == 0 and 0 or 1)
