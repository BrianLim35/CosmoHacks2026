-- Shared camera state for the campus. The camera script writes it each frame;
-- the GUI script reads it to place building labels and to turn mouse clicks
-- into ground positions. Defold scripts share one Lua state, so this module is
-- the hand-off between them (only the camera script writes).
local M = {}

M.FOV = math.rad(48)
M.NEAR, M.FAR = 0.5, 260
M.PITCH = math.rad(42)
M.DISTANCE = 24
M.TARGET_HEIGHT = 1.2

M.yaw = 0              -- 0 looks north (towards -z) from the south
M.view = nil           -- vmath.matrix4 set by the camera script
M.projection = nil
M.view_projection = nil
M.inverse_view_projection = nil

-- Eye position for a camera orbiting the target. Pure, so tests can check it.
function M.eye(target_x, target_y, target_z, yaw, pitch, distance)
  local horizontal = math.cos(pitch) * distance
  return target_x + math.sin(yaw) * horizontal, target_y + math.sin(pitch) * distance, target_z + math.cos(yaw) * horizontal
end

-- World point to normalised device coordinates; nil when behind the camera.
function M.to_ndc(x, y, z)
  if not M.view_projection then return nil end
  local p = M.view_projection * vmath.vector4(x, y, z, 1)
  if p.w <= 0.01 then return nil end
  return p.x / p.w, p.y / p.w, p.z / p.w
end

-- Ray from NDC (x, y in -1..1) intersected with the ground plane y = 0.
function M.ground_from_ndc(nx, ny)
  if not M.inverse_view_projection then return nil end
  local a = M.inverse_view_projection * vmath.vector4(nx, ny, -1, 1)
  local b = M.inverse_view_projection * vmath.vector4(nx, ny, 1, 1)
  local ax, ay, az = a.x / a.w, a.y / a.w, a.z / a.w
  local bx, by, bz = b.x / b.w, b.y / b.w, b.z / b.w
  if math.abs(by - ay) < 1e-6 then return nil end
  local t = -ay / (by - ay)
  if t < 0 then return nil end
  return ax + (bx - ax) * t, az + (bz - az) * t
end

return M
