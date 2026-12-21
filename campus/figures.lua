-- Blocky animated people for the campus, in the rehearsal's character style
-- (navy trousers, coloured shirt, skin-tone head, dark hair). Limbs swing from
-- hip and shoulder pivots; pose options let story stress change the posture.
local g = require "campus.geometry"

local M = {}

M.colors = {
  trousers = { 0.16, 0.23, 0.31, 1 }, skin = { 0.87, 0.66, 0.48, 1 },
  hair = { 0.20, 0.16, 0.17, 1 }, shadow = { 0.18, 0.34, 0.24, 1 },
  student = { 0.17, 0.37, 0.85, 1 },
}

M.HEIGHT = 1.95 -- top of the hair, for placing labels above a person
local HIP_Y = 0.82
local SHOULDER_ABOVE_HIP = 0.63
local LEG_LENGTH, ARM_LENGTH = 0.82, 0.62

-- A box hanging from a pivot. rot: orientation of the parent; (ox, oy, oz):
-- pivot in parent space; swing: rotation about the parent's x axis.
local function limb(b, rot, root_x, root_y, root_z, ox, oy, oz, swing, length, width, color)
  local r = g.mul(rot, g.rot_x(swing))
  local lx, ly, lz = g.apply(r, 0, -length / 2, 0)
  local px, py, pz = g.apply(rot, ox, oy, oz)
  g.box(b, root_x + px + lx, root_y + py + ly, root_z + pz + lz, width, length, width * 1.1, color, { rotation = r })
end

-- pose fields: shirt (colour), phase (walk-cycle radians), moving, wave,
-- slump (0..1, story stress), bounce (metres, idle or cheerful hop).
function M.person(b, x, z, yaw, pose)
  local base = g.rot_y(yaw)
  local swing = pose.moving and math.sin(pose.phase) * 0.6 or 0
  local slump = pose.slump or 0
  local hip = HIP_Y + (pose.bounce or 0) + (pose.moving and math.abs(math.sin(pose.phase)) * 0.05 or 0)
  g.disc(b, x, 0.02, z, 0.45, 10, M.colors.shadow, 0.38)

  limb(b, base, x, 0, z, -0.13, hip, 0, swing, LEG_LENGTH, 0.2, M.colors.trousers)
  limb(b, base, x, 0, z, 0.13, hip, 0, -swing, LEG_LENGTH, 0.2, M.colors.trousers)

  -- The upper body leans forward as stress rises.
  local body = g.mul(base, g.rot_x(slump * 0.35))
  local tx, ty, tz = g.apply(body, 0, 0.32, 0)
  g.box(b, x + tx, hip + ty, z + tz, 0.56, 0.66, 0.32, pose.shirt, { rotation = body })

  local shoulder = SHOULDER_ABOVE_HIP - slump * 0.1
  local right_swing = swing * 0.9
  if pose.wave then right_swing = math.pi * 0.85 + math.sin(pose.phase * 2) * 0.35 end
  limb(b, body, x, hip, z, -0.36, shoulder, 0, -swing * 0.9, ARM_LENGTH, 0.16, M.colors.skin)
  limb(b, body, x, hip, z, 0.36, shoulder, 0, right_swing, ARM_LENGTH, 0.16, M.colors.skin)

  local hx, hy, hz = g.apply(body, 0, 0.92 - slump * 0.1, slump * 0.08)
  g.box(b, x + hx, hip + hy, z + hz, 0.42, 0.42, 0.4, M.colors.skin, { rotation = body })
  local fx, fy, fz = g.apply(body, 0, 0.24, -0.03)
  g.box(b, x + hx + fx, hip + hy + fy, z + hz + fz, 0.46, 0.1, 0.46, M.colors.hair, { rotation = body })
end

return M
