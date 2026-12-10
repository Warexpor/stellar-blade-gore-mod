-- Knockdown Ragdoll subsystem (folded in from Knockdown Ragdoll Edition 0.8.0-KD.1 / v4.2).
-- Owns:
--   * Launch & hit-count knockdown triggers, quick ragdoll, auto-getup, and getup styles
--   * Mouse dragging of Eve's living ragdoll (whole-body, grip, bone-chain stretch cap, crosshair pin, water drag fix)
--   * Body stillness & input pinning under ragdoll (animation clock + move input)
--   * Water buoyancy & water getup depth hold, plus pit-teleport rescue
--   * 4-layer ragdoll invincibility (bCanBeDamaged, ESBActorState 4/3/27/32, laser/dead-water disarm) + getup grace
--   * Sword stow/restore across ragdoll getup
return function(d)
  local goreCtx = d.goreCtx
  local screen = d.screen
  local valid = d.valid
  local try = d.try
  local log = d.log
  local dist = d.dist
  local body_speed = d.body_speed
  local PELVIS = d.PELVIS
  local POLL_MS = d.POLL_MS or 20
  local get_tune = d.get_tune
  local get_active = d.get_active
  local get_saved = d.get_saved
  local get_respawned = d.get_respawned
  local get_hold = d.get_hold
  local get_gore = d.get_gore
  local find_eve = d.find_eve

  local function kd_cfg()
    local t = get_tune()
    return (type(t) == "table" and type(t.kd) == "table") and t.kd or {}
  end

  local kdl = {
    push = nil, hold = nil, getup = nil, pin = nil,
    stillCheckUntil = os.clock() + 20,
    dragBones = {
      "Bip001-Head", "Bip001-Neck", "Bip001-Spine2", "Bip001-Spine1", "Bip001-Pelvis",
      "Bip001-L-Hand", "Bip001-R-Hand", "Bip001-L-LowerArm", "Bip001-R-LowerArm",
      "Bip001-L-UpperArm", "Bip001-R-UpperArm", "Bip001-L-Calf", "Bip001-R-Calf",
      "Bip001-L-Foot", "Bip001-R-Foot",
    },
    INV_STATES = { 4, 3, 27, 32 },
  }
  goreCtx.kdl = kdl

  -- Knockdown trigger state machine (in-memory, no cross-mod lock/req files)
  local S = {
    phase = "idle", t0 = 0, restSince = nil,
    pawn = nil, mesh = nil, cooldown = 0, wantQuick = nil,
    ragdolls = 0, hits = 0, lastHitAt = 0, lastDamageAt = 0,
    launchAt = 0, peak = nil, getupUntil = 0,
  }
  local SHIELD_WIDGET = "WB_MainHud_Shield_C"
  local hpState = {
    shields = {}, shieldTry = 0, shieldSeen = false,
    last = nil, lastAt = 0,
  }
  local WATCH_BONES = {
    "Bip001-Pelvis", "Bip001-Spine2", "Bip001-Head",
    "Bip001-L-Hand", "Bip001-R-Hand", "Bip001-L-Foot", "Bip001-R-Foot",
  }

  local function vlen(v)
    if type(v) ~= "table" and type(v) ~= "userdata" then return 0 end
    local x = try(function() return v.X end)
    local y = try(function() return v.Y end)
    local z = try(function() return v.Z end)
    if type(x) ~= "number" or type(y) ~= "number" then return 0 end
    z = type(z) == "number" and z or 0
    return math.sqrt(x * x + y * y + z * z)
  end

  local function vec_of(o)
    if type(o) ~= "table" and type(o) ~= "userdata" then return nil end
    local x = try(function() return o.X end)
    local y = try(function() return o.Y end)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    local z = try(function() return o.Z end)
    if type(z) ~= "number" then z = 0 end
    return math.sqrt(x * x + y * y + z * z), z
  end

  function kdl.len(v)
    return math.sqrt((v.X or 0) ^ 2 + (v.Y or 0) ^ 2 + (v.Z or 0) ^ 2)
  end

  -- =========================================================================
  -- 1. Launch velocity & hold
  -- =========================================================================
  function kdl.apply(mesh, vel, pawn, softLaunch)
    local how = "velocity added"
    local ok = try(function() mesh:SetAllPhysicsLinearVelocity(vel, true); return true end) == true
    if not ok then
      how = "impulse"
      ok = try(function() mesh:AddImpulseToAllBodiesBelow(vel, FName("Bip001"), true, true); return true end) == true
      if not ok then how = "FAILED" end
    end
    try(function() mesh:WakeAllRigidBodies() end)
    pawn = pawn or try(function() return mesh:GetOwner() end)
    local lim
    if valid(pawn) then
      lim = try(function() return pawn.RagdollInfo.ImpulseLimitVelocity end)
      if type(lim) == "number" and lim > 0 and lim < 5000 then
        try(function() pawn.RagdollInfo.ImpulseLimitVelocity = 5000 end)
      end
    end
    local l = kdl.len(vel)
    local hold_n, hold_force = 3, 0
    if softLaunch then hold_n, hold_force = 1, 0 end
    kdl.hold = {
      mesh = mesh, pawn = pawn, vel = vel, v = l,
      n = hold_n, force = hold_force, lim = lim,
      soft = softLaunch and true or nil,
    }
    kdl.launchFor = { v = l, t = os.clock(), untilAt = os.clock() + 0.7 }
    kdl.travel = {
      mesh = mesh,
      from = try(function() return mesh:GetSocketLocation(FName("Bip001-Pelvis")) end),
      at = os.clock() + 1.0,
    }
    log(string.format("KD: launch %.0f cm/s (%.0f %.0f %.0f) %s on first frame (%s; game speed limit was %s)",
      l, vel.X or 0, vel.Y or 0, vel.Z or 0, how,
      softLaunch and "set once, no hold" or "additive top-up 3 ticks", tostring(lim)))
    return ok
  end

  function kdl.travel_tick()
    local tv = kdl.travel
    if not tv or os.clock() < tv.at then return end
    kdl.travel = nil
    if not (valid(tv.mesh) and tv.from) then return end
    local p = try(function() return tv.mesh:GetSocketLocation(FName("Bip001-Pelvis")) end)
    if not p then return end
    local dx, dy = (p.X or 0) - (tv.from.X or 0), (p.Y or 0) - (tv.from.Y or 0)
    log(string.format("KD: she travelled %.0f cm (up %.0f cm) 1 s after the launch",
      math.sqrt(dx * dx + dy * dy), (p.Z or 0) - (tv.from.Z or 0)))
  end

  function kdl.limit_back(h)
    if type(h.lim) == "number" and valid(h.pawn) then
      try(function() h.pawn.RagdollInfo.ImpulseLimitVelocity = h.lim end)
    end
  end

  function kdl.hold_tick()
    local h = kdl.hold
    if not h then return end
    if not (valid(h.mesh) and get_active()) then
      kdl.limit_back(h)
      kdl.hold = nil
      return
    end
    h.n = h.n - 1
    local sp = body_speed(h.mesh, "Bip001-Pelvis")
    if sp < 0 then kdl.limit_back(h); kdl.hold = nil; return end
    if (h.force or 0) > 0 and h.n > 0 then
      h.force = h.force - 1
      try(function() h.mesh:SetAllPhysicsLinearVelocity(h.vel, false) end)
      try(function() h.mesh:WakeAllRigidBodies() end)
      return
    end
    if h.n <= 0 then
      kdl.limit_back(h)
      kdl.hold = nil
      if not h.soft then log(string.format("KD: launch over (pelvis %.0f cm/s)", sp)) end
      return
    end
    if sp < h.v * 0.65 then
      local want = { X = (h.vel.X or 0) * 0.6, Y = (h.vel.Y or 0) * 0.6, Z = (h.vel.Z or 0) * 0.6 }
      try(function() h.mesh:SetAllPhysicsLinearVelocity(want, true) end)
      try(function() h.mesh:WakeAllRigidBodies() end)
      log(string.format("KD: launch topped up (pelvis %.0f of %.0f cm/s)", sp, h.v))
    end
  end

  -- =========================================================================
  -- 2. Mouse dragging of living ragdoll (Middle Mouse Button)
  -- =========================================================================
  function kdl.drag_view(pawn, gs)
    local pcm = valid(gs) and try(function() return gs:GetPlayerCameraManager(pawn, 0) end)
    if not valid(pcm) then return nil end
    local loc = try(function() local v = pcm:GetCameraLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
    local rot = try(function() local r = pcm:GetCameraRotation(); return { P = r.Pitch, Y = r.Yaw } end)
    local how = "GetCameraLocation/GetCameraRotation"
    if not (loc and rot) then
      local pov = try(function() return pcm.CameraCache.POV end)
      loc = pov and try(function() local v = pov.Location; return { X = v.X, Y = v.Y, Z = v.Z } end) or nil
      rot = pov and try(function() local r = pov.Rotation; return { P = r.Pitch, Y = r.Yaw } end) or nil
      how = "CameraCache.POV"
    end
    if not (loc and rot) then return nil, nil, nil, "camera location/rotation unavailable" end
    local p, y = math.rad(rot.P or 0), math.rad(rot.Y or 0)
    return loc, { X = math.cos(p) * math.cos(y), Y = math.cos(p) * math.sin(y), Z = math.sin(p) }, how
  end

  function kdl.drag_dt(pawn)
    local ksl = kdl.ksl
    if ksl == nil then
      ksl = try(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end) or false
      kdl.ksl = ksl
    end
    if not ksl then return nil end
    local dt = try(function() return ksl:GetWorldDeltaSeconds(pawn) end)
    if type(dt) == "number" and dt >= 0.002 and dt <= 0.1 then return dt end
    return nil
  end

  function kdl.drag_release(why)
    local dg = kdl.drag
    if not dg then return end
    kdl.drag = nil
    if type(dg.lim) == "number" and valid(dg.pawn) then
      try(function() dg.pawn.RagdollInfo.ImpulseLimitVelocity = dg.lim end)
    end
    local moved
    if dg.from and valid(dg.mesh) then
      local p = try(function() return dg.mesh:GetSocketLocation(FName(dg.bone)) end)
      if p and p.Z then
        local dx, dy, dz = p.X - dg.from.X, p.Y - dg.from.Y, p.Z - dg.from.Z
        moved = math.sqrt(dx * dx + dy * dy + dz * dz)
      end
    end
    local thrown
    if (dg.grip or 0) > 0 and valid(dg.mesh) then
      local v = try(function()
        local x = dg.mesh:GetPhysicsLinearVelocity(FName("Bip001-Pelvis"))
        return { X = x.X, Y = x.Y, Z = x.Z }
      end)
      if v then
        local sp = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
        if sp > 2000 then
          local k = 2000 / sp
          try(function() dg.mesh:SetAllPhysicsLinearVelocity({ X = v.X * k, Y = v.Y * k, Z = v.Z * k }, false) end)
          thrown = string.format(", clamped throw from %.0f to 2000 cm/s", sp)
        end
      end
    end
    log(string.format("drag: let go of %s%s%s%s%s%s", dg.bone, why and (" (" .. why .. ")") or "",
      moved and string.format(", dragged her %.0f cm", moved) or "",
      dg.err and dg.whole and string.format(", %.1f cm off aim (worst %.1f)", dg.err, dg.errMax or dg.err) or "",
      dg.pin and string.format(", %.0f cm off screen centre (camera moved %.0f cm)", dg.perp or -1, dg.camMoved or 0) or "",
      thrown or ""))
  end

  function kdl.drag_tick(pawn, mesh)
    local dg = kdl.drag
    local kdset = kd_cfg()
    if kdset.drag == false then
      if dg then kdl.drag_release("kd.drag is off") end
      return
    end
    if dg and not (valid(dg.mesh) and valid(dg.pawn)) then kdl.drag_release("her body changed"); return end
    if not kdl.dragArmed then
      kdl.dragArmed = true
      log("drag: armed (hold middle mouse button while ragdolled; kd.drag turns this off)")
    end
    local gs = goreCtx.statics()
    local pc = valid(gs) and try(function() return gs:GetPlayerController(pawn, 0) end)
    local down = valid(pc) and try(function() return pc:IsInputKeyDown({ KeyName = FName("MiddleMouseButton") }) end) == true
    if not down then
      if dg then kdl.drag_release() end
      return
    end
    local cam, fw, how, whyNot = kdl.drag_view(pawn, gs)
    if not cam then
      if not kdl.dragNoCam then kdl.dragNoCam = true; log("drag: no view to aim along: " .. tostring(whyNot)) end
      return
    end
    if not dg then
      local best, score
      for _, bone in ipairs(kdl.dragBones) do
        local b = try(function() return mesh:GetSocketLocation(FName(bone)) end)
        if b and b.Z and (b.X ~= 0 or b.Y ~= 0 or b.Z ~= 0) then
          local dx, dy, dz = b.X - cam.X, b.Y - cam.Y, b.Z - cam.Z
          local along = dx * fw.X + dy * fw.Y + dz * fw.Z
          if along > 20 and along < 1500 then
            local perp = math.sqrt(math.max(0, dx * dx + dy * dy + dz * dz - along * along))
            local sc = perp + along * 0.02
            if perp < 320 and (not score or sc < score) then
              best, score = { bone = bone, along = along, perp = perp }, sc
            end
          end
        end
      end
      if not best then
        if not kdl.dragTold then
          kdl.dragTold = true
          log("drag: middle mouse button down but no bone near crosshair")
        end
        return
      end
      kdl.dragTold = nil
      local lim = try(function() return pawn.RagdollInfo.ImpulseLimitVelocity end)
      if type(lim) == "number" and lim > 0 and lim < 5000 then
        try(function() pawn.RagdollInfo.ImpulseLimitVelocity = 5000 end)
      end
      local grip = tonumber(kdset.dragGrip)
      if grip == nil then grip = 0.8 end
      if kdset.dragWhole == false then grip = 0 end
      grip = math.min(1, math.max(0, grip))
      local whole = grip > 0
      local pinned = kdset.dragPin ~= false
      local c0 = { X = cam.X, Y = cam.Y, Z = cam.Z }
      local distAlong = pinned and math.min(math.max(best.along, 120), 900) or math.min(math.max(best.along, 80), 1000)
      local b0 = try(function() return mesh:GetSocketLocation(FName(best.bone)) end)
      local off
      if not pinned and b0 and b0.Z then
        off = { X = b0.X - (c0.X + fw.X * distAlong), Y = b0.Y - (c0.Y + fw.Y * distAlong), Z = b0.Z - (c0.Z + fw.Z * distAlong) }
        if math.abs(off.X) + math.abs(off.Y) + math.abs(off.Z) < 0.5 then off = nil end
      end
      local slideT
      if pinned then
        if b0 and b0.Z then
          local jx, jy, jz = (c0.X + fw.X * distAlong) - b0.X, (c0.Y + fw.Y * distAlong) - b0.Y, (c0.Z + fw.Z * distAlong) - b0.Z
          slideT = math.min(0.5, 0.12 + math.sqrt(jx * jx + jy * jy + jz * jz) / 1500)
        else
          slideT = 0.18
        end
      end
      dg = {
        bone = best.bone, dist = distAlong, pawn = pawn, mesh = mesh, lim = lim,
        c0 = c0, off = off, whole = whole and true or nil, grip = grip, from = b0,
        pin = pinned or nil, b0 = b0, pinT = 0, cam0 = c0, n = 0, slideT = slideT,
        follow = math.min(1, math.max(0, tonumber(kdset.dragPinFollow) or 1)),
      }
      kdl.drag = dg
      local chain, curBone, w = {}, dg.bone, 1
      for _ = 1, 3 do
        local par = try(function() return mesh:GetParentBone(FName(curBone)):ToString() end)
        if type(par) ~= "string" or par == "" or par == "None" or par == curBone then break end
        w = w * 0.55
        if w < 0.1 then break end
        chain[#chain + 1] = { bone = par, w = w }
        curBone = par
      end
      dg.chain = chain
      kdl.dragDt = os.clock()
      kdl.dragHow = how
      try(function() mesh:WakeAllRigidBodies() end)
      log(string.format("drag: grabbed %s at %.0f cm (%.0f cm off crosshair; grip %.2f, pin %s, via %s)",
        dg.bone, dg.dist, best.perp, grip, pinned and string.format("on(%.2f)", dg.follow) or "off", how))
    end
    local b = try(function() return mesh:GetSocketLocation(FName(dg.bone)) end)
    if not (b and b.Z) then return end
    local dt = kdl.drag_dt(pawn)
    local gain = dt and (0.9 / dt) or 30
    local tx, ty, tz
    if dg.pin then
      local A = dg.cam0
      local fk = dg.follow or 1
      local ax, ay, az = cam.X, cam.Y, cam.Z
      if A then
        ax, ay, az = A.X + (cam.X - A.X) * fk, A.Y + (cam.Y - A.Y) * fk, A.Z + (cam.Z - A.Z) * fk
      end
      tx, ty, tz = ax + fw.X * dg.dist, ay + fw.Y * dg.dist, az + fw.Z * dg.dist
      local ts = dg.slideT or 0.18
      local sk = math.min(1, (dg.pinT or 0) / ts)
      dg.pinT = (dg.pinT or 0) + (dt or 1 / 60)
      local s = dg.b0
      if s and s.Z and sk < 1 then
        tx, ty, tz = s.X + (tx - s.X) * sk, s.Y + (ty - s.Y) * sk, s.Z + (tz - s.Z) * sk
      end
      local rx, ry, rz = b.X - cam.X, b.Y - cam.Y, b.Z - cam.Z
      local along = rx * fw.X + ry * fw.Y + rz * fw.Z
      dg.perp = math.sqrt(math.max(0, rx * rx + ry * ry + rz * rz - along * along))
      if A then
        local cx, cy, cz = cam.X - A.X, cam.Y - A.Y, cam.Z - A.Z
        dg.camMoved = math.sqrt(cx * cx + cy * cy + cz * cz)
      end
    else
      local c0 = dg.c0 or cam
      local o = dg.off
      tx = c0.X + fw.X * dg.dist + (o and o.X or 0)
      ty = c0.Y + fw.Y * dg.dist + (o and o.Y or 0)
      tz = c0.Z + fw.Z * dg.dist + (o and o.Z or 0)
    end
    local dx, dy, dz = tx - b.X, ty - b.Y, tz - b.Z
    local err = math.sqrt(dx * dx + dy * dy + dz * dz)
    local carry = dg.grip or 0
    if carry <= 0 and not dg.pin then gain = 8 end
    local cap = (carry > 0 or dg.pin) and 4000 or 600
    local vx, vy, vz = dx * gain, dy * gain, dz * gain
    local sp = math.sqrt(vx * vx + vy * vy + vz * vz)
    if sp > cap then local k = cap / sp; vx, vy, vz = vx * k, vy * k, vz * k end
    local REL = tonumber(kdset.dragStretch) or 700
    if REL < 100 then REL = 100 end
    local ex, ey, ez = vx * (1 - carry), vy * (1 - carry), vz * (1 - carry)
    local el = math.sqrt(ex * ex + ey * ey + ez * ez)
    if el > REL then local k = REL / el; ex, ey, ez = ex * k, ey * k, ez * k end
    dg.err = err
    if not dg.errMax or err > dg.errMax then dg.errMax = err end
    if carry > 0 then
      try(function() mesh:WakeAllRigidBodies() end)
      local ok = try(function() mesh:SetAllPhysicsLinearVelocity({ X = vx * carry, Y = vy * carry, Z = vz * carry }, false); return true end) == true
      try(function() mesh:WakeAllRigidBodies() end)
      if carry < 0.999 then
        local bx, by, bz = vx * carry + ex, vy * carry + ey, vz * carry + ez
        try(function() mesh:SetPhysicsLinearVelocity({ X = bx, Y = by, Z = bz }, false, FName(dg.bone)) end)
        for _, c in ipairs(dg.chain or {}) do
          try(function()
            mesh:SetPhysicsLinearVelocity({ X = vx * carry + ex * c.w, Y = vy * carry + ey * c.w, Z = vz * carry + ez * c.w },
              false, FName(c.bone))
          end)
        end
      end
      if kdl.dragSpin ~= false then
        local sok = try(function() mesh:SetAllPhysicsAngularVelocityInDegrees({ X = 0, Y = 0, Z = 0 }, false); return true end) == true
        if not sok then kdl.dragSpin = false end
      end
      if not ok and not dg.told then
        dg.told = true
        log("drag: SetAllPhysicsLinearVelocity failed")
      end
    else
      local bx, by, bz = vx * carry + ex, vy * carry + ey, vz * carry + ez
      local ok = try(function() mesh:SetPhysicsLinearVelocity({ X = bx, Y = by, Z = bz }, false, FName(dg.bone)); return true end) == true
      for _, c in ipairs(dg.chain or {}) do
        try(function()
          mesh:SetPhysicsLinearVelocity({ X = bx * c.w, Y = by * c.w, Z = bz * c.w }, false, FName(c.bone))
        end)
      end
      if not ok and not dg.told then
        dg.told = true
        log("drag: SetPhysicsLinearVelocity failed on bone " .. tostring(dg.bone))
      end
    end
  end

  -- =========================================================================
  -- 3. Capsule placement, getup styles, and body stillness / input pinning
  -- =========================================================================
  function kdl.pin_place(pawn, mesh)
    if not (valid(pawn) and valid(mesh)) then return end
    local p = try(function() local v = mesh:GetSocketLocation(FName("Bip001-Pelvis")); return v and { X = v.X, Y = v.Y, Z = v.Z } end)
    local c = try(function() local v = pawn:K2_GetActorLocation(); return v and { X = v.X, Y = v.Y, Z = v.Z } end)
    if not (p and c) then return end
    local dx, dy = p.X - c.X, p.Y - c.Y
    local hd = math.sqrt(dx * dx + dy * dy)
    if hd < 20 then return end
    local want = { X = p.X, Y = p.Y, Z = c.Z }
    if try(function() pawn:K2_SetActorLocation(want, false, {}, true); return true end) == true then
      local hold = get_hold()
      if hold then hold.at, hold.last = want, want end
      kdl.tpLast = { X = want.X, Y = want.Y, Z = want.Z }
      log(string.format("KD: capsule put under her body for the getup (%.0f cm)", hd))
    end
  end

  function kdl.find_getup_anim()
    local a = kdl.anims
    if a ~= nil then return a.seq, a.len, a.name end
    local best = {}
    for _, o in ipairs(try(function() return FindAllOf("AnimSequence") end) or {}) do
      local n = try(function() return o:GetFName():ToString() end) or ""
      local low = string.lower(n)
      if low:find("getup", 1, true) and not low:find("default__", 1, true) then
        local len = try(function() return o:GetPlayLength() end) or 0
        local fwd = low:find("forward", 1, true) ~= nil
        if best.seq == nil or (fwd and not best.fwd) then best = { seq = o, len = len, name = n, fwd = fwd } end
      end
    end
    kdl.anims = best
    return best.seq, best.len, best.name
  end

  function kdl.anim_getup(mesh)
    local seq, len, nm = kdl.find_getup_anim()
    if not seq then log("getup anim: no Getup_* AnimSequence loaded: standing up instead"); return false end
    try(function() mesh:SetAllBodiesSimulatePhysics(false) end)
    try(function() mesh:SetSimulatePhysics(false) end)
    local ok = try(function()
      mesh:SetAnimationMode(1)
      mesh:SetAnimation(seq)
      mesh:PlayAnimation(seq, false)
      return true
    end) == true
    if not ok then log("getup anim: PlayAnimation failed: standing up instead"); return false end
    local T = tonumber(len) or 0
    if T <= 0 then T = 1.4 end
    kdl.getup = { mesh = mesh, at = os.clock() + T + 0.05, anim = true }
    log(string.format("getup anim: %s %.2f s", tostring(nm), T))
    return true
  end

  function kdl.sandbox_getup()
    local pawn = find_eve()
    local mesh = pawn and try(function() return pawn.Mesh end)
    if not valid(mesh) then log("getup: no Eve"); return end
    if not get_active() then log("getup: not ragdolled"); return end
    if kdl.getup then return end
    local style = tostring(kd_cfg().getupStyle or "instant")
    try(function() mesh:WakeAllRigidBodies() end)
    if style == "anim" and kdl.anim_getup(mesh) then return end
    if style == "roll" then
      local rt = try(function() return mesh:GetRightVector() end) or { X = 1, Y = 0, Z = 0 }
      local rl = math.sqrt((rt.X or 0) ^ 2 + (rt.Y or 0) ^ 2)
      if rl < 1e-3 then rt = { X = 1, Y = 0, Z = 0 }; rl = 1 end
      local ax, ay = rt.X / rl, rt.Y / rl
      local fw = try(function() return mesh:GetForwardVector() end) or { X = 0, Y = 1, Z = 0 }
      local side = ((fw.Z or 0) < -0.15) and -1 or 1
      local spin = 250
      try(function()
        mesh:SetAllPhysicsAngularVelocityInDegrees({ X = ax * spin * side, Y = ay * spin * side, Z = 0 }, false)
      end)
      local lift, push = 340, 120
      local function shove(bone, k)
        try(function()
          mesh:AddImpulse({ X = (fw.X or 0) * push * k, Y = (fw.Y or 0) * push * k, Z = lift * k }, FName(bone), true)
        end)
      end
      shove("Bip001-Pelvis", 1.0)
      shove("Bip001-Spine1", 0.7)
      shove("Bip001-Spine2", 0.6)
      shove("Bip001-L-Thigh", 0.5)
      shove("Bip001-R-Thigh", 0.5)
      try(function() mesh:WakeAllRigidBodies() end)
      kdl.getup = { mesh = mesh, at = os.clock() + 0.40 }
      log(string.format("getup: physics roll (%.0f deg/s, side %d) + lift %.0f, recovering in 0.40 s", spin, side, lift))
      return
    end
    kdl.getup = { mesh = mesh, at = os.clock() + 0.05 }
    log("getup: straight up (kd.getupStyle=instant, recovering in 0.05 s)")
  end

  function kdl.still_release(why)
    local st = kdl.still
    if not st then return end
    kdl.still = nil
    local back = {}
    if valid(st.mesh) and type(st.rate) == "number" then
      local cur = try(function() return st.mesh.GlobalAnimRateScale end)
      if cur == 0 or cur == nil then
        if try(function() st.mesh.GlobalAnimRateScale = st.rate; return true end) == true then
          back[#back + 1] = string.format("animation clock %.2f", st.rate)
        end
      else
        back[#back + 1] = string.format("animation clock left at %.2f (game changed it)", cur)
      end
    end
    if valid(st.pc) then
      if try(function() st.pc:ResetIgnoreMoveInput(); return true end) == true then
        back[#back + 1] = "move input"
      end
    end
    if #back > 0 then
      log(string.format("KD: her clock and input back (%s): %s", tostring(why), table.concat(back, ", ")))
    end
  end

  function kdl.still_repair(pawn, mesh, why)
    if kdl.still then return end
    local fixed = {}
    if valid(mesh) then
      local rate = try(function() return mesh.GlobalAnimRateScale end)
      if rate == 0 then
        if try(function() mesh.GlobalAnimRateScale = 1.0; return true end) == true then
          fixed[#fixed + 1] = "animation clock put back to 1.00"
        end
      end
    end
    local pc = valid(pawn) and try(function() return pawn:GetController() end)
    if valid(pc) and try(function() return pc:IsMoveInputIgnored() end) == true then
      if try(function() pc:ResetIgnoreMoveInput(); return true end) == true then
        fixed[#fixed + 1] = "move input put back"
      end
    end
    if #fixed > 0 then
      log(string.format("KD: stuck stillness repaired (%s): %s", tostring(why), table.concat(fixed, ", ")))
    end
  end

  function kdl.still_apply(pawn)
    local want = kd_cfg().stillBody ~= false
    if not want then kdl.still_release("kd.stillBody is off"); return end
    if not (pawn and valid(pawn)) then return end
    local st = kdl.still
    if st then
      if st.pawn and st.pawn ~= pawn then
        kdl.still_release("her body changed")
      else
        return
      end
    end
    local mesh = try(function() return pawn.Mesh end)
    local pc = try(function() return pawn:GetController() end)
    st = { pawn = pawn, pc = valid(pc) and pc or nil }
    if valid(mesh) then
      local rate = try(function() return mesh.GlobalAnimRateScale end)
      if type(rate) == "number" then
        if try(function() mesh.GlobalAnimRateScale = 0; return true end) == true then
          st.mesh, st.rate = mesh, rate
        end
      end
    end
    if valid(pc) then try(function() pc:SetIgnoreMoveInput(true) end) end
    kdl.still = st
    log(string.format("KD: her own body held still for the ragdoll (animation clock %s, move input off)",
      st.mesh and "at 0" or "left alone"))
  end

  function kdl.pin_off(why)
    local p = kdl.pin
    kdl.pin = nil
    kdl.still_release(why or "her ragdoll ended")
    kdl.stillCheckUntil = os.clock() + 3
    kdl.pinDone = os.clock()
    if not (p and valid(p.pawn)) then return end
    local pc = try(function() return p.pawn:GetController() end)
    if valid(pc) then try(function() p.pawn:EnableInput(pc) end) end
    kdl.still_repair(p.pawn, try(function() return p.pawn.Mesh end), "the ragdoll ended")
    log("KD: her input back on")
  end

  function kdl.pin_tick(pawn, mesh)
    local t = os.clock()
    if kdl.pinDone and t - kdl.pinDone < 0.5 then return end
    local pin = kdl.pin
    if not pin then
      pin = { pawn = pawn, at = t, last = 0, n = 0 }
      kdl.pin = pin
      kdl.still_apply(pawn)
      if not kdl.relaxed then
        local pc = try(function() return pawn:GetController() end)
        if valid(pc) and try(function() pawn:DisableInput(pc); return true end) == true then
          log("KD: her input off for the ragdoll")
        end
      end
    end
    kdl.still_apply(pawn)
    if t - (pin.at or t) > 60 then
      local sim = try(function() return mesh:IsSimulatingPhysics(FName("Bip001-Pelvis")) end) == true
      if not sim then
        kdl.relaxed = true
        kdl.pin_off()
        return
      end
      pin.at = t
    end
    if kdl.drag then return end
    if t < (pin.last or 0) + 0.5 then return end
    pin.last = t
    local sp = body_speed(mesh, "Bip001-Pelvis")
    if sp < 0 or sp > 120 then return end
    local p = try(function() return mesh:GetSocketLocation(FName("Bip001-Pelvis")) end)
    local c = try(function() local v = pawn:K2_GetActorLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
    if not (p and c) then return end
    local dx, dy = (p.X or 0) - c.X, (p.Y or 0) - c.Y
    local hd = math.sqrt(dx * dx + dy * dy)
    if hd < 80 then return end
    local want = { X = p.X, Y = p.Y, Z = c.Z }
    if try(function() pawn:K2_SetActorLocation(want, false, {}, true); return true end) == true then
      pin.n = (pin.n or 0) + 1
      local hold = get_hold()
      if hold then hold.at, hold.last = want, want end
      kdl.tpLast = { X = want.X, Y = want.Y, Z = want.Z }
      log(string.format("KD: capsule moved under her body (#%d, %.0f cm)", pin.n, hd))
    end
  end

  -- =========================================================================
  -- 4. Pit teleport rescue & water buoyancy / water getup hold
  -- =========================================================================
  function kdl.tp_tick(pawn, mesh, from, to)
    if not (valid(mesh) and from and to) then return false end
    if kdl.wet then return false end
    local move = dist(from, to)
    if move < 500 then return false end
    local p = try(function() local v = mesh:GetSocketLocation(PELVIS); return v and { X = v.X, Y = v.Y, Z = v.Z } end)
    if not p then return false end
    local far = dist(p, to)
    if far < 300 then return false end
    local want = { X = to.X, Y = to.Y, Z = (to.Z or 0) + 30 }
    local how = "moved (SetAllPhysicsPosition)"
    local ok = try(function() mesh:SetAllPhysicsPosition(want); return true end) == true
    if not ok then
      how = "moved (K2_SetWorldLocation)"
      ok = try(function() mesh:K2_SetWorldLocation(want, false, {}, true); return true end) == true
    end
    if ok then
      try(function() mesh:SetAllPhysicsLinearVelocity({ X = 0, Y = 0, Z = 0 }, false) end)
      try(function() mesh:SetAllPhysicsAngularVelocityInDegrees({ X = 0, Y = 0, Z = 0 }, false) end)
      try(function() mesh:WakeAllRigidBodies() end)
      kdl.hold = nil
      kdl.travel = nil
      local hold = get_hold()
      if hold then hold.at, hold.last = to, to end
      how = how .. ", 30 cm over the capsule"
    else
      how = "could NOT be moved"
    end
    log(string.format("KD: game moved her capsule %.0f cm: her ragdoll %s (was %.0f cm from it)", move, how, far))
    return ok
  end

  function kdl.tp_watch(pawn, mesh)
    local c = try(function() local v = pawn:K2_GetActorLocation(); return v and { X = v.X, Y = v.Y, Z = v.Z } end)
    if not c then return end
    local last = kdl.tpLast
    kdl.tpLast = c
    if not last then return end
    if dist(last, c) >= 500 then kdl.tp_tick(pawn, mesh, last, c) end
  end

  function kdl.wvol(pawn, mesh)
    local cands = {
      function() return mesh.PhysicsVolume end,
      function() local c = try(function() return pawn.CapsuleComponent end); return c and try(function() return c:GetPhysicsVolume() end) end,
      function() return mesh:GetPhysicsVolume() end,
    }
    for _, f in ipairs(cands) do
      local v = try(f)
      if valid(v) and try(function() return v.bWaterVolume end) == true then return v end
    end
    if try(function() return pawn.CharacterMovement.MovementMode end) == 4 then
      for _, f in ipairs(cands) do local v = try(f); if valid(v) then return v, true end end
    end
  end

  function kdl.wsurf(vol)
    local a = try(function() return vol:GetAddress() end) or 0
    local c = kdl.wInfo
    if c and c.addr == a and os.clock() < (c.t or 0) then return c end
    local o, e = {}, {}
    local ok = pcall(function() vol:GetActorBounds(false, o, e, false) end)
    local info = { addr = a, t = os.clock() + 2 }
    if ok and type(o.Z) == "number" and type(e.Z) == "number" then
      info.line, info.ox, info.oy, info.ex, info.ey = o.Z + e.Z, o.X, o.Y, e.X, e.Y
      info.ob = o.Z - e.Z
      info.how = "the volume's bounds"
    else
      local z = try(function() return vol:K2_GetActorLocation().Z end)
      if type(z) == "number" then info.line, info.how = z, "the volume's location" end
    end
    kdl.wInfo = info
    return info
  end

  function kdl.wbones(mesh)
    local a = try(function() return mesh:GetAddress() end) or 0
    if kdl.wbList and kdl.wbFor == a then return kdl.wbList end
    local out = {}
    local n = try(function() return mesh:GetNumBones() end) or 0
    local skip = {
      "Finger", "Thumb", "Index", "Middle", "Ring", "Pinky", "Toe", "Eye", "Jaw", "Tongue", "Breast",
      "Hair", "Skirt", "Coat", "Cape", "Cloth", "Prop", "Twist", "Sock", "Helper", "Face",
    }
    for i = 0, n - 1 do
      local nm = try(function() return mesh:GetBoneName(i):ToString() end)
      if nm and nm:find("Bip001", 1, true) then
        local keep = true
        for _, s in ipairs(skip) do if nm:find(s, 1, true) then keep = false; break end end
        if keep then out[#out + 1] = { name = nm, fn = FName(nm) } end
      end
    end
    if #out == 0 then
      for _, nm in ipairs({
        "Bip001-Pelvis", "Bip001-Spine1", "Bip001-Spine2", "Bip001-Neck", "Bip001-Head",
        "Bip001-L-Clavicle", "Bip001-R-Clavicle", "Bip001-L-UpperArm", "Bip001-R-UpperArm",
        "Bip001-L-Forearm", "Bip001-R-Forearm", "Bip001-L-Hand", "Bip001-R-Hand",
        "Bip001-L-Thigh", "Bip001-R-Thigh", "Bip001-L-Calf", "Bip001-R-Calf",
        "Bip001-L-Foot", "Bip001-R-Foot",
      }) do
        out[#out + 1] = { name = nm, fn = FName(nm) }
      end
    end
    local k = math.max(1, math.ceil(#out / 28))
    if k > 1 then
      local pick = {}
      for i = 1, #out, k do pick[#pick + 1] = out[i] end
      out = pick
    end
    kdl.wbList, kdl.wbFor = out, a
    if #out > 0 then log("KD: water: " .. #out .. " bones followed for buoyancy") end
    return out
  end

  function kdl.buoy_tick(pawn, mesh)
    local b = tonumber(kd_cfg().buoyancy) or 0
    if b <= 0 then
      if kdl.wet then kdl.wet = nil; kdl.wTold = nil; log("KD: water: buoyancy off (kd.buoyancy 0)") end
      return
    end
    local vol = kdl.wvol(pawn, mesh)
    if not vol then
      if kdl.wet then kdl.wet = nil; kdl.wTold = nil; log("KD: out of the water: buoyancy off") end
      return
    end
    local info = kdl.wsurf(vol)
    local line = info and info.line
    local dt = POLL_MS / 1000
    local wet, deep = false, 0
    local function want_of(sub)
      local w = (b - 1) * 160 * sub
      if w > 700 then w = 700 elseif w < -500 then w = -500 end
      return w
    end
    if kdl.wBulk or not line then
      if not kdl.wNoLine then
        kdl.wNoLine = true
        log("KD: water: surface could not be read (" .. tostring(info and info.how) .. "): whole-body buoyancy")
      end
      local vz = try(function() return tonumber(mesh:GetPhysicsLinearVelocity(PELVIS).Z) end) or 0
      if vz < 150 then
        wet, deep = true, 1
        local dv = (want_of(1) - vz) * math.min(1, 12 * dt)
        if dv > 220 then dv = 220 elseif dv < -220 then dv = -220 end
        if not kdl.drag and math.abs(dv) > 0.3 then
          try(function() mesh:AddImpulseToAllBodiesBelow({ X = 0, Y = 0, Z = dv }, FName("Bip001"), true, true) end)
          try(function() mesh:WakeAllRigidBodies() end)
        end
      end
    else
      local bones = kdl.wbones(mesh)
      local failed = false
      for _, bn in ipairs(bones) do
        local p = try(function() local v = mesh:GetSocketLocation(bn.fn); return v and { X = v.X, Y = v.Y, Z = v.Z } end)
        if p then
          local inside = true
          if info.ex and info.ey then
            inside = math.abs(p.X - info.ox) <= info.ex and math.abs(p.Y - info.oy) <= info.ey
          end
          if inside and p.Z < line then
            wet = true
            local sub = math.min(1, (line - p.Z) / 30)
            if sub > 0.02 then
              deep = deep + 1
              -- Yield vertical velocity to drag while the player is holding her in water.
              if not kdl.drag then
                local v = try(function() return mesh:GetPhysicsLinearVelocity(bn.fn) end)
                local vx, vy, vz = 0, 0, 0
                if v then vx, vy, vz = tonumber(v.X) or 0, tonumber(v.Y) or 0, tonumber(v.Z) or 0 end
                local want = want_of(sub)
                local step = math.min(1, 40 * dt)
                local nz = vz + (want - vz) * step
                if nz > 700 then nz = 700 elseif nz < -500 then nz = -500 end
                local damp = math.max(0, 1 - 0.8 * sub * dt)
                local okb = try(function()
                  mesh:SetPhysicsLinearVelocity({ X = vx * damp, Y = vy * damp, Z = nz }, false, bn.fn)
                  return true
                end)
                if okb ~= true then failed = true; break end
              end
            end
          end
        end
      end
      if failed then
        kdl.wBulk = true
        log("KD: water: per-bone velocity unsupported: whole-body buoyancy from here")
      end
    end
    kdl.wet = wet and true or nil
    if kdl.drag and wet and not kdl.wDragTold then
      kdl.wDragTold = true
      log("KD: water: you hold her while she is in the water: buoyancy hands the up and down to the drag")
    elseif not kdl.drag then
      kdl.wDragTold = nil
    end
    if wet and not kdl.wTold then
      kdl.wTold = true
      log(string.format("KD: in water (surface %s, %d bones under): buoyancy %.2fx, %.0f cm/s up when submerged",
        line and string.format("%.0f cm", line) or "?", deep, b, want_of(1)))
    elseif not wet and kdl.wTold then
      kdl.wTold = nil
      log("KD: out of the water: buoyancy off")
    end
  end

  function kdl.water_getup(pawn, mesh)
    kdl.wetHold = nil
    local hold = get_hold()
    if not (kdl.wet and hold and hold.at) then return end
    local p = try(function() local v = mesh:GetSocketLocation(FName("Bip001-Pelvis")); return { X = v.X, Y = v.Y, Z = v.Z } end)
    local info = kdl.wInfo or {}
    local line, bottom = info.line, info.ob
    if p and type(line) == "number" and p.Z < line - 40 then
      local was = try(function() local v = pawn:K2_GetActorLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
      local want = { X = p.X, Y = p.Y, Z = p.Z + 88 }
      if type(bottom) == "number" and want.Z < bottom + 60 then want.Z = bottom + 60 end
      if was and type(was.Z) == "number" and want.Z > was.Z then want.Z = was.Z end
      local ok = try(function() pawn:K2_SetActorLocation(want, false, {}, true); return true end) == true
      if ok then
        hold.at, hold.last = want, want
        kdl.tpLast = { X = want.X, Y = want.Y, Z = want.Z }
        kdl.wetHold = { pawn = pawn, z = want.Z, x = want.X, y = want.Y, at = os.clock(), line = line, pressed = 0, most = 0 }
      end
      log(string.format("KD: water getup: capsule put %.0f cm under surface%s",
        line - want.Z, not ok and " (move failed)" or ""))
    end
  end

  function kdl.wet_hold_tick(pawn)
    local w = kdl.wetHold
    if not w then return end
    if get_active() or get_respawned() or not valid(pawn) then kdl.wetHold = nil; return end
    local c = try(function() local v = pawn:K2_GetActorLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
    if not c then kdl.wetHold = nil; return end
    local t = os.clock()
    local dx, dy = (c.X or 0) - w.x, (c.Y or 0) - w.y
    local far = math.sqrt(dx * dx + dy * dy)
    local inWater = try(function()
      local cap = pawn.CapsuleComponent
      local v = valid(cap) and cap:GetPhysicsVolume()
      return valid(v) and v.bWaterVolume == true
    end) == true
    local lift = (c.Z or 0) - w.z
    if lift > (w.most or 0) then w.most = lift end
    local why
    if not inWater then why = " (out of water)"
    elseif far > 250 then why = " (she swam away)"
    elseif (t - w.at) > 6 then why = " (6 s up)"
    elseif lift > 120 then why = string.format(" (lifted %.0f cm: let her surface)", lift) end
    if why then
      kdl.wetHold = nil
      if w.wroteZ then
        try(function()
          local cm = pawn.CharacterMovement
          local v = cm and cm.Velocity
          local z = v and tonumber(v.Z)
          if z and z < 0 and math.abs(z - w.wroteZ) < 80 then cm.Velocity = { X = v.X, Y = v.Y, Z = 0 } end
        end)
      end
      log(string.format("KD: water hold: let go after %.1f s%s: pressed %d time(s), highest %.0f cm",
        t - w.at, why, w.pressed or 0, w.most or 0))
      return
    end
    if (t - w.at) < 0.35 then return end
    if lift > 25 then
      local cm = try(function() return pawn.CharacterMovement end)
      local v = cm and try(function() return cm.Velocity end)
      if v and tonumber(v.X) and tonumber(v.Y) then
        local want = -math.min(400, 80 + lift * 2)
        if tonumber(v.Z) and tonumber(v.Z) < want then want = tonumber(v.Z) end
        w.tried = true
        w.wrote = try(function()
          cm.Velocity = { X = v.X, Y = v.Y, Z = want }
          local back = cm.Velocity
          local z = back and tonumber(back.Z)
          return z ~= nil and math.abs(z - want) < 1
        end) == true
        if w.wrote then
          w.wroteZ = want; w.pressed = (w.pressed or 0) + 1
        else
          local down = math.min(1, 0.35 + lift / 200)
          w.pushed2 = try(function() pawn:AddMovementInput({ X = 0, Y = 0, Z = -down }, 1.0); return true end) == true
          if w.pushed2 then w.pressed = (w.pressed or 0) + 1 end
        end
      end
    elseif lift < -10 and w.wroteZ then
      try(function()
        local cm = pawn.CharacterMovement
        local v = cm and cm.Velocity
        local z = v and tonumber(v.Z)
        if z and z < 0 and math.abs(z - w.wroteZ) < 80 then cm.Velocity = { X = v.X, Y = v.Y, Z = 0 } end
      end)
    end
  end

  -- =========================================================================
  -- 5. 4-layer ragdoll invincibility + getup grace
  -- =========================================================================
  function kdl.inv_dmg(pawn, allow)
    if not valid(pawn) then return nil end
    local want = allow == true
    local function read_back()
      local v = try(function() return pawn.bCanBeDamaged end)
      if type(v) == "boolean" then return v end
      local m = try(function() return pawn.Mesh end)
      if valid(m) then
        local w = try(function() return m.bCanBeDamaged end)
        if type(w) == "boolean" then return w end
      end
      return nil
    end
    local ok = try(function() pawn.bCanBeDamaged = want; return true end)
    local got = read_back()
    if ok and got == want then return got end
    try(function() pawn:SetCanBeDamaged(want) end)
    got = read_back()
    if got == want then return got end
    local m = try(function() return pawn.Mesh end)
    if valid(m) then
      try(function() m.bCanBeDamaged = want end)
      got = read_back()
      if got == want then return got end
    end
    return nil
  end

  function kdl.inv_states(addr, on)
    local gore = get_gore()
    local out, raw, left = {}, {}, {}
    for i, id in ipairs(kdl.INV_STATES) do
      local r = "no sbslice"
      if gore and gore.command then r = tostring(gore.command(string.format("a%x,%x,%d", addr, id, on and 1 or 0))) end
      out[i], raw[i] = string.format("%d %s", id, r), r
      left[i] = tonumber(string.match(r, "%-%>%s*(%-?%d+)"))
    end
    return out, raw, left
  end

  function kdl.inv_clear_one(addr, id, most)
    local gore = get_gore()
    if not (gore and gore.command) then return nil, 0 end
    local left, n = nil, 0
    for _ = 1, most or 4 do
      local r = tostring(gore.command(string.format("a%x,%x,0", addr, id)))
      n = n + 1
      left = tonumber(string.match(r, "%-%>%s*(%-?%d+)"))
      if not string.find(r, "^ok") or (left and left <= 0) then break end
    end
    return left, n
  end

  function kdl.inv_probe(pawn)
    local gore = get_gore()
    if not (gore and gore.command) then return nil end
    local a = try(function() return pawn:GetAddress() end)
    if not a then return nil end
    local out, okAny = {}, false
    for _, id in ipairs(kdl.INV_STATES) do
      local r = tostring(gore.command(string.format("a%x,%x,1", a, id)))
      if string.find(r, "^ok") then okAny = true end
      local was = tonumber(string.match(r, "state%s+%d+%s+(%-?%d+)")) or 0
      local left = kdl.inv_clear_one(a, id, math.max(1, was + 2))
      out[#out + 1] = string.format("%d %s", id, was > 0 and string.format("had %d, now %s", was, tostring(left or "?")) or "clear")
    end
    return okAny and table.concat(out, " | ") or nil
  end

  function kdl.inv_trap_list()
    local list = {}
    if goreCtx.lasers then
      for _, k in pairs(goreCtx.lasers) do
        if k and k.obj and valid(k.obj) then list[#list + 1] = k.obj end
      end
    end
    if #list == 0 then
      local ok, found = pcall(FindAllOf, "SBLaserComponent")
      if ok and type(found) == "table" then list = found end
    end
    return list
  end

  function kdl.inv_water_list(pawn, mesh, scan)
    local list, seen = {}, {}
    local function add(o)
      if not valid(o) then return end
      local ad = try(function() return o:GetAddress() end)
      if ad and not seen[ad] then seen[ad] = true; list[#list + 1] = o end
    end
    if pawn and mesh then
      local ok, vol = pcall(kdl.wvol, pawn, mesh)
      if ok and vol then add(vol) end
    end
    if scan and #list == 0 then
      local ok, vols = pcall(FindAllOf, "SBWaterVolume")
      if ok and type(vols) == "table" then for _, o in ipairs(vols) do add(o) end end
    end
    return list
  end

  function kdl.inv_traps(on, pawn, mesh, scan)
    if not on then
      local tr = kdl.invTraps
      kdl.invTraps, kdl.invTrapsAt, kdl.invTrapTries = nil, nil, nil
      if not tr then return nil end
      local n, w, stuck = 0, 0, 0
      for _, e in ipairs(tr) do
        if valid(e.obj) then
          if e.kind == "laser" then
            if type(e.active) == "boolean" then
              try(function() e.obj.bActiveLaser = e.active end)
              if try(function() return e.obj.bActiveLaser end) ~= e.active then stuck = stuck + 1 end
            end
            if type(e.hit) == "boolean" then
              try(function() e.obj.bHitToCharacter = e.hit end)
              if try(function() return e.obj.bHitToCharacter end) ~= e.hit then stuck = stuck + 1 end
            end
            n = n + 1
          else
            if type(e.type) == "number" then
              try(function() e.obj.Type = e.type end)
              if try(function() return e.obj.Type end) ~= e.type then stuck = stuck + 1 end
            end
            w = w + 1
          end
        end
      end
      return string.format("%d laser(s) and %d water volume(s) restored%s", n, w,
        stuck > 0 and string.format(" (%d stuck)", stuck) or "")
    end
    local tr, seen, nL, nW, dead = {}, {}, 0, 0, 0
    for _, o in ipairs(kdl.inv_trap_list()) do
      if valid(o) then
        local ad = try(function() return o:GetAddress() end)
        if ad and not seen[ad] then
          seen[ad] = true
          local act = try(function() return o.bActiveLaser end)
          local hit = try(function() return o.bHitToCharacter end)
          if type(act) == "boolean" or type(hit) == "boolean" then
            local e = { kind = "laser", obj = o, active = act, hit = hit }
            try(function() e.obj.bActiveLaser = false end)
            try(function() e.obj.bHitToCharacter = false end)
            tr[#tr + 1], nL = e, nL + 1
          end
        end
      end
    end
    for _, o in ipairs(kdl.inv_water_list(pawn, mesh, scan == true)) do
      if valid(o) then
        local ad = try(function() return o:GetAddress() end)
        if ad and not seen[ad] then
          seen[ad] = true
          local ty = try(function() return o.Type end)
          if type(ty) == "number" then
            tr[#tr + 1], nW = { kind = "water", obj = o, type = ty }, nW + 1
            if ty == 2 then dead = dead + 1; try(function() o.Type = 0 end) end
          end
        end
      end
    end
    kdl.invTraps = tr
    return string.format("%d laser(s) off, %d water volume(s) normal (%d dead)", nL, nW, dead)
  end

  function kdl.inv_traps_tick(pawn, mesh)
    local tr = kdl.invTraps
    if not tr then return end
    for _, e in ipairs(tr) do
      if valid(e.obj) then
        if e.kind == "laser" then
          if e.active == true and try(function() return e.obj.bActiveLaser end) == true then
            try(function() e.obj.bActiveLaser = false end)
          end
          if e.hit == true and try(function() return e.obj.bHitToCharacter end) == true then
            try(function() e.obj.bHitToCharacter = false end)
          end
        elseif e.type == 2 and try(function() return e.obj.Type end) == 2 then
          try(function() e.obj.Type = 0 end)
        end
      end
    end
    if #tr == 0 and os.clock() >= (kdl.invTrapsAt or 0) then
      kdl.invTrapsAt = os.clock() + 2
      kdl.invTrapTries = (kdl.invTrapTries or 0) + 1
      if kdl.invTrapTries <= 3 then
        log("KD: invincible: traps re-checked: " .. tostring(kdl.inv_traps(true, pawn, mesh, true)))
      end
    end
  end

  function kdl.inv_grace(why)
    local g = tonumber(kd_cfg().getupGrace) or 0
    if not kdl.inv or g <= 0 then
      kdl.invGraceUntil = nil
      if kdl.inv then kdl.inv_off(why) end
      return
    end
    local untilAt = os.clock() + math.min(math.max(g, 0), 3)
    if not kdl.invGraceUntil or untilAt > kdl.invGraceUntil then
      kdl.invGraceUntil = untilAt
      log(string.format("KD: invincible: held %.2f s past getup (kd.getupGrace)", g))
    end
  end

  function kdl.inv_off(why)
    local iv = kdl.inv
    kdl.inv, kdl.invKeep, kdl.invTold = nil, nil, nil
    kdl.invOffAt, kdl.invGraceUntil = os.clock(), nil
    local back = kdl.inv_traps(false)
    if back then log(string.format("KD: invincible off (%s): %s", tostring(why), back)) end
    screen.deadHeld = nil
    if not iv then return end
    local cur = valid(iv.pawn) and try(function() return iv.pawn:GetAddress() end)
    if cur ~= iv.addr then
      log("KD: invincible off (" .. tostring(why) .. "): pawn gone")
      return
    end
    local gore = get_gore()
    local parts = {}
    if gore and gore.command then
      for _, id in ipairs(kdl.INV_STATES) do
        local left, n = kdl.inv_clear_one(iv.addr, id, 12)
        parts[#parts + 1] = string.format("%d %s%s", id,
          left == nil and "?" or (left <= 0 and "off" or (tostring(left) .. " LEFT")),
          n > 1 and string.format(" (%dx)", n) or "")
      end
    end
    local dmg = kdl.inv_dmg(iv.pawn, true)
    log(string.format("KD: invincible off (%s): states %s; damage flag %s",
      tostring(why), #parts > 0 and table.concat(parts, " | ") or "skipped",
      dmg == nil and "unavailable" or (dmg and "back on" or "still off")))
  end

  function kdl.inv_on(pawn, mesh)
    local a = try(function() return pawn:GetAddress() end)
    if not a then return end
    local res, raw, left = kdl.inv_states(a, true)
    local r = raw[3] or "no sbslice"
    local dmg = kdl.inv_dmg(pawn, false)
    local keep = goreCtx.glass and goreCtx.glass.bar_pct and goreCtx.glass.bar_pct(true) or nil
    kdl.inv = {
      pawn = pawn, addr = a, at = os.clock(), state = r, states = res, raw = raw,
      next = 0, statesAt = os.clock() + 0.5, keep = keep, dmg = dmg, holds = 1,
    }
    kdl.invKeep, kdl.invTold = keep, nil
    local traps = kdl.inv_traps(true, pawn, mesh)
    kdl.invTrapsAt, kdl.invTrapTries = os.clock() + 2, 0
    local layers = {}
    for i = 1, #kdl.INV_STATES do layers[i] = tostring(left[i] or "?") end
    log(string.format("KD: invincible on: states %s; bCanBeDamaged=%s (layers %s); traps: %s",
      table.concat(res, " | "), tostring(dmg), table.concat(layers, "/"), tostring(traps)))
  end

  function kdl.inv_tick(pawn, mesh)
    local kd = kd_cfg()
    local active = get_active()
    local saved = get_saved()
    if kd.invincible ~= true or not (active and saved.manual) then
      if kd.invincible == true and not active and kdl.inv and kdl.invGraceUntil then
        if kdl.invGraceUntil - os.clock() > 0 then
          if kdl.inv.dmg ~= nil then kdl.inv_dmg(pawn, false) end
          return
        end
        kdl.invGraceUntil = nil
      end
      if kdl.inv then kdl.inv_off(kd.invincible ~= true and "option off" or "not in ragdoll") end
      if kd.invincible == true and not active and not kdl.invProbed and os.clock() >= (kdl.invProbeAt or 0) then
        kdl.invProbeAt = os.clock() + 2
        local was = kdl.inv_probe(pawn)
        if was then
          kdl.invProbed = true
          log("KD: invincible: states at load: " .. was)
        end
      end
      return
    end
    if not kdl.inv then
      if not (kdl.invOffAt and os.clock() - kdl.invOffAt < 0.5) then kdl.inv_on(pawn, mesh) end
    end
    local iv = kdl.inv
    if not iv then return end
    if iv.dmg ~= nil then kdl.inv_dmg(pawn, false) end
    if os.clock() >= (iv.statesAt or 0) then
      iv.statesAt = os.clock() + 0.5
      kdl.inv_traps_tick(pawn, mesh)
    end
    if os.clock() < (iv.next or 0) then return end
    iv.next = os.clock() + 1.0
    local gore = get_gore()
    if not tostring(iv.state):match("^ok") and os.clock() - (iv.at or 0) >= 1 and (iv.tries or 0) < 5 then
      iv.tries = (iv.tries or 0) + 1
      iv.at = os.clock()
      if gore and gore.command then
        iv.states, iv.raw = kdl.inv_states(iv.addr, true)
        iv.holds = (iv.holds or 1) + 1
        iv.state = iv.raw and iv.raw[3] or iv.state
        log("KD: invincible: states retried: " .. table.concat(iv.states, " | "))
      end
    end
    local glass = goreCtx.glass
    local pct = glass and glass.bar_pct and glass.bar_pct(true)
    if type(pct) == "number" and type(iv.keep) == "number" then
      if pct > iv.keep then
        iv.keep = pct
      elseif pct < iv.keep - 0.02 then
        iv.fell = (iv.fell or 0) + 1
        if iv.fell == 1 then
          log(string.format("KD: invincible: HP bar fell to %.3f (was %.3f): suppressing death screen while ragdolled", pct, iv.keep))
          screen.deadHeld = true
        end
      end
    end
  end

  -- =========================================================================
  -- 6. Weapon stow / restore across ragdoll getup
  -- =========================================================================
  function kdl.wpn_list(pawn)
    local out = {}
    try(function()
      pawn.MeshInfoList:ForEach(function(_, e)
        local info = try(function() return e:get() end)
        local c = info and try(function() return info.MeshComponent end)
        if valid(c) and valid(try(function() return c.SkeletalMesh end)) then
          local slot = try(function() return info.MeshSlot end)
          if type(slot) == "number" and slot >= 5 and slot <= 8 then
            out[#out + 1] = {
              slot = slot, comp = c,
              name = tostring(try(function() return c:GetFName():ToString() end) or "?"),
              parent = try(function() return c:GetAttachParent() end),
              socket = try(function() local s = c:GetAttachSocketName(); return s and s:ToString() end),
              loc = try(function() local v = c.RelativeLocation; return { X = v.X, Y = v.Y, Z = v.Z } end),
              rot = try(function() local r = c.RelativeRotation; return { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } end),
              scale = try(function() local v = c.RelativeScale3D; return { X = v.X, Y = v.Y, Z = v.Z } end),
            }
          end
        end
      end)
    end)
    return out
  end

  function kdl.wpn_dist(mesh, comp)
    local at = try(function() local v = comp:K2_GetComponentLocation(); return { X = v.X, Y = v.Y, Z = v.Z } end)
    if not at then return nil end
    local function d_bone(bone)
      local p = try(function() local v = mesh:GetSocketLocation(FName(bone)); return { X = v.X, Y = v.Y, Z = v.Z } end)
      return p and dist(at, p) or 9999
    end
    return d_bone("Bip001-Head"), math.min(d_bone("Bip001-R-Hand"), d_bone("Bip001-L-Hand"))
  end

  function kdl.wpn_in_hand(head, hand)
    return hand ~= nil and hand < 40 and (head == nil or hand < head)
  end

  function kdl.wpn_learn(pawn, mesh)
    local now = os.clock()
    if now < (kdl.wpnNext or 0) then return end
    kdl.wpnNext = now + 0.5
    for _, w in ipairs(kdl.wpn_list(pawn)) do
      local head, hand = kdl.wpn_dist(mesh, w.comp)
      local inHand = kdl.wpn_in_hand(head, hand)
      kdl.wpnLast = kdl.wpnLast or {}
      kdl.wpnLast[w.slot] = { at = now, atHand = inHand, head = head, hand = hand }
      if inHand and w.parent and w.socket then
        kdl.wpnHand = kdl.wpnHand or {}
        if not kdl.wpnHand[w.slot] then
          kdl.wpnHand[w.slot] = {
            parent = w.parent, socket = w.socket, loc = w.loc, rot = w.rot, scale = w.scale, name = w.name,
          }
        end
      end
    end
  end

  function kdl.wpn_save(pawn, mesh)
    local list = kdl.wpn_list(pawn)
    if #list == 0 then kdl.wpn = nil; return end
    kdl.wpn = list
    for _, w in ipairs(list) do
      local head, hand = kdl.wpn_dist(mesh, w.comp)
      w.head, w.hand = head, hand
      local inHand = kdl.wpn_in_hand(head, hand)
      local last = kdl.wpnLast and kdl.wpnLast[w.slot]
      if not inHand and last and last.atHand and os.clock() - (last.at or 0) < 2 then
        inHand = true
      end
      w.atHand = inHand
    end
  end

  function kdl.wpn_back(pawn, mesh)
    local rec = kdl.wpn
    kdl.wpn = nil
    if not rec or #rec == 0 or not valid(mesh) then return end
    local list = kdl.wpn_list(pawn)
    local fixed, stowed = 0, 0
    for _, r in ipairs(rec) do
      local w
      for _, x in ipairs(list) do if x.slot == r.slot then w = x end end
      if w then
        local head, hand = kdl.wpn_dist(mesh, w.comp)
        local atHead = head and head < 45 and (not hand or hand > head)
        local inHand = kdl.wpn_in_hand(head, hand)
        local tgt
        if atHead and r.atHand then
          tgt = (kdl.wpnHand and kdl.wpnHand[r.slot]) or r
        elseif inHand and not r.atHand then
          tgt = r
        end
        if tgt and valid(tgt.parent) then
          local okk = try(function()
            w.comp:K2_AttachToComponent(tgt.parent, FName(tgt.socket or "None"), 2, 2, 2, false)
            if tgt.loc and tgt.rot then w.comp:K2_SetRelativeLocationAndRotation(tgt.loc, tgt.rot, false, {}, true) end
            if tgt.scale then w.comp:SetRelativeScale3D(tgt.scale) end
            return true
          end)
          if okk then
            if r.atHand then fixed = fixed + 1 else stowed = stowed + 1 end
          end
        end
      end
    end
    if fixed > 0 then log(string.format("KD: restored %d weapon(s) to hand on getup", fixed)) end
    if stowed > 0 then log(string.format("KD: returned %d stowed weapon(s) to hair on getup", stowed)) end
  end

  -- =========================================================================
  -- 7. Knockdown trigger & state machine (launch + hit-count + quick + auto-getup)
  -- =========================================================================
  local function shield_sum()
    local now = os.clock()
    if #hpState.shields == 0 and now >= (hpState.shieldTry or 0) then
      hpState.shieldTry = now + (hpState.shieldSeen and 30 or 15)
      local slots, usable = {}, false
      for _, sl in ipairs(try(function() return FindAllOf(SHIELD_WIDGET) end) or {}) do
        local n = try(function() return sl:GetFullName() end) or ""
        if valid(sl) and not n:find("Default__", 1, true) then
          local p = try(function() return sl.ProgressBar_Shield.Percent end)
          if type(p) == "number" then slots[#slots + 1] = sl; usable = true end
        end
      end
      hpState.shields = slots
      if usable then hpState.shieldSeen = true else hpState.shieldTry = now + 300 end
    end
    local sum, dead = 0, false
    for _, sl in ipairs(hpState.shields) do
      local p = valid(sl) and try(function() return sl.ProgressBar_Shield.Percent end)
      if type(p) == "number" then sum = sum + p else dead = true end
    end
    if dead then
      local kept = {}
      for _, sl in ipairs(hpState.shields) do
        local p = valid(sl) and try(function() return sl.ProgressBar_Shield.Percent end)
        if type(p) == "number" then kept[#kept + 1] = sl end
      end
      hpState.shields = kept
    end
    return sum
  end

  local function combined_hp_pct()
    local gl = goreCtx.glass
    local hpv = gl and gl.bar_pct and gl.bar_pct(true)
    if type(hpv) ~= "number" then return nil end
    return hpv + shield_sum()
  end

  local function is_dead_bar()
    local gl = goreCtx.glass
    local hpv = gl and gl.bar_pct and gl.bar_pct(true)
    return type(hpv) == "number" and hpv <= 0.01
  end

  local function hit_dir(mesh)
    local function unit_xy(o)
      if type(o) ~= "table" and type(o) ~= "userdata" then return nil end
      local x = try(function() return o.X end)
      local y = try(function() return o.Y end)
      local z = try(function() return o.Z end)
      if type(x) ~= "number" or type(y) ~= "number" then return nil end
      local zz = type(z) == "number" and z or 0
      local l = math.sqrt(x * x + y * y + zz * zz)
      if l > 1e-4 then return x / l, y / l end
      return nil
    end
    local x, y = unit_xy(try(function() return mesh.PhysicalHitForceVector end))
    if x then return x, y end
    return unit_xy(try(function() return mesh.VertexShakeInfo.ShakeHitDirection end))
  end

  local function hit_speed(pawn, mesh)
    local sp, up = 0, 0
    local s0, u0 = vec_of(try(function() return pawn:GetVelocity() end))
    if s0 then sp, up = s0, u0 end
    local s1, u1 = vec_of(try(function() return mesh:GetPhysicsLinearVelocity(FName("Bip001-Pelvis")) end))
    if s1 and s1 > sp then sp, up = s1, u1 end
    local s2, u2 = vec_of(try(function() return pawn.CharacterMovement.PendingLaunchVelocity end))
    if s2 then return sp, up, s2, u2 end
    return sp, up, 0, 0
  end

  local function max_body_speed(mesh)
    local m = 0
    for _, b in ipairs(WATCH_BONES) do
      local s = vlen(try(function() return mesh:GetPhysicsLinearVelocity(FName(b)) end))
      if s > m then m = s end
    end
    return m
  end

  local function enter_ragdoll(pawn, mesh, reason, quick)
    if not (valid(pawn) and valid(mesh)) then return false end
    if S.phase ~= "idle" or get_active() then return false end
    local now = os.clock()
    if now < S.cooldown then return false end
    local cfg = kd_cfg()
    local isQuick = quick == true or reason == "quick ragdoll"
    local v = try(function() return pawn:GetVelocity() end)
    local vx, vy, vz = 0, 0, 0
    if v and type(v.X) == "number" then vx, vy, vz = v.X, v.Y, v.Z or 0 end
    local x, y, z, kick = 0, 0, 0, 0
    if isQuick then
      x, y, z = vx, vy, vz
      local cap = tonumber(cfg.quickCarryMax) or 2500
      local sp0 = math.sqrt(x * x + y * y + z * z)
      if sp0 > cap and sp0 > 0 then local sc = cap / sp0; x, y, z = x * sc, y * sc, z * sc end
    else
      kick = math.max(tonumber(cfg.knockback) or 0, 0)
      if kick > 0 then
        local dx, dy = hit_dir(mesh)
        if not dx then
          local hl = math.sqrt(vx * vx + vy * vy)
          if hl > 20 then dx, dy = vx / hl, vy / hl end
        end
        if not dx then
          local fw = try(function() return pawn:GetActorForwardVector() end)
          if fw and type(fw.X) == "number" then
            local fl = math.sqrt(fw.X * fw.X + fw.Y * fw.Y)
            if fl > 1e-3 then dx, dy = -fw.X / fl, -fw.Y / fl end
          end
        end
        if dx then x, y = dx * kick, dy * kick else x, y = vx, vy end
        z = math.max(tonumber(cfg.knockUp) or 0, 0)
      else
        local k = tonumber(cfg.launchCarry) or 1.0
        x, y, z = vx * k, vy * k, vz * k
        local cap = tonumber(cfg.launchCarryMax) or 1800
        local sp0 = math.sqrt(x * x + y * y + z * z)
        if sp0 > cap and sp0 > 0 then local sc = cap / sp0; x, y, z = x * sc, y * sc, z * sc end
        z = z + (tonumber(cfg.knockUp) or 0)
      end
    end
    local len = math.sqrt(x * x + y * y + z * z)
    local vel = len > 20 and { X = x, Y = y, Z = z } or nil
    S.phase, S.t0, S.restSince = "ragdoll", now, nil
    S.pawn, S.mesh = pawn, mesh
    S.ragdolls = S.ragdolls + 1
    S.hits, S.lastDamageAt, S.peak = 0, 0, nil
    S.cooldown = now + 0.25
    log(string.format("KD: ragdoll #%d (%s)%s", S.ragdolls, tostring(reason),
      vel and string.format(" speed %.0f cm/s", len) or " (no speed)"))
    d.sandbox_ragdoll(vel, true, isQuick)
    if not get_active() then
      S.phase, S.pawn, S.mesh = "idle", nil, nil
      return false
    end
    return true
  end

  local function begin_getup(reason)
    if S.phase ~= "ragdoll" then return end
    local now = os.clock()
    S.phase, S.t0 = "getup", now
    S.getupUntil = now + 0.5
    log("KD: getup (" .. tostring(reason) .. ")")
    if get_active() and get_saved().manual then kdl.sandbox_getup() end
  end

  local function finish_getup()
    S.phase, S.pawn, S.mesh = "idle", nil, nil
    S.hits = 0
    S.cooldown = os.clock() + 0.1
  end

  local function on_hp_tick(pawn, mesh)
    local cfg = kd_cfg()
    local p = combined_hp_pct()
    if p == nil then return end
    if hpState.last == nil then hpState.last = p; return end
    local delta = hpState.last - p
    hpState.last = p
    if delta < -0.05 then hpState.lastAt = 0; return end
    if delta < (tonumber(cfg.hitDrop) or 0.02) then return end
    local now = os.clock()
    if now - hpState.lastAt < (tonumber(cfg.hitDebounce) or 0.4) then return end
    hpState.lastAt = now
    S.lastDamageAt = now
    S.peak = nil
    if S.phase ~= "idle" or get_active() then return end
    local hitCount = tonumber(cfg.hitCount) or 0
    if hitCount <= 0 or now < S.cooldown then return end
    if S.lastHitAt > 0 and (now - S.lastHitAt) > (tonumber(cfg.hitWindow) or 3) then S.hits = 0 end
    S.hits = S.hits + 1
    S.lastHitAt = now
    log(string.format("KD: hit %d/%d (HP+shield %.3f -> %.3f)", S.hits, hitCount, p + delta, p))
    if S.hits >= hitCount and not is_dead_bar() then
      S.hits = 0
      enter_ragdoll(pawn, mesh, "hits:" .. tostring(hitCount), false)
    end
  end

  local function poll_launch(pawn, mesh)
    local cfg = kd_cfg()
    if cfg.launchOn ~= true then return end
    if S.phase ~= "idle" or get_active() then return end
    local now = os.clock()
    if now < S.cooldown then return end
    local window = tonumber(cfg.launchWindow) or 0.45
    local since = now - (S.lastDamageAt or 0)
    if since > window then S.peak = nil; return end
    if is_dead_bar() then return end
    local sp, up, psp, pup = hit_speed(pawn, mesh)
    local air = try(function() return pawn.CharacterMovement:IsFalling() end) == true
    local pk = S.peak
    if not pk or now - pk.t > window then
      pk = { t = now, sp = 0, up = 0, pend = 0, air = false }
      S.peak = pk
    end
    if sp > pk.sp then pk.sp, pk.up = sp, up end
    if psp > pk.pend then pk.pend, pk.pup = psp, pup end
    pk.air = pk.air or air
    local top = math.max(pk.sp, pk.pend)
    local topUp = pk.pend >= pk.sp and (pk.pup or 0) or pk.up
    local launchSpeed = tonumber(cfg.launchSpeed) or 500
    local launchUp = tonumber(cfg.launchUp) or 80
    if top < launchSpeed then return end
    if cfg.needGround ~= false and not (air or pk.air) then return end
    if topUp < launchUp and top < launchSpeed * 1.2 then return end
    S.peak = nil
    if enter_ragdoll(pawn, mesh, string.format("launched %.0f cm/s (up %.0f, %.2fs after hit)", top, topUp, since), false) then
      S.launchAt = now
    end
  end

  function kdl.trigger_tick(pawn, mesh)
    local now = os.clock()
    local cfg = kd_cfg()
    if S.phase == "idle" then
      local wq = S.wantQuick
      if wq then
        if now - wq > 2.0 then
          S.wantQuick = nil
        elseif now >= S.cooldown and not get_active() then
          S.wantQuick = nil
          enter_ragdoll(pawn, mesh, "quick ragdoll", true)
        end
      end
      on_hp_tick(pawn, mesh)
      poll_launch(pawn, mesh)
      return
    end
    if not (valid(S.pawn) and valid(S.mesh)) or not get_active() then
      if S.phase == "getup" and now >= S.getupUntil then
        finish_getup()
      elseif not get_active() then
        finish_getup()
      end
      return
    end
    if S.phase == "ragdoll" then
      local elapsed = now - S.t0
      local sim = try(function() return S.mesh:IsSimulatingPhysics(FName("Bip001-Pelvis")) end) == true
      if sim then
        local autoGetup = tonumber(cfg.autoGetup) or 0
        if autoGetup > 0 then
          local sp = max_body_speed(S.mesh)
          local minTime = tonumber(cfg.minTime) or 2.0
          local restSpeed = tonumber(cfg.restSpeed) or 35
          local restHold = tonumber(cfg.restHold) or 1.5
          if elapsed >= minTime and sp >= 0 and sp <= restSpeed then
            S.restSince = S.restSince or now
          else
            S.restSince = nil
          end
          if S.restSince and (now - S.restSince) >= restHold then
            begin_getup(string.format("settled (max %.0f cm/s)", sp))
          elseif elapsed >= autoGetup then
            begin_getup(string.format("auto %.1fs (max %.0f cm/s)", autoGetup, sp))
          end
        end
      elseif elapsed > 10 then
        begin_getup("no-physics safety timeout")
      end
    elseif S.phase == "getup" then
      if now >= S.getupUntil and not kdl.getup then finish_getup() end
    end
  end

  function kdl.tick(pawn, mesh)
    -- Complete scheduled getup transition
    if kdl.getup and os.clock() >= kdl.getup.at then
      local kg = kdl.getup
      kdl.getup = nil
      if kg.anim and valid(kg.mesh) then try(function() kg.mesh:SetAnimationMode(0) end) end
      d.sandbox_recover("KD getup")
    end
    if kdl.push then
      local kp = kdl.push
      if not valid(kp.mesh) or not get_active() then
        kdl.push = nil
      elseif os.clock() >= (kp.at or 0) then
        kdl.push = nil
        kdl.apply(kp.mesh, kp.vel)
      end
    end
    kdl.hold_tick()
    kdl.travel_tick()
    local active = get_active()
    local saved = get_saved()
    if active and saved.manual then
      local dok, derr = pcall(kdl.drag_tick, pawn, mesh)
      if not dok and not kdl.dragErr then
        kdl.dragErr = true
        log("drag: tick failed (" .. tostring(derr) .. ")")
      end
    elseif kdl.drag then
      kdl.drag_release("the ragdoll ended")
    end
    kdl.trigger_tick(pawn, mesh)
  end

  function kdl.on_end(pawn, mesh)
    kdl.water_getup(pawn, mesh)
    kdl.push, kdl.hold, kdl.getup = nil, nil, nil
    kdl.travel = nil
    kdl.relaxed = nil
    if kdl.drag then kdl.drag_release("the ragdoll ended") end
    kdl.inv_grace("the ragdoll ended")
    kdl.wet, kdl.wTold, kdl.wInfo, kdl.wBulk, kdl.wNoLine = nil, nil, nil, nil, nil
    kdl.tpLast = nil
    if kdl.pin then kdl.pin_off() end
    if S.phase ~= "idle" then finish_getup() end
  end

  function kdl.on_world_change()
    kdl.inv_off("world changed")
    kdl.invProbed, kdl.invProbeAt, kdl.invOffAt = nil, nil, nil
    if kdl.drag then kdl.drag_release("world changed") end
    if kdl.pin then kdl.pin_off("world changed") end
    kdl.still_release("world changed")
    kdl.push, kdl.hold, kdl.getup, kdl.travel = nil, nil, nil, nil
    kdl.wet, kdl.wTold, kdl.wInfo, kdl.wBulk, kdl.wNoLine, kdl.wetHold = nil, nil, nil, nil, nil, nil
    kdl.tpLast, kdl.wpn, kdl.wpnLast, kdl.wpnHand, kdl.anims = nil, nil, nil, nil, nil
    hpState.shields, hpState.shieldTry, hpState.last, hpState.lastAt = {}, 0, nil, 0
    S.phase, S.pawn, S.mesh, S.hits, S.peak, S.wantQuick = "idle", nil, nil, 0, nil, nil
  end

  -- Public API exposed on goreCtx.kd (for keys, F3 menu button, gore.lua guard, and tests)
  goreCtx.kd = {
    active = function() return S.phase ~= "idle" end,
    state = S,
    quickRagdoll = function()
      local pawn = find_eve()
      local mesh = pawn and try(function() return pawn.Mesh end)
      if not (valid(pawn) and valid(mesh)) then log("KD: quick ragdoll: no Eve"); return end
      if S.phase == "ragdoll" or (get_active() and get_saved().manual) then
        if S.phase == "ragdoll" then begin_getup("quick ragdoll key")
        else kdl.sandbox_getup() end
      elseif S.phase == "idle" then
        if os.clock() < S.cooldown then
          S.wantQuick = os.clock()
        else
          enter_ragdoll(pawn, mesh, "quick ragdoll", true)
        end
      else
        S.wantQuick = os.clock()
      end
    end,
    quickGetup = function()
      if S.phase == "ragdoll" then
        begin_getup("getup")
      elseif get_active() and get_saved().manual then
        kdl.sandbox_getup()
      end
    end,
    getupKey = function()
      if kd_cfg().getupKeyOn == false then return end
      goreCtx.kd.quickGetup()
    end,
  }
end
