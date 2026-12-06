-- Configuration, F3 menu, dependency, and translation parity gate.
-- Prevents silent drift between tune.lua, settings.default.lua, gui.lua, keys.lua, and lang_*.lua.
local F = require("fake")
local print = F.say
local dir = "ue4ss/Mods/StellarBladeGore/Scripts/"
local tune = dofile(dir .. "tune.lua")
local defaults = dofile(dir .. "settings.default.lua")
local gui = dofile(dir .. "gui.lua")
local keys = dofile(dir .. "keys.lua")

local fails = 0
local function check(ok, what)
  print((ok and "ok   " or "FAIL ") .. what)
  if not ok then fails = fails + 1 end
end

local function flatten(t, prefix, out)
  for k, v in pairs(t) do
    local path = prefix == "" and tostring(k) or (prefix .. "." .. tostring(k))
    if type(v) == "table" then flatten(v, path, out) else out[path] = v end
  end
end

local function lookup(t, path)
  local x = t
  for part in tostring(path):gmatch("[^.]+") do
    if type(x) ~= "table" then return nil end
    x = x[tonumber(part) or part]
  end
  return x
end

-- 1. Every scalar in settings.default.lua must match tune.lua (dev is normalized to false by settings_manager).
local ft, fd = {}, {}
flatten(tune, "", ft)
flatten(defaults, "", fd)
local defaultDiffs = {}
for k, v in pairs(fd) do
  if k ~= "dev" and ft[k] ~= v then
    defaultDiffs[#defaultDiffs + 1] = string.format("%s (tune=%s default=%s)", k, tostring(ft[k]), tostring(v))
  end
end
table.sort(defaultDiffs)
check(#defaultDiffs == 0, "settings.default.lua matches tune.lua" .. (#defaultDiffs > 0 and (": " .. table.concat(defaultDiffs, ", ")) or ""))

-- 2. Every F3 menu setting key must exist in tune.lua (except dev).
local tabs, rows = { Keys = true }, { menuPad = true, holdPad = true }
local missingTune = {}
for _, r in ipairs(gui.ROWS) do
  if r.section then
    tabs[r.section] = true
  else
    local id = r.key or r.call or (r.button and ("button." .. r.button))
    if id then rows[id] = r end
    if r.key and r.key ~= "dev" and lookup(tune, r.key) == nil then
      missingTune[#missingTune + 1] = r.key
    end
  end
end
for _, a in ipairs(keys.ACTIONS) do rows["keys." .. a.id] = a end
table.sort(missingTune)
check(#missingTune == 0, "every gui.lua key exists in tune.lua" .. (#missingTune > 0 and (": " .. table.concat(missingTune, ", ")) or ""))

-- 3. Every gui.lua M.DEPENDS entry must refer to an active row and valid parent key.
local badDeps = {}
for child, deps in pairs(gui.DEPENDS or {}) do
  if not rows[child] then badDeps[#badDeps + 1] = "orphan child " .. child end
  for _, dep in ipairs(deps) do
    if dep[1] ~= "dev" and lookup(tune, dep[1]) == nil then
      badDeps[#badDeps + 1] = child .. " -> missing " .. tostring(dep[1])
    end
  end
end
table.sort(badDeps)
check(#badDeps == 0, "gui.lua M.DEPENDS references only active rows and tune keys" .. (#badDeps > 0 and (": " .. table.concat(badDeps, ", ")) or ""))

-- 4. Every shipped translation must match gui.lua tabs and rows 1-to-1.
for _, code in ipairs({ "zh", "ja", "ko", "ru" }) do
  local L = dofile(dir .. "lang_" .. code .. ".lua")
  local missT, extraT, missR, extraR, badNames = {}, {}, {}, {}, {}
  for t in pairs(tabs) do if not (L.tabs and L.tabs[t]) then missT[#missT + 1] = t end end
  for t in pairs(L.tabs or {}) do if not tabs[t] then extraT[#extraT + 1] = t end end
  for id, r in pairs(rows) do
    local tr = L.rows and L.rows[id]
    if not tr then
      missR[#missR + 1] = id
    elseif type(r) == "table" and r.kind == "list" and r.values and type(tr.names) == "table" then
      for _, val in ipairs(r.values) do
        if tr.names[val] == nil then badNames[#badNames + 1] = id .. "." .. tostring(val) end
      end
    end
  end
  for id in pairs(L.rows or {}) do if not rows[id] then extraR[#extraR + 1] = id end end
  table.sort(missT); table.sort(extraT); table.sort(missR); table.sort(extraR); table.sort(badNames)
  check(#missT == 0 and #extraT == 0,
    string.format("lang_%s tabs match gui.lua (missing=%s extra=%s)", code, table.concat(missT, ","), table.concat(extraT, ",")))
  check(#missR == 0 and #extraR == 0 and #badNames == 0,
    string.format("lang_%s rows match gui.lua (missing=%d extra=%d badNames=%d%s%s)", code, #missR, #extraR, #badNames,
      #missR > 0 and (" miss=" .. table.concat(missR, ",")) or "",
      #extraR > 0 and (" extra=" .. table.concat(extraR, ",")) or ""))
end

print(fails == 0 and "PASS" or ("FAIL (" .. fails .. ")"))
