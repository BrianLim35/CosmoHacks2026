-- Player movement on the campus ground plane. Keyboard input moves relative to
-- the camera; a clicked destination is walked to when no key is held. Pure Lua.
local collision = require "campus.collision"

local M = {}

M.WALK_SPEED = 6.0        -- metres per second
M.PLAYER_RADIUS = 0.45
M.ARRIVE_DISTANCE = 0.35
M.TURN_RATE = 12.0        -- how quickly the figure turns to face its direction
M.STRIDE = 7.5            -- walk-cycle radians per metre

function M.new(x, z)
  return { x = x, z = z, yaw = math.pi, moving = false, phase = 0, target = nil }
end

-- Camera-relative unit direction for held keys. input_x: right(+)/left(-),
-- input_y: forward(+)/back(-). camera_yaw follows campus/view.lua.
function M.direction(input_x, input_y, camera_yaw)
  local fx, fz = -math.sin(camera_yaw), -math.cos(camera_yaw)
  local rx, rz = math.cos(camera_yaw), -math.sin(camera_yaw)
  local dx, dz = fx * input_y + rx * input_x, fz * input_y + rz * input_x
  local len = math.sqrt(dx * dx + dz * dz)
  if len < 1e-6 then return 0, 0 end
  return dx / len, dz / len
end

local function wrap_angle(a)
  while a > math.pi do a = a - 2 * math.pi end
  while a < -math.pi do a = a + 2 * math.pi end
  return a
end

-- Advances the player by dt. speed_factor lets story stress slow the walk.
function M.step(state, world, input_x, input_y, camera_yaw, dt, speed_factor)
  local dx, dz = M.direction(input_x, input_y, camera_yaw)
  if dx ~= 0 or dz ~= 0 then
    state.target, state.way = nil, nil
  elseif state.target then
    local tx, tz = state.target.x - state.x, state.target.z - state.z
    local dist = math.sqrt(tx * tx + tz * tz)
    if dist <= M.ARRIVE_DISTANCE then
      state.target = state.way and table.remove(state.way, 1) or nil -- the next corner, if any
    else
      dx, dz = tx / dist, tz / dist
    end
  end
  if dx == 0 and dz == 0 then
    state.moving = false
    return state
  end
  local step = M.WALK_SPEED * (speed_factor or 1) * dt
  if state.target then
    local tx, tz = state.target.x - state.x, state.target.z - state.z
    step = math.min(step, math.sqrt(tx * tx + tz * tz))
  end
  local nx, nz, blocked = collision.resolve(world, state.x + dx * step, state.z + dz * step, M.PLAYER_RADIUS)
  local moved = math.sqrt((nx - state.x) ^ 2 + (nz - state.z) ^ 2)
  state.x, state.z = nx, nz
  state.moving = moved > 1e-4
  state.phase = state.phase + moved * M.STRIDE
  local desired = math.atan2(dx, dz)
  local diff = wrap_angle(desired - state.yaw)
  state.yaw = wrap_angle(state.yaw + diff * math.min(1, M.TURN_RATE * dt))
  if blocked and state.target and moved < step * 0.2 then state.target, state.way = nil, nil end
  return state
end

-- Nearest place whose door point is within `radius`, or nil.
function M.nearest(points, x, z, radius)
  local best, best_d2 = nil, radius * radius
  for _, p in ipairs(points) do
    local d2 = (p.x - x) ^ 2 + (p.z - z) ^ 2
    if d2 <= best_d2 then best, best_d2 = p, d2 end
  end
  return best
end

return M
