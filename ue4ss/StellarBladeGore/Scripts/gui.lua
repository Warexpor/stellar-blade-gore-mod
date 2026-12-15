-- The in-game settings menu (tune.menuKey F3, or tune.menuPad on the controller): plain UMG widgets made here at
-- runtime in the look of the game's own settings screen (its fonts, colours and layout; nothing in the pak). The
-- menu holds Eve's input and can pause the world. Q/E (LB/RB) switch the tab, Up/Down (or the D-pad) picks a row, < >
-- (or the D-pad) changes it, R / Y (Triangle) puts the tab back to settings.lua, Enter / A presses a button, Backspace / B or the key again closes it. A change applies at once; on
-- closing, the changed values are saved to menu.lua (path = value), which wins over settings.lua, and the settings
-- are read again (the enemies' and the death table's are made over from them). "Reset to settings.lua" deletes it.
-- The Keys tab (keys.lua): Enter on a row, then the new key, which another action had is swapped onto its old one.
local M = {}
local ctx, log, try, valid

M.PATH = "ue4ss/Mods/StellarBladeGore/Scripts/menu.lua"
M.FONT = "/Game/Art/Font/Rajdhani-BoldM_Font.Rajdhani-BoldM_Font"
-- the settings screen's own: labels in Mideum, values and tabs in Bold (M.FONT when one isn't found)
M.FONT_MID = "/Game/Art/Font/Mideum.Mideum"
M.FONT_BOLD = "/Game/Art/Font/Bold.Bold"
-- the menu's languages (tune.language): each but English has its strings in lang_<code>.lua, by row (English is the
-- rows' own). Mideum and Bold carry the game's face for each script, but use it only with the game itself set to
-- that language (their sub-fonts are tied to it): the menu's text is in a copy of them with that face their own and
-- no others, made the first time and kept for good (rooted through sbslice.dll: the engine's font cache keys on the
-- font's address, and a copy freed and another made there would find the old one's)
M.LANGS = { "en", "zh", "ja", "ko", "ru" }
M.LANG_NAMES = { en = "English", zh = "简体中文", ja = "日本語", ko = "한국어", ru = "Русский" }
-- each language's face for Mideum and for Bold (the ones they have for it)
M.FACES = {
  zh = { "/Game/Art/Font/china/MXiangHeHeiSCStd-Light", "/Game/Art/Font/china/MXiangHeHeiSCStd-Regular" },
  ja = { "/Game/Art/Font/Japan/HeiseiKakuGoStd-W3", "/Game/Art/Font/Japan/HeiseiKakuGoStd-W5" },
  ko = { "/Game/Art/Font/korean/KoPubDotumMedium", "/Game/Art/Font/korean/KoPubDotumBold" },
  ru = { "/Game/Art/Font/Cyrillic/TT_Supermolot_Condensed_Light", "/Game/Art/Font/Cyrillic/TT_Supermolot_Condensed_Regular" },
}
-- how far up a language's font draws its line, a share of its size, over the game's (Rajdhani's): the menu's copies
-- of the Chinese and Japanese faces put every line 0.6-0.8 of its size low (playtest screenshots: labels on a focused
-- row's bottom edge, key caps' text below the cap). Korean and Russian sit right. tune.menuTextUp overrides
M.TEXT_UP = { zh = 0.62, ja = 0.76 }
M.fontCode = {} -- a language font's address -> its language
-- the game's own key icons (80 x 80, the key in the middle of each)
M.ICONS = "/Game/Art/UI/Texture/Interaction/"
M.HINTS = {
  kb = { { { "PC/KeyIcon_KeyBoard_Q", "PC/KeyIcon_KeyBoard_E" }, "Tab", "Q E" },
    { { "PC/KeyIcon_KeyBoard_Comma", "PC/KeyIcon_KeyBoard_Period" }, "Adjust", { "<", ">" } },
    { { "PC/KeyIcon_KeyBoard_Enter" }, "Select", "ENTER" },
    { { "PC/KeyIcon_KeyBoard_R" }, "Reset Tab", "R" },
    { { "PC/KeyIcon_KeyBoard_F3" }, "Exit", "F3" } },
  xbox = { { { "XBOX/KeyIcon_XboxOne_Gamepad_LeftShoulder", "XBOX/KeyIcon_XboxOne_Gamepad_RightShoulder" }, "Tab", "LB RB" },
    { { "XBOX/KeyIcon_XboxOne_Gamepad_DPad_X" }, "Adjust", "D-PAD" },
    { { "XBOX/KeyIcon_XboxOne_Gamepad_FaceButton_Bottom" }, "Select", "A" },
    { { "XBOX/KeyIcon_XboxOne_Gamepad_FaceButton_Top" }, "Reset Tab", "Y" },
    { { "XBOX/KeyIcon_XboxOne_Gamepad_FaceButton_Right" }, "Exit", "B" } },
  playstation = { { { "DualSense/KeyIcon_DualSense_Gamepad_LeftShoulder", "DualSense/KeyIcon_DualSense_Gamepad_RightShoulder" }, "Tab", "L1 R1" },
    { { "DualSense/KeyIcon_DualSense_Gamepad_DPad_X" }, "Adjust", "D-PAD" },
    { { "DualSense/KeyIcon_DualSense_Gamepad_FaceButton_Bottom" }, "Select", "X" },
    { { "DualSense/KeyIcon_DualSense_Gamepad_FaceButton_Top" }, "Reset Tab", "TRI" },
    { { "DualSense/KeyIcon_DualSense_Gamepad_FaceButton_Right" }, "Exit", "O" } },
}
-- a key icon's texture, as found in memory (never loaded: a LoadAsset on her tick crashed launches). A
-- DualSense path missing is retried as DualShock4 (same glyphs): whichever set the game has in. A path still
-- missing is looked for again on later opens: the game loads its hints on demand, so one missing at the
-- first open can be there at the next (a white key cap with the key's text meanwhile).
M.missingIcons = {}
function M.icon_tex(path)
  local tex = StaticFindObject(M.ICONS .. path .. "." .. path:match("[^/]+$"))
  if not valid(tex) then
    -- the twin's folder and asset names both say DualShock4 (KeyIcon_DualShock4_...), not just its folder
    local alt = path:gsub("DualSense", "DualShock4")
    if alt ~= path then tex = StaticFindObject(M.ICONS .. alt .. "." .. alt:match("[^/]+$")) end
  end
  if valid(tex) then M.missingIcons[path] = nil; return tex end
  M.missingIcons[path] = true
  return nil
end
-- rows: a tab (section), a setting (bool, num with min/step and optional max, list of values with their names), or a button
M.ROWS = {
  { section = "Gore" },
  { key = "gore.enabled", label = "Cuts and Blood", kind = "bool", help = "Turns cuts, stumps and their blood effects on for Eve and enemies. Off: deaths use intact ragdolls." },
  { button = "balanced", label = "Apply Balanced Cut Preset", help = "Gives Eve a mix of limb, head, waist and vertical cuts on lethal blade hits, and a mix of limb, head and torso smashes on lethal blunt hits. Replaces the cut and smash odds below." },
  { key = "gore.noBursts", label = "No Blood Bursts", kind = "bool", help = "Off by default. On: fresh stumps stay dry, no spurting blood out of cuts, splits or smashes. Floor splats, drips and pools stay as they are." },
  { key = "gore.death.limb", label = "Limb Cut Chance", kind = "num", min = 0, max = 100, step = 1, help = "Rolled when no blade was tracked, or Hit Decides left it aside, leaning to what is near the hit (Chances Follow the Hit). Weight against the other chances: the arm or leg nearest the hit comes off." },
  { key = "gore.death.head", label = "Beheading Chance", kind = "num", min = 0, max = 100, step = 1, help = "Rolled when no blade was tracked, or Hit Decides left it aside, leaning to what is near the hit (Chances Follow the Hit). Weight against the other chances: the head comes off." },
  { key = "gore.death.torso", label = "Waist Cut Chance", kind = "num", min = 0, max = 100, step = 1, help = "Rolled when no blade was tracked, or Hit Decides left it aside, leaning to what is near the hit (Chances Follow the Hit). Weight against the other chances: the body is cut in two at the waist, leaning a little at random." },
  { key = "gore.death.split", label = "Vertical Split Chance", kind = "num", min = 0, max = 100, step = 1, help = "Weight against the other chances: the body splits in two from head to hips. Like the others it is rolled when Hit Decides leaves the cut to chance (a tracked blade decides first); set only this one above 0 and every death splits." },
  { key = "gore.noSplits", label = "No Vertical Splits", kind = "bool", help = "On by default. On: she is never split in half from head to hips, by any blow, chance or hit after her death. A blade down her length becomes a beheading or a waist cut based on where it struck; other cuts follow the usual rules. The split chance goes to the others." },
  --[[ 0.9.0 Procedural Anatomy & Slicer menu rows (commented out for 0.8.2):
  { key = "gore.procedural.enabled", label = "Procedural Anatomy & Slicer (Exp.)", kind = "bool", help = "Experimental 0.9.0 engine. Off by default. On: exact-plane cuts (unlocking head/hair splits and diagonal splits across Eve and enemies) with real BodyParts3D 3D anatomical cross-sections on humanoids (Eve, Tachy, Raven, Angels and humanoid replacers like Warmaidens) while Naytiba monsters keep flesh caps." },
  { key = "gore.procedural.style", label = "   Cross-Section Style", kind = "list", values = { "organic", "androeidos", "simple" },
    names = { organic = "Anatomical (Organic)", androeidos = "Andro-Eidos (Biomech)", simple = "Simple Flesh" },
    help = "Interior look on humanoid cuts when Procedural Anatomy is on. Anatomical shows realistic BodyParts3D organs, bones, ribs, brain and muscles; Andro-Eidos uses dark metallic alloy skeleton and synthetic fibers; Simple Flesh keeps the classic meat texture." },
  { key = "gore.procedural.resolution", label = "   Anatomy Texture Size", kind = "list", values = { 256, 384, 512 },
    names = { [256] = "256 (Fast)", [384] = "384 (Balanced)", [512] = "512 (Sharp)" },
    help = "Resolution of generated anatomical cross-section PBR maps. 256 is fastest; 512 is sharpest for close-up photo mode." },
  { key = "gore.procedural.headSplits", label = "   Head & Hair Splits", kind = "bool", help = "With Procedural Anatomy on: blades crossing the skull cleave through face, skull, brain and hair cleanly instead of only beheading at the neck." },
  { key = "gore.procedural.diagonalSplits", label = "   Diagonal & Arbitrary Splits", kind = "bool", help = "With Procedural Anatomy on: unlocks steep diagonal and vertical body splits at the blade's real angle across Eve and enemies." },
  ]]
  { key = "gore.death.moreLimbs", label = "Extra Limb Chance", kind = "num", min = 0, max = 1, step = 0.05, help = "Chance a limb cut takes the next nearest limb too (0-1), and a third at the same chance again. At 0.35: 35% two or more limbs, 12% three. Rolled limb cuts only; a tracked blade cuts every limb it crosses." },
  { key = "gore.followUpCuts", label = "Follow-up Cuts", kind = "bool", help = "One swing cuts everything it went through: both arms and the body, say. Off: one cut a swing, the body when the blade went through it, else the limb it met first (Extra Limb Chance does nothing either). A laser trap still cuts along its beam." },
  { key = "gore.bladeFollow", label = "Hit Decides", kind = "num", min = 0, max = 1, step = 0.05, help = "Share of deaths with a tracked blade where the blade alone decides what is cut (0-1). The rest roll the chances above. At 1 most deaths are waist cuts or splits, since a blade mostly crosses her body." },
  { key = "gore.oddsNear.enabled", label = "Chances Follow the Hit", kind = "bool", help = "The chances above lean to what is near where the blow landed: a swing at her waist cuts the waist, a nearby arm or leg, or splits her if it came down her length, never her head; a blow at her neck mostly beheads. Set only one chance above 0 and every death still does that one, wherever it hit. Off: the chances as they are." },
  { key = "gore.oddsNear.floor", label = "   Far Part Chance", kind = "num", min = 0, max = 1, step = 0.05, help = "With Chances Follow the Hit: share of its chance a part far from the hit keeps (0-1). 0: never (a waist swing never beheads), 0.1: now and then, 1: as if off." },
  { key = "gore.afterHits.enabled", label = "Hits After Death", kind = "bool", help = "Weapon swings can cut Eve again; reported projectile hits can smash her when Blunt Smash is enabled. No per-death hit limit: set gore.afterHits.max in tune.lua to cap it." },
  { key = "gore.smash.enabled", label = "Blunt Smash", kind = "bool", help = "On by default. A killing blow from a blunt weapon (a hammer, a fist, a stomp) smashes the arm, leg, head or upper body it hit: the part vanishes and the game's meat chunks burst out with blood, the stump stays. Blades still cut." },
  { key = "gore.smash.fullBody", label = "   Full-Body Smashes", kind = "bool", help = "On by default. Broad impacts covering her upper and lower trunk can smash the whole body. Narrow hits and unknown hit sizes stay local. Earlier cuts prevent a full-body result." },
  { key = "gore.smash.fullBodyChance", label = "      Full-Body Chance", kind = "num", min = 0, max = 1, step = 0.05, pct = true, help = "Maximum full-body chance for a body-covering impact. Smaller or off-centre hits reduce it. A simultaneous volley adds 0.1 per extra impact, up to +0.3. Even 100% cannot make a narrow hit smash the whole body." },
  { key = "gore.smash.overrideTargets", label = "   Custom Smash Mix", kind = "bool", help = "Off by default: smashes follow the hit. On: choose limb, head or upper body by the weights below. Full-Body Chance is rolled first." },
  { key = "gore.smash.targetWeights.limb", label = "      Limb Smash Weight", kind = "num", min = 0, max = 100, step = 1, help = "Relative weight for a limb smash in Custom Smash Mix. The hit selects which limb." },
  { key = "gore.smash.targetWeights.head", label = "      Head Smash Weight", kind = "num", min = 0, max = 100, step = 1, help = "Relative weight for a head smash in Custom Smash Mix." },
  { key = "gore.smash.targetWeights.torso", label = "      Upper-Body Smash Weight", kind = "num", min = 0, max = 100, step = 1, help = "Relative weight for an upper-body smash in Custom Smash Mix. All weights zero returns to hit targeting." },
  { key = "gore.smash.always", label = "   Smash Every Death", kind = "bool", help = "Off by default. With Blunt Smash on: every death smashes a part, whatever hit her. To try the smash out." },
  { key = "gore.smash.finisherSlams", label = "   Finisher Ground Slams", kind = "bool", help = "On by default. When a grab finisher slams Eve into the ground after her HP hits zero, the impact smashes her body (or head if her waist is already cut)." },
  { key = "gore.laserCut", label = "Laser Cuts Along the Beam", kind = "bool", help = "A laser trap death cuts Eve along the beam that killed her: every arm, leg, her body or her head the beam's plane goes through comes off. Off: laser deaths roll the cut chances like any death with no blade seen." },
  { key = "gore.bluntRagdoll", label = "Blunt Kills Only Ragdoll", kind = "bool", help = "Off by default. A killing blow from a blunt weapon (a hammer, a fist, a stomp) cuts nothing: Eve dies a plain ragdoll, and hits after it cut nothing either. Blades still cut. Goes before Blunt Smash." },
  { key = "gore.throw", label = "Cut Piece Force", kind = "num", min = 0, max = 800, step = 25, unit = " cm/s", help = "Speed a piece flies off with when it wasn't cut by the killing blow, e.g. a hit after death (0: it just drops). The killing blow's pieces fly with the blow (deathThrow in tune.lua)." },
  { section = "Death" },
  { key = "deathScreen", label = "Death Screen", kind = "list", values = { "game", "delay", "key" },
    names = { game = "Instant", delay = "Delayed", key = "On Press" },
    help = "When the death screen appears. Instant: as the game shows it. Delayed: after Death Screen Delay. On Press: only when you press Hold the Death (Shift+F4, or D-pad down + R1 held for a second, unless rebound), which also brings it up early or hides it again." },
  { key = "hideHud", label = "Hide HUD on Death", kind = "bool", help = "Hides the HUD (HP bar, skills, minimap, notices) through a death, so the body lies on a clean screen. The death screen still comes up as Death Screen says. Off: the HUD stays up, as in the game." },
  { key = "reviveAt", label = "Death Screen Delay", kind = "num", min = 1, max = 60, step = 1, unit = " s", help = "Seconds into a death before the death screen (and the revive item screen) shows. Only used with Death Screen set to Delayed." },
  { key = "deathSlowmo.enabled", label = "Slow Motion on Death", kind = "bool", help = "The game runs in slow motion for a few seconds when she dies, so the damage reads, then time goes back well before the death screen. Off: deaths play at normal speed." },
  { key = "deathSlowmo.speed", label = "   Slow Motion Speed", kind = "num", min = 0.01, max = 0.9, step = 0.01, help = "With Slow Motion on Death: game speed while it lasts, any fraction of full speed." },
  { key = "deathSlowmo.duration", label = "   Slow Motion Length", kind = "num", min = 0.5, max = 60, step = 0.5, unit = " s", help = "With Slow Motion on Death: real seconds it lasts." },
  { key = "deathSlowmo.easeOut", label = "   Slow Motion Ease Back", kind = "num", min = 0, max = 5, step = 0.1, unit = " s", help = "With Slow Motion on Death: seconds gliding back to full speed after (0: back at once)." },
  { key = "manualSlowmo.enabled", label = "Manual Slow Motion (Experimental)", kind = "bool", help = "Off by default, being tested. The Slow Motion key (Y, rebindable under Keys) runs the game at Slow Motion Speed till the key again. A death's own slow motion runs first while it lasts." },
  { key = "gore.voice.enabled", label = "Death Scream", kind = "bool", help = "Eve cries out, from her own voice recordings, the moment she dies. Off: only the game's own death voice." },
  { key = "gore.voice.fullSpeed", label = "   Scream at Full Speed", kind = "bool", help = "On: the death scream always plays at full speed, slow motion never bends it. Off: it slows partway with slow motion instead of dragging all the way down with it." },
  { key = "gore.deathFace.enabled", label = "Death Expression", kind = "bool", help = "Holds a lifeless expression on her face for the whole death, her eyes closing. Off: the game's own face, which goes blank about a second in with her eyes open." },
  { key = "convulse.enabled", label = "Post-Death Movement", kind = "bool", help = "For a few seconds after she falls: winces, gasps, eye flutters and a last breath. Enable Body Convulsions below to also convulse her torso and legs on any ragdoll death." },
  { key = "convulse.face", label = "   Facial Movement", kind = "bool", help = "The winces, gasps and eyelid flutters on her face. Off: her face stays still (the neck and the breathing can still play)." },
  { key = "convulse.voice.enabled", label = "   Breathing Sounds", kind = "bool", help = "Quiet breaths with her gasps and an occasional moan. Never once she is beheaded, and never over her death scream." },
  { key = "convulse.voice.volume", label = "   Breathing Volume", kind = "num", min = 0, max = 3, step = 0.1, help = "Volume of those breaths and moans (1: default, 0: silent)." },
  { key = "convulse.neck.enabled", label = "   Neck Movement", kind = "bool", help = "Her head strains to lift or turn, shakes with the effort, drops back, then jerks a few times. Not once she is beheaded." },
  { key = "convulse.body", label = "   Body Convulsions", kind = "bool", help = "Off by default. Her torso arches, her chest heaves and her legs spasm after any ragdoll death, even with nothing cut off." },
  { key = "deathMoves", label = "Death Struggle", kind = "bool", help = "On by default. After a ragdoll death with a limb cut off, or cut across the waist, she struggles on the floor over her last seconds: a hand on the stump or going out to it, trying to sit up or crawl, then dies (after a waist cut her upper body clutches the wound and crawls). Her arms also swing in her last movements. Off: her body lies still (her face and breathing still move with Post-Death Movement). Each move is logged (struggle: lines)." },
  { key = "struggle.strength", label = "   Struggle Strength", kind = "num", min = 0.25, max = 3, step = 0.25, unit = "x", help = "With Death Struggle on: how hard she moves in it (1: default)." },
  { key = "struggle.length", label = "   Struggle Length", kind = "num", min = 0.5, step = 0.25, unit = "x", help = "With Death Struggle on: how long it lasts before she dies (1: 5-8 s, 2: twice that). No upper limit." },
  { key = "struggle.rise.alone", label = "   Sit Up Uncut", kind = "num", min = 0, max = 1, step = 0.05, pct = true, help = "With Death Struggle on: the share of ragdoll deaths with nothing cut off in which she still tries to sit up or prop herself up before dying (0: those lie still)." },
  { key = "struggle.crawl.enabled", label = "   Crawl Away (Experimental)", kind = "bool", help = "With Death Struggle on, Eve can lift her head and crawl after a face-down death if she has an intact arm." },
  { key = "struggle.crawl.distance", label = "      Crawl Distance", kind = "num", min = 0.5, max = 10, step = 0.5, unit = " m", help = "How far Eve attempts to crawl before stopping." },
  { key = "convulse.armSwing.enabled", label = "   Arm Swings", kind = "bool", help = "With Death Struggle on: her arms lift and drop, or make a crawl's stroke, now and then in her last movements (also beheaded or split). Off: only the struggle moves them." },
  { key = "active.animated", label = "Animated Death Falls", kind = "bool", help = "Standing and light-hit deaths play Eve's own fall animation and hold its end pose; cut pieces still fall by physics. Heavy hits, explosions, mid-air deaths and splits are ragdolls, and so is every death with Cuts and Blood off. Off: every death is a full ragdoll." },
  { key = "gore.headRagdoll", label = "   Ragdoll When Beheaded", kind = "bool", help = "A beheading during an animated fall always switches her to a full ragdoll. Off: the chance below decides." },
  { key = "gore.headRagdollChance", label = "   Beheading Ragdoll Chance", kind = "num", min = 0, max = 1, step = 0.1, help = "With Ragdoll When Beheaded off: the chance a beheading during an animated fall ragdolls her. The rest play the fall on headless." },
  { key = "gore.legRagdoll", label = "   Ragdoll When Leg Cut", kind = "bool", help = "A leg cut during an animated fall switches her to a full ragdoll. Off: she plays the fall to the end without the leg." },
  { key = "gore.armRagdoll", label = "   Ragdoll When Arm Cut", kind = "bool", help = "An arm cut during an animated fall switches her to a full ragdoll. Off: she plays the fall on and the arm drops away." },
  { key = "gore.armRagdollChance", label = "   Arm Cut Ragdoll Chance", kind = "num", min = 0, max = 1, step = 0.1, help = "With Ragdoll When Arm Cut off: the chance an arm cut during an animated fall ragdolls her anyway (each arm rolled, so both off is likelier). 0: she always plays the fall on." },
  { key = "gore.torsoLegs.enabled", label = "   Waist Cut Leg Animation", kind = "bool", help = "A waist cut during an animated death fall: the legs and hips keep playing the fall while the upper body flies off as a ragdoll. Off: the whole body goes ragdoll." },
  { key = "gore.torsoLegs.rolled", label = "   Leg Animation Chance", kind = "num", min = 0, max = 1, step = 0.05, help = "Chance of the leg animation when no blade was tracked (0-1). A level swing uses 0.75 and a slanted one 0.35 (tune.lua)." },
  { key = "active.fallRagdoll", label = "Fall Damage Ragdoll", kind = "bool", help = "A death from fall damage is a ragdoll. Off: a drop that kills her once she has landed plays her animated fall (with Animated Death Falls on), as a stand death." },
  { key = "active.push", label = "Death Push", kind = "num", min = 0, max = 4, step = 0.25, unit = "x", help = "How hard the killing blow throws Eve's body, on top of the game's own throw (1: default, 0: the game's alone, 2: twice the default)." },
  { key = "active.stiffness", label = "Ragdoll Stiffness", kind = "num", min = 0, max = 3, step = 0.25, help = "Muscle tone in her ragdoll as she falls. 0: limp from the start, 1: default (firm, going limp as she lands), 2-3: she holds her shape longer." },
  { key = "active.neutral.enabled", label = "Relaxed Pose In Flight", kind = "bool", help = "Thrown by a hard hit, her joints are pulled towards a relaxed, curled pose (knees and elbows bent, arms forward) until she lands, instead of her limbs flying out straight." },
  { key = "active.jiggle.enabled", label = "Jiggle After Death", kind = "bool", help = "On by default. In her ragdoll her breasts sway and bounce on a soft spring with her falls and landings. Off: they stay locked to her chest, as before (loose, they used to shake her on the floor)." },
  { key = "active.weaponCut.enabled", label = "Breakable Sword", kind = "bool", help = "On by default. When the killing blow's blade crosses her sword as it falls from her hand, the sword is cut in two there, each half falling on its own; a killing blow through her guard (blocked within half a second) always breaks it. Off: her sword always falls whole." },
  { section = "Enemies" },
  { key = "enemies.enabled", label = "Enemy Gore", kind = "bool", help = "Cuts and blood on generic humanoid enemies killed near or far." },
  { key = "enemies.afterDeath.enabled", label = "Attacks After Death (Experimental)", kind = "bool", help = "Off by default, being tested. After Eve dies, the enemies around her keep at her body for 30 s: those within 4.5 m play their own attacks at it, and their weapons cut it through Hits After Death." },
  { key = "enemies.cutChance", label = "   Cut Chance", kind = "num", min = 0, max = 1, step = 0.05, help = "Chance a kill cuts something off (0-1): along your swing when you swung, else a limb, the head or a waist cut at random." },
  { key = "enemies.pushScale", label = "Death Throw", kind = "num", min = 0, max = 4, step = 0.25, unit = "x", help = "Scales the game's own throw of a dying enemy (1: as the game, 0: it drops on the spot, 2: twice as far). Works with Enemy Gore off too." },
  { key = "enemies.push", label = "Extra Death Push", kind = "num", min = 0, max = 1000, step = 50, unit = " cm/s", help = "Speed added to every enemy death along the blow, slightly upward, on top of Death Throw (0: none). Works with Enemy Gore off too." },
  { key = "enemies.corpseTime", label = "Corpse Stay Time", kind = "list", values = { 0, 60, 300, 900, -1 },
    names = { [0] = "Game Default", [60] = "1 min", [300] = "5 min", [900] = "15 min", [-1] = "Never" },
    help = "How long dead enemy bodies stay on the ground before dissolving (humanoids, Warmaidens, angels and Naytiba). Never keeps bodies until you leave the area or use Remove Spawned." },
  { key = "enemies.forceGrabs", label = "Always Grab Attacks (Experimental)", kind = "bool", help = "Off by default, being tested. Only enemies that have a grab-QTE attack of their own are affected. Those always attack with it: a close attack or a lunging one plays its tree's own grab instead of its attack, so every attack up close comes out a grab-QTE move. Enemies with no grab skill, and dodges, get-ups, guards, ranged shots and beams, stay as they are." },
  { section = "Blood" },
  { key = "gore.uncutPool", label = "Blood Pool With Cuts Off", kind = "bool", help = "With Cuts and Blood off, a blood pool grows on the ground under Eve after her ragdoll settles." },
  { key = "gore.deathFluid.enabled", label = "Incontinence After Death (Experimental)", kind = "bool", help = "After Eve dies and settles, a short downward seep forms a puddle beneath her hips. Recovery clears the effect." },
  { key = "gore.deathFluid.spray", label = "   Seep Duration", kind = "num", min = 0, max = 6, step = 0.5, unit = " s", help = "How long the seep lasts. Set it to zero for a puddle alone." },
  { key = "gore.deathFluid.lactation.enabled", label = "Lactation After Death (Experimental)", kind = "bool", help = "Adds a brief pale seep and a small puddle under Eve's chest once she settles. Independent of incontinence." },
  { key = "stains.enabled", label = "Bloodstains (Experimental)", kind = "bool", help = "Uses the game's native skin-layer blood, even with Cuts and Blood off. Works best with the Skin Suit and exposed skin on supported outfits." },
  { key = "stains.scale", label = "   Blood Amount", kind = "num", min = 0.25, max = 3, step = 0.25, unit = "x", help = "With Bloodstains on: blood gained from her damage and nearby enemy hits or cuts (1: default, 2: twice as much)." },
  { key = "stains.splash.enabled", label = "   Enemy Blood Splatter", kind = "bool", help = "Enemies hit or cut near her add blood to her skin, more the closer they are." },
  { key = "stains.splash.range", label = "      Splatter Range", kind = "num", min = 100, max = 2000, step = 100, unit = " cm", help = "Distance within which enemy hits and cuts bloody her skin. Default: 1000 cm (10 m)." },
  { key = "stains.heal.enabled", label = "   Healing Cleans Her", kind = "bool", help = "Recovering a share of missing HP gradually removes the same share of her blood. Healing to full clears it." },
  { key = "stains.wash.enabled", label = "   Water Washes It Off", kind = "bool", help = "Swimming gradually washes blood off her skin." },
  { key = "stains.rest", label = "   Camp Rest Cleans Her", kind = "bool", help = "Resting at a camp clears the blood from her skin. Her next life always starts clean." },
  { key = "stains.fade", label = "   Fades By Itself", kind = "num", min = 0, max = 30, step = 1, unit = " min", help = "Minutes for blood to fade without healing or water (0: never)." },
  { button = "call", call = "stains.test_blood", label = "Add Blood", help = "Gradually adds a quarter more blood through her native skin layer." },
  { button = "call", call = "stains.clean", label = "Clean Her", help = "Gradually clears blood from her skin." },
  { section = "Gameplay" },
  { key = "holdDown", label = "Stay Down After Knockdown", kind = "bool", help = "When knocked down, Eve stays on the ground until you dodge or jump. Off: she gets up by herself after a second, as in the game." },
  { key = "gore.lowArm.enabled", label = "Lose Arm at Low HP", kind = "bool", help = "A hit that leaves Eve under Arm Comes Off Below of her HP (25% by default) cuts an arm off (Which Arm), and she fights on without it. It returns after she gets up from a camp rest, or at her next life." },
  { key = "gore.lowArm.settledCopy", label = "   Settled Arm Copy (Experimental)", kind = "bool", help = "Off by default while a possible crash is investigated. On: a detached arm gets its own mesh once settled, so it stays on the ground during animations. Off: it stays on Eve's mesh and may briefly move with her during some animations." },
  { key = "gore.lowArm.below", label = "   Arm Comes Off Below", kind = "num", min = 0.01, max = 0.9, step = 0.01, pct = true, help = "With Lose Arm at Low HP: the share of her HP a hit has to leave her under for the arm to come off (25%: a quarter). Grows Back With HP waits for at least 1% more than this." },
  { key = "gore.lowArm.side", label = "   Which Arm", kind = "list", values = { "hit", "left", "right", "either" },
    names = { hit = "Side Hit", left = "Left", right = "Right", either = "Either" },
    help = "With Lose Arm at Low HP: the arm that comes off. Side Hit (the default): the one on the side of her the blow landed on (one at random when it landed on her middle). Left: no heals or gun without it. Right: no sword without it. Either: one at random each time." },
  { key = "gore.lowArm.noHealGun", label = "   No Heals or Gun Without It", kind = "bool", help = "With Lose Arm at Low HP: while her left arm is off, Eve can't use heal items or shoot the gun, both done with her left hand. The game's own item blocks, lifted when the arm is back." },
  { key = "gore.lowArm.noSword", label = "   No Sword Without It", kind = "bool", help = "With Lose Arm at Low HP: while her right arm is off, Eve can't use her sword. The game's own swordless stance (as where her sword is taken from her): it is folded away; dodges, the gun and heals still work, but there is no lock-on or drone scan. Lifted when the arm is back." },
  { key = "gore.lowArm.notice", label = "   'Cannot Use' Notice", kind = "bool", help = "With No Heals or Gun Without It: her aim or heal key pressed while the arm is off shows the game's own \"Cannot use right now.\" notice, with its sound." },
  { key = "gore.lowArm.healBack", label = "   Grows Back With HP", kind = "bool", help = "Off by default. With Lose Arm at Low HP: the arm also grows back once her HP is back up to Grows Back At, however she healed (gear that restores HP on kills or over time; heal items too with No Heals or Gun off). Off: only a camp rest or her next life bring it back." },
  { key = "gore.lowArm.healAt", label = "   Grows Back At", kind = "num", min = 0.3, max = 1, step = 0.01, pct = true, help = "With Grows Back With HP: the share of her HP bar at which the arm grows back (90% by default)." },
  { key = "gore.lowArm.effect", label = "Regrow Effect", kind = "bool", help = "Grows Back With HP dissolves the arm back in with a glow. Off: it is back at once. Camp recovery restores missing parts after Eve gets up." },
  { section = "Knockdown" },
  { key = "kd.launchOn", label = "Launched Into Ragdoll (Experimental)", kind = "bool", help = "Off by default. When a heavy hit throws Eve off the ground right after losing HP/shield, she enters a full ragdoll. Light hits leave her standing." },
  { key = "kd.launchSpeed", label = "   Launched Speed", kind = "num", min = 50, max = 8000, step = 25, unit = " cm/s", help = "Minimum speed within 0.45 s of taking damage to count as launched. Default 500." },
  { key = "kd.launchCarry", label = "   Carry Her Speed", kind = "num", min = 0, max = 5, step = 0.1, help = "Used only when Launch Speed is 0: share of her velocity carried into the ragdoll." },
  { key = "kd.knockback", label = "   Launch Speed", kind = "num", min = 0, max = 20000, step = 100, unit = " cm/s", help = "Absolute throw speed along the blow direction when launched (0 uses Carry Her Speed instead). Default 650." },
  { key = "kd.knockUp", label = "      Launch Lift", kind = "num", min = 0, max = 5000, step = 25, unit = " cm/s", help = "Upward speed added with the launch so she flies in an arc. Default 160." },
  { key = "kd.needGround", label = "   Needs Airborne", kind = "bool", help = "On: only hits that knock her airborne trigger launch. Off: standing hits above Launched Speed can ragdoll her too." },
  { key = "kd.hitCount", label = "Hits Before Ragdoll", kind = "num", min = 0, max = 20, step = 1, help = "Consecutive HP/shield hits before she is knocked into a ragdoll (0 disables hit-count trigger)." },
  { key = "kd.autoGetup", label = "Auto Getup After", kind = "num", min = 0, max = 30, step = 0.5, unit = " s", help = "Seconds before she gets up automatically (0 = manual getup via key or Get Up Now button)." },
  { key = "kd.getupStyle", label = "   Getup Style", kind = "list", values = { "instant", "roll", "anim" },
    names = { instant = "Straight Up", roll = "Roll Over", anim = "Game Animation (may crash)" },
    help = "How Eve gets up: Straight Up hands back to the game blend at once, Roll Over applies a physics roll, Game Animation plays Getup_* (experimental, may crash)." },
  { key = "kd.getupKeyOn", label = "Getup Key", kind = "bool", help = "Allows the Knockdown Getup key (F3 → Keys, default Ctrl+F7) to stand Eve up from a knockdown ragdoll." },
  { button = "call", call = "kd.quickGetup", label = "Get Up Now", help = "Gets Eve up from a knockdown or quick ragdoll immediately." },
  { key = "kd.buoyancy", label = "Water Buoyancy", kind = "num", min = 0, max = 6, step = 0.05, unit = "x", help = "In water, submerged bones float: 1.0 holds depth, 1.5 rises gently, 0 sinks." },
  { key = "kd.invincible", label = "Invincible in Ragdoll", kind = "bool", help = "Protects Eve while lying in a knockdown or quick ragdoll (damage flag, NoDamage/Immortal states, and temporary laser/dead-water disarming)." },
  { key = "kd.getupGrace", label = "   Invincible After Getup", kind = "num", min = 0, max = 3, step = 0.1, unit = " s", help = "Seconds invincibility stays active after getup so a hazard at the getup spot does not kill her immediately." },
  { key = "kd.drag", label = "Drag Ragdoll With Mouse", kind = "bool", help = "Hold the middle mouse button while ragdolled to grab and drag the bone nearest the crosshair." },
  { key = "kd.dragWhole", label = "   Move Her Whole Body", kind = "bool", help = "On: dragging any bone moves her whole body. Off: moves only the grabbed bone chain for posing." },
  { key = "kd.dragGrip", label = "      How Firmly She Is Held", kind = "num", min = 0, max = 1, step = 0.05, help = "0..1 body follow firmness during whole-body drag (1 = rigid follow, lower = lighter trail)." },
  { key = "kd.dragStretch", label = "      Max Bone Chain Speed", kind = "num", min = 100, max = 4000, step = 50, unit = " cm/s", help = "Caps relative speed of the grabbed bone chain vs her body so limbs do not stretch like rubber. Default 700." },
  { key = "kd.dragPin", label = "   Hold Grabbed Point On Crosshair", kind = "bool", help = "Keeps the grabbed point pinned to the crosshair as you turn the camera." },
  { key = "kd.dragPinFollow", label = "      Crosshair Camera Follow", kind = "num", min = 0, max = 1, step = 0.05, help = "How strongly the pinned drag point follows camera rotation (1 = locked to crosshair, 0 = anchored)." },
  { key = "kd.stillBody", label = "Keep Her Own Body Still In Ragdoll", kind = "bool", help = "Freezes Eve's underlying animation clock and move input while ragdolled so no unseen footsteps or capsule walking occur." },
  { section = "Spawner", dev = true },
  { key = "spawner.count", label = "Spawn Count", kind = "num", min = 1, max = 9, step = 1, dev = true, help = "How many each Spawn makes, in a row across in front of her." },
  { button = "call", call = "enemies.spawn_pick", label = "Spawn", dev = true, help = "The picked NPC, Spawn Count of them in front of her, facing her." },
  { button = "call", call = "enemies.remove_spawned", label = "Remove Spawned", dev = true, help = "Every boss and NPC spawned here goes, corpses too." },
  { button = "call", call = "enemies.kill_nearest", label = "Kill Nearest", dev = true, help = "The followed character nearest her goes down as a ragdoll (the cut follows). Passive NPCs the blows don't hurt go down this way." },
  { key = "spawner.hostile", label = "Hostile", kind = "list", dev = true, values = { "game", "hostile", "passive" },
    names = { game = "As Game", hostile = "Hostile to Eve", passive = "Passive" },
    help = "What NPCs spawned here fight. Hostile to Eve: even the angels turn on her (their row made hostile and damageable while one is up). Passive: their AI stopped, they never fight. As Game: as the game has them." },
  { key = "spawner.infight", label = "   Fight Each Other", kind = "bool", dev = true, help = "With Hostile to Eve: spawned NPCs fight each other too, not only Eve." },
  { key = "spawner.id", label = "   CharacterTable ID", kind = "num", min = 0, max = 999999, step = 1, ingroup = "custom", help = "With the Custom ID entry picked: the CharacterTable ID spawned instead (any NPC in the game)." },
  { key = "bosses.enabled", label = "Sandbox Bosses (Experimental)", kind = "bool", ingroup = "bosses", help = "Off by default. Spawn Tachy, Raven, Scarlet or a Royal Guard Sister in front of Eve, anywhere, and kill them like any enemy: no death cutscene, no phase changes to wait out. They are cut as enemies are, then struggle on the floor and wear a dead face. While one you spawned is up, that boss is mortal everywhere, a story fight with it too." },
  { key = "bosses.hpScale", label = "   Boss HP", kind = "num", min = 0.05, max = 1, step = 0.05, pct = true, ingroup = "bosses", help = "With Sandbox Bosses on: their HP and shield, as a share of the game's (25%: a quarter). Takes effect for the next boss once none you spawned is up." },
  { key = "bosses.passive", label = "   Passive Bosses", kind = "bool", ingroup = "bosses", help = "With Sandbox Bosses on: a boss you spawned stands where it is and never attacks, so you can cut it at will. Off again, it fights." },
  { key = "bosses.struggle", label = "   Boss Struggle", kind = "bool", ingroup = "bosses", help = "With Sandbox Bosses and Death Struggle on: a boss with a limb cut off struggles on the floor before it dies, as Eve does." },
  { key = "bosses.face", label = "   Boss Death Expression", kind = "bool", ingroup = "bosses", help = "With Sandbox Bosses and Death Expression on: a dead face held on the boss's face." },
  { section = "Camera" },
  { key = "cameraStill", label = "Free Camera", kind = "bool", help = "At a death the camera stops riding her pawn and holds where it is until she gets up. Turn it with the mouse or right stick; fly it with WASD, Q/E or the left stick and triggers (Shift: faster); zoom with the mouse wheel or the D-pad (up in, down out), right up to her." },
  { key = "cameraMouse", label = "   Mouse Sensitivity", kind = "num", min = 0.5, max = 10, step = 0.5, help = "How fast the mouse turns the death camera." },
  { key = "cameraStick", label = "   Stick Sensitivity", kind = "num", min = 30, max = 400, step = 10, help = "How fast the right stick turns the death camera, in degrees a second at full tilt." },
  { key = "cameraInvertY", label = "   Invert Vertical Look", kind = "bool", help = "Reverse vertical mouse and right-stick movement in the death camera." },
  { key = "cameraBody", label = "   Follow Her Body", kind = "bool", help = "On by default. The death camera stays locked on her body as it falls and tumbles, up and down too, while you turn and zoom round it. It stops following once you fly it. Off: it only slides after her on the level (Follow Strength)." },
  { key = "cameraFlyAfter", label = "   Fly After", kind = "num", min = 0, max = 10, step = 0.5, unit = " s", help = "Seconds into her death before WASD, Q/E or the left stick and triggers fly the camera. Till then it stays locked on her body while you turn and zoom round her; the first fly press after that lets go of her and flies it." },
  { key = "cameraBodyBone", label = "   Follow Point", kind = "list", values = { "upper", "pelvis" },
    names = { upper = "Upper Body", pelvis = "Pelvis" }, help = "Which part of her the death camera follows and turns round: her upper body (chest) or her pelvis." },
  { key = "cameraBodyKey", label = "   Follow-Point Hotkey", kind = "bool", help = "Off by default. The follow-point key (C, F3 → Keys) switches Follow Point at once, mid-death too. Off: the key does nothing." },
  { key = "cameraTrack", label = "   Follow Strength", kind = "num", min = 0, max = 10, step = 0.5, help = "With Follow Her Body off: how quickly the death camera slides sideways after her body, never up or down (0: it stays put). It stops following once you fly it." },
  { key = "cameraMove", label = "   Fly Speed", kind = "num", min = 100, max = 2000, step = 50, unit = " cm/s", help = "How fast the death camera flies (Shift: three times that). It stays within 15 m of where it started." },
  { section = "Mod" },
  { key = "language", label = "Language", kind = "list", values = M.LANGS, names = M.LANG_NAMES, help = "The language of this menu: English, Chinese (Simplified), Japanese, Korean or Russian. The rest of the mod (settings.lua, the log, the README) stays in English." },
  { key = "menuGrouped", label = "Grouped Layout", kind = "bool", help = "On by default. Groups related settings together. Off restores the previous menu order immediately; your settings stay as they are." },
  { key = "menuPadIcons", label = "Controller Icons", kind = "list", values = { "xbox", "playstation" },
    names = { xbox = "Xbox", playstation = "PlayStation" }, help = "Which controller's buttons this menu shows when you use a controller." },
  { key = "fewerGC", label = "Fewer GC Hitches", kind = "bool", help = "Stops the engine forcing a garbage collection each time it unloads part of the map, one of the causes of the game's own half-second freezes. Its regular pass once a minute still runs. Off: the game's own behaviour. Takes effect within a minute." },
  { key = "smoothAnim", label = "Smooth Character Animation", kind = "bool", help = "Animates every character every frame. The engine updates distant or small characters less often, which can look choppy, most of all when they run. Costs some CPU with many on screen." },
  { key = "verboseLog", label = "Detailed Log", kind = "bool", help = "Writes every per-frame detail to stellarbladegore.log, for bug reports. The log grows much faster; leave it off otherwise." },
  { key = "dev", label = "Developer Keys", kind = "bool", help = "Test keys (F6 struggle test, F7 ragdoll, F9-F11 cuts), and the enemy spawner. See the README." },
  { button = "reset", label = "Reset to settings.lua", help = "Throws away every change made in this menu (deletes menu.lua) and goes back to settings.lua's values." },
  { button = "close", label = "Close", help = "Closes the menu. Changes are already applied, and are saved to menu.lua, which wins over settings.lua." },
}
M.VISIBLE = 12 -- rows on screen at once (a longer tab scrolls)
M.KEYS = {
  -- (the arrow keys come from keys.lua's own binds, ctx.keys.nav: the engine never saw them down)
  up = { "Gamepad_DPad_Up", "Gamepad_LeftStick_Up" },
  down = { "Gamepad_DPad_Down", "Gamepad_LeftStick_Down" },
  -- (< and > on Comma and Period; the arrow keys come from keys.lua's own binds, ctx.keys.nav: the engine never saw
  -- them down)
  left = { "Comma", "Gamepad_DPad_Left", "Gamepad_LeftStick_Left" },
  right = { "Period", "Gamepad_DPad_Right", "Gamepad_LeftStick_Right" },
  ok = { "Enter", "Gamepad_FaceButton_Bottom" },
  back = { "BackSpace", "Gamepad_FaceButton_Right" },
  reset = { "R", "Gamepad_FaceButton_Top" },
  tabl = { "Q", "Gamepad_LeftShoulder" },
  tabr = { "E", "Gamepad_RightShoulder" },
}
-- every controller button a combo can take, and its name on each controller
M.PAD = { "Gamepad_FaceButton_Bottom", "Gamepad_FaceButton_Right", "Gamepad_FaceButton_Left", "Gamepad_FaceButton_Top",
  "Gamepad_LeftShoulder", "Gamepad_RightShoulder", "Gamepad_LeftTrigger", "Gamepad_RightTrigger",
  "Gamepad_LeftThumbstick", "Gamepad_RightThumbstick", "Gamepad_DPad_Up", "Gamepad_DPad_Down", "Gamepad_DPad_Left",
  "Gamepad_DPad_Right", "Gamepad_Special_Left", "Gamepad_Special_Right" }
M.PAD_NAMES = {
  xbox = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "Up", "Down", "Left", "Right", "View", "Menu" },
  playstation = { "Cross", "Circle", "Square", "Triangle", "L1", "R1", "L2", "R2", "L3", "R3", "Up", "Down", "Left",
    "Right", "Create", "Options" },
}
-- the menu in the language picked: its strings (nil for English), loaded once
M.lang = {}
local function lang()
  local code = ctx.tune.language
  if not M.FACES[code] then return nil, "en" end
  if M.lang[code] == nil then
    local ok, t = pcall(dofile, "ue4ss/Mods/StellarBladeGore/Scripts/lang_" .. code .. ".lua")
    if not ok or type(t) ~= "table" then log("menu: lang_" .. code .. ".lua not read: " .. tostring(t)); t = false end
    M.lang[code] = t
  end
  return M.lang[code] or nil, code
end
local function row_id(r) return r.key or r.call or r.select or (r.group and ("group." .. r.group)) or (r.button and ("button." .. r.button)) end
local function row_tr(r) local L = lang(); return L and L.rows and L.rows[row_id(r)] end
-- (a sub-setting keeps its indent: the rows' look of it)
local function label_of(r)
  local t = row_tr(r)
  if not (t and t[1]) then return r.label end
  return (r.label:match("^%s*") or "") .. t[1]
end
local function help_of(r)
  local t = row_tr(r)
  if not (t and t[2]) then return r.help end
  local L = lang()
  if r.kind == "key" and L.ui and L.ui.keySuffix then return t[2] .. " " .. L.ui.keySuffix end
  return t[2]
end
local function ui_text(s) local L = lang(); return L and L.ui and L.ui[s] or s end
local function tab_name(s) local L = lang(); return L and L.tabs and L.tabs[s] or s end
local function pad_show(combo)
  if type(combo) ~= "table" or #combo == 0 then return ui_text("None") end
  local names = M.PAD_NAMES[ctx.tune.menuPadIcons == "xbox" and "xbox" or "playstation"]
  local out = {}
  for i, k in ipairs(combo) do
    local n = k
    for j, p in ipairs(M.PAD) do if p == k then n = names[j] end end
    out[i] = n
  end
  return table.concat(out, " + ")
end
local function same_combo(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end
M.state = { open = false, sel = 2, top = 1, ui = nil, held = {}, changed = {}, toggled = 0 }

function M.init(c)
  ctx, log, try, valid = c, c.log, c.try, c.valid
  -- the Keys tab (keys.lua's actions), before Mod
  if ctx.keys and not M.keysAdded then
    M.keysAdded = true
    local at = #M.ROWS + 1
    for i, r in ipairs(M.ROWS) do if r.section == "Mod" then at = i; break end end
    local rows = { { section = "Keys" } }
    for _, a in ipairs(ctx.keys.ACTIONS) do
      rows[#rows + 1] = { key = "keys." .. a.id, id = a.id, label = a.label, kind = "key", dev = a.dev,
        help = a.help .. " Enter, then press the new key (Ctrl, Shift and Alt can go with it); Backspace cancels. A key another action had is swapped with this one's. Keyboard keys only: changed from the keyboard." }
    end
    -- the controller's combos: A, then hold the new buttons together and let go
    rows[#rows + 1] = { key = "menuPad", id = "menuPad", label = "Menu (Controller)", kind = "pad", min = 2, max = 3,
      help = "Opens and closes this menu on the controller, all held together. A, then hold 2 or 3 buttons together and let go; B alone cancels." }
    rows[#rows + 1] = { key = "holdPad", id = "holdPad", label = "Death Hold (Controller)", kind = "pad", min = 2, max = 2,
      help = "Shift+F4 on the controller: both held for a second in a death show the death screen or hide it again. A, then hold 2 buttons together and let go; B alone cancels." }
    for k, r in ipairs(rows) do table.insert(M.ROWS, at + k - 1, r) end
    M.TABS = nil
  end
  M.ALL = M.ALL or M.ROWS
  M.refresh()
  M.prune()
end

-- a setting by its dotted path in the live tune table, and set
local function get_in(t, path)
  for part in path:gmatch("[^.]+") do
    if type(t) ~= "table" then return nil end
    t = t[tonumber(part) or part]
  end
  return t
end
local function get(path)
  local t = ctx.tune
  for part in path:gmatch("[^.]+") do
    if type(t) ~= "table" then return nil end
    t = t[tonumber(part) or part]
  end
  return t
end
local function set(path, v)
  local t, last = ctx.tune, nil
  local parts = {}
  for part in path:gmatch("[^.]+") do parts[#parts + 1] = tonumber(part) or part end
  for i = 1, #parts - 1 do
    if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
    t = t[parts[i]]
  end
  last = parts[#parts]
  t[last] = v
end
M.get = get

-- the Spawner groups' effective folded state: everything folded till the first touch (set on toggle, saved to menu.lua)
local function eff_collapsed()
  local g = (ctx.tune or {}).spawner or {}
  local saved = type(g.collapsed) == "table" and g.collapsed or {}
  local folded, opened = {}, false
  if ctx.enemies and ctx.enemies.pick_groups then
    for _, gr in ipairs(ctx.enemies.pick_groups()) do
      local open = saved[gr.id] == false and not opened
      folded[gr.id] = not open
      if open then opened = true end
    end
  end
  return folded
end

-- Visual dependencies only: dim an unavailable child without hiding it or changing its saved value.
M.DEPENDS = {
  ["gore.smash.always"] = { { "gore.smash.enabled", true } },
  ["gore.smash.finisherSlams"] = { { "gore.smash.enabled", true } },
  ["gore.smash.fullBody"] = { { "gore.smash.enabled", true } },
  ["gore.smash.fullBodyChance"] = { { "gore.smash.enabled", true }, { "gore.smash.fullBody", true } },
  ["gore.smash.overrideTargets"] = { { "gore.smash.enabled", true } },
  ["gore.oddsNear.floor"] = { { "gore.oddsNear.enabled", true } },
  ["enemies.cutChance"] = { { "enemies.enabled", true } },
  ["convulse.face"] = { { "convulse.enabled", true } },
  ["convulse.voice.enabled"] = { { "convulse.enabled", true } },
  ["gore.voice.fullSpeed"] = { { "gore.voice.enabled", true } },
  ["convulse.voice.volume"] = { { "convulse.enabled", true }, { "convulse.voice.enabled", true } },
  ["convulse.neck.enabled"] = { { "convulse.enabled", true } },
  ["convulse.body"] = { { "convulse.enabled", true } },
  ["struggle.strength"] = { { "deathMoves", true } }, ["struggle.length"] = { { "deathMoves", true } },
  ["struggle.rise.alone"] = { { "deathMoves", true } }, ["convulse.armSwing.enabled"] = { { "deathMoves", true } },
  ["struggle.crawl.enabled"] = { { "deathMoves", true } },
  ["struggle.crawl.distance"] = { { "deathMoves", true }, { "struggle.crawl.enabled", true } },
  ["gore.uncutPool"] = { { "gore.enabled", false } },
  ["gore.deathFluid.spray"] = { { "gore.deathFluid.enabled", true } },
  ["gore.headRagdollChance"] = { { "active.animated", true }, { "gore.headRagdoll", false } },
  ["gore.armRagdollChance"] = { { "active.animated", true }, { "gore.armRagdoll", false } },
  ["gore.torsoLegs.rolled"] = { { "active.animated", true }, { "gore.torsoLegs.enabled", true } },
  ["reviveAt"] = { { "deathScreen", "delay" } },
  ["stains.splash.range"] = { { "stains.enabled", true }, { "stains.splash.enabled", true } },
  ["gore.lowArm.healAt"] = { { "gore.lowArm.enabled", true }, { "gore.lowArm.healBack", true } },
}
for _, key in ipairs({ "gore.smash.targetWeights.limb", "gore.smash.targetWeights.head", "gore.smash.targetWeights.torso" }) do
  M.DEPENDS[key] = { { "gore.smash.enabled", true }, { "gore.smash.overrideTargets", true } }
end
for _, key in ipairs({ "gore.headRagdoll", "gore.legRagdoll", "gore.armRagdoll", "gore.torsoLegs.enabled" }) do
  M.DEPENDS[key] = { { "active.animated", true } }
end
for _, key in ipairs({ "stains.scale", "stains.splash.enabled", "stains.heal.enabled",
  "stains.wash.enabled", "stains.rest", "stains.fade", "stains.test_blood", "stains.clean" }) do
  M.DEPENDS[key] = { { "stains.enabled", true } }
end
for _, key in ipairs({ "gore.lowArm.settledCopy", "gore.lowArm.below", "gore.lowArm.side", "gore.lowArm.noHealGun", "gore.lowArm.noSword",
  "gore.lowArm.notice", "gore.lowArm.healBack" }) do M.DEPENDS[key] = { { "gore.lowArm.enabled", true } } end
M.DEPENDS["gore.lowArm.notice"] = { { "gore.lowArm.enabled", true }, { "gore.lowArm.noHealGun", true } }
for _, key in ipairs({ "bosses.hpScale", "bosses.passive", "bosses.struggle", "bosses.face" }) do
  M.DEPENDS[key] = { { "bosses.enabled", true } }
end
for _, key in ipairs({ "cameraMouse", "cameraStick", "cameraInvertY", "cameraBody", "cameraFlyAfter", "cameraBodyBone", "cameraBodyKey", "cameraTrack", "cameraMove" }) do
  M.DEPENDS[key] = { { "cameraStill", true } }
end
M.DEPENDS.cameraBodyBone = { { "cameraStill", true }, { "cameraBody", true } }
M.DEPENDS.cameraTrack = { { "cameraStill", true }, { "cameraBody", false } }
M.DEPENDS["kd.dragWhole"] = { { "kd.drag", true } }
M.DEPENDS["kd.dragGrip"] = { { "kd.drag", true }, { "kd.dragWhole", true } }
M.DEPENDS["kd.dragStretch"] = { { "kd.drag", true } }
M.DEPENDS["kd.dragPin"] = { { "kd.drag", true } }
M.DEPENDS["kd.dragPinFollow"] = { { "kd.drag", true }, { "kd.dragPin", true } }
M.DEPENDS["kd.getupGrace"] = { { "kd.invincible", true } }
M.DEPENDS["spawner.id"] = { { "spawner.pick", "custom" } }
M.DEPENDS["spawner.infight"] = { { "spawner.hostile", "hostile" } }
function M.dimmed(row)
  for _, dep in ipairs(M.DEPENDS[row_id(row)] or {}) do if get(dep[1]) ~= dep[2] then return true end end
  return false
end
-- Reversible ordering only: no option, value, tab or binding is dropped.
function M.group_rows(rows)
  local function after(key, anchor)
    local from, to
    for i, r in ipairs(rows) do if r.key == key then from = i end; if r.key == anchor then to = i end end
    if not from or not to then return end
    local r = table.remove(rows, from)
    if from < to then to = to - 1 end
    table.insert(rows, to + 1, r)
  end
  after("gore.smash.enabled", "gore.enabled")
  after("gore.smash.fullBody", "gore.smash.enabled")
  after("gore.smash.fullBodyChance", "gore.smash.fullBody")
  after("gore.smash.overrideTargets", "gore.smash.fullBodyChance")
  after("gore.smash.targetWeights.limb", "gore.smash.overrideTargets")
  after("gore.smash.targetWeights.head", "gore.smash.targetWeights.limb")
  after("gore.smash.targetWeights.torso", "gore.smash.targetWeights.head")
  after("gore.smash.always", "gore.smash.targetWeights.torso")
  after("gore.smash.finisherSlams", "gore.smash.always")
  after("gore.bluntRagdoll", "gore.smash.finisherSlams")
  after("reviveAt", "deathScreen")
  after("enemies.cutChance", "enemies.enabled")
  return rows
end

-- the rows shown: the test keys' only with Developer Keys on (they do nothing without it). M.ALL holds every row;
-- the selection stays on its row
function M.refresh()
  local s, cur, first = M.state, M.ROWS[M.state.sel], M.ROWS[M.state.top]
  local dev = get("dev") == true
  local rows = {}
  for _, r in ipairs(M.ALL or M.ROWS) do if not r.dev or dev then rows[#rows + 1] = r end end
  -- the Spawner tab's foldable groups: a header and one select row per NPC, built from the spawner's kinds (a
  -- user's own kinds show up without touching the menu); static ingroup rows rejoin their group
  do
    local extra, plain, at = {}, {}, nil
    for _, r in ipairs(rows) do
      if r.ingroup then extra[r.ingroup] = extra[r.ingroup] or {}; extra[r.ingroup][#extra[r.ingroup] + 1] = r
      else plain[#plain + 1] = r; if r.section == "Spawner" then at = #plain end end
    end
    rows = plain
    local collapsed = eff_collapsed()
    if at and ctx and ctx.enemies and ctx.enemies.pick_groups then
      local dyn = {}
      for _, gr in ipairs(ctx.enemies.pick_groups()) do
        local n = #gr.members + (gr.id == "custom" and 1 or 0)
        dyn[#dyn + 1] = { kind = "group", group = gr.id, label = gr.label .. " (" .. n .. ")", dyn = true, help = gr.help }
        if not collapsed[gr.id] then
          for _, m in ipairs(gr.members) do
            dyn[#dyn + 1] = { select = m.alias, label = "  " .. m.label, ingroup = gr.id, dyn = true,
              help = "Spawn " .. m.label .. ": picks it (Spawn makes Spawn Count of them)." }
          end
          if gr.id == "custom" then
            dyn[#dyn + 1] = { select = "custom", label = "  Custom ID...", ingroup = gr.id, dyn = true,
              help = "Spawn any NPC by its CharacterTable ID (set below); Spawn makes Spawn Count of them." }
          end
          for _, r in ipairs(extra[gr.id] or {}) do dyn[#dyn + 1] = r end
        end
      end
      for i, r in ipairs(dyn) do table.insert(rows, at + i, r) end
    elseif at then
      -- the spawner not loaded (the menu first): its static rows stay under the section
      local back = {}
      for _, r in ipairs(M.ALL or {}) do if r.ingroup then back[#back + 1] = r end end
      for i, r in ipairs(back) do table.insert(rows, at + i, r) end
    end
  end
  if get("menuGrouped") ~= false then M.group_rows(rows) end
  M.ROWS, M.TABS = rows, nil
  -- a collapsed group or a rebuild: stay on the same NPC or group header (dynamic rows are made again each time)
  local function same(a, b)
    return a and b and ((a.select ~= nil and a.select == b.select) or (a.group ~= nil and a.group == b.group))
  end
  if cur and (cur.select ~= nil or cur.group ~= nil) then
    local found = nil
    for i, r in ipairs(rows) do if same(r, cur) then found = i; break end end
    if not found and cur.ingroup then
      for i, r in ipairs(rows) do if r.group == cur.ingroup then found = i; break end end
    end
    if found then s.sel = found end
  end
  local top = nil
  for i, r in ipairs(rows) do
    if r == cur then s.sel = i end
    if r == first then top = i end
  end
  if s.sel > #rows then s.sel = 2 end
  s.top = math.min(top or s.sel, s.sel)
end

-- menu.lua: { ["path"] = value, ... } read over the settings (main.lua's load_tune), written here
function M.overlay(t)
  local ok, m = pcall(dofile, M.PATH)
  if not ok or type(m) ~= "table" then return 0 end
  local n = 0
  for path, v in pairs(m) do
    if type(path) == "string" then
      local parts, x = {}, t
      for part in path:gmatch("[^.]+") do parts[#parts + 1] = tonumber(part) or part end
      for i = 1, #parts - 1 do
        if type(x[parts[i]]) ~= "table" then x[parts[i]] = {} end
        x = x[parts[i]]
      end
      x[parts[#parts]] = v
      n = n + 1
    end
  end
  return n
end
local write_menu
local function save()
  local saved = {}
  local ok, m = pcall(dofile, M.PATH)
  if ok and type(m) == "table" then for k, v in pairs(m) do saved[k] = v end end
  for k in pairs(M.state.changed) do saved[k] = get(k) end
  -- (a value back at settings.lua's, a tab reset, is dropped from menu.lua)
  local base = ctx.base_tune and ctx.base_tune()
  if base then for k in pairs(M.state.changed) do if same_combo(get_in(base, k), saved[k]) then saved[k] = nil end end end
  return write_menu(saved)
end
-- menu.lua written from { path = value } (nothing to write: left as it is)
function write_menu(saved)
  local keys = {}
  for k in pairs(saved) do keys[#keys + 1] = k end
  if #keys == 0 then os.remove(M.PATH); return true end
  table.sort(keys)
  local f = io.open(M.PATH, "w")
  if not f then log("menu: can't write " .. M.PATH); return false end
  f:write("-- Settings changed in the in-game menu (F3). They win over settings.lua; delete this file (or the menu's\n")
  f:write("-- \"Reset to settings.lua\") to go back to it.\nreturn {\n")
  for _, k in ipairs(keys) do
    local v = saved[k]
    if type(v) == "table" then
      -- (a controller combo: its button names)
      local q = {}
      for i, x in ipairs(v) do q[#q + 1] = string.format("%q", tostring(x)) end
      local names = {}
      for key, value in pairs(v) do
        if type(key) == "string" and type(value) == "boolean" then names[#names + 1] = key end
      end
      table.sort(names)
      for _, key in ipairs(names) do q[#q + 1] = string.format("[%q] = %s", key, tostring(v[key])) end
      f:write(string.format("  [%q] = { %s },\n", k, table.concat(q, ", ")))
    else
      f:write(string.format("  [%q] = %s,\n", k, type(v) == "string" and string.format("%q", v) or tostring(v)))
    end
  end
  f:write("}\n")
  f:close()
  return true
end
-- a hotkey's change outside the menu (the follow-point toggle): set live and save to menu.lua at once,
-- so opening the menu (which re-reads the settings) doesn't revert it.
function M.persist(path, value)
  set(path, value)
  M.state.changed[path] = true
  return save()
end
-- a change in menu.lua whose row the menu no longer has (taken out, parked) is dropped from it, the settings read
-- again: it went on winning over settings.lua with no row to see or turn it back (Attacks While Down, taken out of
-- the menu once switched off in it, kept enemies waiting with settings.lua's attackDown true; playtest)
function M.prune()
  local ok, m = pcall(dofile, M.PATH)
  if not ok or type(m) ~= "table" then return end
  local known = {}
  for _, r in ipairs(M.ALL or M.ROWS) do if r.key then known[r.key] = true end end
  local kept, gone = {}, {}
  for k, v in pairs(m) do
    if type(k) == "string" and (known[k] or k == "spawner.collapsed" or k:find("^keys%.")) then kept[k] = v else gone[#gone + 1] = tostring(k) end
  end
  if #gone == 0 then return end
  table.sort(gone)
  if next(kept) then
    if not write_menu(kept) then return end
  else
    os.remove(M.PATH)
  end
  log("menu: dropped from menu.lua, no longer in the menu: " .. table.concat(gone, " ") .. " (settings.lua's values apply)")
  if ctx.reload_tune then ctx.reload_tune() end
end

local function value_text(row)
  if row.kind == "group" then
    return (eff_collapsed()[row.group] and "[+]" or "[-]")
  end
  if row.select then return get("spawner.pick") == row.select and "Picked" or "" end
  if row.kind == "key" then
    if M.state.capture and M.state.capture.id == row.id then return ui_text("Press a key...") end
    local k = ctx.keys.show(ctx.keys.binding(row.id))
    return k == "None" and ui_text(k) or k
  end
  if row.kind == "pad" then
    local c = M.state.capture
    if c and c.id == row.id then return #c.combo > 0 and (pad_show(c.combo) .. "...") or ui_text("Hold the buttons...") end
    return pad_show(get(row.key))
  end
  local v = get(row.key)
  if row.kind == "bool" then return ui_text(v and "On" or "Off") end
  if row.kind == "list" then
    local t = row.key ~= "language" and row_tr(row)
    return (t and t.names and t.names[v]) or (row.names and row.names[v]) or tostring(v)
  end
  if type(v) ~= "number" then return tostring(v) end
  -- (a share of her HP, 0-1, shown as a percent)
  if row.pct then return string.format("%d%%", math.floor(v * 100 + 0.5)) end
  local s = row.step < 1 and string.format("%.2f", v):gsub("0$", "") or string.format("%d", math.floor(v + 0.5))
  return s .. (row.unit or "")
end

local function selectable(i) local r = M.ROWS[i]; return r and not r.section end
-- the tabs: { name, first, last } (row indices), one per section
local function tabs()
  if M.TABS then return M.TABS end
  local t = {}
  for i, r in ipairs(M.ROWS) do
    if r.section then t[#t + 1] = { name = r.section, first = i + 1, last = i }
    elseif t[#t] then t[#t].last = i end
  end
  M.TABS = t
  return t
end
local function tab_of(i)
  local T = tabs()
  for k, t in ipairs(T) do if i >= t.first and i <= t.last then return k, t end end
  return 1, T[1]
end

-- a string on a TextBlock. UE4SS makes every FText from Lua (FText(), a UFunction's FText return too) with the
-- engine's FText constructor, which its scan doesn't find in this game without UE4SS_Signatures/FText_Constructor.lua:
-- it called address 0 and the game crashed at the menu's first text (0.4.1 report, then reproduced). That file (UE4SS
-- packs ship it off, as dFText_Constructor.lua) has UE4SS call the constructor as the game starts, and with the Steam
-- overlay on the game closes at launch (the reporter's, and ours on 2026-10-25). So sbslice.dll sets the text ("T":
-- the FText made there, only once the menu is up, handed to SetText), and UE4SS's FText is only the way left when the
-- DLL can't (and its constructor was found: "Failed to find FText::FText" isn't in UE4SS.log, made anew each start)
local ftextMissing
local function ftext_missing()
  if ftextMissing ~= nil then return ftextMissing end
  ftextMissing = false
  local f = io.open("ue4ss/UE4SS.log", "r")
  if not f then return false end
  for line in f:lines() do
    if line:find("Failed to find FText::FText", 1, true) then ftextMissing = true; break end
  end
  f:close()
  return ftextMissing
end
-- the DLL's text: asked once ("T?"), with SetText's address. M.textBy: "dll", "ue4ss" or nil (neither: no menu)
local function text_by()
  if M.textBy ~= nil then return M.textBy or nil end
  local g = ctx.gore
  -- (sbslice not up yet: asked again at the next open)
  if not (g and g.native_ready and g.native_ready() and g.command) then return not ftext_missing() and "ue4ss" or nil end
  local r = g.command("T?")
  local fn = StaticFindObject("/Script/UMG.TextBlock:SetText")
  M.setTextFn = valid(fn) and try(function() return fn:GetAddress() end) or nil
  if r == "ok" and M.setTextFn then M.textBy = "dll"
  elseif not ftext_missing() then M.textBy = "ue4ss"
  else M.textBy = false end
  log(string.format("menu: its text by %s (sbslice: %s)", M.textBy or "nothing", tostring(r)))
  return M.textBy or nil
end
-- (to the DLL past ASCII as \1 and 4 hex digits, decoded there: what UE4SS makes of UTF-8 on its way to an FString
-- isn't ours to count on)
local function escaped(s)
  if not s:find("[\128-\255]") then return s end
  local ok, r = pcall(function()
    return (s:gsub(utf8.charpattern, function(c)
      local cp = utf8.codepoint(c)
      if cp < 128 then return c end
      return cp > 0xffff and "?" or string.format("\1%04x", cp)
    end))
  end)
  return ok and r or s
end
local function set_text(tb, s)
  s = tostring(s or "")
  if M.textBy == "dll" then
    s = escaped(s)
    local a = try(function() return tb:GetAddress() end)
    if a then ctx.gore.fire(string.format("T%x,%x;%s", a, M.setTextFn, s)) end
  else
    tb:SetText(FText(s))
  end
end

-- a language's copy of Mideum (w 1) or Bold (w 2), base the game's: its face found in memory (Mideum and Bold hold
-- them all), the copy made in the transient package with base its template, rooted, its own typeface's fonts given
-- that face and the sub-fonts dropped. Nil (base used) when sbslice.dll can't root it or any step doesn't take
M.fonts = {}
local function lang_font_make(code, w, base)
  local name = "SBGore_Font_" .. code .. w
  if M.fonts[name] ~= nil then return M.fonts[name] or nil end
  M.fonts[name] = false
  local g = ctx.gore
  local function no(why) log("menu: no " .. name .. ": " .. why); return nil end
  if not valid(base) then return no("the game's font isn't loaded") end
  if not (g and g.native_ready and g.native_ready() and g.command) then return no("sbslice.dll isn't up") end
  local path = M.FACES[code][w]
  local face = StaticFindObject(path .. "." .. path:match("[^/]+$"))
  if not valid(face) then return no(path .. " isn't loaded") end
  local f = try(function() return StaticFindObject("/Engine/Transient." .. name) end)
  if not valid(f) then
    -- (the transient package: the game engine's outer; StaticFindObject("/Engine/Transient") throws "Name wasn't
    -- long" in UE4SS, and the menu fell back to the game's fonts, a Simplified Chinese menu missing every character
    -- the English game's sub-fonts don't have, playtest)
    local eng = FindFirstOf("GameEngine")
    local pkg = valid(eng) and try(function() return eng:GetOuter() end)
    if not valid(pkg) then return no("no transient package") end
    f = try(function() return StaticConstructObject(base:GetClass(), pkg, FName(name), 0, 0, false, false, base) end)
    if not valid(f) then return no("not made") end
  end
  local r = g.command(string.format("o%x", f:GetAddress()))
  if not r:match("^ok") then return no("not rooted: " .. r) end
  local ok, err = pcall(function()
    local cf = f.CompositeFont
    local list = cf.DefaultTypeface.Fonts
    local n = list:GetArrayNum()
    if n == 0 then error("the copy has no fonts (its template not copied)") end
    for i = 1, n do list[i].Font.FontFaceAsset = face end
    local got = list[1].Font.FontFaceAsset
    if not (valid(got) and got:GetAddress() == face:GetAddress()) then error("its face didn't take") end
    cf.SubTypefaces:Empty()
  end)
  if not ok then return no(tostring(err)) end
  log("menu: " .. name .. " made (" .. path:match("[^/]+$") .. ")")
  M.fonts[name] = f
  M.fontCode[f:GetAddress()] = code
  return f
end
-- (a step that throws leaves the game's font, never the menu unmade: the language row's change closed the menu,
-- playtest)
local function lang_font(code, w, base)
  local ok, f = pcall(lang_font_make, code, w, base)
  if ok then return f end
  log(string.format("menu: no SBGore_Font_%s%d: %s", code, w, tostring(f)))
  return nil
end

-- ---- the widgets ----
local function build()
  -- each stage logged first (the log is flushed a line at a time): a crash in the game's code here leaves no Lua
  -- error, only the last stage reached
  local function stage(what) log("menu: making it: " .. what) end
  stage("game instance")
  local function cls(p)
    local c = StaticFindObject(p)
    if not valid(c) then error("no class " .. p) end
    return c
  end
  local gi = FindFirstOf("GameInstance")
  if not valid(gi) then error("no game instance") end
  -- layout units: 1920 x 1080 fitted into the viewport (by its height on a wider screen: scaled by the width alone,
  -- a 21:9 screen was 810 units tall and the last rows and the help line fell off its bottom)
  local K = 1.0
  try(function()
    local lib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local size, scale = lib:GetViewportSize(gi), lib:GetViewportScale(gi)
    if size.X > 0 and size.Y > 0 and scale > 0 then K = math.min(size.X / 1920, size.Y / 1080) / scale end
  end)
  if K < 0.5 or K > 4 then K = 1.0 end
  -- fonts and icons only as found in memory, never loaded: LoadAsset from her tick is the likely crash of
  -- 0.4.0's F3 for players whose game hadn't loaded them yet (reported: every time). Not found: a
  -- TextBlock's own font, a key cap for an icon
  local function load_font(path)
    local f = StaticFindObject(path)
    return valid(f) and f or nil
  end
  stage("fonts")
  local fallback = load_font(M.FONT)
  local mid, bold = load_font(M.FONT_MID) or fallback, load_font(M.FONT_BOLD) or fallback
  log(string.format("menu: fonts found: %s %s %s", fallback and "yes" or "no", load_font(M.FONT_MID) and "yes" or "no",
    load_font(M.FONT_BOLD) and "yes" or "no"))
  -- the language's, and each language's own name in its Bold (the Language row shows it whatever the menu is in)
  local _, code = lang()
  local enBold = bold -- (a key cap's text is Latin: the game's own, whatever the menu's language)
  local names = { en = bold }
  for c in pairs(M.FACES) do names[c] = lang_font(c, 2, load_font(M.FONT_BOLD)) end
  if code ~= "en" then
    mid = lang_font(code, 1, load_font(M.FONT_MID)) or mid
    bold = names[code] or bold
  end
  -- the viewport's height in layout units (the backdrop covers it)
  local VH, VW = 1080, 1920
  try(function()
    local lib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local size, scale = lib:GetViewportSize(gi), lib:GetViewportScale(gi)
    if size.Y > 0 and scale > 0 then VH = size.Y / scale / K end
    if size.X > 0 and scale > 0 then VW = size.X / scale / K end
  end)
  stage("widgets")
  local stamp = string.format("%d%04d", os.time(), math.random(0, 9999))
  local w = StaticConstructObject(cls("/Script/UMG.UserWidget"), gi, FName("SBGore_Menu_" .. stamp))
  local tree = StaticConstructObject(cls("/Script/UMG.WidgetTree"), w, FName("SBGore_MenuTree"))
  w.WidgetTree = tree
  local canvas = StaticConstructObject(cls("/Script/UMG.CanvasPanel"), tree, FName("SBGore_MenuCanvas"))
  tree.RootWidget = canvas
  -- (the widgets stage in parts: a 0.4.1 report crashed in it, its last line "making it: widgets")
  stage("widgets: backdrop")
  local n = 0
  -- ax, ay: the slot's alignment (0.5: x / y is its middle)
  local function place(slot, x, y, ww, hh, ax, ay)
    slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
    slot:SetAlignment({ X = ax or 0, Y = ay or 0 })
    slot:SetPosition({ X = x * K, Y = y * K })
    if ww then slot:SetAutoSize(false); slot:SetSize({ X = ww * K, Y = hh * K }) else slot:SetAutoSize(true) end
  end
  local function box(x, y, ww, hh, r, g, b, a)
    n = n + 1
    local im = StaticConstructObject(cls("/Script/UMG.Image"), tree, FName("SBGore_Img" .. n))
    local slot = canvas:AddChildToCanvas(im)
    place(slot, x, y, ww, hh)
    im:SetColorAndOpacity({ R = r, G = g, B = b, A = a })
    return im, slot
  end
  -- o: { font, wrap (the width it breaks at, layout units), boxw + just (in a box that wide: 1 centred, 2 right),
  -- spacing, mid (y is the line's middle: centred on a box's), centre (x is its middle) }
  local function text(x, y, size, s, o)
    o = o or {}
    n = n + 1
    local tb = StaticConstructObject(cls("/Script/UMG.TextBlock"), tree, FName("SBGore_Txt" .. n))
    -- (the glyphs sit a little above their line's middle: 1/12 of the size down; a language's font as far up again
    -- as it draws low, M.TEXT_UP)
    if o.mid then
      y = y + size / 12
      local fo = o.font or mid
      local code = fo and M.fontCode[try(function() return fo:GetAddress() end) or 0]
      local up = code and ((ctx.tune.menuTextUp or {})[code] or M.TEXT_UP[code])
      if up then y = y - size * up end
    end
    place(canvas:AddChildToCanvas(tb), x, y, o.boxw, o.boxw and size * 1.8, o.centre and 0.5, o.mid and 0.5)
    try(function()
      local f = tb.Font
      local fo = o.font or mid
      if fo then f.FontObject = fo end
      f.Size = math.floor(size * K + 0.5)
      if o.spacing then f.LetterSpacing = o.spacing end
    end)
    if o.wrap then try(function() tb.WrapTextAt = o.wrap * K; tb.AutoWrapText = false end) end
    if o.just then
      if not try(function() tb:SetJustification(o.just); return true end) then try(function() tb.Justification = o.just end) end
    end
    set_text(tb, s)
    return tb
  end
  local function tint(tb, r, g, b, a)
    try(function() tb:SetColorAndOpacity({ SpecifiedColor = { R = r, G = g, B = b, A = a or 1 }, ColorUseRule = 0 }) end)
  end
  -- a focus box: white, a blue glow round it (as the game's Slot_Focus); its parts, shown and hidden together
  local function focus(x, y, ww, hh)
    local parts = {}
    for _, gl in ipairs({ { 8, 0.10 }, { 5, 0.22 }, { 2, 0.5 } }) do
      parts[#parts + 1] = box(x - gl[1], y - gl[1], ww + 2 * gl[1], hh + 2 * gl[1], 0.02, 0.22, 0.75, gl[2])
    end
    parts[#parts + 1] = box(x, y, ww, hh, 1, 1, 1, 1)
    return parts
  end

  -- the backdrop: near black, lighter blue-grey to the right, darker to the bottom, the faint crosses of the
  -- game's screen down the left
  box(0, 0, VW, VH, 0.004, 0.006, 0.009, 0.985)
  for i = 0, 39 do
    box(880 + i * (VW - 880) / 40, 0, (VW - 880) / 40 + 1, VH, 0.03, 0.045, 0.065, ((i + 1) / 40) ^ 1.6 * 0.6)
  end
  for i = 0, 9 do
    box(0, VH - 170 + i * 17, VW, 18, 0, 0, 0, (i + 1) / 10 * 0.55)
  end
  for _, c in ipairs({ { 96, 150 }, { 264, 186 }, { 96, 300 }, { 264, 312 }, { 96, 432 }, { 264, 440 }, { 96, 575 },
      { 264, 568 }, { 96, 720 }, { 264, 704 }, { 96, 852 }, { 264, 828 }, { 434, 210 }, { 434, 806 }, { 588, 800 } }) do
    box(c[1] - 30, c[2], 60, 1, 1, 1, 1, 0.06)
    box(c[1], c[2] - 30, 1, 60, 1, 1, 1, 0.06)
  end
  local ui = { w = w, rows = {}, tabs = {}, K = K, tint = tint, gi = gi }
  stage("widgets: title")
  -- the title (the game's orange), the mod's name and version small under it
  tint(text(101, 92, 23, ui_text("Gore Settings")), 0.716, 0.246, 0.034)
  tint(text(101, 196, 9, "STELLAR BLADE GORE MOD  " .. tostring(ctx.version or ""), { font = bold, spacing = 200 }), 0.25, 0.27, 0.3)
  -- tabs and rows on one grid: the same top, height and spacing, so a tab lines up with the row beside it
  local r0, rh, bh = 222, 58, 48
  ui.r0, ui.rh, ui.bh = r0, rh, bh
  ui.context = text(400, 195, 12, "", { font = bold, spacing = 100 })
  ui.counter = text(1160, 195, 12, "", { font = bold, centre = true })
  tint(ui.context, 0.48, 0.50, 0.54); tint(ui.counter, 0.40, 0.42, 0.46)
  stage("widgets: tabs and rows")
  -- the tabs down the left
  for k, t in ipairs(tabs()) do
    local ty = r0 + (k - 1) * rh
    ui.tabs[k] = { focus = focus(101, ty, 208, bh), txt = text(116, ty + bh / 2, 17, tab_name(t.name), { font = bold, mid = true }) }
  end
  -- the rows: label left, value centred (at 945), arrows the same distance either side of it on the focused row
  local vc = 945
  ui.vc = vc
  for i = 1, M.VISIBLE do
    local ry = r0 + (i - 1) * rh
    local cy = ry + bh / 2
    ui.rows[i] = { focus = focus(385, ry, 790, bh),
      lab = text(400, cy, 17, "", { wrap = 360, mid = true }),
      -- (a label too long for one line at 17: this one, smaller, instead; a wrapped one ran into the next row)
      labS = text(400, cy, 13, "", { wrap = 360, mid = true }),
      val = text(vc, cy, 18, "", { font = bold, centre = true, mid = true }),
      la = text(vc - 170, cy, 18, "<", { font = bold, centre = true, mid = true }),
      ra = text(vc + 170, cy, 18, ">", { font = bold, centre = true, mid = true }) }
  end
  -- the Language row's value: each language's name in its own font, one shown over the row's (moved to it)
  -- the Spawner tab's avatar (the play-as menu's picture): the selected NPC's, right of the rows, else none
  ui.portraitImg = box(VW - 580, r0, 540, 540, 1, 1, 1, 1)
  try(function() ui.portraitImg:SetRenderOpacity(0) end)
  ui.portraitFor, ui.portraitOk = nil, false
  ui.langVal, ui.langUp = {}, {}
  for c, f in pairs(names) do
    ui.langVal[c] = text(vc, 0, 18, M.LANG_NAMES[c], { font = f or bold, centre = true, mid = true })
    ui.langUp[c] = f and ((ctx.tune.menuTextUp or {})[c] or M.TEXT_UP[c]) or 0
    try(function() ui.langVal[c]:SetRenderOpacity(0) end)
  end
  -- a thin scroll bar right of the rows, for a tab longer than the screen
  ui.track = { x = 1196, y = r0, h = M.VISIBLE * rh - 10 }
  ui.trackBg = box(ui.track.x, ui.track.y, 2, ui.track.h, 1, 1, 1, 0.08)
  ui.thumb, ui.thumbSlot = box(ui.track.x, ui.track.y, 2, rh, 0.02, 0.32, 0.9, 1)
  stage("widgets: help line")
  -- what the focused row does
  ui.help = text(400, r0 + M.VISIBLE * rh + 14, 15, "", { wrap = 780 })
  tint(ui.help, 0.32, 0.33, 0.35)
  -- the keys, bottom right: the game's key icons and their names, the keyboard's or the controller's (the last one
  -- used; the controller's as menuPadIcons says). An icon that doesn't load is a white key cap with its text
  local function hints(list)
    -- each key its own: the game's icon (44 square, the key ~30 of it in the middle) where one is in memory, else a
    -- white key cap of the icon's height, as wide as its text. Caps were one box over the whole hint, sized for the
    -- icons, the text spilling out of them (playtest)
    local IS, GAP, KGAP, CAP, CW = 44, 30, 6, 30, 9 -- icon; between hints; between keys; cap height; a cap letter
    local function ulen(t) return (utf8 and utf8.len(t)) or #t end
    -- (a hint's name as wide as it is drawn: a CJK character about two Latin ones)
    local function wide(t)
      local ok, w = pcall(function()
        local n = 0
        for _, cp in utf8.codes(t) do n = n + (cp >= 0x1100 and 2.25 or 1) end
        return n
      end)
      return ok and w or #t
    end
    local function caps_of(h)
      local c = h[3]
      if type(c) == "table" then return c end
      if #h[1] == 1 then return { c } end
      local t = {}
      for w in tostring(c):gmatch("%S+") do t[#t + 1] = w end
      return t
    end
    local plan, width = {}, 0
    for i, h in ipairs(list) do
      local caps, keys, kw = caps_of(h), {}, 0
      for j, p in ipairs(h[1]) do
        local tex = M.icon_tex(p)
        local cap = caps[j] or "?"
        local w = tex and (CAP + 2) or math.max(CAP, ulen(cap) * CW + 14)
        keys[j] = { tex = tex, cap = cap, w = w }
        kw = kw + w + (j > 1 and KGAP or 0)
      end
      local name = ui_text(h[2])
      local lw = #name > 0 and (10 + wide(name) * 10) or 0
      -- (a hint with no name shares the next one's: its keys sit close before the next keys)
      local g = i < #list and (h[2] == "" and KGAP * 2 or GAP) or 0
      plan[i] = { keys = keys, kw = kw, lw = lw, g = g, name = name }
      width = width + kw + lw + g
    end
    local x, cy, out = VW - 90 - width, VH - 73, {}
    for _, pl in ipairs(plan) do
      for j, k in ipairs(pl.keys) do
        local made = false
        if k.tex then
          -- (the icon drawn at its full 44, centred on the key's slot: its margins spill either side)
          local im = box(x + k.w / 2 - IS / 2, cy - IS / 2, IS, IS, 1, 1, 1, 1)
          if try(function() im:SetBrushFromTexture(k.tex, false); return true end) then out[#out + 1] = im; made = true
          else try(function() im:SetRenderOpacity(0) end) end
        end
        if not made then
          local w = math.max(CAP, ulen(k.cap) * CW + 14)
          out[#out + 1] = box(x, cy - CAP / 2, w, CAP, 0.95, 0.95, 0.95, 1)
          local kt = text(x + w / 2, cy, 15, k.cap, { font = enBold, centre = true, mid = true })
          tint(kt, 0.03, 0.035, 0.05)
          out[#out + 1] = kt
        end
        x = x + k.w + (j < #pl.keys and KGAP or 0)
      end
      if pl.lw > 0 then out[#out + 1] = text(x + 10, cy, 17, pl.name, { font = bold, mid = true }) end
      x = x + pl.lw + pl.g
    end
    return out
  end
  stage("key icons")
  ui.keys = {}
  local function make_keys()
    -- drop the old hint widgets and make them again: an icon missing at build can be in memory now
    for _, list in pairs(ui.keys) do for _, o in ipairs(list) do try(function() o:RemoveFromParent() end) end end
    ui.keys = {}
    -- the keyboard's Exit is the menu's key as bound (a key cap with its name when the game has no icon for it)
    local mk = ctx.keys and ctx.keys.binding("menu") or "F3"
    ui.menuKey = mk
    for set, list in pairs(M.HINTS) do
      if set == "kb" and ctx.keys then
        local l = {}
        for i, h in ipairs(list) do l[i] = h end
        local mods, key = ctx.keys.parse(mk)
        local k = key and ctx.keys.BY_ENUM[key]
        local plain = k and next(mods) == nil
        l[#l] = { { "PC/KeyIcon_KeyBoard_" .. (plain and k.fkey or "None") }, "Exit", ctx.keys.show(mk) }
        list = l
      end
      ui.keys[set] = hints(list)
    end
  end
  make_keys()
  ui.rekey = make_keys
  return ui
end

-- how wide a line of text is drawn, in layout units, at size (points: 4/3 of a unit each): a CJK character a full
-- em, a Hangul one nearly, Cyrillic and Latin about half (Rajdhani and Supermolot are narrow)
function M.text_width(t, size)
  local ok, n = pcall(function()
    local n = 0
    for _, cp in utf8.codes(t) do n = n + (cp >= 0x2E80 and 1 or cp >= 0x1100 and 0.95 or cp >= 0x400 and 0.55 or 0.47) end
    return n
  end)
  return (ok and n or #t * 0.5) * size * 4 / 3
end
local function show(im, on) try(function() im:SetRenderOpacity(on and 1 or 0) end) end
local function show_all(list, on) for _, x in ipairs(list) do show(x, on) end end
local function render()
  local s, ui = M.state, M.state.ui
  if not ui then return end
  local tint = ui.tint
  local tk, t = tab_of(s.sel)
  -- the selection kept on screen, within its tab
  if s.top < t.first or s.top > t.last then s.top = t.first end
  if s.sel < s.top then s.top = s.sel end
  if s.sel > s.top + M.VISIBLE - 1 then s.top = s.sel - M.VISIBLE + 1 end
  -- (and no empty rows below a tab's end while rows above are scrolled off)
  if s.top > t.first and t.last - s.top + 1 < M.VISIBLE then s.top = math.max(t.first, t.last - M.VISIBLE + 1) end
  -- the tab strip names it plain; its own header keeps the experimental mark
  local title = tab_name(t.name)
  if t.name == "Spawner" then title = title .. " (Experimental)" end
  try(function() set_text(ui.context, title); set_text(ui.counter, string.format("%d / %d", s.sel - t.first + 1, t.last - t.first + 1)) end)
  show(ui.context, get("menuGrouped") ~= false); show(ui.counter, get("menuGrouped") ~= false)
  local langShown
  for k, tab in ipairs(ui.tabs) do
    local on = k == tk
    show_all(tab.focus, on)
    if on then tint(tab.txt, 0.022, 0.025, 0.05) else tint(tab.txt, 0.62, 0.63, 0.65) end
  end
  for i = 1, M.VISIBLE do
    local r = ui.rows[i]
    local idx = s.top + i - 1
    local row = idx <= t.last and M.ROWS[idx] or nil
    local on = row ~= nil and idx == s.sel
    local dim = row and M.dimmed(row)
    show_all(r.focus, on)
    local lab, val = row and label_of(row) or "", row and (row.key or row.select or row.kind == "group") and value_text(row) or ""
    -- (the Language row's value: its name in its own font, over the row's empty one)
    local lv = row and row.key == "language" and ui.langVal and ui.langVal[get("language") or "en"] or nil
    -- (too long for one line at 17: the smaller label)
    local small = r.labS and M.text_width(lab, 17) > 360
    try(function()
      set_text(r.lab, small and "" or lab); set_text(r.val, lv and "" or val)
      if r.labS then set_text(r.labS, small and lab or "") end
    end)
    if lv then
      langShown = lv
      local up = ui.langUp and ui.langUp[get("language") or "en"] or 0
      try(function() lv.Slot:SetPosition({ X = ui.vc * ui.K, Y = (ui.r0 + (i - 1) * ui.rh + ui.bh / 2 + 18 / 12 - 18 * up) * ui.K }) end)
      if on then tint(lv, 0.022, 0.025, 0.05) else tint(lv, 0.85, 0.85, 0.86) end
    end
    -- (no arrows on a key: Enter takes a new one; none on a picked NPC either)
    local arrows = on and val ~= "" and row.kind ~= "key" and row.kind ~= "pad" and not row.select
    show(r.la, arrows); show(r.ra, arrows)
    if on then
      local c = dim and 0.43 or 0.022
      tint(r.lab, c, c, dim and 0.46 or 0.05); tint(r.val, c, c, dim and 0.46 or 0.05)
      if r.labS then tint(r.labS, c, c, dim and 0.46 or 0.05) end
      tint(r.la, 0.02, 0.32, 0.9); tint(r.ra, 0.02, 0.32, 0.9)
    else
      -- a sub-setting (its label indented) a shade dimmer
      local c = dim and 0.23 or (lab:sub(1, 1) == " " and 0.48 or 0.6)
      local v = dim and 0.38 or 0.85
      tint(r.lab, c, c, c * 1.03); tint(r.val, v, v, v + 0.01)
      if r.labS then tint(r.labS, c, c, c * 1.03) end
    end
  end
  for _, lv in pairs(ui.langVal or {}) do show(lv, lv == langShown) end
  local cur = M.ROWS[s.sel]
  try(function() set_text(ui.help, cur and help_of(cur) or "") end)
  -- its avatar on the Spawner tab (the play-as menu's picture): the first candidate the game has, else none
  local paths = t.name == "Spawner" and cur and cur.select and ctx.enemies and ctx.enemies.portrait_paths
    and ctx.enemies.portrait_paths(cur.select) or nil
  if paths and #paths > 0 then
    if ui.portraitFor ~= cur.select and (not ui.portraitRetry or os.clock() >= ui.portraitRetry) then
      ui.portraitFor = cur.select
      ui.portraitOk = false
      for _, ppath in ipairs(paths) do
        local full = ppath:find("%.") and ppath or (ppath .. "." .. (ppath:match("[^/]+$") or ""))
        local tex = try(function() return StaticFindObject(full) end)
        if valid(tex) and try(function() ui.portraitImg:SetBrushFromTexture(tex, false); return true end) then
          ui.portraitOk = true
          break
        end
      end
      if not ui.portraitOk then
        log("menu: no portrait for " .. tostring(cur.select) .. " (" .. #paths .. " paths tried, none loaded)")
        ui.portraitFor = nil -- retry when loading is safe or the asset becomes available
        ui.portraitRetry = os.clock() + 10
      end
    end
  else
    if t.name == "Spawner" and cur and cur.select and cur.select ~= "custom" and ui.noPortraitFor ~= cur.select then
      ui.noPortraitFor = cur.select
      log("menu: no portrait for " .. tostring(cur.select) .. " (no known path)")
    end
    ui.portraitFor = nil
  end
  show(ui.portraitImg, paths ~= nil and #paths > 0 and ui.portraitOk == true)
  local padSet = ctx.tune.menuPadIcons == "xbox" and "xbox" or "playstation"
  for set, list in pairs(ui.keys) do show_all(list, set == (s.pad and padSet or "kb")) end
  -- the scroll bar, only on a tab longer than the screen
  local count = t.last - t.first + 1
  local long = count > M.VISIBLE
  show(ui.trackBg, long); show(ui.thumb, long)
  if long then
    local tr, K = ui.track, ui.K
    local th = tr.h * M.VISIBLE / count
    local ty = tr.y + (tr.h - th) * (s.top - t.first) / (count - M.VISIBLE)
    try(function()
      ui.thumbSlot:SetPosition({ X = tr.x * K, Y = ty * K })
      ui.thumbSlot:SetSize({ X = 2 * K, Y = th * K })
    end)
  end
end

-- ---- open, close, her input held ----
local function controller(pawn)
  local gs = ctx.statics and ctx.statics() or StaticFindObject("/Script/Engine.Default__GameplayStatics")
  return gs, valid(gs) and try(function() return gs:GetPlayerController(pawn, 0) end)
end
local function pause(pawn, on)
  local s = M.state
  local gs, pc = controller(pawn)
  if not valid(gs) then return end
  if on and not s.paused then
    s.paused = { pawn = pawn, pc = pc }
    if valid(pc) then
      try(function() pc:SetIgnoreMoveInput(true) end)
      try(function() pc:SetIgnoreLookInput(true) end)
      try(function() pawn:DisableInput(pc) end)
      -- the mouse: its cursor shown, free of the viewport's capture (game and UI), the clicks still read as keys
      s.paused.cursor = try(function() return pc.bShowMouseCursor end)
      try(function() pc.bShowMouseCursor = true end)
      local wbl = try(function() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end)
      if valid(wbl) then try(function() wbl:SetInputMode_GameAndUIEx(pc, nil, 0, false) end) end
    end
    -- the world stopped under it (tune.menuPause): the game paused, her actor ticking through it (the menu runs on her
    -- tick, and the mod's own work waits too: main.lua's game_tick runs only the menu meanwhile). A pause already on
    -- (the game's own) is left to the game
    if ctx.tune.menuPause ~= false and valid(pawn) and try(function() return gs:IsGamePaused(pawn) end) == false then
      s.paused.tick = try(function() return pawn.PrimaryActorTick.bTickEvenWhenPaused end)
      if s.paused.tick ~= nil then
        if not s.paused.tick then try(function() pawn:SetTickableWhenPaused(true) end) end
        if try(function() return pawn.PrimaryActorTick.bTickEvenWhenPaused end) == true then
          s.paused.world = try(function() return gs:SetGamePaused(pawn, true) end) == true
        end
        if not s.paused.world and not s.paused.tick then try(function() pawn:SetTickableWhenPaused(false) end) end
      end
      log("menu: the game " .. (s.paused.world and "paused" or "didn't pause"))
    end
  elseif not on and s.paused then
    local p = s.paused
    s.paused = nil
    if valid(p.pc) then
      try(function() p.pc:ResetIgnoreMoveInput() end)
      try(function() p.pc:ResetIgnoreLookInput() end)
      if valid(pawn) then try(function() pawn:EnableInput(p.pc) end) end
      try(function() p.pc.bShowMouseCursor = p.cursor == true end)
      local wbl = try(function() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end)
      if valid(wbl) then try(function() wbl:SetInputMode_GameOnly(p.pc) end) end
    end
    if p.world then
      if valid(pawn) then try(function() gs:SetGamePaused(pawn, false) end) end
      if valid(p.pawn) then try(function() p.pawn:SetTickableWhenPaused(p.tick == true) end) end
    end
  end
end
-- the game paused by the menu (main.lua's game_tick runs only the menu then)
function M.pausing() return M.state.open and M.state.paused ~= nil and M.state.paused.world == true end
local function waiting_for_text()
  local g = ctx.gore
  local state = g and g.native_state and g.native_state()
  return state == "init" or state == "waiting"
end

local function show_menu(reuse)
  log("menu: making it: first draw")
  render()
  log("menu: making it: on screen")
  local w = M.state.ui.w
  w:SetVisibility(3) -- clicks reach the game's input, read in M.tick
  if not reuse then w:AddToViewport(960) end
  if not w:IsInViewport() then error("widget did not enter the viewport", 0) end
end

function M.open(pawn)
  local s = M.state
  if s.open then return end
  if waiting_for_text() then
    if not s.pending then log("menu: waiting for SBSlice startup") end
    s.pending = true
    return
  end
  s.pending = nil
  log("menu: opening")
  local ok, err = pcall(function()
    local gs, pc = controller(pawn)
    if not (valid(gs) and valid(pc)) then error("no player controller", 0) end
    if ctx.reload_tune then ctx.reload_tune() end
    M.refresh()
    local reuse = s.ui and valid(s.ui.w) and s.ui.w:IsInViewport()
    if reuse and ctx.keys and s.ui.menuKey ~= ctx.keys.binding("menu") then
      s.ui.w:RemoveFromParent()
      reuse = false
    end
    if not reuse then
      s.ui = nil
      if not text_by() then
        error("no usable FText constructor (see SBSlice startup and FText messages in UE4SS.log)", 0)
      end
      s.ui = build()
    else
      -- Icons missing at build may have been loaded by the game since.
      local missed = {}
      for path in pairs(M.missingIcons) do missed[#missed + 1] = path end
      local found = false
      for _, path in ipairs(missed) do if M.icon_tex(path) then found = true end end
      if found then s.ui.rekey() end
    end
    if not selectable(s.sel) then s.sel = 2 end
    show_menu(reuse)
  end)
  if not ok then
    if s.ui and valid(s.ui.w) then try(function() s.ui.w:RemoveFromParent() end) end
    s.ui = nil
    log("menu: couldn't open: " .. tostring(err))
    return
  end
  s.open, s.held, s.changed, s.swallow = true, {}, {}, true
  s.tickAt = os.clock()
  pause(pawn, true)
  log("menu: opened")
end
local function capture_end()
  M.state.capture = nil
  if ctx.keys then ctx.keys.capture = nil end
  -- (the key just taken, still down, isn't a press in the menu)
  M.state.swallow = true
end
function M.close(pawn)
  local s = M.state
  if not s.open then return end
  if s.capture then capture_end() end
  s.open = false
  if s.ui and valid(s.ui.w) then try(function() s.ui.w:SetVisibility(1) end) end
  pause(pawn, false)
  local names = {}
  for k in pairs(s.changed) do names[#names + 1] = k .. "=" .. tostring(get(k)) end
  table.sort(names)
  if #names > 0 then
    save()
    log("menu: closed, saved to menu.lua: " .. table.concat(names, " "))
    if ctx.reload_tune then ctx.reload_tune() end
  else
    log("menu: closed, nothing changed")
  end
end
-- pad: opened from the controller (its key hints shown till a key is pressed)
function M.toggle(pawn, pad)
  local now = os.clock()
  if now - M.state.toggled < 0.3 then return end
  M.state.toggled = now
  if M.state.pending then
    M.state.pending = nil
    log("menu: cancelled the pending open")
    return
  end
  if not M.state.open then M.state.pad = pad == true end
  if M.state.open then M.close(pawn) else M.open(pawn) end
end

local function toggle_group(row)
  local g = ctx.tune.spawner or {}
  local ids = {}
  if ctx.enemies and ctx.enemies.pick_groups then for _, gr in ipairs(ctx.enemies.pick_groups()) do ids[#ids + 1] = gr.id end end
  local collapsed = eff_collapsed()
  if collapsed[row.group] then
    -- unfolding: fold everything else (only one group open at a time)
    local open = {}
    for _, id in ipairs(ids) do open[id] = id ~= row.group end
    collapsed = open
  else
    collapsed[row.group] = true
  end
  g.collapsed = collapsed
  if not ctx.tune.spawner then ctx.tune.spawner = g end
  set("spawner.collapsed", collapsed)
  M.state.changed["spawner.collapsed"] = true
  log("menu: Spawner group " .. tostring(row.group) .. (collapsed[row.group] and " folded" or " unfolded"))
  M.refresh()
end

local function step(dir)
  local s = M.state
  local row = M.ROWS[s.sel]
  if row and row.kind == "group" then toggle_group(row); render(); return end
  if not row or not row.key or row.kind == "key" or row.kind == "pad" then return end
  local previous = get(row.key)
  local v = previous
  if row.kind == "bool" then v = not (v == true)
  elseif row.kind == "list" then
    if #row.values == 0 then return end
    local k = 1
    for i, x in ipairs(row.values) do if x == v then k = i end end
    v = row.values[(k - 1 + dir) % #row.values + 1]
  else
    local nv = (tonumber(v) or row.min) + dir * row.step
    -- (a num row without max is uncapped above: Struggle Length has no upper limit)
    if row.max ~= nil then nv = math.min(row.max, nv) end
    v = math.max(row.min, nv)
    v = math.floor(v / row.step + 0.5) * row.step
    if row.step >= 1 then v = math.floor(v + 0.5) end
    -- (whole percents stored clean: 0.27, not 0.27000000000000002)
    if row.pct then v = math.floor(v * 100 + 0.5) / 100 end
  end
  set(row.key, v)
  if row.key == "dev" or row.key == "menuGrouped" then M.refresh() end
  -- (another language: the menu made again, in its strings and fonts)
  if row.key == "language" then
    local old = s.ui
    local function redraw()
      s.ui = build()
      show_menu(false)
    end
    for _ = 1, 2 do
      s.ui = nil
      local ok, err = pcall(redraw)
      if ok then
        if old and valid(old.w) then try(function() old.w:RemoveFromParent() end) end
        s.changed[row.key] = true
        return
      end
      if s.ui and valid(s.ui.w) then try(function() s.ui.w:RemoveFromParent() end) end
      log("menu: couldn't rebuild for the new language: " .. tostring(err))
    end
    s.ui = old
    set(row.key, previous)
    return
  end
  s.changed[row.key] = true
  -- (a row whose change shows at once on what is already out: its function on gore)
  if row.apply and ctx.gore and ctx.gore[row.apply] then
    local ok, err = pcall(ctx.gore[row.apply])
    if not ok then log("menu: " .. row.apply .. " failed: " .. tostring(err)) end
  end
  render()
end
local function press(pawn)
  local s = M.state
  local row = M.ROWS[s.sel]
  if not row then return end
  if row.call then
    -- (a module's function: "bosses.spawn_pick" is ctx.bosses.spawn_pick(pawn))
    local m, f = row.call:match("^(%w+)%.([%w_]+)$")
    local fn = m and ctx[m] and ctx[m][f]
    if fn then
      local ok, err = pcall(fn, pawn)
      log("menu: " .. row.label .. (ok and "" or (" failed: " .. tostring(err))))
    else
      log("menu: " .. row.label .. ": " .. tostring(row.call) .. " not loaded")
    end
  elseif row.button == "balanced" then
    local values = {
      ["gore.enabled"] = true, ["gore.noSplits"] = false, ["gore.bladeFollow"] = 0.35,
      ["gore.death.limb"] = 55, ["gore.death.head"] = 20, ["gore.death.torso"] = 10, ["gore.death.split"] = 15,
      ["gore.oddsNear.enabled"] = true, ["gore.oddsNear.floor"] = 0.5, ["gore.bluntRagdoll"] = false,
      ["gore.smash.enabled"] = true, ["gore.smash.overrideTargets"] = true, ["gore.smash.always"] = false,
      ["gore.smash.targetWeights.limb"] = 55, ["gore.smash.targetWeights.head"] = 30, ["gore.smash.targetWeights.torso"] = 15,
    }
    for key, value in pairs(values) do
      set(key, value)
      s.changed[key] = true
    end
    log("menu: applied Balanced Cut Preset")
    render()
  elseif row.button == "close" then M.close(pawn)
  elseif row.button == "reset" then
    os.remove(M.PATH)
    s.changed = {}
    if ctx.reload_tune then ctx.reload_tune() end
    log("menu: back to settings.lua (menu.lua deleted)")
    M.refresh()
    render()
  elseif row.kind == "group" then
    toggle_group(row)
    render()
  elseif row.select then
    -- the play-as menu's picker: Enter on a name picks it (Spawn makes Spawn Count of them)
    set("spawner.pick", row.select)
    s.changed["spawner.pick"] = true
    log("menu: Spawn picks " .. tostring(row.select))
    render()
  elseif row.kind == "bool" or row.kind == "list" then step(1)
  elseif row.kind == "pad" then
    -- (read in M.tick: nothing counts till every button is up, A included)
    s.capture = { id = row.id, key = row.key, pad = true, combo = {}, ready = false, t = os.clock(), min = row.min, max = row.max }
    render()
  elseif row.kind == "key" and ctx.keys and s.pad then
    -- (the mod's keys are keyboard keys: A on a controller waited 10 s for one)
    log("menu: " .. tostring(row.id) .. ": a keyboard key, changed from the keyboard")
  elseif row.kind == "key" and ctx.keys then
    -- the next key pressed (keys.lua hands it here instead of to its action)
    s.capture = { id = row.id, key = row.key, t = os.clock() }
    ctx.keys.capture = function(combo)
      local c = s.capture
      capture_end()
      if not c then return end
      local old = ctx.keys.binding(c.id)
      local others = ctx.keys.on_combo(combo, c.id)
      set(c.key, combo)
      s.changed[c.key] = true
      local swapped = {}
      for _, a in ipairs(others) do
        set("keys." .. a.id, old)
        s.changed["keys." .. a.id] = true
        swapped[#swapped + 1] = a.label
      end
      log(string.format("menu: %s on %s%s", c.id, combo, #swapped > 0 and (" (" .. table.concat(swapped, ", ") .. " moved to " .. old .. ")") or ""))
      render()
    end
    render()
  end
end
-- the tab's rows back to settings.lua's values (R / Y / Triangle), applied at once; menu.lua drops them on closing
local function reset_tab()
  local s = M.state
  local base = ctx.base_tune and ctx.base_tune()
  if not base then log("menu: tab reset: settings couldn't be read"); return end
  local _, t = tab_of(s.sel)
  local n, applies = 0, {}
  local resetRows = {}
  for i = t.first, t.last do resetRows[#resetRows + 1] = M.ROWS[i] end
  if t.name == "Spawner" then
    for _, row in ipairs(M.ALL or {}) do if row.ingroup then resetRows[#resetRows + 1] = row end end
    set("spawner.collapsed", nil); s.changed["spawner.collapsed"] = true
  end
  for _, row in ipairs(resetRows) do
    if row.key then
      local v = get_in(base, row.key)
      -- (a key unset in settings.lua goes back to its default: unset here too)
      if (v ~= nil or row.kind == "key") and v ~= get(row.key) then
        set(row.key, v); s.changed[row.key] = true; n = n + 1
        if row.apply then applies[row.apply] = true end
      end
    end
  end
  for fn in pairs(applies) do
    if ctx.gore and ctx.gore[fn] then
      local ok, err = pcall(ctx.gore[fn])
      if not ok then log("menu: " .. fn .. " failed: " .. tostring(err)) end
    end
  end
  log(string.format("menu: %s tab reset to settings.lua (%d changed)", t.name, n))
  M.refresh()
  render()
end
-- up/down within the tab (round from its last row to its first), the tabs round too
local function move(dir)
  local s = M.state
  local _, t = tab_of(s.sel)
  local i = s.sel
  repeat
    i = i + dir
    if i > t.last then i = t.first elseif i < t.first then i = t.last end
  until selectable(i)
  s.sel = i
  render()
end
local function switch(dir)
  local s = M.state
  local T = tabs()
  local k = (tab_of(s.sel) - 1 + dir) % #T + 1
  s.sel, s.top = T[k].first, T[k].first
  render()
end

-- the mouse: a row or tab under it (once it moves) is picked, a click on a tab opens it, on a row's arrows steps it,
-- elsewhere on a row presses it (as Enter); the wheel moves up and down. Hit-tested here against the layout (the
-- widgets aren't hit-testable), its position in layout units
local function mouse(pawn, pc, down)
  local s, ui = M.state, M.state.ui
  if not ui then return end
  M.wll = valid(M.wll) and M.wll or StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
  local p = valid(M.wll) and try(function() return M.wll:GetMousePositionOnViewport(ui.gi) end)
  if not p then return end
  local x, y = p.X / ui.K, p.Y / ui.K
  local moved = s.mx ~= nil and math.abs(x - s.mx) + math.abs(y - s.my) > 2
  s.mx, s.my = x, y
  local lmb = down("LeftMouseButton")
  local click = lmb and not s.lmb
  s.lmb = lmb
  local function just(k) return try(function() return pc:WasInputKeyJustPressed({ KeyName = FName(k) }) end) == true end
  local wheel = just("MouseScrollUp") and -1 or just("MouseScrollDown") and 1 or nil
  if (moved or click or wheel) and s.pad then s.pad = false; render() end
  if wheel then move(wheel); return end
  if not (moved or click) then return end
  local tk, t = tab_of(s.sel)
  for k in ipairs(ui.tabs) do
    local ty = ui.r0 + (k - 1) * ui.rh
    if x >= 101 and x <= 309 and y >= ty and y <= ty + ui.bh then
      if click and k ~= tk then switch(k - tk) end
      return
    end
  end
  for i = 1, M.VISIBLE do
    local ry = ui.r0 + (i - 1) * ui.rh
    if x >= 385 and x <= 1175 and y >= ry and y <= ry + ui.bh then
      local idx = s.top + i - 1
      if idx > t.last or not selectable(idx) then return end
      if s.sel ~= idx then s.sel = idx; render() end
      if click then
        if x >= ui.vc - 215 and x <= ui.vc - 120 then step(-1)
        elseif x >= ui.vc + 120 and x <= ui.vc + 215 then step(1)
        else press(pawn) end
      end
      return
    end
  end
end
M.FG_S = 0.1
-- every tick of hers: the open combo on the controller, and the menu's keys while it is open (a key held repeats)
function M.tick(pawn)
  local s = M.state
  s.tickAt = os.clock()
  if s.pending and not waiting_for_text() then M.open(pawn) end
  -- (main.lua's watchdog unpaused the game: her tick had stopped under the menu's pause)
  if s.unstuck then
    s.unstuck = nil
    log("menu: her tick stopped under the menu's pause: unpaused, closed")
    if s.open then M.close(pawn) end
    return
  end
  local _, pc = controller(pawn)
  if not valid(pc) then return end
  local function down(name) return try(function() return pc:IsInputKeyDown({ KeyName = FName(name) }) end) == true end
  local pad = ctx.tune.menuPad
  if type(pad) == "table" and #pad > 0 and not s.capture then
    local all = true
    for _, k in ipairs(pad) do if not down(k) then all = false; break end end
    if all and not s.padWas then M.toggle(pawn, true) end
    s.padWas = all
  end
  -- (arrows pressed with the menu shut, or while a key is being taken, don't wait for it)
  if ctx.keys and (not s.open or s.capture) and #ctx.keys.nav > 0 then ctx.keys.nav = {} end
  if not s.open then return end
  local now = os.clock()
  -- the game's window put behind another (alt-tab): closed, her input given back. Left open, the game's pause on losing
  -- focus stopped her tick, which this runs on, and the menu stood frozen over it (reported). Asked of sbslice.dll
  -- (Windows' foreground window) every FG_S s
  if now >= (s.fgNext or 0) then
    s.fgNext = now + M.FG_S
    local g = ctx.gore
    local r = g and g.native_ready and g.native_ready() and g.command and g.command("K")
    if type(r) == "string" and r:match(" fg0") then
      log("menu: the game's window lost focus (alt-tab): closed")
      s.focusLost = true -- keep the transition even if the game stops ticking in the background
      M.close(pawn)
      return
    end
  end
  -- waiting for a key to bind: only Backspace / B (cancel) is read, and it gives up after 10 s
  if s.capture and s.capture.pad then
    local c = s.capture
    local held = {}
    for _, k in ipairs(M.PAD) do if down(k) then held[#held + 1] = k end end
    local bs = down("BackSpace")
    if not c.ready then
      if #held == 0 then c.ready = true end
    elseif #held > 0 then
      -- the buttons in the order they went down, up to max
      for _, k in ipairs(held) do
        local have = false
        for _, x in ipairs(c.combo) do if x == k then have = true end end
        if not have and #c.combo < c.max then c.combo[#c.combo + 1] = k; c.t = now; render() end
      end
    elseif #c.combo > 0 then
      -- all let go: taken, or (one button) B cancels, anything else too few
      local combo = c.combo
      if #combo >= c.min then
        local old = get(c.key)
        set(c.key, combo)
        s.changed[c.key] = true
        log(string.format("menu: %s on %s (was %s)", c.id, table.concat(combo, "+"), type(old) == "table" and table.concat(old, "+") or tostring(old)))
        capture_end()
      elseif #combo == 1 and combo[1] == "Gamepad_FaceButton_Right" then
        log("menu: " .. c.id .. " not changed (cancelled)")
        capture_end()
      else
        log(string.format("menu: %s needs %d buttons held together, got %d", c.id, c.min, #combo))
        c.combo = {}
      end
      render()
      return
    end
    if bs or now - c.t > 10 then
      log("menu: " .. c.id .. " not changed (" .. (bs and "cancelled" or "no buttons in 10 s") .. ")")
      capture_end()
      render()
    end
    return
  end
  if s.capture then
    local back = false
    for _, k in ipairs(M.KEYS.back) do if down(k) then back = true end end
    if back or now - s.capture.t > 10 then
      log("menu: key not changed (" .. (back and "cancelled" or "no key in 10 s") .. ")")
      capture_end()
      render()
    end
    return
  end
  if not s.swallow then mouse(pawn, pc, down) end
  if ctx.keys and #ctx.keys.nav > 0 then
    local nav = ctx.keys.nav
    ctx.keys.nav = {}
    if s.pad then s.pad = false; render() end
    for _, d in ipairs(nav) do
      if d == "up" then move(-1) elseif d == "down" then move(1) elseif d == "left" then step(-1) else step(1) end
    end
    s.arrow = { what = nav[#nav], next = now + 0.4 }
  end
  -- an arrow held repeats as the controller's do: its state asked of sbslice.dll (Windows' own, the engine never sees
  -- it), only while one is held and only as a repeat is due
  local ar = s.arrow
  if ar and now >= ar.next then
    local g = ctx.gore
    local r = g and g.native_ready and g.native_ready() and g.command and g.command("K26,28,25,27")
    local bits = type(r) == "string" and r:match("^ok ([01][01][01][01])")
    local at = ({ up = 1, down = 2, left = 3, right = 4 })[ar.what]
    if bits and bits:sub(at, at) == "1" then
      ar.next = now + 0.08
      if at == 1 then move(-1) elseif at == 2 then move(1) elseif at == 3 then step(-1) else step(1) end
    else s.arrow = nil end
  end
  if not s.open then return end
  for what, names in pairs(M.KEYS) do
    local on = false
    local pad
    for _, k in ipairs(names) do if down(k) then on = true; pad = k:sub(1, 7) == "Gamepad"; break end end
    local h = s.held[what]
    -- the key hints follow the last key used
    if on and not h and pad ~= s.pad then s.pad = pad; render() end
    if not on then s.held[what] = nil
    elseif s.swallow and not h then s.held[what] = { at = now, next = math.huge } -- down as it opened: not a press
    elseif not h or now >= h.next then
      s.held[what] = { at = h and h.at or now, next = now + (h and 0.08 or 0.4) }
      if what == "up" then move(-1) elseif what == "down" then move(1)
      elseif what == "tabl" and not h then switch(-1) elseif what == "tabr" and not h then switch(1)
      elseif what == "left" then step(-1) elseif what == "right" then step(1)
      elseif what == "ok" and not h then press(pawn)
      elseif what == "reset" and not h then reset_tab()
      elseif what == "back" and not h then M.close(pawn); return end
    end
  end
  s.swallow = false
end

return M
