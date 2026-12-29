-- Raven Boss Challenge clash-failure bisection: early waist cut persists through generic death StartRagdoll
-- (no grabEnd), stays full ragdoll even with a 701 animated marker, skips duplicate death cry, and survives
-- a competing second death show briefly dropping physics at HP 0.
local F = require("fake")
local E = require("eve")
local pawn = E.make(F)
local print = F.say
local DIR = "ue4ss/Mods/StellarBladeGore/Scripts/"
local f = assert(io.open(DIR .. "settings.lua", "w"))
f:write([[
local s = dofile("ue4ss/Mods/StellarBladeGore/Scripts/settings.default.lua")
s.dev = true
s.gore.noSplits = true
s.gore.smash.enabled = false
s.active.animated = true
return s
]])
f:close()
F.sbslice.c = "ok verts=62882 mode=0 limb=7912 seam=138 vanished=0 unsunk=0 reweighted=3786 stuck=0 watched=114 far=23.5 sinks=100,85 new=2 sinkmoved=2 held=2 active=928/0 cyc=192/85/0 pieces=5"
F.sbslice.f = "ok photo shield 1"

local original_dofile, G = dofile, nil
dofile = function(path)
  local r = original_dofile(path)
  if path == DIR .. "gore.lua" then G = r end
  return r
end
local ok, err = pcall(dofile, DIR .. "main.lua")
dofile = original_dofile
if not ok then print("FAIL: main.lua didn't load: " .. tostring(err)); return end
F.fire("/Script/Engine.PlayerController:ClientRestart", F.param(nil))
F.run(16, pawn)

local fails = 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end
local function mark() return #F.log_lines() + 1 end

-- Track rebreak_cuts calls and montage stops.
local rebreaks, montageStops = 0, 0
local origRebreak = G.rebreak_cuts
G.rebreak_cuts = function(...)
  rebreaks = rebreaks + 1
  return origRebreak(...)
end
local activeMontage = nil
rawset(E.mesh, "GetAnimInstance", function()
  return F.obj("ABP_Eve", "AnimInstance", {
    GetCurrentActiveMontage = function() return activeMontage and F.obj(activeMontage, "AnimMontage") or nil end,
    Montage_Stop = function() montageStops = montageStops + 1; activeMontage = nil end,
  })
end)

-- 1. Early waist bisection (like Raven clash-failure kill: HP hits 0, Bip001-Spine1 cut opens immediately, NO grab).
E.s.hp = 0
F.run(0.1, pawn)
check(G.slice_bone(pawn, E.mesh, "Bip001-Spine1", E.bone("Bip001-Spine1"), "death") == true,
  "1: early waist bisection started at clash hit")
F.run(0.6, pawn) -- > 0.4 s elapsed since lethal hit, cut fully open
check(G.has_cut(E.mesh, "Bip001-Spine1") == true, "1: waist bisection is open before Boss Challenge death show")

-- 2. Boss Challenge starts generic death ragdoll (even with 701 animated marker, grabEnd == false).
rawset(pawn, "RagdollInfo", { ImpulseLimitVelocity = 701 })
local startAt = mark()
local rb0 = rebreaks
E.die(true)
F.run(0.25, pawn)

check(rebreaks > rb0, "2: on_start re-breaks open waist cut unconditionally (even without grabEnd)")
check(E.s.sim == true, "2: waist bisection stays full ragdoll despite 701 marker")
check(F.find("waist or head already cut, the ragdoll instead of an animated fall", startAt) ~= nil,
  "2: animated_death refused to turn physics off on bisected body")
check(F.find("voice: skipped %(her head or upper body is already gone%)", startAt) ~= nil,
  "2: duplicate death cry silenced when waist was already bisected")

-- 3. Competing second death show briefly drops physics (sim = false) at 0.3 s while Eve is still dead (HP = 0).
local dropAt = mark()
local rb1, ms1 = rebreaks, montageStops
E.s.sim = false
activeMontage = "P_Eve_Dead_Generic"
F.run(0.2, pawn)

check(E.s.sim == true, "3: physics re-engaged after competing death show dropped sim at HP 0")
check(montageStops > ms1, "3: competing death montage stopped")
check(rebreaks > rb1, "3: open waist cut re-broken after re-engaging ragdoll")
check(G.has_cut(E.mesh, "Bip001-Spine1") == true, "3: upper body stayed bisected (no premature gore.cleanup)")
check(F.find("ragdoll: physics dropped .* re%-engaged", dropAt) ~= nil, "3: re-engage logged")
check(F.find("ragdoll #%d+ end", dropAt) == nil, "3: did not prematurely end ragdoll #1")

-- 4. Real respawn (HP back to 1.0 + NotifyBP_ReInitActor) ends ragdoll and cleans up cleanly.
local respAt = mark()
E.respawn()
F.run(0.4, pawn)
check(E.s.sim == false and G.has_cut(E.mesh, "Bip001-Spine1") == false,
  "4: real respawn still ends ragdoll and restores body cleanly")
check(F.find("ragdoll #%d+ end", respAt) ~= nil, "4: real respawn ended ragdoll normally")

for _, e in ipairs(F.errors) do print("FAIL hook: " .. e); fails = fails + 1 end
local te = F.find("tick error")
if te then print("FAIL tick: " .. te); fails = fails + 1 end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
