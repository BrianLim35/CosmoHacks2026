-- Animated people for the campus, in the rehearsal's character style (navy
-- trousers, coloured shirt, skin-tone head, dark hair) with more natural
-- proportions: a slim tapered torso, neck, head with hair and eyes, upper and
-- lower limbs with knees and elbows that bend as they swing, hands and shoes.
-- Pose options let story stress change posture; `look` varies skin, hair and
-- trousers so residents are distinguishable.
local g = require "campus.geometry"

local M = {}

M.colors = {
  trousers = { 0.16, 0.23, 0.31, 1 }, skin = { 0.87, 0.66, 0.48, 1 },
  hair = { 0.20, 0.16, 0.17, 1 }, shadow = { 0.30, 0.37, 0.31, 1 },
  student = { 0.17, 0.37, 0.85, 1 }, shoe = { 0.13, 0.14, 0.17, 1 }, marker = { 1.0, 0.82, 0.25, 1 }, eye = { 0.10, 0.10, 0.13, 1 },
}

-- Residents' variations: skin, hair, trousers.
M.looks = {
  { skin = { 0.87, 0.66, 0.48, 1 }, hair = { 0.20, 0.16, 0.17, 1 }, trousers = { 0.16, 0.23, 0.31, 1 } },
  { skin = { 0.62, 0.43, 0.30, 1 }, hair = { 0.10, 0.08, 0.08, 1 }, trousers = { 0.30, 0.27, 0.24, 1 } },
  { skin = { 0.95, 0.78, 0.64, 1 }, hair = { 0.55, 0.35, 0.18, 1 }, trousers = { 0.22, 0.25, 0.30, 1 } },
  { skin = { 0.78, 0.55, 0.39, 1 }, hair = { 0.35, 0.28, 0.24, 1 }, trousers = { 0.20, 0.30, 0.28, 1 } },
  { skin = { 0.45, 0.31, 0.22, 1 }, hair = { 0.08, 0.07, 0.07, 1 }, trousers = { 0.18, 0.20, 0.27, 1 } },
  { skin = { 0.91, 0.72, 0.56, 1 }, hair = { 0.75, 0.62, 0.40, 1 }, trousers = { 0.35, 0.30, 0.26, 1 } },
  { skin = { 0.70, 0.50, 0.36, 1 }, hair = { 0.62, 0.62, 0.64, 1 }, trousers = { 0.24, 0.24, 0.30, 1 } },
}

M.HEIGHT = 1.95 -- top of the hair, for placing labels above a person
local HIP_Y = 0.88
local THIGH, SHIN = 0.44, 0.40
local UPPER_ARM, FOREARM = 0.29, 0.27

-- Which way a positive rot_x swing moves a hanging limb's end: +1 forward
-- (+z at yaw 0), -1 backward. Knees then bend the opposite way to elbows.
local _, _, fz = g.apply(g.rot_x(1), 0, -1, 0)
local FORWARD = fz > 0 and 1 or -1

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
    g.box(b, jx + ex, jy + ey, jz + ez, end_piece.w, end_piece.h, end_piece.d, end_piece.colour, { rotation = r2 })
  end
end

-- pose fields: shirt (colour), look (index into M.looks), phase (walk-cycle
-- radians), moving, wave, slump (0..1, story stress), bounce (metres), far
-- (true: distance LOD that drops collar, fringe, sideburns and eyes).
function M.person(b, x, z, yaw, pose)
  local look = M.looks[pose.look or 1] or M.looks[1]
  local base = g.rot_y(yaw)
  local c = M.colors
  local swing = pose.moving and math.sin(pose.phase) * 0.62 or 0
  local slump = pose.slump or 0
  local hip = HIP_Y + (pose.bounce or 0) + (pose.moving and math.abs(math.sin(pose.phase)) * 0.045 or 0)
  if pose.marker then g.disc(b, x, 0.09, z, 0.82, 14, c.marker) end -- ring that picks the student out
  g.disc(b, x, 0.1, z, 0.5, 10, c.shadow, 0.42)

  -- legs: the knee bends as the leg lifts through its swing
  local lift_l = pose.moving and math.max(0, math.cos(pose.phase)) * 0.85 or 0
  local lift_r = pose.moving and math.max(0, -math.cos(pose.phase)) * 0.85 or 0
  local shoe = { drop = 0.05, forward = 0.07, w = 0.15, h = 0.09, d = 0.3, colour = c.shoe }
  limb(b, base, { x, 0, z }, { -0.11, hip, 0 }, swing, lift_l, -1, { THIGH, 0.18 }, { SHIN, 0.15 }, look.trousers, look.trousers, shoe)
  limb(b, base, { x, 0, z }, { 0.11, hip, 0 }, -swing, lift_r, -1, { THIGH, 0.18 }, { SHIN, 0.15 }, look.trousers, look.trousers, shoe)

  -- pelvis, then the body (which leans forward with stress)
  g.box(b, x, hip + 0.04, z, 0.4, 0.2, 0.26, look.trousers, { rotation = base })
  local body = g.mul(base, g.rot_x(slump * 0.35 * -FORWARD))
  local function at(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return x + px, hip + py, z + pz end
  local cx, cy, cz = at(0, 0.16, 0)
  g.box(b, cx, cy, cz, 0.44, 0.26, 0.27, pose.shirt, { rotation = body }) -- waist
  cx, cy, cz = at(0, 0.45, 0)
  g.box(b, cx, cy, cz, 0.54, 0.36, 0.3, pose.shirt, { rotation = body }) -- chest and shoulders
  cx, cy, cz = at(0, 0.66, 0.0)
  if not pose.far then g.box(b, cx, cy, cz, 0.2, 0.06, 0.22, pose.shirt, { rotation = body }) end -- collar line
  cx, cy, cz = at(0, 0.74, 0)
  g.box(b, cx, cy, cz, 0.12, 0.12, 0.12, look.skin, { rotation = body }) -- neck

  -- arms hang from the shoulders; the elbow bends forward as the arm swings
  local right_swing = -swing * 0.9
  local right_bend = 0.35 + math.max(0, right_swing * FORWARD) * 0.4
  local left_swing = swing * 0.9
  if pose.wave then right_swing = FORWARD * math.pi * 0.8; right_bend = math.sin(pose.phase * 2) * 0.55 end
  local hand = { drop = 0.04, forward = 0, w = 0.11, h = 0.12, d = 0.11, colour = look.skin }
  limb(b, body, { x, hip, z }, { -0.33, 0.58, 0 }, left_swing, 0.3 + math.max(0, left_swing * FORWARD) * 0.4, 1,
    { UPPER_ARM, 0.14 }, { FOREARM, 0.115 }, pose.shirt, look.skin, hand)
  limb(b, body, { x, hip, z }, { 0.33, 0.58, 0 }, right_swing, right_bend, 1,
    { UPPER_ARM, 0.14 }, { FOREARM, 0.115 }, pose.shirt, look.skin, hand)

  -- head: slightly forward when stressed, with hair and eyes
  local hx, hy, hz = at(0, 0.96, slump * 0.07)
  g.box(b, hx, hy, hz, 0.34, 0.36, 0.34, look.skin, { rotation = body })
  local function head(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return hx + px, hy + py, hz + pz end
  local ax, ay, az = head(0, 0.2, -0.02)
  g.box(b, ax, ay, az, 0.38, 0.12, 0.38, look.hair, { rotation = body }) -- crown
  ax, ay, az = head(0, 0.04, -0.17)
  g.box(b, ax, ay, az, 0.38, 0.3, 0.07, look.hair, { rotation = body }) -- back of the head
  ax, ay, az = head(0, 0.14, 0.18)
  if pose.far then return end
  g.box(b, ax, ay, az, 0.36, 0.06, 0.05, look.hair, { rotation = body }) -- fringe
  for _, side in ipairs({ -1, 1 }) do
    ax, ay, az = head(side * 0.185, 0.02, 0)
    g.box(b, ax, ay, az, 0.04, 0.2, 0.3, look.hair, { rotation = body }) -- sideburn
    ax, ay, az = head(side * 0.08, 0.02, 0.172)
    g.box(b, ax, ay, az, 0.06, 0.06, 0.02, c.eye, { rotation = body }) -- eye
  end
end

return M
