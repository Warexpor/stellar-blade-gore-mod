-- Blunt smash XXTB / PostProcess AnimBP ordering, deferred re-enable, JALI face guard, and reload cancellation.
local T = require("smash_world").boot([[
s.gore.smash = { enabled = true, always = true }
s.active.animated = false
s.gore.afterHits = { enabled = false }
s.deathMoves = false
s.gore.blood = false
]])
local F, E, G, pawn = T.F, T.E, T.G, T.pawn
local print, fails = F.say, 0
local function check(c, what)
  print((c and "ok   " or "FAIL ") .. what)
  if not c then fails = fails + 1 end
end
local function frames(n) for _ = 1, n do F.step(1 / 60); G.tick(pawn); G.pump() end end

-- Track exact call ordering for PostProcess disable vs HideBoneByName / UnHideBoneByName.
local ops = {}
local function attach_rig(comp, tag, initialDisabled, hasPost)
  comp.bDisablePostProcessBlueprint = initialDisabled
  comp.SetDisablePostProcessBlueprint = function(self, off)
    self.bDisablePostProcessBlueprint = off and true or false
    ops[#ops + 1] = { t = F.t, tag = tag, op = off and "rig_off" or "rig_on" }
  end
  if hasPost then
    local inst = F.obj(tag .. "_ABP", "XXTB_Core_ABP_C")
    comp.GetPostProcessInstance = function() return inst end
  end
  local oldHide = comp.HideBoneByName
  comp.HideBoneByName = function(self, b, opt)
    ops[#ops + 1] = { t = F.t, tag = tag, op = "hide:" .. tostring(b) }
    if oldHide then return oldHide(self, b, opt) end
  end
  local oldUnhide = comp.UnHideBoneByName
  comp.UnHideBoneByName = function(self, b)
    ops[#ops + 1] = { t = F.t, tag = tag, op = "unhide:" .. tostring(b) }
    if oldUnhide then return oldUnhide(self, b) end
  end
end

attach_rig(E.mesh, "body", false, true)
local xxtbOutfit = F.obj("XXTBOutfit", "SkeletalMeshComponent", {
  GetBoneIndex = E.mesh.GetBoneIndex,
})
attach_rig(xxtbOutfit, "xxtb", false, true)
-- Slave component without Bip001-Spine1 directly, but carrying a post-process AnimBP.
local xxtbSlave = F.obj("XXTBSlave", "SkeletalMeshComponent", {
  GetBoneIndex = function() return -1 end,
})
attach_rig(xxtbSlave, "slave", false, true)
-- Component whose post-process AnimBP was ALREADY disabled before smash: must not be re-enabled on recovery.
local alreadyOff = F.obj("PreDisabled", "SkeletalMeshComponent", {
  GetBoneIndex = E.mesh.GetBoneIndex,
})
attach_rig(alreadyOff, "preoff", true, false)

local origInfo = pawn.MeshInfoList
pawn.MeshInfoList = {
  ForEach = function(_, cb)
    cb(1, { get = function() return { MeshSlot = 1, MeshComponent = T.face } end })
    cb(2, { get = function() return { MeshSlot = 2, MeshComponent = xxtbOutfit } end })
    cb(3, { get = function() return { MeshSlot = 3, MeshComponent = xxtbSlave } end })
    cb(4, { get = function() return { MeshSlot = 4, MeshComponent = alreadyOff } end })
  end,
}

local function find_op(tag, op, from)
  for i = from or 1, #ops do
    if ops[i].tag == tag and ops[i].op == op then return i, ops[i] end
  end
end

-- 1. Torso blunt smash disables PostProcess BEFORE HideBoneByName on body + XXTB outfit + slave,
--    and never calls HideBoneByName on the JALI face mesh (hides face via SetVisibility instead).
ops = {}
E.s.sim = true
check(G.smash(pawn, E.mesh, { loc = E.bone("Bip001-Spine2") }, "death") == true, "1: torso smash accepted")
frames(25)
local bodyOff = find_op("body", "rig_off")
local bodyHide = find_op("body", "hide:Bip001-Spine1")
local xxtbOff = find_op("xxtb", "rig_off")
local xxtbHide = find_op("xxtb", "hide:Bip001-Spine1")
check(bodyOff and bodyHide and bodyOff < bodyHide, "1: body PostProcess disabled strictly before HideBoneByName")
check(xxtbOff and xxtbHide and xxtbOff < xxtbHide, "1: XXTB outfit PostProcess disabled strictly before HideBoneByName")
check(xxtbSlave.bDisablePostProcessBlueprint == true, "1: master-posed XXTB slave PostProcess disabled on torso smash")
check(T.face.visible == false and next(T.face.hiddenBones) == nil,
  "1: torso smash hides JALI face via SetVisibility, never HideBoneByName")

-- 2. Recovery unhides bones first and defers PostProcess re-enable by 0.5 s (never same-frame),
--    leaving pre-disabled components disabled.
local beforeClean = #ops + 1
G.cleanup(pawn, E.mesh)
local bodyUnhide = find_op("body", "unhide:Bip001-Spine1", beforeClean)
local bodyOnNow = find_op("body", "rig_on", beforeClean)
check(bodyUnhide ~= nil and bodyOnNow == nil, "2: cleanup unhides bones without same-frame PostProcess re-enable")
check(E.mesh.bDisablePostProcessBlueprint == true and xxtbOutfit.bDisablePostProcessBlueprint == true,
  "2: PostProcess stays disabled during the 0.5 s transform settle window")
frames(20) -- ~0.33 s: still waiting
check(E.mesh.bDisablePostProcessBlueprint == true, "2: PostProcess still disabled at 0.33 s")
frames(20) -- ~0.66 s total: now restored
local bodyOnLater = find_op("body", "rig_on", beforeClean)
check(bodyOnLater and bodyUnhide and bodyUnhide < bodyOnLater, "2: PostProcess re-enables after 0.5 s, strictly after UnHideBoneByName")
check(E.mesh.bDisablePostProcessBlueprint == false and xxtbOutfit.bDisablePostProcessBlueprint == false
  and xxtbSlave.bDisablePostProcessBlueprint == false, "2: all smashed components restore PostProcess after settle")
check(alreadyOff.bDisablePostProcessBlueprint == true and find_op("preoff", "rig_on", beforeClean) == nil,
  "2: pre-disabled component is never erroneously re-enabled")
check(T.face.visible == true, "2: JALI face visibility restored on cleanup")

-- 3. A second smash within the 0.5 s settle window cancels the earlier pending re-enable.
ops = {}
G.smash(pawn, E.mesh, { loc = E.bone("Bip001-Spine2") }, "death")
frames(20)
G.cleanup(pawn, E.mesh)
frames(10) -- 0.17 s into deferred window
G.smash(pawn, E.mesh, { loc = E.bone("Bip001-Spine2") }, "death")
frames(45) -- well past original 0.5 s deadline
check(E.mesh.bDisablePostProcessBlueprint == true and xxtbOutfit.bDisablePostProcessBlueprint == true,
  "3: second smash cancels stale pending re-enable")
G.cleanup(pawn, E.mesh)
frames(45)
check(E.mesh.bDisablePostProcessBlueprint == false and xxtbOutfit.bDisablePostProcessBlueprint == false,
  "3: recovery after second smash still re-enables PostProcess after settle")

-- 4. World reload (G.forget) during the 0.5 s settle window drops pending re-enable without touching freed meshes.
G.cleanup(pawn, E.mesh)
local doomed = F.obj("DoomedMesh", "SkeletalMeshComponent")
G.rig(doomed, false)
G.rig_back(0.5)
doomed.__freed = true
G.forget(nil)
frames(45)
check(#F.errors == 0 and #G.rigPending == 0, "4: world reload cancels pending PostProcess re-enable without probing freed mesh")

pawn.MeshInfoList = origInfo
for _, e in ipairs(F.errors) do print("FAIL hook: " .. e); fails = fails + 1 end
print(fails == 0 and "PASS" or "FAIL")
