-- Animated people for the campus, in the rehearsal's character style (navy
-- trousers, coloured shirt, skin-tone head, dark hair) with natural
-- proportions: a tapered torso, a rounded head with a hairstyle, upper and
-- lower limbs with knees and elbows that bend as they swing, hands and shoes,
-- and optional backpacks, hoodies, jackets and shorts. Pose options let story
-- stress change posture and the ring under the student; `look` varies skin,
-- hair, clothing and bag so residents are distinguishable.
local g = require "campus.geometry"

local M = {}

M.colors = {
  trousers = { 0.16, 0.23, 0.31, 1 }, skin = { 0.87, 0.66, 0.48, 1 },
  hair = { 0.20, 0.16, 0.17, 1 }, shadow = { 0.30, 0.37, 0.31, 1 },
  student = { 0.17, 0.37, 0.85, 1 }, shoe = { 0.13, 0.14, 0.17, 1 }, eye = { 0.10, 0.10, 0.13, 1 },
  marker = { 1.0, 0.82, 0.25, 1 }, marker_stressed = { 0.95, 0.38, 0.25, 1 },
}

-- Residents' variations. Index 1 is the student: short hair, a hoodie look
-- (hood and pocket) in the shirt colour, and a red backpack.
-- hair_style: short | long | ponytail | bun | curly
-- top: tee | hoodie | stripe | jacket     pack: colour or nil     shorts: bool
M.looks = {
  { skin = { 0.87, 0.66, 0.48, 1 }, hair = { 0.20, 0.16, 0.17, 1 }, trousers = { 0.16, 0.23, 0.31, 1 },
    hair_style = "short", top = "hoodie", pack = { 0.84, 0.33, 0.25, 1 } },
  { skin = { 0.62, 0.43, 0.30, 1 }, hair = { 0.10, 0.08, 0.08, 1 }, trousers = { 0.30, 0.27, 0.24, 1 },
    hair_style = "curly", top = "stripe", trim = { 0.96, 0.93, 0.84, 1 } },
  { skin = { 0.95, 0.78, 0.64, 1 }, hair = { 0.55, 0.35, 0.18, 1 }, trousers = { 0.22, 0.25, 0.30, 1 },
    hair_style = "ponytail", top = "tee", pack = { 0.28, 0.55, 0.45, 1 } },
  { skin = { 0.78, 0.55, 0.39, 1 }, hair = { 0.35, 0.28, 0.24, 1 }, trousers = { 0.20, 0.30, 0.28, 1 },
    hair_style = "short", top = "jacket", trim = { 0.93, 0.90, 0.82, 1 }, shorts = true },
  { skin = { 0.45, 0.31, 0.22, 1 }, hair = { 0.08, 0.07, 0.07, 1 }, trousers = { 0.18, 0.20, 0.27, 1 },
    hair_style = "long", top = "tee", pack = { 0.92, 0.72, 0.28, 1 } },
  { skin = { 0.91, 0.72, 0.56, 1 }, hair = { 0.75, 0.62, 0.40, 1 }, trousers = { 0.35, 0.30, 0.26, 1 },
    hair_style = "bun", top = "hoodie" },
  { skin = { 0.70, 0.50, 0.36, 1 }, hair = { 0.62, 0.62, 0.64, 1 }, trousers = { 0.24, 0.24, 0.30, 1 },
    hair_style = "short", top = "stripe", trim = { 0.30, 0.34, 0.45, 1 }, pack = { 0.35, 0.38, 0.55, 1 } },
}

M.HEIGHT = 1.95 -- top of the hair, for placing labels above a person
local HIP_Y = 0.88
local THIGH, SHIN = 0.44, 0.40
local UPPER_ARM, FOREARM = 0.29, 0.27

-- Which way a positive rot_x swing moves a hanging limb's end: +1 forward
-- (+z at yaw 0), -1 backward. Knees then bend the opposite way to elbows.
local _, _, fz = g.apply(g.rot_x(1), 0, -1, 0)
local FORWARD = fz > 0 and 1 or -1

local function lighter(c, k) return { math.min(1, c[1] + k), math.min(1, c[2] + k), math.min(1, c[3] + k), 1 } end
local function mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, 1 } end

-- Two hinged segments hanging from a pivot, with an optional end piece (hand
-- or shoe). `bend` flexes the joint towards `dir` (+1 forward, -1 backward).
local function limb(b, rot, root, pivot, swing, bend, dir, seg1, seg2, colour1, colour2, end_piece)
  local r1 = g.mul(rot, g.rot_x(swing))
  local px, py, pz = g.apply(rot, pivot[1], pivot[2], pivot[3])
  local ox, oy, oz = root[1] + px, root[2] + py, root[3] + pz
  local ax, ay, az = g.apply(r1, 0, -seg1[1] / 2, 0)
  g.box(b, ox + ax, oy + ay, oz + az, seg1[2], seg1[1], seg1[2] * 1.05, colour1, { rotation = r1 })
  local kx, ky, kz = g.apply(r1, 0, -seg1[1], 0)
  local r2 = g.mul(r1, g.rot_x(bend * dir * FORWARD))
  local bx, by, bz = g.apply(r2, 0, -seg2[1] / 2, 0)
  local jx, jy, jz = ox + kx, oy + ky, oz + kz
  g.box(b, jx + bx, jy + by, jz + bz, seg2[2], seg2[1], seg2[2] * 1.05, colour2, { rotation = r2 })
  if end_piece then
    local ex, ey, ez = g.apply(r2, 0, -seg2[1] + end_piece.drop, end_piece.forward)
    if end_piece.round then
      g.blob(b, jx + ex, jy + ey, jz + ez, end_piece.w / 2, end_piece.h / 2, end_piece.d / 2, 6, end_piece.colour, end_piece.colour, 1)
    else
      g.box(b, jx + ex, jy + ey, jz + ez, end_piece.w, end_piece.h, end_piece.d, end_piece.colour, { rotation = r2 })
    end
  end
end

-- Hair for the given style, placed relative to the head centre.
local function hair(b, head, look, body, far)
  local c = look.hair
  local top = lighter(c, 0.08)
  local style = look.hair_style or "short"
  local x, y, z = head(0, 0.07, -0.015)
  if far then
    g.box(b, x, y, z, 0.36, 0.2, 0.38, c, { rotation = body }) -- distant hair: one block
    return
  end
  if style == "curly" then
    g.blob(b, x, y + 0.03, z, 0.235, 0.19, 0.235, 6, c, top, 3)
  else
    g.blob(b, x, y, z, 0.2, 0.15, 0.205, 6, c, top, 3)
  end
  if style == "short" then
    local fx, fy, fz2 = head(0, 0.12, 0.17)
    g.box(b, fx, fy, fz2, 0.3, 0.06, 0.05, c, { rotation = body }) -- fringe
  elseif style == "long" then
    local bx, by, bz = head(0, -0.14, -0.17)
    g.box(b, bx, by, bz, 0.36, 0.55, 0.08, c, { rotation = body }) -- hair falling down the back
    for _, side in ipairs({ -1, 1 }) do
      local sx, sy, sz = head(side * 0.185, -0.05, -0.02)
      g.box(b, sx, sy, sz, 0.05, 0.32, 0.26, c, { rotation = body })
    end
    local fx, fy, fz2 = head(0, 0.12, 0.17)
    g.box(b, fx, fy, fz2, 0.32, 0.07, 0.05, c, { rotation = body })
  elseif style == "ponytail" then
    local tx, ty, tz = head(0, -0.04, -0.24)
    g.box(b, tx, ty, tz, 0.09, 0.3, 0.09, c, { rotation = body })
    local rx, ry, rz = head(0, 0.08, -0.2)
    g.box(b, rx, ry, rz, 0.1, 0.05, 0.1, { 0.85, 0.35, 0.40, 1 }, { rotation = body }) -- hair tie
    local fx, fy, fz2 = head(0, 0.12, 0.17)
    g.box(b, fx, fy, fz2, 0.3, 0.05, 0.05, c, { rotation = body })
  elseif style == "bun" then
    local ux, uy, uz = head(0, 0.2, -0.1)
    g.blob(b, ux, uy, uz, 0.1, 0.09, 0.1, 5, c, top, 5)
    local fx, fy, fz2 = head(0, 0.12, 0.17)
    g.box(b, fx, fy, fz2, 0.3, 0.05, 0.05, c, { rotation = body })
  end
end

-- pose fields: shirt (colour), look (index into M.looks), phase (walk-cycle
-- radians), moving, wave, cheer (both arms up), slump (0..1, story stress),
-- bounce (metres), marker (ground ring that turns warmer with stress), far
-- (true: distance LOD that drops collar, fringe, hair detail, straps and eyes).
function M.person(b, x, z, yaw, pose)
  local look = M.looks[pose.look or 1] or M.looks[1]
  local base = g.rot_y(yaw)
  local c = M.colors
  local far = pose.far
  local swing = pose.moving and math.sin(pose.phase) * 0.62 or 0
  local slump = pose.slump or 0
  local walking = pose.moving
  local hip = HIP_Y + (pose.bounce or 0) + (walking and math.abs(math.sin(pose.phase)) * 0.045 or 0)
  if pose.marker then
    g.disc(b, x, 0.09, z, 0.82, 14, mix(c.marker, c.marker_stressed, math.min(1, slump * 1.2))) -- ring that picks the student out
  end
  g.disc(b, x, 0.1, z, 0.5, 10, c.shadow, 0.42)

  local shirt = pose.shirt
  local long_sleeves = look.top == "hoodie" or look.top == "jacket"
  local trousers = look.trousers

  -- legs: the knee bends as the leg lifts through its swing
  local lift_l = walking and math.max(0, math.cos(pose.phase)) * 0.85 or 0
  local lift_r = walking and math.max(0, -math.cos(pose.phase)) * 0.85 or 0
  local shoe = { drop = 0.05, forward = 0.07, w = 0.15, h = 0.09, d = 0.3, colour = c.shoe }
  local shin_colour = look.shorts and look.skin or trousers
  limb(b, base, { x, 0, z }, { -0.11, hip, 0 }, swing, lift_l, -1, { THIGH, 0.18 }, { SHIN, 0.15 }, trousers, shin_colour, shoe)
  limb(b, base, { x, 0, z }, { 0.11, hip, 0 }, -swing, lift_r, -1, { THIGH, 0.18 }, { SHIN, 0.15 }, trousers, shin_colour, shoe)

  -- pelvis, then the body: it twists against the stride and leans forward with stress
  g.box(b, x, hip + 0.04, z, 0.4, 0.2, 0.26, trousers, { rotation = base })
  local twist = walking and math.sin(pose.phase) * 0.12 or 0
  local body = g.mul(g.mul(base, g.rot_y(twist)), g.rot_x(slump * 0.35 * -FORWARD))
  local function at(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return x + px, hip + py, z + pz end
  local cx, cy, cz = at(0, 0.16, 0)
  g.box(b, cx, cy, cz, 0.44, 0.26, 0.27, shirt, { rotation = body }) -- waist
  cx, cy, cz = at(0, 0.45, 0)
  g.box(b, cx, cy, cz, 0.54, 0.36, 0.3, shirt, { rotation = body }) -- chest and shoulders

  -- clothing detail
  if look.top == "stripe" then
    cx, cy, cz = at(0, 0.45, 0)
    g.box(b, cx, cy, cz, 0.55, 0.07, 0.31, look.trim, { rotation = body })
  elseif look.top == "jacket" and not far then
    cx, cy, cz = at(0, 0.38, 0.152)
    g.box(b, cx, cy, cz, 0.13, 0.5, 0.01, look.trim, { rotation = body }) -- open front showing the shirt beneath
  elseif look.top == "hoodie" then
    cx, cy, cz = at(0, 0.68, -0.13)
    g.box(b, cx, cy, cz, 0.3, 0.14, 0.12, shirt, { rotation = body }) -- hood resting on the shoulders
    if not far then
      cx, cy, cz = at(0, 0.14, 0.145)
      g.box(b, cx, cy, cz, 0.3, 0.11, 0.02, lighter(shirt, -0.08), { rotation = body }) -- pouch pocket
    end
  elseif not far then
    cx, cy, cz = at(0, 0.66, 0.0)
    g.box(b, cx, cy, cz, 0.2, 0.06, 0.22, shirt, { rotation = body }) -- collar line
  end
  cx, cy, cz = at(0, 0.74, 0)
  g.box(b, cx, cy, cz, 0.12, 0.12, 0.12, look.skin, { rotation = body }) -- neck

  -- backpack, riding on the back and bobbing slightly with the stride
  if look.pack then
    cx, cy, cz = at(0, 0.36, -0.23)
    g.box(b, cx, cy, cz, 0.34, 0.44, 0.17, look.pack, { rotation = body })
    cx, cy, cz = at(0, 0.28, -0.325)
    g.box(b, cx, cy, cz, 0.24, 0.2, 0.04, lighter(look.pack, -0.1), { rotation = body }) -- outer pocket
    if not far then
      for _, side in ipairs({ -1, 1 }) do
        cx, cy, cz = at(side * 0.14, 0.5, 0.152)
        g.box(b, cx, cy, cz, 0.05, 0.34, 0.015, lighter(look.pack, -0.2), { rotation = body }) -- strap
      end
    end
  end

  -- arms hang from the shoulders; the elbow bends forward as the arm swings,
  -- and drops forward further as stress rises
  local shoulder_y = 0.58 - slump * 0.04
  local calm_bend = 0.3 + slump * 0.45
  local left_swing = swing * 0.9
  local right_swing = -swing * 0.9
  local left_bend = calm_bend + math.max(0, left_swing * FORWARD) * 0.4
  local right_bend = calm_bend + 0.05 + math.max(0, right_swing * FORWARD) * 0.4
  if not walking and not pose.wave and not pose.cheer then
    -- idle: arms drift gently, slower and smaller when stressed
    local t = (pose.phase or 0) * 0.6
    left_swing = math.sin(t) * 0.05
    right_swing = -math.sin(t + 0.6) * 0.05
  end
  if pose.wave then
    right_swing = FORWARD * math.pi * 0.8
    right_bend = math.sin(pose.phase * 2) * 0.55
  end
  if pose.cheer then
    left_swing, right_swing = FORWARD * math.pi * 0.85, FORWARD * math.pi * 0.85
    left_bend, right_bend = 0.25, 0.25
  end
  local hand = { drop = 0.04, forward = 0, w = 0.12, h = 0.12, d = 0.12, colour = look.skin }
  local sleeve2 = long_sleeves and shirt or look.skin
  limb(b, body, { x, hip, z }, { -0.33, shoulder_y, 0 }, left_swing, left_bend, 1,
    { UPPER_ARM, 0.14 }, { FOREARM, 0.115 }, shirt, sleeve2, hand)
  limb(b, body, { x, hip, z }, { 0.33, shoulder_y, 0 }, right_swing, right_bend, 1,
    { UPPER_ARM, 0.14 }, { FOREARM, 0.115 }, shirt, sleeve2, hand)

  -- head: forward and lower when stressed; a rounded skull with hair and eyes
  local hx, hy, hz = at(0, 0.96 - slump * 0.03, slump * 0.07)
  g.blob(b, hx, hy, hz, 0.17, 0.19, 0.18, far and 5 or 7, look.skin, lighter(look.skin, 0.03), 1)
  local function head(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return hx + px, hy + py, hz + pz end
  hair(b, head, look, body, far)
  if far then return end
  for _, side in ipairs({ -1, 1 }) do
    local ax, ay, az = head(side * 0.075, 0.02, 0.165)
    g.box(b, ax, ay, az, 0.05, 0.06, 0.02, c.eye, { rotation = body }) -- eye
  end
end

return M
