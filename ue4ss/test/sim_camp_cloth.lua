-- CNS NvCloth outfit (e.g. Lily's Wardrobe) camp restoration: suspend cloth before x / SetPhysicsAsset,
-- restore after cleanup, and defer settled-piece copy destruction via ExecuteWithDelay.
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
s.gore.lowArm.settledCopy = true
return s
]])
f:close()
F.sbslice.c = "ok verts=62882 mode=0 limb=7912 seam=138 vanished=0 unsunk=0 reweighted=3786 stuck=0 watched=114 far=23.5 sinks=100,85 new=2 sinkmoved=2 held=2 active=928/0 cyc=192/85/0 pieces=5"
F.sbslice.f = "ok photo shield 1"

-- Provide ExecuteWithDelay (matching real UE4SS) to verify deferred settled-piece copy destruction.
local delayed = {}
ExecuteWithDelay = function(ms, fn)
  delayed[#delayed + 1] = { at = F.t + (ms or 0) / 1000, fn = fn }
end
local function flush_delayed()
  local q = delayed
  delayed = {}
  for _, item in ipairs(q) do item.fn() end
end

local function cloth_asset(name, count)
  return F.obj(name, "SkeletalMesh", { MeshClothingAssets = { GetArrayNum = function() return count end } })
end

-- Lily's Wardrobe CNS-style setup: body mesh + separate NvCloth coat component in MeshInfoList.
local pa = F.obj("PA_Lily", "PhysicsAsset")
rawset(E.mesh, "SkeletalMesh", cloth_asset("CH_P_EVE_LilyBody_CNS", 1))
rawset(E.mesh, "ClothBlendWeight", 1.0)
rawset(E.mesh, "bDisableClothSimulation", false)
rawset(E.mesh, "GetPhysicsAsset", function() return pa end)

local coat = F.obj("LilyCoat_CNS", "SkeletalMeshComponent", {
  SkeletalMesh = cloth_asset("SK_LilyCoat_CNS", 1),
  ClothBlendWeight = 0.85,
  bDisableClothSimulation = false,
})
pawn.MeshInfoList = {
  ForEach = function(_, cb)
    cb(1, { get = function() return { MeshSlot = 2, MeshComponent = coat } end })
  end,
}

local bodyClothAtReset, coatClothAtReset = nil, nil
rawset(E.mesh, "SetPhysicsAsset", function(self, newPa, force)
  if force then
    bodyClothAtReset = self.bDisableClothSimulation
    coatClothAtReset = coat.bDisableClothSimulation
  end
end)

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

-- 1. Cut arm alive on CNS cloth outfit: NvCloth simulation suspended while cut is active.
local at = mark()
E.s.hp = 0.3
F.run(0.5, pawn)
F.press("F8", "ALT")
F.run(3.0, pawn)
check(F.find("her right arm cut off", at) ~= nil, "1: arm cut on CNS cloth outfit")
check(E.mesh.bDisableClothSimulation == true and E.mesh.ClothBlendWeight == 0,
  "1: non-Bayonetta NvCloth body suspends cloth simulation during cut")
check(F.find("piece settled: 1 piece%(s%) onto a copy", at) ~= nil, "1: settled arm copy created")
local copy = E.added[#E.added]

-- 2. Camp chair rest + stand up restores arm cleanly without live NvCloth during SetPhysicsAsset
--    and defers settled-piece copy destruction via ExecuteWithDelay.
local seq = F.obj("Interaction_Camp_Chair", "LevelSequence", {
  GetFullName = function() return "LevelSequence /Game/Sequence/Interaction_Camp_Chair.Interaction_Camp_Chair" end,
})
local player = F.obj("SequencePlayer", "LevelSequencePlayer", {
  IsPlaying = function() return true end,
  GetSequence = function() return seq end,
})
F.classes.LevelSequenceActor = { F.obj("CampChairActor", "LevelSequenceActor", { SequencePlayer = player }) }
E.s.mode = 0
F.run(6.0, pawn)
F.classes.LevelSequenceActor = {}
E.s.mode = 1
local restAt = mark()
F.run(1.5, pawn)

check(F.find("regrow: a camp rest", restAt) ~= nil and F.find("undid cut of", restAt) ~= nil,
  "2: camp rest restored arm after standing up")
check(bodyClothAtReset == true, "2: body NvCloth simulation was suspended before SetPhysicsAsset(pa, true)")
check(coatClothAtReset == true, "2: CNS MeshInfoList coat NvCloth simulation was suspended before SetPhysicsAsset(pa, true)")
check(E.mesh.bDisableClothSimulation == false and E.mesh.ClothBlendWeight == 1.0,
  "2: body NvCloth simulation and blend weight restored after cleanup")
check(coat.bDisableClothSimulation == false and coat.ClothBlendWeight == 0.85,
  "2: CNS coat NvCloth simulation and blend weight restored after cleanup")
check(copy and copy.hidden == true and not copy.__dead and #delayed > 0,
  "2: settled piece copy hidden/detached and queued for deferred destruction instead of same-tick destroy")
flush_delayed()
check(copy and copy.__dead == true, "2: deferred callback destroys settled piece copy on next frame")

for _, e in ipairs(F.errors) do print("FAIL hook: " .. e); fails = fails + 1 end
local te = F.find("tick error")
if te then print("FAIL tick: " .. te); fails = fails + 1 end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
