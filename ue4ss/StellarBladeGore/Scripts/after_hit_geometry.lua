-- Geometry of a weapon or hand crossing body segments after death.
  return function(try, vof, SWING_AT, sub, dot, dist, seg_dist)
  local function after_radius(b)
    if b == "Bip001-Head" then return 12 end
    if b == "Bip001-Neck" then return 9 end
    if b == "Bip001-Spine" or b == "Bip001-Spine1" or b == "Bip001-Spine2" then return 16 end
    if b:find("UpperArm") or b:find("Forearm") then return 8 end
    if b:find("Hand") then return 10 end
    if b:find("Thigh") or b:find("Calf") then return 9 end
    if b:find("Foot") then return 8 end
    return 8
  end
  local function seg_seg(p1, q1, p2, q2)
    local d1 = sub(q1, p1)
    local d2 = sub(q2, p2)
    local r = sub(p1, p2)
    local a = dot(d1, d1)
    local e = dot(d2, d2)
    if a < 1e-8 and e < 1e-8 then return dist(p1, p2), p1, p2 end
    if a < 1e-8 then
      local t = math.max(0, math.min(1, dot(sub(p1, p2), d2) / math.max(e, 1e-4)))
      local cc = { X = p2.X + d2.X * t, Y = p2.Y + d2.Y * t, Z = p2.Z + d2.Z * t }
      return dist(p1, cc), p1, cc
    end
    if e < 1e-8 then
      local s = math.max(0, math.min(1, dot(sub(p2, p1), d1) / math.max(a, 1e-4)))
      local cc = { X = p1.X + d1.X * s, Y = p1.Y + d1.Y * s, Z = p1.Z + d1.Z * s }
      return dist(cc, p2), cc, p2
    end
    local f = dot(d2, r)
    local cc0 = dot(d1, r)
    local b = dot(d1, d2)
    local denom = a * e - b * b
    local s = denom > 1e-8 and math.max(0, math.min(1, (b * f - cc0 * e) / denom)) or 0
    local t = math.max(0, math.min(1, (b * s + f) / e))
    s = math.max(0, math.min(1, (b * t - cc0) / math.max(a, 1e-8)))
    local c1 = { X = p1.X + d1.X * s, Y = p1.Y + d1.Y * s, Z = p1.Z + d1.Z * s }
    local c2 = { X = p2.X + d2.X * t, Y = p2.Y + d2.Y * t, Z = p2.Z + d2.Z * t }
    return dist(c1, c2), c1, c2
  end
  -- Body segments in world space (sockets read once per call: a tick evaluates many candidates against
  -- the same body, and re-reading ~15 sockets per candidate cost tens of ms, playtest). Pass segments
  -- built by the second return to share them; without, they are built here.
  local build_segs
  do
    -- Body segments in world space: full limb segments where SWING_AT names both ends, spheres elsewhere.
    -- A swing must cross one of these within tolerance, not merely pass near a joint point. Missing sockets
    -- are skipped: no geometry, no hit. Parts already cut off her are skipped too (a swing through her body
    -- after a beheading must read the torso, never the severed head wherever it flew).
    -- A bare hand, foot or claw has no blade: its tracked point sits in the palm while the fist reaches on
    -- past it, so point trails get the fist's own extent (+20, still capped by the configured reach: the old
    -- 40 cm hand window is the ceiling). Blades stay anatomical (their width is in the sweep).
    build_segs = function(mesh, is_cut)
    local function gone(b)
      if not is_cut then return false end
      local ok, r = pcall(is_cut, b)
      return ok and r or false
    end
    local segs, sockets = {}, {}
    local function socket(name)
      if sockets[name] then return sockets[name] end
      local position = try(function() return vof(mesh:GetSocketLocation(FName(name))) end)
      if position then sockets[name] = position end
      return position
    end
    local head = socket("Bip001-Head")
    if head and not gone("Bip001-Head") then segs[#segs + 1] = { a = head, b = nil, bone = "Bip001-Head", r = after_radius("Bip001-Head") } end
    for _, e in ipairs(SWING_AT) do
      if gone(e[1]) then
        -- (its segment lies where the piece flew, not on her: a later swing must read what is left)
      elseif e[3] then
        local a, b = socket(e[1]), socket(e[3])
        if a and b then segs[#segs + 1] = { a = a, b = b, bone = e[1], r = after_radius(e[1]) } end
      else
        local a = socket(e[1])
        if a then segs[#segs + 1] = { a = a, b = nil, bone = e[1], r = after_radius(e[1]) } end
      end
    end
    return segs
    end
  end
  local function dist_xy(a, b)
    local dx, dy = a.X - b.X, a.Y - b.Y
    return math.sqrt(dx * dx + dy * dy)
  end
  local function seg_dist_ground(a, b, p)
    local d3 = seg_dist(a, b, p)
    local dx, dy = b.X - a.X, b.Y - a.Y
    local denom = dx * dx + dy * dy
    local t = denom > 1e-8 and math.max(0, math.min(1, ((p.X - a.X) * dx + (p.Y - a.Y) * dy) / denom)) or 0
    local cx, cy, cz = a.X + dx * t, a.Y + dy * t, a.Z + (b.Z - a.Z) * t
    local dz = cz - p.Z
    if dz >= -30 and dz <= 140 then
      return math.min(d3, math.sqrt((cx - p.X) * (cx - p.X) + (cy - p.Y) * (cy - p.Y)))
    end
    return d3
  end
  local function seg_seg_ground(p1, q1, p2, q2)
    local d3, c1, c2 = seg_seg(p1, q1, p2, q2)
    -- Standing enemies attacking a lying corpse swing at chest height (60-130 cm above the floor).
    -- Evaluate horizontal segment crossing when the weapon passes within that vertical band over her body.
    local a1, b1 = { X = p1.X, Y = p1.Y, Z = 0 }, { X = q1.X, Y = q1.Y, Z = 0 }
    local a2, b2 = { X = p2.X, Y = p2.Y, Z = 0 }, { X = q2.X, Y = q2.Y, Z = 0 }
    local dxy, h1, h2 = seg_seg(a1, b1, a2, b2)
    local l1 = dist_xy(p1, q1)
    local l2 = dist_xy(p2, q2)
    local s = l1 > 1e-4 and math.max(0, math.min(1, dist_xy(p1, h1) / l1)) or 0
    local t = l2 > 1e-4 and math.max(0, math.min(1, dist_xy(p2, h2) / l2)) or 0
    local z1 = p1.Z + (q1.Z - p1.Z) * s
    local z2 = p2.Z + (q2.Z - p2.Z) * t
    local dz = z1 - z2
    if dz >= -30 and dz <= 140 and dxy < d3 then
      return dxy, { X = h1.X, Y = h1.Y, Z = z1 }, { X = h2.X, Y = h2.Y, Z = z2 }
    end
    return d3, c1, c2
  end
  local function evaluate(segs, best, cfgReach, blades, seg_seg_fn, seg_dist_fn)
    local at, d, bone, allow
    for _, s in ipairs(segs) do
      local lim = math.min(s.r + (best.steps and 4 or 20), cfgReach)
      if best.steps and #blades > 0 then
        for _, bl in ipairs(blades) do
          local dd, c2
          if bl.q then
            dd = s.b and select(1, seg_seg_fn(bl.a, bl.q, s.a, s.b)) or seg_dist_fn(bl.a, bl.q, s.a)
            c2 = s.a
          elseif s.b then
            local closest
            dd, closest, c2 = seg_seg_fn(bl.a, bl.b, s.a, s.b)
          else
            local da = seg_dist_fn(bl.a, bl.b, s.a)
            dd, c2 = da, s.a
          end
          if dd and (not d or dd - lim < d - allow) then at, d, bone, allow = c2, dd, s.bone, lim end
        end
        for _, st in ipairs(best.steps) do
          local dd, c2
          if s.b then
            local closest
            dd, closest, c2 = seg_seg_fn(st[1], st[2], s.a, s.b)
          else dd, c2 = seg_dist_fn(st[1], st[2], s.a), s.a end
          if dd and (not d or dd - lim < d - allow) then at, d, bone, allow = c2, dd, s.bone, lim end
        end
      else
        local dd, c2
        if s.b then
          local closest
          dd, closest, c2 = seg_seg_fn(best.p, best.q, s.a, s.b)
        else dd, c2 = seg_dist_fn(best.p, best.q, s.a), s.a end
        if dd and (not d or dd - lim < d - allow) then at, d, bone, allow = c2, dd, s.bone, lim end
      end
    end
    return at, d, bone, allow
  end
  local function geometry(mesh, best, cfgReach, is_cut, pre, groundSwing)
    local segs = pre or build_segs(mesh, is_cut)
    -- Blade sweep: the blade segment at sampled fractions of this step (every ~15 cm of travel, up to 8
    -- samples), so a fast swing cannot tunnel past a limb between endpoints. Hand/claw motion (no blade
    -- mesh) is a single moving point instead. Weapon bounds are used as-is; only the tolerance shrank.
    local blades = {}
    if best.steps then
      local A0, A1, B0, B1
      if best.steps[1] and best.steps[3] then
        A0, A1, B0, B1 = best.steps[1][1], best.steps[1][2], best.steps[3][1], best.steps[3][2]
      end
      if A0 and A1 and B0 and B1 then
        local travel = math.max(dist(A0, A1), dist(B0, B1))
        local cuts = math.max(1, math.min(8, math.ceil(travel / 15)))
        for j = 0, cuts do
          local f = j / cuts
          blades[#blades + 1] = {
            a = { X = A0.X + (A1.X - A0.X) * f, Y = A0.Y + (A1.Y - A0.Y) * f, Z = A0.Z + (A1.Z - A0.Z) * f },
            b = { X = B0.X + (B1.X - B0.X) * f, Y = B0.Y + (B1.Y - B0.Y) * f, Z = B0.Z + (B1.Z - B0.Z) * f },
          }
        end
      else
        for _, st in ipairs(best.steps) do blades[#blades + 1] = { a = st[1], b = st[1], q = st[2] } end
      end
    end
    -- Always prefer genuine 3D contact first; only fall back to the standing-swing vertical band
    -- when an afterDeath ground attack passes above her lying body without 3D contact.
    local at, d, bone, allow = evaluate(segs, best, cfgReach, blades, seg_seg, seg_dist)
    if groundSwing and (not at or not allow or d > allow) then
      local gat, gd, gbone, gallow = evaluate(segs, best, cfgReach, blades, seg_seg_ground, seg_dist_ground)
      if gat and gallow and gd <= gallow then
        return gat, gd, gbone, gallow, true
      end
    end
    return at, d, bone, allow, false
  end
  return geometry, build_segs
end
