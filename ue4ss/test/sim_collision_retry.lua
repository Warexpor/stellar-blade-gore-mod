-- Cloth reset and photo collision recovery must survive transient native lifetime bridge failures
-- without stranding meshes in QueryOnly or restoring pre-ragdoll collision over an active ragdoll.
local F = require("fake")
local E = require("eve")
local print = F.say
local fails = 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end

local pawn = E.make(F)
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
local screen = assert(tick and findup(tick, "screen"), "screen")
local goreCtx = assert(tick and findup(tick, "goreCtx"), "goreCtx")
local gore = assert(goreCtx.gore, "gore")
gore.tick(pawn)
F.step(1 / 60, pawn)
gore.tick(pawn)
assert(gore.native_ready(), "native liveness needs the simulated helper")
local origAsk = goreCtx.alive_ask

-- 1. If the bridge is unavailable during stage 2 of cloth reset, meshes are NOT switched to QueryOnly.
local mesh = E.mesh
local SMC = "/Script/Engine.SkeletalMeshComponent"
rawset(F.objects[SMC], "__path", SMC)
rawset(mesh, "__isa", { [SMC] = true })
rawset(pawn, "RootComponent", F.obj("Root", "CapsuleComponent", {
  AttachChildren = { ForEach = function(_, fn) fn(1, { get = function() return mesh end }) end },
}))
local coll = 3
rawset(mesh, "GetCollisionEnabled", function() return coll end)
rawset(mesh, "SetCollisionEnabled", function(_, v) coll = v end)
local bridgeOk = false
goreCtx.alive_ask = function(list)
  if not bridgeOk then return nil end
  return origAsk(list)
end
screen.cloth = { at = os.clock() - 10, i = 1, why = "bridge down" }
screen.cloth_tick(pawn)
check(coll == 3 and screen.clothColl == nil, "cloth stage 2 leaves collision untouched when bridge fails")

-- 2. Stage 2 succeeds with bridge up, then stage 3 restore hits a transient bridge failure and retries cleanly.
bridgeOk = true
screen.cloth = { at = os.clock() - 10, i = 1, why = "bridge up" }
screen.cloth_tick(pawn)
check(coll == 1 and screen.clothColl ~= nil, "cloth stage 2 switches to QueryOnly when bridge indexes guards")
bridgeOk = false
screen.cloth.at = os.clock() - 10
screen.cloth_tick(pawn)
check(coll == 1 and screen.clothColl and screen.clothColl.pending, "transient bridge failure retains cloth collision snapshot")
bridgeOk = true
screen.cloth_tick(pawn)
check(coll == 3 and screen.clothColl == nil, "subsequent tick retries and restores cloth collision")

-- 3. Ragdoll takeover (cloth_give_back) drops the snapshot on bridge failure instead of restoring over the ragdoll later.
screen.cloth = { at = os.clock() - 10, i = 1, why = "ragdoll takeover" }
screen.cloth_tick(pawn)
check(coll == 1 and screen.clothColl ~= nil, "cloth switched to QueryOnly before ragdoll takeover")
bridgeOk = false
screen.cloth_give_back()
check(screen.clothColl == nil and screen.cloth == nil, "ragdoll takeover drops failed cloth restore rather than scheduling late restore")
coll = 3

-- 4. Photo collision snapshot skipped when bridge fails at save, and retried cleanly when bridge fails at restore.
bridgeOk = false
screen.photo_coll_save(pawn)
check(screen.photoColl == nil, "photo save drops unindexed snapshot when bridge fails")

bridgeOk = true
screen.photo_coll_save(pawn)
check(screen.photoColl ~= nil, "photo save retains indexed snapshot when bridge succeeds")
coll = 1
bridgeOk = false
screen.photo_coll_restore()
check(coll == 1 and screen.photoColl and screen.photoColl.pending, "transient bridge failure retains photo collision snapshot")
bridgeOk = true
screen.photo_coll_tick()
check(coll == 3 and screen.photoColl == nil, "photo_coll_tick retries and restores photo collision")

-- 5. Bounded retry cap: repeated failures give up cleanly instead of spinning forever.
screen.photo_coll_save(pawn)
coll = 1
bridgeOk = false
for _ = 1, 10 do screen.photo_coll_restore() end
check(screen.photoColl == nil, "photo collision restore gives up after bounded retry cap")

goreCtx.alive_ask = origAsk
print(fails == 0 and "PASS" or ("FAIL (" .. fails .. ")"))
