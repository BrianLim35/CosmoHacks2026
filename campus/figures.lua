-- Animated people for the campus, in the rehearsal's character style (navy
-- trousers, coloured shirt, skin-tone head, dark hair) with natural
-- proportions: a rounded, shaped torso, a rounded head with a hairstyle, upper
-- and lower limbs with knees and elbows that bend as they swing, hands, shoes,
-- and optional backpacks, hoodies, jackets and shorts. Pose options let story
-- stress change posture and the ring under the student; `look` varies skin,
-- hair, clothing and bag so residents are distinguishable.
local g = require "campus.geometry"

local M = {}

M.colors = {
  trousers = { 0.16, 0.23, 0.31, 1 }, skin = { 0.87, 0.66, 0.48, 1 },
  hair = { 0.20, 0.16, 0.17, 1 }, shadow = { 0.36, 0.38, 0.33, 1 },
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
  -- 8 and 9 are only seen among the students walking about
  { skin = { 0.74, 0.53, 0.39, 1 }, hair = { 0.88, 0.84, 0.76, 1 }, trousers = { 0.30, 0.30, 0.42, 1 },
    hair_style = "scarf", top = "jacket", trim = { 0.94, 0.90, 0.84, 1 }, pack = { 0.62, 0.44, 0.34, 1 } },
  { skin = { 0.52, 0.36, 0.26, 1 }, hair = { 0.12, 0.10, 0.10, 1 }, trousers = { 0.42, 0.38, 0.32, 1 },
    hair_style = "cap", top = "tee", cap = { 0.85, 0.36, 0.30, 1 }, pack = { 0.24, 0.30, 0.42, 1 } },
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
-- Segments are { length, radius at the top, radius at the bottom }.
-- Returns where the end is and how it is turned, for something to hold.
local function limb(b, rot, root, pivot, swing, bend, dir, seg1, seg2, colour1, colour2, end_piece, sides)
  local r1 = g.mul(rot, g.rot_x(swing))
  local px, py, pz = g.apply(rot, pivot[1], pivot[2], pivot[3])
  local ox, oy, oz = root[1] + px, root[2] + py, root[3] + pz
  -- rounded at the top, so shoulders and hips are closed
  g.lathe(b, ox, oy, oz, r1, { { seg1[2] * 0.85, 0, 0 }, { 0.02, seg1[2], seg1[2] }, { -seg1[1], seg1[3], seg1[3] } }, sides, colour1)
  local kx, ky, kz = g.apply(r1, 0, -seg1[1], 0)
  local r2 = g.mul(r1, g.rot_x(bend * dir * FORWARD))
  local jx, jy, jz = ox + kx, oy + ky, oz + kz
  g.lathe(b, jx, jy, jz, r2, { { 0.03, seg1[3], seg1[3] }, { -seg2[1], seg2[3], seg2[3] } }, sides, colour2)
  local ex, ey, ez = g.apply(r2, 0, -seg2[1] + end_piece.drop, end_piece.forward)
  if end_piece.round then
    g.lathe(b, jx + ex, jy + ey, jz + ez, r2, { { 0.07, 0.035, 0.04 }, { 0, 0.055, 0.065 }, { -0.075, 0, 0 } }, 5, end_piece.colour)
  else
    g.box(b, jx + ex, jy + ey, jz + ez, end_piece.w, end_piece.h, end_piece.d, end_piece.colour, { rotation = r2 })
  end
  return jx + ex, jy + ey, jz + ez, r2
end

-- Hair for the given style, placed relative to the head centre.
local function hair(b, head, look, body, far)
  local c = look.hair
  local top = lighter(c, 0.08)
  local style = look.hair_style or "short"
  if style == "scarf" and not far then
    local cx, cy, cz = head(0, 0, -0.02)
    g.lathe(b, cx, cy, cz, body, { { -0.27, 0.20, 0.17, -0.01 }, { -0.12, 0.17, 0.17, -0.03 }, { 0.05, 0.195, 0.19, -0.035 }, { 0.17, 0.13, 0.135, -0.01 }, { 0.22, 0, 0, 0 } }, 8, c)
    return
  end
  local x, y, z = head(0, 0.07, -0.015)
  if far then
    g.box(b, x, y, z, 0.36, 0.2, 0.38, c, { rotation = body }) -- distant hair: one block
    return
  end
  if style == "curly" then
    g.blob(b, x, y + 0.03, z, 0.235, 0.19, 0.235, 6, c, top, 3)
  else
    -- a cap over the top and back of the head, clear of the face
    local cx, cy, cz = head(0, 0.02, -0.03)
    g.lathe(b, cx, cy, cz, body, { { -0.06, 0.18, 0.165, -0.025 }, { 0.08, 0.19, 0.185, -0.01 }, { 0.17, 0.13, 0.135, 0 }, { 0.215, 0, 0, 0 } }, 8, c)
  end
  -- a fringe lies on the forehead, sloping back into the hair
  local lie = g.mul(body, g.rot_x(-FORWARD * 0.5))
  if style == "short" then
    local fx, fy, fz2 = head(0.02, 0.105, 0.125)
    g.box(b, fx, fy, fz2, 0.24, 0.09, 0.07, c, { rotation = lie })
  elseif style == "cap" then
    local cx, cy, cz = head(0, 0.05, -0.01)
    g.lathe(b, cx, cy, cz, body, { { 0.02, 0.195, 0.19 }, { 0.12, 0.17, 0.17 }, { 0.19, 0, 0 } }, 8, look.cap)
    local fx, fy, fz2 = head(0, 0.09, 0.23)
    g.box(b, fx, fy, fz2, 0.26, 0.03, 0.18, look.cap, { rotation = body }) -- peak
  elseif style == "long" then
    local bx, by, bz = head(0, -0.14, -0.17)
    g.box(b, bx, by, bz, 0.36, 0.55, 0.08, c, { rotation = body }) -- hair falling down the back
    for _, side in ipairs({ -1, 1 }) do
      local sx, sy, sz = head(side * 0.185, -0.05, -0.02)
      g.box(b, sx, sy, sz, 0.05, 0.32, 0.26, c, { rotation = body })
    end
    local fx, fy, fz2 = head(0, 0.11, 0.12)
    g.box(b, fx, fy, fz2, 0.28, 0.08, 0.07, c, { rotation = lie })
  elseif style == "ponytail" then
    local tx, ty, tz = head(0, -0.04, -0.24)
    g.box(b, tx, ty, tz, 0.09, 0.3, 0.09, c, { rotation = body })
    local rx, ry, rz = head(0, 0.08, -0.2)
    g.box(b, rx, ry, rz, 0.1, 0.05, 0.1, { 0.85, 0.35, 0.40, 1 }, { rotation = body }) -- hair tie
    local fx, fy, fz2 = head(-0.02, 0.11, 0.12)
    g.box(b, fx, fy, fz2, 0.26, 0.07, 0.07, c, { rotation = lie })
  elseif style == "bun" then
    local ux, uy, uz = head(0, 0.2, -0.1)
    g.blob(b, ux, uy, uz, 0.1, 0.09, 0.1, 5, c, top, 5)
    local fx, fy, fz2 = head(0, 0.11, 0.12)
    g.box(b, fx, fy, fz2, 0.26, 0.07, 0.07, c, { rotation = lie })
  end
end

-- What someone is holding, in the hand at (x, y, z).
local PAPER, COVER, CUP = { 0.97, 0.95, 0.88, 1 }, { 0.25, 0.47, 0.70, 1 }, { 0.98, 0.93, 0.84, 1 }
function M.prop(b, kind, x, y, z, rot, body, centre)
  local function at(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return x + px, y + py, z + pz end
  local cx, cy, cz
  if kind == "book" or kind == "folder" then
    cx, cy, cz = at(centre and -0.27 or -0.08, 0.08, 0.06)
    local tilt = g.mul(body, g.rot_x(-FORWARD * 0.7))
    g.box(b, cx, cy, cz, 0.36, 0.05, 0.27, kind == "book" and COVER or { 0.80, 0.62, 0.36, 1 }, { rotation = tilt, top = PAPER })
  elseif kind == "mug" then
    cx, cy, cz = at(0, 0.08, 0.03)
    g.lathe(b, cx, cy, cz, body, { { -0.07, 0.05, 0.05 }, { 0.07, 0.06, 0.06 } }, 6, CUP)
    g.disc(b, cx, cy + 0.06, cz, 0.055, 6, { 0.35, 0.22, 0.15, 1 })
  elseif kind == "ball" then
    cx, cy, cz = at(0, 0.14, 0.06)
    g.lathe(b, cx, cy, cz, body, { { -0.15, 0, 0 }, { -0.09, 0.12, 0.12 }, { 0.06, 0.14, 0.14 }, { 0.15, 0, 0 } }, 7, PAPER)
  elseif kind == "phone" then
    cx, cy, cz = at(0, 0.09, 0.04)
    g.box(b, cx, cy, cz, 0.09, 0.16, 0.03, M.colors.eye, { rotation = body })
  end
end

-- pose fields: shirt (colour), look (index into M.looks), phase (walk-cycle
-- radians), moving, stride (how far the legs swing; a run by default), prop (see M.prop), glance (head turn), sway, wave, cheer (both arms up), slump (0..1, story stress),
-- bounce (metres), marker (ground ring that turns warmer with stress), far
-- (true: distance LOD that drops collar, fringe, hair detail, straps and eyes),
-- sit ("seat" or "lawn"), act ("read", "talk" or "drink": what the arms and head
-- are doing, moved on by phase).
function M.person(b, x, z, yaw, pose)
  local look = M.looks[pose.look or 1] or M.looks[1]
  local base = g.rot_y(yaw)
  local c = M.colors
  local far = pose.far
  local swing = pose.moving and math.sin(pose.phase) * (pose.stride or 0.62) or 0
  local slump = pose.slump or 0
  local walking = pose.moving
  local seated = pose.sit
  local hip = (seated == "seat" and 0.56 or seated == "lawn" and 0.2 or HIP_Y) + (pose.bounce or 0) + (walking and math.abs(math.sin(pose.phase)) * 0.045 or 0)
  if pose.marker then
    g.disc(b, x, 0.13, z, 0.82, 14, mix(c.marker, c.marker_stressed, math.min(1, slump * 1.2))) -- ring that picks the student out
  end
  g.disc(b, x, 0.15, z, 0.5, 10, c.shadow, 0.42)

  local shirt = pose.shirt
  local long_sleeves = look.top == "hoodie" or look.top == "jacket"
  local trousers = look.trousers

  -- legs: the knee bends as the leg lifts through its swing
  local sides = far and 4 or 6
  local lift_l = walking and math.max(0, math.cos(pose.phase)) * (pose.stride or 0.62) * 1.37 or 0
  local lift_r = walking and math.max(0, -math.cos(pose.phase)) * (pose.stride or 0.62) * 1.37 or 0
  local shoe = { drop = 0.045, forward = 0.06, w = 0.13, h = 0.09, d = 0.28, colour = c.shoe }
  local shin_colour = look.shorts and look.skin or trousers
  local thigh, shin = { THIGH, 0.105, 0.078 }, { SHIN, 0.078, look.shorts and 0.05 or 0.062 }
  local left_leg, right_leg = swing, -swing
  if seated then
    left_leg, right_leg = FORWARD * 1.5, FORWARD * (seated == "lawn" and 1.75 or 1.5)
    lift_l, lift_r = seated == "lawn" and 0.05 or 1.45, seated == "lawn" and 0.7 or 1.35
  end
  limb(b, base, { x, 0, z }, { -0.1, hip, 0 }, left_leg, lift_l, -1, thigh, shin, trousers, shin_colour, shoe, sides)
  limb(b, base, { x, 0, z }, { 0.1, hip, 0 }, right_leg, lift_r, -1, thigh, shin, trousers, shin_colour, shoe, sides)

  -- pelvis, then the body: it twists against the stride and leans forward with stress
  g.lathe(b, x, hip, z, base, { { -0.06, 0.15, 0.12 }, { 0.12, 0.2, 0.145 } }, sides + 2, trousers)
  local twist = walking and math.sin(pose.phase) * 0.12 or (pose.sway or 0)
  local body = g.mul(g.mul(base, g.rot_y(twist)), g.rot_x(slump * 0.35 * -FORWARD))
  local function at(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return x + px, hip + py, z + pz end
  local cx, cy, cz
  -- hem, waist, chest, shoulders and the slope up to the neck
  g.lathe(b, x, hip, z, body, { { 0.05, 0.215, 0.158 }, { 0.2, 0.2, 0.145 }, { 0.42, 0.25, 0.165 }, { 0.58, 0.245, 0.14 }, { 0.68, 0.075, 0.075 } },
    far and 6 or 8, shirt)

  -- clothing detail
  if look.top == "stripe" then
    cx, cy, cz = at(0, 0.45, 0)
    g.lathe(b, cx, cy, cz, body, { { -0.05, 0.257, 0.172 }, { 0.05, 0.259, 0.172 } }, far and 6 or 8, look.trim)
  elseif look.top == "jacket" and not far then
    cx, cy, cz = at(0, 0.34, 0.152)
    g.box(b, cx, cy, cz, 0.11, 0.5, 0.03, look.trim, { rotation = body }) -- open front showing the shirt beneath
  elseif look.top == "hoodie" then
    cx, cy, cz = at(0, 0.64, -0.09)
    g.lathe(b, cx, cy, cz, body, { { -0.09, 0.13, 0.1 }, { 0.03, 0.16, 0.13 }, { 0.1, 0.12, 0.1 } }, 6, lighter(shirt, -0.05)) -- hood resting on the shoulders
    if not far then
      cx, cy, cz = at(0, 0.2, 0.135)
      g.box(b, cx, cy, cz, 0.22, 0.11, 0.04, lighter(shirt, -0.08), { rotation = body }) -- pouch pocket
    end
  elseif not far then
    cx, cy, cz = at(0, 0.67, 0.0)
    g.lathe(b, cx, cy, cz, body, { { -0.03, 0.1, 0.1 }, { 0.03, 0.085, 0.085 } }, 6, lighter(shirt, 0.08)) -- collar
  end
  g.lathe(b, x, hip, z, body, { { 0.64, 0.062, 0.062 }, { 0.82, 0.058, 0.058 } }, 5, look.skin) -- neck

  -- backpack, riding on the back and bobbing slightly with the stride
  if look.pack then
    cx, cy, cz = at(0, 0.36, -0.23)
    g.box(b, cx, cy, cz, 0.34, 0.44, 0.17, look.pack, { rotation = body })
    cx, cy, cz = at(0, 0.28, -0.325)
    g.box(b, cx, cy, cz, 0.24, 0.2, 0.04, lighter(look.pack, -0.1), { rotation = body }) -- outer pocket
    if not far then
      for _, side in ipairs({ -1, 1 }) do
        cx, cy, cz = at(side * 0.13, 0.46, 0.15)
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
  if pose.prop and not pose.act then
    -- something in the right hand: the forearm comes up to show it
    right_swing, right_bend = FORWARD * 0.35, 1.15
  end
  if pose.act == "read" then -- a book held open in front in both hands
    left_swing, right_swing, left_bend, right_bend = FORWARD * 0.5, FORWARD * 0.5, 1.45, 1.45
  elseif pose.act == "talk" then -- the free hand helps to explain
    local t = pose.phase or 0
    right_swing, right_bend = FORWARD * (0.45 + 0.22 * math.sin(t)), 1.25 + 0.4 * math.sin(t * 2 + 0.6)
    left_bend = 0.5 + 0.2 * math.sin(t + 1)
  elseif pose.act == "drink" then -- a sip now and then
    local sip = math.max(0, math.sin((pose.phase or 0) * 0.5) - 0.55) / 0.45
    right_swing, right_bend = FORWARD * (0.35 + 0.35 * sip), 1.15 + 1.0 * sip
  end
  local hand = { drop = 0.0, forward = 0, round = true, colour = look.skin }
  local sleeve2 = long_sleeves and shirt or look.skin
  local upper, fore = { UPPER_ARM, 0.078, 0.058 }, { FOREARM, 0.058, 0.046 }
  limb(b, body, { x, hip, z }, { -0.27, shoulder_y, 0 }, left_swing, left_bend, 1, upper, fore, shirt, sleeve2, hand, sides)
  local px, py, pz, hold = limb(b, body, { x, hip, z }, { 0.27, shoulder_y, 0 }, right_swing, right_bend, 1, upper, fore, shirt,
    sleeve2, hand, sides)
  if pose.prop and not far then M.prop(b, pose.prop, px, py, pz, hold, body, pose.act == "read") end

  -- head: forward and lower when stressed; a rounded skull with hair and eyes
  local hx, hy, hz = at(0, 0.96 - slump * 0.03, slump * 0.07)
  if pose.act == "read" then body = g.mul(body, g.rot_x(-FORWARD * 0.38)) end
  if pose.glance and not far then body = g.mul(body, g.rot_y(pose.glance)) end -- looking about, or at someone
  g.lathe(b, hx, hy, hz, body, far and { { -0.18, 0.07, 0.08 }, { 0, 0.16, 0.17 }, { 0.17, 0, 0 } } or
    { { -0.19, 0.05, 0.06, 0.02 }, { -0.12, 0.125, 0.135, 0.01 }, { 0.03, 0.165, 0.172 }, { 0.14, 0.12, 0.125 }, { 0.19, 0, 0 } }, far and 6 or 8, look.skin)
  local function head(ox, oy, oz) local px, py, pz = g.apply(body, ox, oy, oz) return hx + px, hy + py, hz + pz end
  hair(b, head, look, body, far)
  if far then return end
  for _, side in ipairs({ -1, 1 }) do
    local ax, ay, az = head(side * 0.062, 0.01, 0.158)
    g.box(b, ax, ay, az, 0.036, 0.058, 0.03, c.eye, { rotation = body }) -- eye
  end
end

return M
