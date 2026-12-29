-- Outfit post-process animation and physics controls.
return function(M, get_guards, get_ctx)
local function try(...) local f = get_guards(); return f(...) end
local function valid(...) local _, f = get_guards(); return f(...) end
local function ctx() return get_ctx and get_ctx() or nil end
-- the outfit's post-process AnimBP (CH_P_EVE_09_AnimBP) poses the rig's Dm- drivers after her arms and legs. A split
-- half has too few other helpers, so some of its sinks are on drivers of the limbs it keeps (Dm-R-Trape, Dm-R-AX2-Root:
-- "a sink ... a Dm- driver moves" in the harness): as those limbs flailed in the ragdoll the drivers carried the
-- collapsed skin out through the lid, spikes and patches over the cut face (playtest). Off on both halves before the
-- cut (prep waits 3 frames), so the drivers hold their place on the spine and pelvis as the harness has them; back on
-- for her when the split is undone or she is reused
-- the outfit's KawaiiPhysics (its post-process AnimBP: Raven's suit, CH_P_EVE_11, swings its front flap, back tail and
-- thigh charm with it) off while the body is a ragdoll: it chased bones the ragdoll flung about, and her front flap,
-- a chain with no bodies of its own, jumped about like crazy (playtest, Play As Raven). Each node's Alpha 0 (the bones
-- then ride their parents as animated), back to what it was with on. The ControlRig node moving her Dm- drivers runs
-- on. Nodes found by their struct type, once a class (up through its parents). Returns how many were switched
-- (class address -> its nodes' names; "instance:node" -> its Alpha before. Module fields: gore.lua is at Lua's local limit)
M.kawaiiNodes, M.kawaiiWas = {}, {}
function M.kawaii(mesh, on)
  local kawaiiNodes, kawaiiWas = M.kawaiiNodes, M.kawaiiWas
  local inst = valid(mesh) and try(function() return mesh:GetPostProcessInstance() end)
  if not valid(inst) then return 0 end
  local cls = try(function() return inst:GetClass() end)
  local ca = cls and try(function() return cls:GetAddress() end)
  if not ca then return 0 end
  local names = kawaiiNodes[ca]
  if not names then
    names = {}
    local c = cls
    for _ = 1, 4 do
      if not valid(c) then break end
      try(function() c:ForEachProperty(function(p)
        local st = try(function() return p:GetStruct():GetFName():ToString() end)
        if st == "AnimNode_KawaiiPhysics" then names[#names + 1] = p:GetFName():ToString() end
      end) end)
      c = try(function() return c:GetSuperStruct() end)
      local cn = valid(c) and try(function() return c:GetFName():ToString() end)
      if not cn or cn == "AnimInstance" or cn == "SBAnimInstance" then break end
    end
    kawaiiNodes[ca] = names
  end
  local ia = try(function() return inst:GetAddress() end) or 0
  local n = 0
  for _, nm in ipairs(names) do
    local key = string.format("%x:%s", ia, nm)
    local ok = try(function()
      local node = inst[nm]
      if not on then
        if kawaiiWas[key] == nil then kawaiiWas[key] = node.Alpha end
        node.Alpha = 0
      else
        node.Alpha = kawaiiWas[key] or 1
        kawaiiWas[key] = nil
      end
      return true
    end)
    if ok then n = n + 1 end
  end
  return n, #names
end

M.rigoff, M.rigoffSeen, M.rigPending = {}, {}, {}

local function rig_key(mesh)
  return try(function() return mesh:GetAddress() end) or mesh
end

local function rig_cancel_pending(key)
  local pending = M.rigPending
  if not pending or #pending == 0 then return false end
  local removed = false
  for i = #pending, 1, -1 do
    local list = pending[i].list
    for j = #list, 1, -1 do
      if list[j].key == key then table.remove(list, j); removed = true end
    end
    if #list == 0 then table.remove(pending, i) end
  end
  return removed
end

function M.rig(mesh, on)
  if not valid(mesh) then return false end
  local key = rig_key(mesh)
  M.rigoff = M.rigoff or {}
  M.rigoffSeen = M.rigoffSeen or {}
  if not on then
    local wasPending = rig_cancel_pending(key)
    -- Never record a component whose post-process AnimBP was already disabled before we touched it,
    -- unless it is still disabled only because our own deferred re-enable was pending.
    if not wasPending and not M.rigoffSeen[key] and try(function() return mesh.bDisablePostProcessBlueprint end) == true then
      return true
    end
  end
  local ok = try(function() mesh:SetDisablePostProcessBlueprint(not on); return true end) == true
  if not ok then
    ok = try(function()
      if mesh.bDisablePostProcessBlueprint ~= nil then
        mesh.bDisablePostProcessBlueprint = not on
        return true
      end
    end) == true
  end
  if not on and ok and not M.rigoffSeen[key] then
    M.rigoffSeen[key] = true
    M.rigoff[#M.rigoff + 1] = mesh
  end
  return ok
end

function M.rig_back(delaySec)
  local list = M.rigoff or {}
  M.rigoff, M.rigoffSeen = {}, {}
  if #list == 0 then return end
  if type(delaySec) == "number" and delaySec > 0 then
    local c = ctx()
    local entries = {}
    for _, m in ipairs(list) do
      if valid(m) then
        local held = c and c.keep and c.keep(m) or nil
        entries[#entries + 1] = { key = rig_key(m), m = m, held = held }
      end
    end
    if #entries > 0 then
      M.rigPending = M.rigPending or {}
      M.rigPending[#M.rigPending + 1] = { at = os.clock() + delaySec, list = entries }
    end
    return
  end
  for _, m in ipairs(list) do M.rig(m, true) end
end

function M.rig_tick()
  local pending = M.rigPending
  if not pending or #pending == 0 then return end
  local now = os.clock()
  local c = ctx()
  local seen = M.rigoffSeen or {}
  for i = #pending, 1, -1 do
    local p = pending[i]
    if now >= p.at then
      table.remove(pending, i)
      for _, it in ipairs(p.list) do
        if not seen[it.key] then
          local obj = nil
          if it.held and c and c.held then
            if c.held(it.held) and valid(it.held.obj) then obj = it.held.obj end
          elseif not it.held and valid(it.m) then
            obj = it.m
          end
          if obj then M.rig(obj, true) end
        end
      end
    end
  end
end

-- A new world can free old meshes and reuse object addresses. Drop references and derived state without probing them.
function M.outfit_forget()
  M.rigoff, M.rigoffSeen, M.rigPending, M.kawaiiWas, M.kawaiiNodes = {}, {}, {}, {}, {}
end
end
