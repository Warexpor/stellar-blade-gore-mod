-- Camp healing waits for ordinary movement. A reset can replace Eve before that happens.
local F = require("fake")
local E = require("eve")
local pawn = E.make(F)
local print = F.say
local DIR = "ue4ss/Mods/StellarBladeGore/Scripts/"
local f = assert(io.open(DIR .. "settings.lua", "w"))
f:write([[
local s = dofile("ue4ss/Mods/StellarBladeGore/Scripts/settings.default.lua")
s.dev = true
s.gore.lowArm.enabled = true
return s
]])
f:close()
F.sbslice.c = "ok verts=62882 mode=0 limb=7912 seam=138 vanished=0 unsunk=0 reweighted=3786 stuck=0 watched=114 far=23.5 sinks=100,85 new=2 sinkmoved=2 held=2 active=928/0 cyc=192/85/0 pieces=5"
F.sbslice.f = "ok photo shield 1"
local ASSET = F.obj("SK_CH_P_EVE_01", "SkeletalMesh")
rawset(E.mesh, "SkeletalMesh", ASSET)
local ok, err = pcall(dofile, DIR .. "main.lua")
if not ok then print("FAIL: main.lua didn't load: " .. tostring(err)); return end
F.fire("/Script/Engine.PlayerController:ClientRestart", F.param(nil))
F.run(16, pawn)

local fails = 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end
local function mark() return #F.log_lines() + 1 end

local at = mark()
E.s.hp = 0.3
F.run(0.5, pawn)
F.press("F8", "ALT")
F.run(3, pawn)
check(F.find("her right arm cut off", at) ~= nil, "Alt+F8: her right arm cut off")

-- She keeps the cut during the camp reset instead of starting a dissolve on the seated pawn.
local seq = F.obj("Interaction_Camp_Chair", "LevelSequence", {
  GetFullName = function() return "LevelSequence /Game/Sequence/Interaction_Camp_Chair.Interaction_Camp_Chair" end,
})
local player = F.obj("SequencePlayer", "LevelSequencePlayer", {
  IsPlaying = function() return true end,
  GetSequence = function() return seq end,
})
F.classes.LevelSequenceActor = { F.obj("Interaction_Camp_Chair_Actor", "LevelSequenceActor", { SequencePlayer = player }) }
local rest = mark()
E.s.mode = 0
F.run(6.5, pawn)
check(F.find("regrow: a camp rest", rest) == nil, "the cut stays while she is seated")

-- The rest reloaded the level before she stood up.
local c0 = #F.cmds
local old = pawn
pawn = E.make(F)
rawset(E.mesh, "SkeletalMesh", ASSET)
old.__dead, old.__freed = true, true
F.classes.LevelSequenceActor = {}
E.s.mode = 1
local r0 = mark()
F.run(9, pawn)
E.s.hp = 0.3
F.run(3, pawn)
check(F.find("new Eve .* the level reloaded", r0) ~= nil, "the new Eve adopted")
local z = false
for i = c0 + 1, #F.cmds do if F.cmds[i].s:sub(1, 1) == "Z" then z = true end end
check(not z, "camp recovery did not start a matrix animation")
check(F.find("level change with .* cut off her alive", r0) == nil, "the arm coming back isn't carried into the new level")
check(F.find("%(carried%)", r0) == nil, "nothing cut again on the new Eve")
F.press("F8", "ALT")
F.run(3, pawn)
local secondRest = mark()
F.classes.LevelSequenceActor = { F.obj("CampChair", "LevelSequenceActor", { SequencePlayer = player }) }
E.s.mode = 0
F.run(6.5, pawn)
check(not F.find("regrow: a camp rest", secondRest), "no mesh changes at a camp without a reload")
F.classes.LevelSequenceActor = {}
E.s.mode = 1
F.run(0.5, pawn)
check(not F.find("regrow: a camp rest", secondRest), "returning movement must stay stable")
F.run(1, pawn)
check(F.find("regrow: a camp rest", secondRest) and F.find("undid cut of", secondRest)
  and not F.find("dissolving back in over", secondRest), "walking restores the cut at once")
for _, e in ipairs(F.errors) do print("hook error: " .. e) end
local te = F.find("tick error")
if te then print("tick error in the log: " .. te) end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
