-- Pre-unload override release (Great Desert -> Xion elevator with a severed arm) and single-enemy unload release.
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
local ASSET = F.obj("SK_CH_P_EVE_01", "SkeletalMesh")
rawset(E.mesh, "SkeletalMesh", ASSET)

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
local function has_cmd(from, pat)
  for i = from, #F.cmds do
    if F.cmds[i].s:match(pat) then return F.cmds[i].s end
  end
end

local EVE_ENDPLAY = "/Game/Art/Character/PC/CH_P_EVE_01/Blueprints/CH_P_EVE_01_Blueprint.CH_P_EVE_01_Blueprint_C:ReceiveEndPlay"
local ACTOR_ENDPLAY = "/Script/Engine.Actor:ReceiveEndPlay"
local PRELOAD_MAP = "/Script/SB.SBGameInstance:PreLoadMap"

-- 1. Cut right arm alive and let settled piece copy spawn, then trigger Eve's ReceiveEndPlay before map teardown.
local at = mark()
E.s.hp = 0.25
F.run(0.5, pawn)
F.press("F8", "ALT")
F.run(3.0, pawn)
check(F.find("her right arm cut off", at) ~= nil, "1: right arm cut off alive")
check(F.find("piece settled: 1 piece%(s%) onto a copy", at) ~= nil, "1: settled arm copy created")
check(G.has_any_overrides() == true, "1: active overrides reported before unload")

local meshAddr = E.mesh:GetAddress()
local copy = E.added[#E.added]
local copyAddr = copy:GetAddress()
local c0 = #F.cmds
local u0 = mark()

F.fire(EVE_ENDPLAY, F.param(pawn), F.param(3)) -- EEndPlayReason::LevelTransition
local relMesh = has_cmd(c0 + 1, string.format("^x%x,0,1$", meshAddr))
local relCopy = has_cmd(c0 + 1, string.format("^x%x,0,1$", copyAddr))
local relSinks = has_cmd(c0 + 1, "^r$")
check(relMesh ~= nil, "1: Eve mesh override released before teardown (" .. tostring(relMesh) .. ")")
check(relCopy ~= nil, "1: settled piece copy override released before teardown (" .. tostring(relCopy) .. ")")
check(relSinks ~= nil, "1: shared mesh asset sinks restored before teardown")
check(G.has_any_overrides() == false, "1: overrides cleared after pre-unload")
check(F.find("pre%-unload %(Eve:ReceiveEndPlay%): saved Bip001%-R%-UpperArm to carry", u0) ~= nil,
  "1: severed arm saved to carry before overrides cleared")

-- Duplicate Actor:ReceiveEndPlay after Eve:ReceiveEndPlay must be a fast no-op.
local cDup = #F.cmds
F.fire(ACTOR_ENDPLAY, F.param(pawn), F.param(3))
check(#F.cmds == cDup, "1: duplicate Actor:ReceiveEndPlay is a zero-command no-op")

-- Simulate the actual Xion map load: free old world, spawn new Eve, verify arm carries quietly with zero errors.
local oldPawn = pawn
F.free_world({ ASSET })
oldPawn.__dead, oldPawn.__freed = true, true
pawn = E.make(F)
rawset(E.mesh, "SkeletalMesh", ASSET)
E.s.hp = 0.25
local r0 = mark()
F.run(9, pawn)
check(F.find("new Eve .* the level reloaded", r0) ~= nil, "1: new Xion Eve adopted after unload")
check(F.find("level change with Bip001%-R%-UpperArm cut off her alive", r0) ~= nil, "1: arm carried into Xion")
check(F.find("carried %(level change%): Bip001%-R%-UpperArm cut again", r0) ~= nil, "1: arm quietly recut on new Eve")

-- 2. Single cut enemy unloading via Actor:ReceiveEndPlay releases ONLY that enemy's override, keeping Eve's cut intact.
local enemyActor = F.obj("Enemy_01", "SBCharacter")
local enemyMesh = F.obj("EnemyMesh_01", "SkeletalMeshComponent", {
  SkeletalMesh = F.obj("SK_Enemy_01", "SkeletalMesh"),
  GetBoneIndex = E.mesh.GetBoneIndex,
  GetSocketLocation = E.mesh.GetSocketLocation,
  GetSocketTransform = E.mesh.GetSocketTransform,
  GetBoneName = E.mesh.GetBoneName,
  GetParentBone = E.mesh.GetParentBone,
  GetNumBones = E.mesh.GetNumBones,
  K2_GetComponentLocation = E.mesh.K2_GetComponentLocation,
})
enemyActor.Mesh = enemyMesh
local eOwner = enemyActor:GetAddress()
G.enemy_cut(eOwner, enemyActor, enemyMesh, { loc = E.bone("Bip001-L-UpperArm") }, "limb")
F.run(1.5, pawn)
check(G.enemy_cuts(eOwner) > 0, "2: enemy cut recorded alongside Eve's carried arm")
local cE0 = #F.cmds
local eLog = mark()
F.fire(ACTOR_ENDPLAY, F.param(enemyActor), F.param(0))
local relEnemy = has_cmd(cE0 + 1, string.format("^x%x,0,1$", enemyMesh:GetAddress()))
check(relEnemy ~= nil, "2: enemy unload released enemy skin-weight override (" .. tostring(relEnemy) .. ")")
check(G.enemy_cuts(eOwner) == 0, "2: enemy cuts cleaned up")
check(G.has_cut(E.mesh, "Bip001-R-UpperArm") == true, "2: Eve's own cut stayed intact when enemy unloaded")

-- 3. PreLoadMap hook also releases overrides cleanly when ReceiveEndPlay has not fired yet.
local cP0 = #F.cmds
F.fire(PRELOAD_MAP, F.param(nil), F.param("/Game/Map/Xion"))
check(has_cmd(cP0 + 1, string.format("^x%x,0,1$", E.mesh:GetAddress())) ~= nil, "3: PreLoadMap releases Eve override")
check(G.has_any_overrides() == false, "3: PreLoadMap leaves zero active overrides")

for _, e in ipairs(F.errors) do print("FAIL hook: " .. e); fails = fails + 1 end
local te = F.find("tick error")
if te then print("FAIL tick: " .. te); fails = fails + 1 end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
