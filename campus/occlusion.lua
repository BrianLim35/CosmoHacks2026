-- Keeps the student visible: finds a camera pitch (and, if that is not enough,
-- a shorter distance) at which no building or tree stands between the camera
-- and the student. Pure Lua, covered by headless tests.
local locations = require "campus.locations"
local view = require "campus.view"

local M = {}

local BUILDING_PAD = 0.6      -- footprint margin, metres
local PORCH = 2.6          -- how far the entrance projects
local ROOF_PAD = 1.4          -- parapets, chimneys and cupolas above `h`
local TREE_RADIUS = 1.9       -- canopy
local TREE_BOTTOM, TREE_TOP = 1.4, 5.6
local SAMPLES = 24
local PITCH_STEP = math.rad(5)
M.MAX_PITCH = math.rad(82)
M.MIN_DISTANCE_FACTOR = 0.55
local PLAYER_HEIGHT = 1.0

-- True when the point is inside a building volume or a tree canopy.
function M.solid_at(x, y, z)
  for _, place in ipairs(locations.list) do
    -- the door side also carries porches, columns and awnings
    local fx, fz = locations.face_direction(place.door)
    local ox, oz = fx * PORCH / 2, fz * PORCH / 2
    if y < place.h + ROOF_PAD
      and math.abs(x - place.x - ox) < place.w / 2 + BUILDING_PAD + math.abs(ox)
      and math.abs(z - place.z - oz) < place.d / 2 + BUILDING_PAD + math.abs(oz) then
      return true
    end
  end
  if y > TREE_BOTTOM and y < TREE_TOP then
    for _, t in ipairs(locations.trees) do
      local dx, dz = x - t[1], z - t[2]
      if dx * dx + dz * dz < TREE_RADIUS * TREE_RADIUS then return true end
    end
  end
  return false
end

-- Is the line from the student (px, pz) to the eye blocked? The first few
-- samples are skipped so that standing beside a wall does not count.
function M.blocked(px, pz, ex, ey, ez)
  for i = 3, SAMPLES do
    local t = i / SAMPLES
    if M.solid_at(px + (ex - px) * t, PLAYER_HEIGHT + (ey - PLAYER_HEIGHT) * t, pz + (ez - pz) * t) then
      return true
    end
  end
  return false
end

-- Pitch and distance for a camera looking at (tx, tz) from `yaw`, as close to
-- the wanted pitch and distance as the scenery allows. The student is at (px, pz).
function M.solve(px, pz, tx, tz, yaw, pitch, distance)
  local p, d, ok = M.solve_fixed_yaw(px, pz, tx, tz, yaw, pitch, distance)
  return p, d, ok
end

function M.solve_fixed_yaw(px, pz, tx, tz, yaw, pitch, distance)
  local p = pitch
  while p <= M.MAX_PITCH do
    local ex, ey, ez = view.eye(tx, view.TARGET_HEIGHT, tz, yaw, p, distance)
    if not M.blocked(px, pz, ex, ey, ez) then return p, distance, true end
    p = p + PITCH_STEP
  end
  -- Steepest view still blocked: draw the camera in as well.
  local factor = 1
  while factor > M.MIN_DISTANCE_FACTOR do
    factor = factor - 0.1
    local ex, ey, ez = view.eye(tx, view.TARGET_HEIGHT, tz, yaw, M.MAX_PITCH, distance * factor)
    if not M.blocked(px, pz, ex, ey, ez) then return M.MAX_PITCH, distance * factor, true end
  end
  return M.MAX_PITCH, distance * M.MIN_DISTANCE_FACTOR, false
end

local YAW_STEP = math.rad(20)

-- Like solve, but when no pitch or distance helps (the student stands hard
-- against a tall building) the view also swings round to the nearest side that
-- is clear. Returns yaw_offset, pitch, distance. `previous` is the offset used
-- last frame; it is kept while it still works, so the view does not flip back
-- and forth.
function M.solve_view(px, pz, tx, tz, yaw, pitch, distance, previous)
  local p, d, ok = M.solve(px, pz, tx, tz, yaw, pitch, distance)
  if ok then return 0, p, d end
  if previous and previous ~= 0 then
    local p2, d2, ok2 = M.solve(px, pz, tx, tz, yaw + previous, pitch, distance)
    if ok2 then return previous, p2, d2 end
  end
  for k = 1, 9 do
    for _, sign in ipairs({ 1, -1 }) do
      local offset = sign * k * YAW_STEP
      local p3, d3, ok3 = M.solve(px, pz, tx, tz, yaw + offset, pitch, distance)
      if ok3 then return offset, p3, d3 end
    end
  end
  return 0, p, d
end

return M
