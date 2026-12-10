-- Focused unit & lifecycle simulation for Knockdown Ragdoll (knockdown.lua) and Camera Through Walls (camera_walls.lua).
local F = require("fake")
local print = F.say
local dir = "ue4ss/Mods/StellarBladeGore/Scripts/"

local fails = 0
local function check(ok, what)
  print((ok and "ok   " or "FAIL ") .. what)
  if not ok then fails = fails + 1 end
end

local function valid(o) return type(o) == "table" and not o._dead end
local function try(fn) local ok, a, b, c = pcall(fn); if ok then return a, b, c end return nil end
local logs = {}
local function log(s) logs[#logs + 1] = tostring(s) end
local function dist(a, b)
  if not (a and b) then return 9999 end
  local dx, dy, dz = (a.X or 0) - (b.X or 0), (a.Y or 0) - (b.Y or 0), (a.Z or 0) - (b.Z or 0)
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Fake clock
local fakeClock = 100.0
local origClock = os.clock
os.clock = function() return fakeClock end

-- Fake FName
_G.FName = function(s) return { _n = tostring(s), ToString = function(self) return self._n end } end
_G.FindAllOf = function() return {} end
_G.StaticFindObject = function() return nil end

-- 1. Test camera_walls.lua
do
  local tune = { cameraRagdollWalls = false }
  local goreCtx = { statics = function() return nil end }
  dofile(dir .. "camera_walls.lua")(goreCtx, valid, try, log, function() return tune end)

  local boom = {
    bDoCollisionTest = true,
    TargetArmLength = 350,
    GetAddress = function() return 0xB001 end,
    GetClass = function() return { GetFName = function() return FName("SpringArmComponent") end } end,
  }
  local pawn = {
    CameraBoom = boom,
    GetAddress = function() return 0xA001 end,
  }

  goreCtx.cameraWalls.tick(pawn, false)
  check(boom.bDoCollisionTest == true, "camera_walls leaves boom collision on while standing")

  goreCtx.cameraWalls.tick(pawn, true)
  check(boom.bDoCollisionTest == false, "camera_walls disables boom collision while ragdolled")

  -- Simulate game re-enabling mid-ragdoll
  boom.bDoCollisionTest = true
  goreCtx.cameraWalls.tick(pawn, true)
  check(boom.bDoCollisionTest == false, "camera_walls re-disables boom collision if game flips it back mid-ragdoll")

  -- Restore on ragdoll end
  goreCtx.cameraWalls.restore(pawn, "she got up")
  check(boom.bDoCollisionTest == true, "camera_walls restores boom collision on ragdoll end")

  -- Respect cameraRagdollWalls = true
  tune.cameraRagdollWalls = true
  goreCtx.cameraWalls.tick(pawn, true)
  check(boom.bDoCollisionTest == true, "camera_walls respects cameraRagdollWalls = true")
end

-- 2. Test knockdown.lua: quick ragdoll, stillness, buoyancy + water drag fix, invincibility, weapons
do
  local tune = dofile(dir .. "tune.lua")
  -- Enable features explicitly in this sim (shipped defaults are off)
  tune.kd.launchOn = true
  tune.kd.buoyancy = 1.5
  tune.kd.stillBody = true
  tune.kd.drag = true
  tune.kd.getupKeyOn = true
  local active = false
  local saved = {}
  local respawned = false
  local hold = { at = { X = 0, Y = 0, Z = 0 }, last = { X = 0, Y = 0, Z = 0 } }
  local sbsliceCmds = {}
  local stateLayers = { [4] = 0, [3] = 0, [27] = 0, [32] = 0 }
  local gore = {
    command = function(cmd)
      sbsliceCmds[#sbsliceCmds + 1] = cmd
      local _, idHex, on = cmd:match("^a(%x+),(%x+),(%d)$")
      if idHex then
        local id = tonumber(idHex, 16)
        local was = stateLayers[id] or 0
        local nxt = on == "1" and (was + 1) or math.max(0, was - 1)
        stateLayers[id] = nxt
        return string.format("ok state %d %d -> %d", id, was, nxt)
      end
      return "ok"
    end,
  }

  local laser = {
    bActiveLaser = true,
    bHitToCharacter = true,
    GetAddress = function() return 0x1001 end,
  }
  local waterVol = {
    bWaterVolume = true,
    Type = 2, -- SBWater_Dead
    GetAddress = function() return 0x2001 end,
    GetActorBounds = function(_, _, o, e)
      o.X, o.Y, o.Z = 0, 0, 0
      e.X, e.Y, e.Z = 500, 500, 200 -- waterline at Z = 200
    end,
  }

  local boneVelWrites = 0
  local lastBoneVel = nil
  local allVel = nil
  local inputDisabled = false
  local moveIgnored = false
  local pc = {
    SetIgnoreMoveInput = function(_, v) moveIgnored = v == true end,
    ResetIgnoreMoveInput = function() moveIgnored = false end,
    IsMoveInputIgnored = function() return moveIgnored end,
    IsInputKeyDown = function() return false end,
  }

  local swordComp = {
    SkeletalMesh = { _ok = true },
    loc = { X = 0, Y = 0, Z = 100 }, -- starts near hand
    parent = { _name = "EveMesh" },
    socket = "Weapon_R",
    RelativeLocation = { X = 0, Y = 0, Z = 0 },
    RelativeRotation = { Pitch = 0, Yaw = 0, Roll = 0 },
    RelativeScale3D = { X = 1, Y = 1, Z = 1 },
    reattachedTo = nil,
    GetFName = function() return FName("SwordComp") end,
    GetAttachParent = function(self) return self.parent end,
    GetAttachSocketName = function(self) return FName(self.socket) end,
    K2_GetComponentLocation = function(self) return self.loc end,
    K2_AttachToComponent = function(self, par, sock) self.parent = par; self.socket = sock:ToString(); self.reattachedTo = sock:ToString() end,
    K2_SetRelativeLocationAndRotation = function() end,
    SetRelativeScale3D = function() end,
  }

  local mesh = {
    GlobalAnimRateScale = 1.0,
    PhysicsVolume = nil,
    simulating = false,
    GetAddress = function() return 0x3001 end,
    GetNumBones = function() return 2 end,
    GetBoneName = function(_, i) return FName(i == 0 and "Bip001-Pelvis" or "Bip001-Head") end,
    IsSimulatingPhysics = function(self) return self.simulating end,
    SetAllBodiesSimulatePhysics = function(self, v) self.simulating = v end,
    SetSimulatePhysics = function(self, v) self.simulating = v end,
    SetAllPhysicsLinearVelocity = function(_, v) allVel = v end,
    SetPhysicsLinearVelocity = function(_, v) boneVelWrites = boneVelWrites + 1; lastBoneVel = v end,
    GetPhysicsLinearVelocity = function() return { X = 0, Y = 0, Z = -100 } end,
    WakeAllRigidBodies = function() end,
    GetSocketLocation = function(_, fn)
      local n = fn:ToString()
      if n == "Bip001-Head" then return { X = 0, Y = 0, Z = 170 } end
      if n == "Bip001-R-Hand" or n == "Bip001-L-Hand" then return { X = 0, Y = 0, Z = 100 } end
      return { X = 0, Y = 0, Z = 100 } -- submerged under waterline 200
    end,
    GetParentBone = function() return FName("None") end,
  }

  local pawn = {
    Mesh = mesh,
    bCanBeDamaged = true,
    RagdollInfo = { ImpulseLimitVelocity = 700 },
    CharacterMovement = { MovementMode = 1, IsFalling = function() return false end },
    MeshInfoList = {
      ForEach = function(_, cb)
        cb(0, { get = function() return { MeshSlot = 5, MeshComponent = swordComp } end })
      end,
    },
    GetAddress = function() return 0x4001 end,
    GetVelocity = function() return { X = 300, Y = 0, Z = 0 } end,
    GetController = function() return pc end,
    DisableInput = function() inputDisabled = true end,
    EnableInput = function() inputDisabled = false end,
    K2_GetActorLocation = function() return { X = 0, Y = 0, Z = 100 } end,
    K2_SetActorLocation = function() return true end,
  }

  local goreCtx = {
    lasers = { [1] = { obj = laser } },
    glass = { bar_pct = function() return 0.9 end },
    statics = function() return { GetPlayerController = function() return pc end } end,
  }
  local screen = {}

  local function sandbox_ragdoll(vel, fromKD, softLaunch)
    goreCtx.kdl.wpn_save(pawn, mesh)
    active = true
    saved.manual = true
    mesh.simulating = true
    if vel then goreCtx.kdl.apply(mesh, vel, pawn, softLaunch) end
  end
  local function sandbox_recover()
    active = false
    mesh.simulating = false
    goreCtx.kdl.on_end(pawn, mesh)
    goreCtx.kdl.wpn_back(pawn, mesh)
  end

  dofile(dir .. "knockdown.lua")({
    goreCtx = goreCtx, screen = screen, valid = valid, try = try, log = log,
    dist = dist, body_speed = function() return 10 end, PELVIS = FName("Bip001-Pelvis"), POLL_MS = 20,
    get_tune = function() return tune end,
    get_active = function() return active end,
    get_saved = function() return saved end,
    get_respawned = function() return respawned end,
    get_hold = function() return hold end,
    get_gore = function() return gore end,
    find_eve = function() return pawn end,
    sandbox_ragdoll = sandbox_ragdoll,
    sandbox_recover = sandbox_recover,
  })

  -- Learn weapon in hand while standing
  goreCtx.kdl.wpn_learn(pawn, mesh)
  check(goreCtx.kdl.wpnHand and goreCtx.kdl.wpnHand[5] and goreCtx.kdl.wpnHand[5].socket == "Weapon_R",
    "wpn_learn records sword in hand socket")

  -- Trigger quick ragdoll
  goreCtx.kd.quickRagdoll()
  check(active == true and goreCtx.kd.active() == true, "quickRagdoll activates living ragdoll")
  check(allVel and allVel.X == 300, "quickRagdoll preserves Eve's velocity")

  -- Stillness + input pin
  goreCtx.kdl.pin_tick(pawn, mesh)
  check(mesh.GlobalAnimRateScale == 0 and moveIgnored == true and inputDisabled == true,
    "pin_tick freezes animation clock and disables move/actor input")

  -- Water buoyancy (submerged under Z=200)
  mesh.PhysicsVolume = waterVol
  boneVelWrites = 0
  goreCtx.kdl.buoy_tick(pawn, mesh)
  check(goreCtx.kdl.wet == true and boneVelWrites > 0 and lastBoneVel and lastBoneVel.Z > 0,
    "buoy_tick lifts submerged bones when buoyancy = 1.5")

  -- Water drag fix (0.8.0-KD.1): buoyancy yields velocity writes while drag holds her
  boneVelWrites = 0
  goreCtx.kdl.drag = { bone = "Bip001-Pelvis", pawn = pawn, mesh = mesh }
  goreCtx.kdl.buoy_tick(pawn, mesh)
  check(goreCtx.kdl.wet == true and boneVelWrites == 0,
    "buoy_tick yields vertical velocity to active mouse drag in water")
  goreCtx.kdl.drag = nil

  -- 4-layer invincibility
  tune.kd.invincible = true
  goreCtx.kdl.inv_tick(pawn, mesh)
  check(pawn.bCanBeDamaged == false and stateLayers[4] == 1 and stateLayers[3] == 1 and stateLayers[27] == 1 and stateLayers[32] == 1,
    "inv_tick disables bCanBeDamaged and applies ESBActorState 4/3/27/32")
  check(laser.bActiveLaser == false and laser.bHitToCharacter == false and waterVol.Type == 0,
    "inv_tick disarms lasers and turns dead water into normal water")

  -- Simulate sword stuck at head during ragdoll, then trigger getup
  swordComp.loc = { X = 0, Y = 0, Z = 175 }
  swordComp.socket = "Hairpin_Socket"
  goreCtx.kd.quickGetup()
  fakeClock = fakeClock + 0.1
  goreCtx.kdl.tick(pawn, mesh)
  check(active == false and goreCtx.kd.active() == false, "quickGetup completes instant recovery")
  check(mesh.GlobalAnimRateScale == 1.0 and moveIgnored == false and inputDisabled == false,
    "pin_off restores animation clock and input on getup")
  check(swordComp.reattachedTo == "Weapon_R", "wpn_back restores sword to hand socket on getup")

  -- Getup grace holds invincibility briefly, then releases cleanly
  goreCtx.kdl.inv_tick(pawn, mesh)
  check(goreCtx.kdl.inv ~= nil and pawn.bCanBeDamaged == false, "getupGrace keeps invincibility active right after getup")
  fakeClock = fakeClock + 0.6
  goreCtx.kdl.inv_tick(pawn, mesh)
  check(goreCtx.kdl.inv == nil and pawn.bCanBeDamaged == true and stateLayers[4] == 0 and stateLayers[27] == 0,
    "inv_off clears all state layers and restores bCanBeDamaged after getupGrace")
  check(laser.bActiveLaser == true and laser.bHitToCharacter == true and waterVol.Type == 2,
    "inv_off restores lasers and dead water volume after getupGrace")
end

os.clock = origClock
print(fails == 0 and "PASS" or ("FAIL (" .. fails .. ")"))
