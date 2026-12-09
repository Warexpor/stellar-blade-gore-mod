local F = require("fake")
local fluid = dofile("ue4ss/Mods/StellarBladeGore/Scripts/death_fluid.lua")
local function v(x, y, z) return { X = x, Y = y, Z = z } end
local positions = {
  ["Bip001-Pelvis"] = v(0, 0, 15),
  ["Bip001-Spine"] = v(15, 0, 17),
  ["Bip001-Spine1"] = v(20, 0, 15), ["Bip001-Spine2"] = v(30, 0, 15),
  ["Bip001-L-Clavicle"] = v(30, 8, 15), ["Bip001-R-Clavicle"] = v(30, -8, 15),
  ["Bip001-L-Thigh"] = v(0, 8, 14), ["Bip001-R-Thigh"] = v(0, -8, 14),
  ["Bip001-L-Calf"] = v(-25, 8, 10), ["Bip001-R-Calf"] = v(-25, -8, 10),
}
local mesh = F.obj("Eve", "SkeletalMeshComponent", { GetSocketLocation = function(_, bone) return positions[tostring(bone)] end })
local actors = {}
local gs = F.obj("GameplayStatics", "GameplayStatics", {
  BeginDeferredActorSpawnFromClass = function(_, _, _, transform)
    local actor = F.obj("Fluid", "StaticMeshActor")
    actor.origin = transform.Translation
    actors[#actors + 1] = actor
    actor.AddComponentByClass = function()
      return F.obj("FluidMesh", "ProceduralMeshComponent", {
        CreateMeshSection_LinearColor = function(_, _, verts, tris, normals, uvs, _, _, _, colors)
          assert(#verts > 20 and #tris > 20)
          actor.drawn = true
          actor.lastVerts = verts
          actor.lastColors = colors
        end,
        UpdateMeshSection_LinearColor = function(_, _, verts, normals, uvs, _, _, _, colors)
          actor.lastVerts = verts
          actor.lastColors = colors
        end,
      })
    end
    actor.K2_SetActorLocation = function(_, loc)
      actor.origin = loc
      actor.moved = (actor.moved or 0) + 1
      return true
    end
    actor.K2_DestroyActor = function() actor.__dead = true end
    return actor
  end,
  FinishSpawningActor = function(_, actor) return actor end,
})
local config = { enabled = false, still = 0.5, delay = 1, spray = 1, lactation = { enabled = false, delay = 1 } }
local function try(fn) local ok, a = pcall(fn); if ok then return a end end
local function valid(o) return o and o:IsValid() end
local function alive(h) return h and not h.obj.__freed and valid(h.obj) end
fluid.init({
  try = try, valid = valid, log = function() end,
  keep = function(o) return { obj = o } end, held = alive,
  alive_ask = function(list)
    for _, item in ipairs(list) do item.alive = alive(item) end
    return true
  end,
  tune = { gore = { enabled = false, deathFluid = config } },
  gore = {
    native_ready = function() return true end,
    guarded_asset = function(path)
      if path:find("GameplayStatics", 1, true) then return gs end
      return F.obj(path, "Asset")
    end,
    pool_trace = function(_, from, target)
      if from.Z >= 0 and target.Z <= 0 then return true, v(from.X, from.Y, 0), v(0, 0, 1) end
      return false
    end,
  },
})
local function run(seconds, dead)
  for _ = 1, seconds * 10 do
    F.t = F.t + 0.1
    fluid.tick({}, mesh, dead)
  end
end
run(2, true)
assert(#actors == 0, "disabled effect never spawns")
config.enabled = true
run(2, false)
assert(#actors == 0, "effect never runs while alive")
run(3, true)
assert(#actors == 2 and actors[1].drawn and actors[2].drawn, "stream and puddle draw their own meshes")
assert(actors[1].origin.Z > 14, "the hip source is on the front of a face-up body")
-- Parabolic arc: landing puddle is offset horizontally from the hip source, not a straight vertical column
local dx = actors[2].origin.X - actors[1].origin.X
local dy = actors[2].origin.Y - actors[1].origin.Y
assert(math.sqrt(dx * dx + dy * dy) > 4, "incontinence stream arcs horizontally instead of dropping in a straight column")
-- Smooth puddle rim: 48 angular segments and outer ring tapers alpha to 0
assert(fluid.PUDDLE_N == 48, "puddle uses smooth 48-segment rim")
assert(actors[2].lastVerts and #actors[2].lastVerts == 1 + 4 * 48, "puddle has center + 4 smooth rings")
assert(actors[2].lastColors and actors[2].lastColors[#actors[2].lastColors].A == 0, "puddle outer skirt feathers alpha to 0")
actors[2].__freed = true
run(1, false)
assert(actors[1].__dead and #F.errors == 0, "recovery removes the live actor and skips the freed one")
-- Crawl + incontinence: moving Eve forward while streaming keeps the stream moving with her and trails puddles
config.spray = 1.5
run(2.1, true)
local crawlStream = actors[3]
assert(crawlStream and crawlStream.drawn, "crawl test stream started")
local crawlStartX = crawlStream.origin.X
local beforeTrail = #actors
local firstPuddleX = actors[beforeTrail].origin.X
for step = 1, 15 do
  for _, pos in pairs(positions) do pos.X = pos.X + 4 end
  F.t = F.t + 0.1
  fluid.tick({}, mesh, true)
end
assert((crawlStream.moved or 0) > 0, "stream actor moves with Eve as she crawls")
assert(crawlStream.origin.X > crawlStartX + 40, "stream actor actually tracks Eve's forward crawl position")
assert(#actors > beforeTrail, "crawling drops overlapping trail puddles along her path")
assert(actors[#actors].origin.X > firstPuddleX + 20, "trail puddles advance forward with Eve's crawl")
run(1, false)
for i = 3, #actors do assert(actors[i].__dead, "recovery clears crawl stream and all trail puddles") end
-- Reset positions for remaining checks
for _, pos in pairs(positions) do pos.X = pos.X - 60 end
config.spray = 0
local beforeZero = #actors
run(3, true)
assert(#actors == beforeZero + 1 and actors[#actors].drawn, "zero duration draws just the puddle")
local zeroActor = actors[#actors]
fluid.forget()
assert(not zeroActor.__dead, "world change discards references without touching old objects")
-- Dual nipple lactation (left and right breasts, laterally offset from sternum center)
config.enabled, config.lactation.enabled = false, true
config.lactation.spray = 1
local beforeLac = #actors
run(3, true)
assert(#actors == beforeLac + 4, "lactation spawns left and right nipple streams and puddles")
-- Both sides exist (left and right breasts); verify both Y sides emit laterally from the nipples
local hasNegY, hasPosY = false, false
for i = beforeLac + 1, #actors do
  assert(actors[i].drawn, "lactation actor drew its mesh")
  if actors[i].origin.Y < -5 then hasNegY = true end
  if actors[i].origin.Y > 5 then hasPosY = true end
end
assert(hasNegY and hasPosY, "lactation emits from both left and right nipple areas, not sternum center")
-- Breast bone targeting (Dm-L-Breast / Dm-R-Breast)
positions["Dm-L-Breast"] = v(28, 9, 21)
positions["Dm-R-Breast"] = v(28, -9, 21)
run(1, false)
local beforeBoneLac = #actors
run(3, true)
assert(#actors == beforeBoneLac + 4, "lactation with breast bones spawns both sides")
local boneNegY, bonePosY = false, false
for i = beforeBoneLac + 1, #actors do
  if actors[i].origin.Y < -5 then boneNegY = true end
  if actors[i].origin.Y > 5 then bonePosY = true end
end
assert(boneNegY and bonePosY, "breast-bone lactation targets both left and right nipples")
config.enabled = true
local beforeBoth = #actors
run(2, true)
assert(#actors > beforeBoth and actors[#actors].drawn, "both fluid effects can coexist")
config.lactation.enabled = false
run(1, true)
assert(actors[beforeBoneLac + 1].__dead and not actors[#actors].__dead, "disabling chest seepage clears only its own actors")
run(1, false)
assert(actors[#actors].__dead, "recovery clears the remaining pool")
F.say("PASS")
