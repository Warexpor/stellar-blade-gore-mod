-- Disables Eve's spring-arm wall collision test while she is ragdolled so the camera
-- does not snap into walls when she is launched or lying near geometry.
-- Restored as soon as she leaves ragdoll (or on world change / ragdoll end).
-- Controlled by tune.cameraRagdollWalls (false = through walls, true = game clamp).
return function(goreCtx, valid, try, log, get_tune)
  local st = { on = false }

  local function addr(o)
    return (o and try(function() return o:GetAddress() end)) or nil
  end

  local function is_arm(c)
    if not valid(c) then return false end
    local n = try(function() return c:GetClass():GetFName():ToString() end) or ""
    return n:find("SpringArm", 1, true) ~= nil
  end

  local function boom_of(pawn)
    if not valid(pawn) then return nil end
    local b = try(function() return pawn.CameraBoom end)
    if valid(b) then return b end
    local cam = try(function() return pawn.FollowCamera end)
    local p = valid(cam) and try(function() return cam.AttachParent end) or nil
    if is_arm(p) then return p end
    for _, nm in ipairs({ "SpringArm", "CameraSpringArm", "CameraBoomComp" }) do
      local c = try(function() return pawn[nm] end)
      if valid(c) then return c end
    end
    return nil
  end

  local function is_on(v) return v == true or v == 1 end
  local function is_off(v) return v == false or v == 0 end

  local function flag(b)
    local v = try(function() return b.bDoCollisionTest end)
    if v == nil then v = try(function() return b:GetPropertyValue("bDoCollisionTest") end) end
    return v
  end

  local function set_test(b, on)
    local want = on == true
    for w = 1, 2 do
      if w == 1 then
        try(function() b.bDoCollisionTest = want; return true end)
      else
        try(function() return b:SetPropertyValue("bDoCollisionTest", want) end)
      end
      local v = flag(b)
      if v ~= nil and ((want and is_on(v)) or (not want and is_off(v))) then return true end
    end
    return false
  end

  local function view_away(b, pawn)
    local bl = try(function() local v = b:K2_GetComponentLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
    local gs = try(function() return goreCtx.statics() end)
    local pcm = valid(gs) and try(function() return gs:GetPlayerCameraManager(pawn, 0) end) or nil
    local cam = valid(pcm) and try(function() local v = pcm:GetCameraLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end) or nil
    if not (bl and cam) then return nil end
    local dx, dy, dz = cam.X - bl.X, cam.Y - bl.Y, cam.Z - bl.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
  end

  local function restore(pawn, why)
    local s = st
    if not s.on then return end
    st = { told = s.told, probeAddr = s.probeAddr }
    local b = boom_of(pawn)
    if not (b and addr(b) == s.addr) then return end
    local saved = s.saved
    local now = flag(b)
    if now ~= nil and ((is_on(now) and is_on(saved)) or (is_off(now) and is_off(saved))) then return end
    local already = is_on(saved) or saved == nil
    if not set_test(b, already) then
      log("KD: camera through walls: the boom's collision test could not be put back on")
      return
    end
    log("KD: camera through walls: her boom's collision test back on (" .. (why or "she is not a ragdoll") .. ")")
  end

  local function tick(pawn, ragdoll)
    local tune = get_tune()
    local through = not (type(tune) == "table" and tune.cameraRagdollWalls == true)
    if not through then
      if st.on then restore(pawn, "tune.cameraRagdollWalls is on") end
      return
    end
    local now = os.clock()
    if not ragdoll and valid(pawn) then
      local a = addr(pawn)
      if st.probeAddr ~= a then
        st.probeAddr = a
        local b = boom_of(pawn)
        if not b then
          log("KD: camera through walls: her pawn has no camera boom (ASBCharacter.CameraBoom)")
        else
          local cls = try(function() return b:GetClass():GetFName():ToString() end) or "?"
          local v = flag(b)
          local arm = tonumber(try(function() return b.TargetArmLength end)) or -1
          log(string.format("KD: camera through walls: her boom is a %s, %.0f cm, collision test %s",
            cls, arm, tostring(v)))
        end
      end
    end
    if not (ragdoll and valid(pawn)) then
      if not st.on then return end
      st.offAt = st.offAt or now
      if now - st.offAt >= 0.2 then restore(pawn, "she is not a ragdoll") end
      return
    end
    st.offAt = nil
    local b = boom_of(pawn)
    if not b then
      local a = addr(pawn)
      if st.miss ~= a then
        st.miss = a
        log("KD: camera through walls: her pawn has no camera boom to disable collision test")
      end
      return
    end
    local a = addr(b)
    if not st.on or st.addr ~= a then
      local v = flag(b)
      if v == nil then
        if st.told ~= a then
          st.told = a
          log("KD: camera through walls: her boom's bDoCollisionTest could not be read")
        end
        return
      end
      st.addr, st.saved, st.checked, st.t0 = a, v, nil, now
      if is_off(v) then
        st.on = true
        log("KD: camera through walls: her boom's collision test is off already")
      elseif set_test(b, false) then
        st.on = true
        log(string.format("KD: camera through walls: her boom's collision test off for this ragdoll (was %s)", tostring(v)))
      else
        st.on = false
        log(string.format("KD: camera through walls: her boom would not accept bDoCollisionTest=false (reads %s)", tostring(v)))
      end
    elseif not is_off(flag(b)) then
      if set_test(b, false) then
        st.putBack = (st.putBack or 0) + 1
        if st.putBack == 1 then
          log("KD: camera through walls: game re-enabled boom collision mid-ragdoll; turned off again")
        end
      end
    end
    if st.on and not st.checked and now - (st.t0 or now) >= 1.0 then
      st.checked = true
      local arm = tonumber(try(function() return b.TargetArmLength end))
      local d = view_away(b, pawn)
      if arm and d and arm > 100 and d < arm * 0.8 then
        log(string.format("KD: camera through walls: view sits %.0f cm from boom (length %.0f cm)", d, arm))
      end
    end
  end

  goreCtx.cameraWalls = {
    tick = tick,
    restore = function(pawn, why) restore(pawn, why) end,
    forget = function() st = { on = false } end,
    state = function()
      return st.on and string.format("through walls (boom %x, was %s)", st.addr or 0, tostring(st.saved)) or "off"
    end,
  }
end
