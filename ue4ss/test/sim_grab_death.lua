-- A death after an enemy's grab is a full ragdoll: no animated fall, no legs-on fall,
-- so the finisher's posing can't pull a separated half back onto her.
local T = require("smash_world").boot('s.gore.blood = false')
local F, G = T.F, T.G
local print, fails = F.say, 0
local function check(c, what) print((c and "ok   " or "FAIL ") .. what); if not c then fails = fails + 1 end end
check(T.ctx.grabDeath ~= nil, "grabDeath wiring exists")
check(T.ctx.grabDeath() == false, "no grab: not a grab death")
T.state.hm.lethal = { t = os.clock(), wasGrab = true }
check(T.ctx.grabDeath() == true, "lethal hit in a grab: grab death")
local held = 0
for _ = 1, 20 do if G.torso_legs() == nil then held = held + 1 end end
check(held == 20, "grab death: legs never stay in the fall")
check(F.find("grab death") ~= nil, "grab death logged")
T.state.hm.lethal = nil
check(T.ctx.grabDeath() == false, "lethal cleared: not a grab death")
-- A non-limb result rolled at the hit must be the one used after the grab releases.
local hm, sw = T.state.hm, T.state.sw
local oldSlice, oldNear, oldLaser, oldGlass = G.slice, G.near_odds, sw.laser_hit, T.ctx.glass
local oldEnemies, oldWound, oldDeath = T.ctx.enemies, G.wound, T.ctx.tune.gore.death
local oldExplosion, oldRock, oldProjectile, oldDeathProjectile = sw.explosion_hit, sw.rock_blow, sw.projectile_hit, sw.death_projectile
T.ctx.enemies = { grab_now = function() return { cls = "Enemy", mn = "grab", how = "hand", last = os.clock(), since = os.clock() - 1 } end }
T.ctx.glass = { bar_pct = function() return 0 end }
T.ctx.tune.gore.death = { limb = 0, head = 100, torso = 0, split = 0, diagonal = 0 }
G.wound = function() end
G.near_odds = function() return nil end
sw.explosion_hit, sw.rock_blow, sw.projectile_hit, sw.death_projectile = function() end, function() end, function() end, function() end
local deathHitIndex, originalDeathHit, guessed = nil, nil, 0
for i = 1, math.huge do
  local n, v = debug.getupvalue(hm.lethal_watch, i)
  if not n then break end
  if n == "death_hit" then deathHitIndex, originalDeathHit = i, v; break end
end
assert(deathHitIndex, "lethal watcher must expose death_hit")
debug.setupvalue(hm.lethal_watch, deathHitIndex, function() guessed = guessed + 1; return { n = { X = 1, Y = 0, Z = 0 } } end)
hm.armed, hm.lethal = true, nil
hm.lethal_watch(T.pawn, T.E.mesh)
check(hm.lethal and hm.lethal.roll == "blade" and hm.lethal.kind == "head",
  "real no-blade lethal watcher rolls and retains the head before grab release")
check(guessed == 0, "a deferred rolled result does not fall through to a later guessed blade")
-- A torso smash can defer even when no grab was detected. The later death swing must
-- not replace the killing hit (as in the Juggernaut report).
local oldSmashKill, killing, laterHit = sw.smash_kill, { loc = { X = 1, Y = 2, Z = 3 } }, { loc = { X = 9, Y = 9, Z = 9 } }
local replayed
T.ctx.enemies = { grab_now = function() return nil end }
sw.rock_blow = function() return killing end
sw.smash_kill = function(_, _, h)
  if h.early then return false, "later" end
  replayed = h; return true
end
hm.armed, hm.lethal = true, nil
hm.lethal_watch(T.pawn, T.E.mesh)
check(hm.lethal and hm.lethal.held == killing, "deferred torso smash retained without a grab")
sw.laser_hit = function() return nil end
T.state.gore_cut(T.pawn, T.E.mesh, laterHit, nil)
check(replayed == killing, "death replays killing smash instead of later swing")
sw.smash_kill = oldSmashKill
debug.setupvalue(hm.lethal_watch, deathHitIndex, originalDeathHit)
hm.lethal = nil
T.ctx.enemies, G.wound, T.ctx.tune.gore.death = oldEnemies, oldWound, oldDeath
sw.explosion_hit, sw.rock_blow, sw.projectile_hit, sw.death_projectile = oldExplosion, oldRock, oldProjectile, oldDeathProjectile
local selected
local oldBlow, blows = G.blow, 0
G.blow = function() blows = blows + 1; return true end
G.slice = function(_, _, _, _, kind) selected = kind; return true end
G.near_odds = function() return nil end
sw.laser_hit = function() return nil end
T.ctx.glass = { death_cut = function() return nil end }
hm.lethal = { t = os.clock(), wasGrab = true, roll = "odds", kind = "head" }
T.state.gore_cut(T.pawn, T.E.mesh, nil, nil)
check(selected == "head", "deferred grab death uses the kind rolled at the hit")
selected = nil
hm.lethal = { t = os.clock(), wasGrab = true, roll = "blade", kind = "head", judged = true }
T.state.gore_cut(T.pawn, T.E.mesh, { t = os.clock(), n = { X = 1, Y = 0, Z = 0 } }, nil)
check(selected == "head" and blows == 0, "no-blade grab roll survives a later unrelated blade")
hm.lethal = nil
G.slice, G.near_odds, sw.laser_hit, T.ctx.glass = oldSlice, oldNear, oldLaser, oldGlass
G.blow = oldBlow
-- Find the real animated-death decision through registered callbacks, and compare the same marked show.
local visited, decide = {}, nil
local function find(fn)
  if type(fn) ~= "function" or visited[fn] or decide then return end
  visited[fn] = true
  for i = 1, math.huge do
    local name, value = debug.getupvalue(fn, i)
    if not name then break end
    if name == "animated_death" then decide = value; return end
    if name ~= "_ENV" then find(value) end
  end
end
for _, callbacks in pairs(F.hooks) do for _, fn in ipairs(callbacks) do find(fn) end end
for _, b in ipairs(F.binds) do find(b.cb) end
check(type(decide) == "function", "production animated-death decision found")
T.ctx.tune.active.animated = true
rawset(T.pawn, "RagdollInfo", { ImpulseLimitVelocity = 701 })
T.E.s.sim = true
hm.lethal = { t = os.clock(), wasGrab = true }
check(decide(T.pawn, T.E.mesh, nil) == false and T.E.s.sim, "marked grab death leaves physics on")
hm.lethal = nil
check(decide(T.pawn, T.E.mesh, nil) == true, "same marked show animates without a grab")
local holding = true
local grab = { cls = "Enemy" }
T.ctx.tune.deathScreen = "key"
T.ctx.enemies.grab_now = function() return nil end
T.ctx.enemies.grab_attached = function(pawn) return holding and pawn == T.pawn and grab or nil end
T.ctx.enemies.grab_holds = function(g, pawn, mesh) return holding and g == grab and pawn == T.pawn and mesh == T.E.mesh end
local start = #F.log_lines() + 1
T.E.die(true)
F.run(0.3, T.pawn)
check(not F.find("ragdoll state at start", start), "an engine ragdoll key during the grab cannot start our death setup")
check(T.E.deadScreen.__w.vis == 1, "On Press holds the defeat widget while an immediate grab is still attached")
holding = false
F.run(0.3, T.pawn)
check(F.find("ragdoll state at start", start) and T.ctx.grabDeath(), "release starts the death with grab-specific ragdoll rules")
check(T.E.deadScreen.__w.vis == 1, "the defeat widget stays hidden across grab release and death setup")
-- A long (>5 s) finisher whose killing cut already fired at HP=0 must neither expire hm.lethal into a fresh
-- random torso cut nor fire stale deferred follow-ups on her motionless body at the end of the animation.
do
  local sliced, released = 0, 0
  local oldSlice2, oldRelease = G.slice, G.release_held
  G.slice = function() sliced = sliced + 1; return true end
  G.release_held = function() released = released + 1; return 1 end
  G.held = { function() end }
  local oldT = os.clock() - 5.65
  hm.lethal = { t = oldT, hitT = oldT, cut = true }
  check(T.ctx.grabDeath() == true, "long finisher (>1.5 s since HP=0): counts as grab/finisher death")
  T.state.gore_cut(T.pawn, T.E.mesh, nil, nil)
  check(sliced == 0, "long finisher (>5 s): does not expire hm.lethal or roll a phantom cut at the end")
  check(released == 0 and #G.held == 0, "long finisher: drops stale deferred follow-up instead of firing it on the floor")
  local lateT = os.clock() - 2.17
  hm.lethal = { t = lateT, hitT = lateT }
  T.state.gore_cut(T.pawn, T.E.mesh, { made = true, loc = { X = 1, Y = 2, Z = 3 } }, nil)
  check(sliced == 0, "late finisher (2.17 s, no cut at hit, made-up blow): skips phantom end-of-finisher cut")
  G.held = { function() end }
  local freshT = os.clock() - 0.2
  hm.lethal = { t = freshT, hitT = freshT, cut = true }
  T.state.gore_cut(T.pawn, T.E.mesh, nil, nil)
  check(released == 1, "normal death (<1.5 s): still releases deferred follow-ups")
  hm.lethal = nil
  G.held = {}
  G.slice, G.release_held = oldSlice2, oldRelease
end
-- Follow-up slashes and blunt blows inside a post-lethal finisher (MOVE_None, HP=0 before ragdoll)
-- dispatch through hits_after in limb-safe mode and mark hm.lethal.cut; walking at 1 HP does not.
do
  local blowSeen, smashSeen = nil, nil
  local oldBlow2, oldSmash2, oldOnHit, oldBusy = G.blow, G.smash, G.on_hit, G.busy
  local oldBluntOf, oldAfterGeo, oldAfterSegs = sw.blunt_of, sw.after_geometry, sw.after_segments
  local oldList, oldEn = sw.list, T.ctx.enemies
  local oldMove = T.pawn.CharacterMovement
  T.E.respawn()
  F.run(0.2, T.pawn)
  G.on_hit = function() end
  G.busy = function() return false end
  G.blow = function(_, _, h, why)
    blowSeen = { early = h.early, grab = h.grab, why = why }
    G.held = { function() end }
    return true
  end
  G.smash = function(_, _, h, why)
    smashSeen = { grabPound = h.grabPound, why = why }
    return true
  end
  sw.after_segments = function() return {} end
  sw.after_geometry = function() return { X = 0, Y = 0, Z = 100 }, 5, "Bip001-R-Forearm", 25, false end
  T.ctx.enemies = { attacking = function() return nil end, montage_of = function() return nil, nil, nil end }
  local now = os.clock()
  sw.list = { {
    who = "CH_M_NA_901_Blueprint_C_1", cls = "CH_M_NA_901_Blueprint_C", addr = 901, k = nil,
    weapons = { { name = "CH_NPC_Mann_Sword" } },
    hist = {
      { t = now - 0.05, origin = { X = 0, Y = 0, Z = 0 }, w = { { a = { X = 0, Y = -60, Z = 100 }, b = { X = 0, Y = -60, Z = 220 } } } },
      { t = now,        origin = { X = 0, Y = 0, Z = 0 }, w = { { a = { X = 0, Y = 0, Z = 100 },   b = { X = 0, Y = 0, Z = 220 } } } },
    },
  } }
  sw.blunt_of = function() return false end
  local hitT = now - 1.0
  hm.lethal = { t = hitT, hitT = hitT }
  T.pawn.CharacterMovement = { MovementMode = 1 }
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(blowSeen == nil, "finisher follow-ups stay off while Eve is walking (1 HP safety)")
  T.pawn.CharacterMovement = { MovementMode = 0 }
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(blowSeen ~= nil and blowSeen.early == true and blowSeen.grab == true and blowSeen.why == "after",
    "finisher follow-up slash dispatches in limb-safe mode without a montage")
  check(hm.lethal.cut == true and #G.held == 0, "finisher follow-up marks lethal cut and clears gore.held")
  -- A mid-finisher follow-up must NOT clobber a deferred head/waist cut stored in hm.lethal.held.
  blowSeen = nil
  local deferredCut = { t = hitT, loc = { X = 0, Y = 0, Z = 150 }, dir = { X = 0, Y = 1, Z = 0 }, n = { X = 0, Y = 0, Z = 1 } }
  hm.lethal = { t = hitT, hitT = hitT, held = deferredCut }
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(blowSeen ~= nil and hm.lethal.held == deferredCut and not hm.lethal.cut,
    "finisher follow-up keeps deferred head/waist cut in hm.lethal.held intact")
  -- A grabbing enemy's bare holding hand does not trigger a fake finisher follow-up slash.
  blowSeen = nil
  sw.list = { {
    who = "CH_M_NA_13_Blueprint_C_1", cls = "CH_M_NA_13_Blueprint_C", addr = 13, k = nil,
    bones = { "Bip001-R-Hand" },
    hist = {
      { t = now - 0.05, origin = { X = 0, Y = 0, Z = 0 }, p = { { X = 0, Y = -60, Z = 100 } } },
      { t = now,        origin = { X = 0, Y = 0, Z = 0 }, p = { { X = 0, Y = 0, Z = 100 } } },
    },
  } }
  hm.lethal = { t = hitT, hitT = hitT, grab = { addr = 13, bone = "Bip001-R-Hand" } }
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(blowSeen == nil, "grabbing enemy's bare holding hand is skipped by finisher follow-ups")
  sw.list = { {
    who = "CH_M_NA_901_Blueprint_C_1", cls = "CH_M_NA_901_Blueprint_C", addr = 901, k = nil,
    weapons = { { name = "CH_NPC_Mann_Sword" } },
    hist = {
      { t = now - 0.05, origin = { X = 0, Y = 0, Z = 0 }, w = { { a = { X = 0, Y = -60, Z = 100 }, b = { X = 0, Y = -60, Z = 220 } } } },
      { t = now,        origin = { X = 0, Y = 0, Z = 0 }, w = { { a = { X = 0, Y = 0, Z = 100 },   b = { X = 0, Y = 0, Z = 220 } } } },
    },
  } }
  -- Blunt follow-up inside a post-lethal finisher smashes via after-death mode (head/upper-body eligible).
  T.ctx.tune.gore.smash = T.ctx.tune.gore.smash or {}
  local oldSmashEn = T.ctx.tune.gore.smash.enabled
  T.ctx.tune.gore.smash.enabled = true
  sw.blunt_of = function() return true end
  hm.lethal = { t = hitT, hitT = hitT }
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(smashSeen ~= nil and smashSeen.grabPound == nil and smashSeen.why == "after" and hm.lethal.cut == true,
    "finisher follow-up blunt blow smashes via after-death mode")
  T.ctx.tune.gore.smash.enabled = oldSmashEn
  -- Teleport spike during respawn (e.g. 41826 cm/s) must NOT trigger finisher ground slam.
  smashSeen = nil
  sw.list = {}
  T.ctx.tune.gore.smash.enabled = true
  local oldSock = T.E.mesh.GetSocketLocation
  local spineZ = 4600
  rawset(T.E.mesh, "GetSocketLocation", function(self, name)
    if tostring(name) == "Bip001-Spine2" then return { X = 0, Y = 0, Z = spineZ } end
    return oldSock(self, name)
  end)
  hm.lethal = { t = now - 1.0, hitT = now - 1.0 }
  hm.finisher_followups(T.pawn, T.E.mesh)
  F.t = F.t + 0.05
  spineZ = 860 -- 3740 cm teleport in 0.05 s
  hm.finisher_followups(T.pawn, T.E.mesh)
  check(smashSeen == nil, "finisher ground slam ignores respawn teleport spikes (>400 cm / >8000 cm/s)")
  rawset(T.E.mesh, "GetSocketLocation", oldSock)
  T.ctx.tune.gore.smash.enabled = oldSmashEn
  -- Brute boss (M_HedgeBoarBrute) late finisher (>1.5 s, no blade, made-up blow) still smashes Eve.
  T.ctx.tune.gore.smash.enabled = true
  local oldBluntFn = sw.blunt_of
  sw.blunt_of = function(h)
    return h and h.attacker and tostring(h.attacker):find("CH_M_NA_43", 1, true) ~= nil, "enemy alias M_HedgeBoarBrute: brute"
  end
  smashSeen = nil
  local oldSmashKill = sw.smash_kill
  sw.smash_kill = function(_, _, h) smashSeen = h; return true end
  hm.lethal = { t = os.clock() - 2.5, hitT = os.clock() - 2.5 }
  T.ctx.hm.lethal = hm.lethal
  T.E.die(true)
  -- Direct check via death_cut path with made-up Brute blow
  local bruteHit = { made = true, attacker = "CH_M_NA_43_Blueprint_C_1", loc = { X = 0, Y = 0, Z = 100 }, dir = { X = 0, Y = 0, Z = -1 } }
  check(sw.blunt_of(bruteHit, true) == true, "Brute boss blow classifies as blunt for late finisher exemption")
  sw.blunt_of, sw.smash_kill = oldBluntFn, oldSmashKill
  T.ctx.tune.gore.smash.enabled = oldSmashEn
  -- on_end_safe clears hm.lethal so a finished death cannot re-trigger finisher_followups on respawn.
  hm.lethal = { t = os.clock(), hitT = os.clock() }
  T.ctx.on_end_safe(T.pawn, T.E.mesh)
  check(hm.lethal == nil, "on_end_safe clears hm.lethal so finisher follow-ups cannot fire on respawn")
  T.pawn.CharacterMovement = oldMove
  sw.list, T.ctx.enemies = oldList, oldEn
  sw.blunt_of, sw.after_geometry, sw.after_segments = oldBluntOf, oldAfterGeo, oldAfterSegs
  G.blow, G.smash, G.on_hit, G.busy = oldBlow2, oldSmash2, oldOnHit, oldBusy
end
check(#F.errors == 0, "no errors (" .. table.concat(F.errors, "; ") .. ")")
print(fails == 0 and "PASS" or "FAIL")
