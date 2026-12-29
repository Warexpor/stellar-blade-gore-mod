-- Animated Death Falls OFF (active.animated = false) with deathScreen = "key":
-- 1) Enemy-hit vanilla death montage taken over quickly (montage stopped, full ragdoll).
-- 2) Enemy-hit death with HUD CurrentState == 1 (Dead) taken over after grace.
-- 3) HUD CurrentState == 2 (DeadRespawn) never triggers takeover.
-- 4) Pressing R (WB_Common_btn_2_Event_0) while active == false suppresses late takeover.
-- 5) Stuck black camera fade after alive walking recovery is cleared cleanly.
local F = require("fake")
local E = require("eve")
local pawn = E.make(F)
local print = F.say
local DIR = "ue4ss/Mods/StellarBladeGore/Scripts/"
local f = assert(io.open(DIR .. "settings.lua", "w"))
f:write([[
local s = dofile("ue4ss/Mods/StellarBladeGore/Scripts/settings.default.lua")
s.active.animated = false
s.deathScreen = "key"
s.gore.death = { limb = 100, head = 0, torso = 0, split = 0, moreLimbs = 0 }
s.gore.smash.enabled = false
return s
]])
f:close()
F.sbslice.c = "ok verts=62882 mode=0 limb=7912 seam=138 vanished=0 unsunk=0 reweighted=3786 stuck=0 watched=114 far=23.5 sinks=100,85 new=2 sinkmoved=2 held=2 active=928/0 cyc=192/85/0 pieces=5"
F.sbslice.f = "ok photo shield 1"

local fade = { bEnableFading = false, FadeAmount = 0, stopped = 0, manualCalls = 0 }
local pcm = F.obj("PlayerCameraManager_0", "PlayerCameraManager", {
  StopCameraFade = function(self) self.bEnableFading = false; self.FadeAmount = 0; fade.stopped = fade.stopped + 1 end,
  SetManualCameraFade = function(self, amt) self.FadeAmount = amt; self.bEnableFading = amt > 0; fade.manualCalls = fade.manualCalls + 1 end,
})
local pcmMt = getmetatable(pcm)
local origIdx = pcmMt.__index
setmetatable(pcm, {
  __index = function(t, k)
    if k == "bEnableFading" then return fade.bEnableFading end
    if k == "FadeAmount" then return fade.FadeAmount end
    return origIdx(t, k)
  end,
  __newindex = function(_, k, v)
    if k == "bEnableFading" then fade.bEnableFading = v
    elseif k == "FadeAmount" then fade.FadeAmount = v
    else rawset(pcm, k, v) end
  end,
})
local gs = F.obj("Default__GameplayStatics", "GameplayStatics", {
  GetPlayerCameraManager = function() return pcm end,
})
F.objects["/Script/Engine.Default__GameplayStatics"] = gs

local activeMontage, montageStops = nil, 0
rawset(E.mesh, "GetAnimInstance", function()
  return F.obj("ABP_Eve", "AnimInstance", {
    GetCurrentActiveMontage = function() return activeMontage and F.obj(activeMontage, "AnimMontage") or nil end,
    Montage_Stop = function() montageStops = montageStops + 1; activeMontage = nil end,
  })
end)

local ok, err = pcall(dofile, DIR .. "main.lua")
if not ok then print("FAIL: main.lua didn't load: " .. tostring(err)); return end
F.fire("/Script/Engine.PlayerController:ClientRestart", F.param(nil))
F.run(24, pawn) -- ensure all 7 death screen hooks (1/s) are registered

local fails = 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end
local function mark() return #F.log_lines() + 1 end
local function hit_eve(fx)
  local p = E.bone("Bip001-Spine2")
  rawset(E.mesh, "PhysicalHitForceVector", { X = fx or -350, Y = 0, Z = 0 })
  rawset(E.mesh, "PhysicalHitForceLocation", { X = p.X + 8, Y = p.Y, Z = p.Z })
  rawset(E.mesh, "PhysicalHitForceTargetBone", F.fname("Bip001-Spine2"))
end
local REFRESH_FN = "/Game/Art/UI/Widget/HUD/WB_MainHUD_Dead.WB_MainHUD_Dead_C:RefreshState"
local BTN2_FN = "/Game/Art/UI/Widget/HUD/WB_MainHUD_Dead.WB_MainHUD_Dead_C:WB_Common_btn_2_Event_0"

-- 1. Enemy-hit vanilla death montage (P_Eve_Dead2) with active.animated = false: taken over fast and montage stopped.
local at = mark()
local ms0 = montageStops
hit_eve(-350)
F.run(0.1, pawn)
activeMontage = "P_Eve_Dead2"
E.s.hp = 0
F.run(0.4, pawn)
check(E.s.sim == true and F.find("death: taken over", at) ~= nil,
  "1: vanilla death montage taken over quickly when Animated Death Falls is off")
check(montageStops > ms0, "1: vanilla death montage stopped on takeover")
E.respawn()
F.run(2.5, pawn)

-- 2. Enemy-hit death (lt.at set) with no montage, HUD CurrentState == 1 (Dead): taken over after 0.35 s grace.
at = mark()
activeMontage = nil
hit_eve(-420)
F.run(0.1, pawn)
E.s.hp = 0
local deadW = F.obj("WB_MainHUD_Dead_State", "WB_MainHUD_Dead_C", { CurrentState = 1 })
F.fire(REFRESH_FN, F.param(deadW))
F.run(0.55, pawn)
check(E.s.sim == true and F.find("death: taken over", at) ~= nil,
  "2: enemy-hit death confirmed via HUD CurrentState == 1 (Dead)")
E.respawn()
F.run(2.5, pawn)

-- 3. HUD CurrentState == 2 (DeadRespawn) alone must NEVER trigger takeover.
at = mark()
hit_eve(-480)
F.run(0.1, pawn)
E.s.hp = 0
local respawnW = F.obj("WB_MainHUD_Dead_Respawn", "WB_MainHUD_Dead_C", { CurrentState = 2 })
F.fire(REFRESH_FN, F.param(respawnW))
F.run(0.8, pawn)
check(E.s.sim == false and F.find("death: taken over", at) == nil,
  "3: HUD CurrentState == 2 (DeadRespawn) does not trigger late takeover")
E.s.hp = 1.0
F.run(0.3, pawn)

-- 4. Pressing R (WB_Common_btn_2_Event_0) while active == false suppresses any late takeover.
at = mark()
hit_eve(-520)
F.run(0.1, pawn)
E.s.hp = 0
F.run(0.15, pawn)
F.fire(BTN2_FN, F.param(deadW))
F.fire(REFRESH_FN, F.param(deadW)) -- even if Dead state arrives right after R press
F.run(0.7, pawn)
check(E.s.sim == false and F.find("death: taken over", at) == nil,
  "4: pressing R while inactive suppresses late takeover")
check(F.find("skipped takeover .* death screen button was already pressed", at) ~= nil,
  "4: skipped takeover logged cleanly")
E.s.hp = 1.0
F.run(0.3, pawn)

-- 5. Stuck black camera fade after alive walking recovery is rescued; never triggers while MOVE_None.
at = mark()
E.s.hp = 0
E.die(true)
F.run(0.4, pawn)
E.respawn()
fade.bEnableFading, fade.FadeAmount, fade.stopped = true, 1.0, 0
E.s.mode = 0 -- cutscene / MOVE_None: must NOT clear fade
F.run(4.0, pawn)
check(fade.stopped == 0 and fade.bEnableFading == true,
  "5: camera fade is left alone while MovementMode == 0 (cutscene)")
E.s.mode = 1 -- walking alive with HP 1.0 and no death screen
F.run(2.2, pawn)
check(fade.stopped > 0 and fade.bEnableFading == false and fade.FadeAmount == 0,
  "5: stuck black camera fade cleared once Eve is walking alive after recovery")
check(F.find("recovery: cleared stuck black camera fade", at) ~= nil, "5: fade rescue logged")

for _, e in ipairs(F.errors) do print("FAIL hook: " .. e); fails = fails + 1 end
local te = F.find("tick error")
if te then print("FAIL tick: " .. te); fails = fails + 1 end
check(not te and #F.errors == 0, "no errors")
print(fails == 0 and "PASS" or "FAIL")
