-- Stellar Blade Gore Mod settings. Edit and save, then restart the game or open the F3 menu in game to re-read it.
-- (settings.default.lua is what ships: the mod copies it to settings.lua on its first start, and reads settings.lua.
-- Edit settings.lua; an update replaces only the default.)
-- Anything here overrides the same key in tune.lua (the full list of knobs, for tinkering).
return {
  gore = {
    enabled = true,            -- false: disables cuts and their blood effects
    uncutPool = false,         -- blood pool under Eve's ragdoll when cuts are off
    deathFluid = { enabled = false, lactation = { enabled = false } }, -- Independent after-death fluid effects.
    death = {                  -- relative odds of what her death does when the blow doesn't decide it
      limb = 42,               --   an arm or leg off
      head = 25,               --   beheaded
      torso = 15,              --   cut in half at the waist
      split = 18,              --   cut in half top to bottom (when the blow doesn't decide; a blade down her length splits too)
      moreLimbs = 0.35,        --   chance a limb cut takes another limb too (and a third, at the same chance again)
    },
    noSplits = true,           -- true: she is never split top to bottom, by any blow, roll or hit after death (the
                               -- lengthwise hits choose a neck or waist cut by hit position)
    --[[ 0.9.0 experimental procedural anatomy & slicer (commented out for 0.8.2):
    procedural = {             -- experimental: procedural exact-plane cuts & BodyParts3D 3D anatomical cross-sections
      enabled = false,         --   false by default; enable here or in F3 -> Gore to try the 0.9.0 procedural engine
      style = "organic",       --   "organic" (human organs/bones), "androeidos" (dark-alloy biomech), "simple" (plain flesh)
      resolution = 256,        --   cross-section texture size: 256, 384 or 512
      headSplits = true,       --   allow skull/face/hair splits at any angle
      diagonalSplits = true,   --   allow arbitrary diagonal and vertical splits across Eve and enemies
    },
    ]]
    followUpCuts = true,       -- one swing cuts everything it went through (both arms and her body); false: one cut
                               -- a swing, her body when it went through it (a laser trap still cuts along its beam)
    bladeFollow = 0.85,        -- share of deaths with a tracked blade where the blade alone decides the cut; the rest
                               -- roll the odds above (1: always the blade, mostly waist cuts and splits)
    oddsNear = {
      enabled = true,          -- the odds above follow where the blow landed: a part far from the hit isn't rolled
                               -- (a waist swing never beheads). Odds whose only kind is far from it still roll it
      floor = 0,               -- share of its odds a part far from the hit keeps (0-1; 1: the odds as they are)
    },
    torsoLegs = {
      enabled = true,          -- a cut across her waist sometimes leaves her legs playing her fall while the upper
                               -- body flies off (more often from a level swing; false: all of her ragdolls)
    },
    afterHits = {
      enabled = true,          -- enemies swinging at her body after she died cut it again
    },
    smash = {
      enabled = true,          -- blunt killing blows smash the part hit
      fullBody = true,         -- broad, centred impacts can smash the full body; narrow/unknown hits stay local
      fullBodyChance = 0.5,    -- maximum full-body chance, reduced by estimated impact coverage
                               -- (a simultaneous volley adds 0.1 per extra impact, up to +0.3; an explicit 0 stays never)
      overrideTargets = false, -- optional weighted choice of local smash type instead of hit-based type
      targetWeights = { limb = 1, head = 1, torso = 1 }, -- relative weights; all 0 falls back to hit targeting
      always = false,          -- every death smashes, regardless of the blow (to try it out)
      finisherSlams = true,    -- grab finishers slamming her into the ground after HP=0 smash her body (or head if waist-cut)
    },
    laserCut = true,           -- a laser trap death cuts along the beam, everything it went through (false: the odds)
    asyncLoad = true,          -- the cuts' effects, materials and sounds loaded ahead by the game's async loader
    bluntRagdoll = false,      -- a blunt killing blow (a hammer, a fist, a stomp) cuts nothing: a plain ragdoll death
                               -- (blades still cut)
    lowArm = {
      enabled = false,         -- a hit that leaves her HP under a quarter cuts an arm off; she fights on without
                               -- it (returns after she gets up from a camp rest, or at her next life)
      settledCopy = false,     -- experimental: move the settled arm to a separate mesh
      side = "hit",            -- which arm: "hit" the one on the side the blow landed on, "left", "right" or
                               -- "either" (one at random each time)
      below = 0.25,            -- the share of her HP (0-1) a hit has to leave her under for it to come off
      noHealGun = true,        -- while the left one is off: no heal items, no gun (both need her left hand)
      notice = true,           -- and trying either shows the game's "Cannot use right now." with its sound
      noSword = true,          -- while the right one is off: no sword (gun and heals still work)
      healBack = false,        -- it also grows back once her HP is back at healAt (0.9), however she healed
      healAt = 0.9,
      effect = true,           -- what comes back at a camp rest dissolves back in (false: back at once, no effect)
    },
    throw = 250,               -- cm/s a cut-off piece flies off with (0: it just drops)
    headRagdoll = false,       -- a beheading during her animated fall always makes her a full ragdoll (false: the
    headRagdollChance = 0.6,   --   share of beheadings that do, 0-1; the rest play the fall on headless)
    legRagdoll = true,         -- a leg cut does too
    armRagdoll = false,        -- an arm cut does too (false: she falls on, the arm drops)
    armRagdollChance = 0.4,    --   with it off: the share of arm cuts that ragdoll her anyway (0-1)
    voice = {
      enabled = true,          -- her own death cry (false: the game's death voice only)
      -- sounds = { "vo_eve_die_01", "vo_eve_die_fall_01" },  -- which recordings (default: vo_eve_die_01-05); names
      --   under Sound/Dialogue/ActionVoice/Eve, or full paths of another mod's SoundWaves / SoundCues
    },
    deathFace = {
      enabled = true,          -- a dead face on her as she dies, eyes closing (false: the game's own, gone 1 s in)
    },
  },
  stains = {
    enabled = false,           -- experimental, F3 → Blood: the game's own blood layer on her skin only
    splash = { enabled = true }, -- enemy hits/cuts within 10 m splash blood onto her skin
    heal = { enabled = true }, -- healing gradually clears blood
    wash = { enabled = true }, -- swimming gradually washes it off
    rest = true,               -- resting at a camp cleans her; a new life starts clean
    fade = 0,                  -- minutes to fade by itself (0: never)
  },
  convulse = {
    enabled = true,            -- after her death her face winces, gasps and twitches for a while, fading out (beheaded
                               -- or split down her length: none of it)
    face = true,               --   her face moving (false: it stays as the death face left it)
    voice = {
      enabled = true,          --   quiet breaths and moans along (false: silent)
      volume = 1.0,            --   how loud, times the default (0.5: half)
    },
    armSwing = {
      enabled = true,          --   with deathMoves: her arms lifting and dropping now and then (false: only the
    },                         --   struggle moves them)
    neck = {
      enabled = true,          --   her neck straining and twitching: her head trying to lift or turn, shaking, and
                               --   dropping back, sharp jerks after (false: her head lies still)
    },
    body = false,              --   her torso and legs convulsing too on any ragdoll death, even with nothing cut off
  },
  deathMoves = true,           -- her body moving after a ragdoll death. Maimed (a limb off, or cut across the waist),
                               -- she struggles on the floor over her last seconds: a hand on the stump or going out
                               -- to it, trying to sit up or crawl; her arms swing in her last movements too
                               -- (false: she lies still, her face and breathing alone moving)
  struggle = {
    strength = 1.0,            --   how hard she moves in it, times the default
    length = 1.0,              --   how long it lasts, times the default (5-8 s)
    rise = {
      alone = 0.5,             --   share of ragdoll deaths with nothing cut off that still try to sit up (0: none)
    },
  },
  cameraStill = true,          -- after her death you turn the camera round her, mouse or right stick, fly it with
                               -- WASD, Q/E (down/up), Shift (faster) or the left stick and triggers, and zoom it with
                               -- the mouse wheel or the D-pad (up in, down out), till the death screen (false: the
                               -- game's own camera, which jerks after her body)
  cameraMouse = 3,             --   mouse speed
  cameraStick = 150,           --   right stick speed, degrees a second
  cameraInvertY = false,       --   reverse vertical mouse and right-stick movement
  cameraBody = true,           --   it follows her body closely, up and down too, till you fly it (false: it only
                               --   slides after her on the level, cameraTrack)
  cameraFlyAfter = 1.5,        --   seconds into her death before WASD / Q/E (or the left stick and triggers) fly it;
                               --   the first press after that lets go of her body
  cameraBodyBone = "upper",    --   which part it follows: "upper" (her upper body) or "pelvis"
  cameraBodyKey = false,       --   the follow-point hotkey (C) switches it between the two at once, mid-death too
                                --   (false: the key does nothing; F3 → Camera turns it on)
  cameraTrack = 2.5,           --   (cameraBody off) how closely it slides after her body, on the level, till you fly it (0: it stays put)
  cameraMove = 400,            --   flying speed, cm a second
  deathSlowmo = {
    enabled = true,           -- slow motion on her death: the game runs slower for a few seconds so the damage
                              --   reads, then time goes back well before the death screen
    speed = 0.15,             --   game speed while it lasts, any fraction of full speed
    duration = 2.5,           --   real seconds it lasts, no upper limit
    easeOut = 1.2,            --   seconds gliding back to full speed after (0: back at once)
  },
  manualSlowmo = {
    enabled = false,          -- the Slow Motion key (Y): the death slow motion's speed on demand, till the key again
  },
  active = {
    animated = true,           -- light deaths play her own fall animation and only the cut pieces fall by physics
                               -- (heavy hits, explosions, falls, waist cuts and splits are ragdolls anyway, and every
                               -- death with gore.enabled false); false:
                               -- every death a full ragdoll
    fallRagdoll = true,        -- a fall damage death is a ragdoll (false: her animated fall, when it is one)
    push = 1.0,                -- how hard the killing blow throws her body, times the default (0: no push of ours)
    stiffness = 1.0,           -- how stiff her ragdoll is: 0 limp as a sack, 1 as made, 2-3 she keeps her shape as
                               -- she falls and lies (a stiffer, more held-together body)
    jiggle = {
      enabled = true,          -- her breasts sway on a spring of their own in the ragdoll (false: they
    },                         -- ride her chest locked, as ever)
    weaponCut = {
      enabled = true,          -- her sword breaks: cut in two where the killing blade crosses it, and always by a
    },                         -- killing blow through her guard (false: it always falls whole)
  },
  deathScreen = "delay",       -- when the death screen comes up: "game" at once, as the game does; "delay" 8 s into
                               -- the death; "key" only when you press Shift+F4. Shift+F4 also shows it early, and
                               -- hides it again once it is up (she stays down till you press it again)
  reviveAt = 8,                -- the death screen (and the revive item's) held hidden this many seconds into the death
  fewerGC = false,            -- fewer garbage collection hitches: no forced pass each time the game unloads part of
                              -- the map (its regular pass a minute still runs); off by default (the game's own behaviour)
  customizedRagdoll = false,  -- with Customized Ragdoll (Nexus 3884) installed: its death camera, and the death screen
                              -- up at once but invisible, F / R still working (Shift+F4 shows it); this mod's ragdoll,
                              -- cuts and struggle as ever
  hideHud = true,             -- the HUD (HP bar, skills, minimap) hidden through a death, back as she is up again
  holdPad = { "Gamepad_DPad_Down", "Gamepad_RightShoulder" }, -- Shift+F4 on the controller: both down in a death
                               -- shows the death screen or hides it again; key names as UE's Gamepad_* (false: none)
  holdPadFor = 1.0,           -- seconds both are held before it counts (a quick press of both in a fight came by accident)
  holdDown = true,             -- knocked down, she stays down till you dodge or jump (false: she gets up on her own)
  enemies = {
    enabled = true,            -- the same cuts on generic humanoid enemies you kill
    attackDown = true,         -- they keep attacking her while she is knocked down (false: they wait, as in the game)
    afterDeath = {
      enabled = false,         -- after her death the enemies around her keep attacking her body (being tested): those
      time = 30,               --   within 4.5 m play their own attacks at it for this many seconds, and their weapons
    },                         --   cut it through Hits After Death
    cutChance = 1.0,           -- chance a kill near her cuts something off (0-1)
    pushScale = 1.0,           -- times the game's own throw of a dying enemy (0: drops on the spot; 2: twice as far);
                               -- works with the cuts off too
    push = 0,                  -- cm/s every dying enemy is pushed along the blow on top (0: none)
    corpseTime = 0,            -- seconds dead enemy bodies stay before dissolving (0: game default, -1: never)
  },
  spawner = {                  -- experimental entity spawner (F3 → Spawner, requires dev = true)
    pick = "M_SkullSword",     -- the NPC the Spawn button and F5 spawn (a kinds alias, a boss key, or "custom")
    id = 0,                    -- a CharacterTable ID spawned instead of the pick (0: the pick)
    count = 1,                 -- how many each Spawn makes (1-9), in a row across in front of her
    hostile = "game",          -- spawned NPCs: "game" as the game has them, "hostile" hostile to Eve and damageable,
                               -- "passive" their AI stopped, they never fight
    infight = false,           -- with hostile: spawned NPCs fight each other too (hostile to each other)
  },
  bosses = {                   -- Sandbox Bosses (F3 → Spawner → Bosses): spawn Tachy, Raven, Scarlet or a Royal Guard Sister and kill
    enabled = false,           -- them like any enemy (no cutscene), cut, struggling and with a dead face
    pick = "tachy",            -- tachy, raven, scarlet (DLC), royalguard (a Royal Guard Sister)
    hpScale = 0.25,            -- their HP and shield times this
    struggle = true,           -- their death struggle (with Death Struggle on)
  },
  smoothAnim = false,          -- every character animated every frame: the engine skips frames on characters further
                               -- off or small on screen, which can look choppy, running most (costs some CPU)
  menuPause = true,            -- the F3 menu pauses the game while it is open, the mod's own work too (false: the world
                               -- goes on under it, she doesn't move)
  language = "en",             -- the F3 menu's language: "en" English, "zh" Chinese (Simplified), "ja" Japanese,
                               -- "ko" Korean, "ru" Russian (the menu's Mod tab sets it too)
  verboseLog = false,          -- a detailed log, for a bug report when asked for one (the log is made anew each start,
                               -- the last one kept as stellarbladegore.log.old)
  cameraWalls = true,          -- walls stop the held death view (true) or it goes through them (false)
  cameraRagdollWalls = true,   -- her third-person boom stops at walls while ragdolled (true) or goes through them (false)
  kd = {                       -- Knockdown Ragdoll (F3 → Knockdown; off by default)
    launchOn = false,
    launchSpeed = 500,
    launchCarry = 1.0,
    knockback = 650,
    knockUp = 160,
    needGround = true,
    buoyancy = 0,
    invincible = false,
    getupGrace = 0.5,
    drag = false,
    dragWhole = true,
    dragGrip = 0.8,
    dragPin = true,
    dragPinFollow = 1.0,
    dragStretch = 700,
    stillBody = false,
    getupStyle = "instant",
    hitCount = 0,
    autoGetup = 6.0,
    getupKeyOn = false,
  },
  dev = false,                 -- test keys (F5-F11, Insert, Delete, Home, End, Page Up, Page Down), the enemy spawner, the glass
                               -- cannon mode (Page Down) and the schema dump on first start; see the README
}
