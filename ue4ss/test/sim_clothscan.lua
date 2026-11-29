-- screen.sim_bodies (the cloth reset's hair scan): each bone's first Bip001 ancestor is resolved once per mesh
-- asset instead of walking the parent chain on every reset (tens of engine reads on a respawn's tick, playtest).
-- Simulating state is still asked every time; the same bones come out.
local F = require("fake")
local E = require("eve")
local print = F.say
local fails = 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end
local pawn = E.make(F)

local parentCalls = 0
local sim = { H1 = true, H2 = true, ["Bip001-Head"] = false }
local pa = F.obj("TestPhys", "PhysicsAsset", {
  SkeletalBodySetups = { ForEach = function(_, fn)
    for _, b in ipairs({ "Bip001-Head", "Bip001-Pelvis", "H1", "H2" }) do
      fn(nil, { get = function() return F.obj("BodySetup_" .. b, "BodySetup", { BoneName = F.fname(b) }) end })
    end
  end },
})
local mesh = F.obj("TestMesh", "SkeletalMeshComponent", {
  GetPhysicsAsset = function() return pa end,
  IsSimulatingPhysics = function(_, b) return sim[b and b:ToString()] == true end,
  GetParentBone = function(_, b)
    parentCalls = parentCalls + 1
    local n = b:ToString()
    if n == "H1" then return F.fname("Bip001-Head") end
    if n == "H2" then return F.fname("H1") end
    return F.fname("None")
  end,
})

local ok, err = pcall(dofile, "ue4ss/Mods/StellarBladeGore/Scripts/main.lua")
if not ok then print("FAIL: main.lua didn't load: " .. tostring(err)); return end
F.fire("/Script/Engine.PlayerController:ClientRestart", F.param(nil))
F.run(2, pawn)
local function findup(fn, want, seen)
  seen = seen or {}
  if type(fn) ~= "function" or seen[fn] then return nil end
  seen[fn] = true
  for i = 1, 200 do
    local n, v = debug.getupvalue(fn, i)
    if not n then break end
    if n == want then return v end
    if n ~= "_ENV" and type(v) == "function" then
      local x = findup(v, want, seen)
      if x then return x end
    end
  end
end
local tick = F.hooks["/Game/Art/Character/PC/CH_P_EVE_01/Blueprints/CH_P_EVE_01_Blueprint.CH_P_EVE_01_Blueprint_C:ReceiveTick"]
tick = tick and tick[1] or nil
local screen = assert(tick and findup(tick, "screen"), "screen context")
local function names(list)
  local out = {}
  for _, b in ipairs(list) do out[#out + 1] = b end
  table.sort(out)
  return table.concat(out, ",")
end
local first = screen.sim_bodies(mesh)
check(names(first) == "H1,H2" and parentCalls > 0, "hair under a still head resolves (" .. names(first) .. ", " .. parentCalls .. " parent reads)")
local scanned = parentCalls
local second = screen.sim_bodies(mesh)
check(names(second) == names(first) and parentCalls == scanned, "the next reset reuses the ancestors (no new parent reads)")
sim["Bip001-Head"] = true
local third = screen.sim_bodies(mesh)
check(names(third) == "" and parentCalls == scanned, "simulating state is still asked live (head simulating holds both)")
sim["Bip001-Head"] = false
local mesh2 = F.obj("TestMesh2", "SkeletalMeshComponent", {
  GetPhysicsAsset = function() return pa end,
  IsSimulatingPhysics = function(_, b) return sim[b and b:ToString()] == true end,
  GetParentBone = function(_, b)
    parentCalls = parentCalls + 1
    local n = b:ToString()
    if n == "H1" then return F.fname("Bip001-Head") end
    if n == "H2" then return F.fname("H1") end
    return F.fname("None")
  end,
})
screen.sim_bodies(mesh2)
check(parentCalls > scanned, "a new mesh resolves its own ancestors")
-- The collision restore already owns its guarded component list; walking attachments here is unused.
local walk, restore = screen.cloth_meshes, screen.cloth_restore
local walks, restores = 0, 0
screen.cloth_meshes = function(p) walks = walks + 1; return walk(p) end
screen.cloth_restore = function() restores = restores + 1; return 0 end
screen.cloth = { at = os.clock() - 10, i = 2, why = "restore regression" }
screen.cloth_tick(pawn)
check(restores == 1 and screen.cloth == nil, "due collision restore still runs and completes the reset")
check(walks == 0, "collision-only restore performs no unused attachment walk")
screen.cloth_meshes, screen.cloth_restore, screen.autoF8 = walk, restore, nil
-- A pending recovery must neither scan sequences every tick nor reset dynamics while a cut is off.
local gore = assert(findup(screen.auto_f8, "get_gore"))()
local cut_parts, scene = gore.cut_parts, screen.cloth_scene
local scans = 0
gore.cut_parts = function() return { "Bip001-L-UpperArm" } end
screen.cloth_scene = function(_, sequences) if sequences then scans = scans + 1 end; return false end
screen.cloth, screen.autoF8 = nil, os.clock() - 1
screen.auto_f8(pawn)
check(scans == 0 and screen.autoF8 > os.clock(), "piece off backs automatic recovery off before sequence scan")
screen.cloth = { at = os.clock() - 10, i = 1, why = "pending reset" }
screen.cloth_tick(pawn)
check(screen.cloth and screen.cloth.i == 1 and scans == 0, "pending cloth reset waits while piece is off")
gore.cut_parts, screen.cloth_scene = cut_parts, scene
screen.cloth, screen.autoF8 = nil, nil
gore.tick(pawn)
F.step(1 / 60, pawn)
gore.tick(pawn)
assert(gore.native_ready(), "native liveness needs the simulated helper")

local function cloth_asset(name, count)
  return F.obj(name, "SkeletalMesh", { MeshClothingAssets = { GetArrayNum = function() return count end } })
end
local skirt = F.obj("ModdedSkirt", "SkeletalMeshComponent", {
  SkeletalMesh = cloth_asset("SkirtAsset", 1), ClothBlendWeight = 0.75,
})
local rigid = F.obj("RigidMesh", "SkeletalMeshComponent", {
  SkeletalMesh = cloth_asset("RigidAsset", 0), ClothBlendWeight = 1,
})
gore.skin_cut_cloth(rigid)
check(rigid.ClothBlendWeight == 1, "mesh without cloth stays unchanged")
gore.skin_cut_cloth(skirt)
gore.skin_cut_cloth(skirt)
check(skirt.ClothBlendWeight == 0, "cloth on a previously unknown outfit switches to skinned weights")
skirt.SkeletalMesh = cloth_asset("ReplacementSkirt", 1)
gore.swapped(skirt)
check(skirt.ClothBlendWeight == 0.75, "outfit replacement restores the original weight once")
gore.skin_cut_cloth(skirt)
gore.cleanup(pawn, E.mesh)
check(skirt.ClothBlendWeight == 0.75, "recovery restores cloth on the current outfit")
gore.skin_cut_cloth(skirt)
skirt.__freed = true
F.run(0.1, pawn)
gore.cleanup(pawn, E.mesh)
check(skirt.ClothBlendWeight == 0, "recovery skips freed clothing components")
local bayonetta = F.obj("BayonettaMesh", "SkeletalMeshComponent", {
  SkeletalMesh = cloth_asset("CH_P_EVE_Bayonetta_02", 1), ClothBlendWeight = 0.8, bDisableClothSimulation = false,
})
gore.protect_death_cloth(bayonetta)
gore.protect_death_cloth(bayonetta)
check(bayonetta.ClothBlendWeight == 0 and bayonetta.bDisableClothSimulation,
  "Bayonetta cloth is suspended before death physics touches it")
gore.cleanup(pawn, E.mesh)
check(bayonetta.ClothBlendWeight == 0.8 and bayonetta.bDisableClothSimulation == false,
  "recovery restores Bayonetta's original cloth simulation")

for _, e in ipairs(F.errors) do print("hook error: " .. e) end
local te = F.find("tick error")
if te then print("tick error in the log: " .. te) end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
