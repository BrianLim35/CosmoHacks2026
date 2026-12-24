-- Keeps the student visible: finds a camera pitch (and, if that is not enough,
-- a shorter distance) at which no building or tree stands between the camera
-- and the student. Pure Lua, covered by headless tests.
local locations = require "campus.locations"
local view = require "campus.view"

local M = {}

local BUILDING_PAD = 0.6      -- footprint margin, metres
local PORTICO = { library = true, hall = true } -- styles with a columned or gabled porch
local PORTICO_DEPTH = 2.6
local AWNING_DEPTH, AWNING_HALF_WIDTH = 1.6, 1.9
local AWNING_BOTTOM, AWNING_TOP = 2.4, 3.2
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
    local fx, fz = locations.face_direction(place.door)
    -- the door side: columns and a gable (library, hall) fill the whole porch
    -- volume; elsewhere only the awning is above the student, a thin slab
    local portico = PORTICO[place.style]
    local depth = portico and PORTICO_DEPTH or AWNING_DEPTH
    local face_half = (fz ~= 0 and place.w or place.d) / 2
    local half_along = portico and face_half + BUILDING_PAD or AWNING_HALF_WIDTH
    -- extent across the face: width for ±z doors, depth for ±x doors
    local across_x = fx ~= 0 and (depth / 2) or half_along
    local across_z = fz ~= 0 and (depth / 2) or half_along
    local cx = place.x + fx * (place.w / 2 + depth / 2)
    local cz = place.z + fz * (place.d / 2 + depth / 2)
    local low, high = 0, place.h + ROOF_PAD
    if not portico then low, high = AWNING_BOTTOM, AWNING_TOP end
    if y > low and y < high and math.abs(x - cx) < across_x and math.abs(z - cz) < across_z then return true end
    if y < place.h + ROOF_PAD
      and math.abs(x - place.x) < place.w / 2 + BUILDING_PAD
      and math.abs(z - place.z) < place.d / 2 + BUILDING_PAD then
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

-- How much of the open ground round the student the picture shows, 0..1. A clear
-- line to the student alone can still squeeze past a roof that fills the rest.
M.OPEN_VIEW = 0.7
function M.openness(px, pz, ex, ey, ez, yaw)
  local c, s = math.cos(yaw), math.sin(yaw)
  local n, seen = 0, 0
  for i = -2, 2 do
    for j = -1, 1 do
      local x, z = px + c * i * 2.6 + s * j * 3, pz - s * i * 2.6 + c * j * 3
      if not M.solid_at(x, 0.5, z) then
        n = n + 1
        if not M.blocked(x, z, ex, ey, ez) then seen = seen + 1 end
      end
    end
  end
  return n > 0 and seen / n or 0
end

local YAW_STEP = math.rad(20)
local BESIDE, FACING = -0.05, 0.6 -- how far round to the door's side the view must be
M.COMFORT_PITCH = math.rad(60) -- steeper than this the picture is mostly roof

-- Like solve, but when no pitch or distance helps (the student stands hard
-- against a tall building) the view also swings round to the nearest side that
-- is clear. Returns yaw_offset, pitch, distance. `previous` is the offset used
-- last frame; it is kept while it still works, so the view does not flip back
-- and forth.
-- With `settled` (the student is standing in a place, not steering) it would
-- rather swing round than look straight down on a roof, and it stays on the
-- door's side of the building. `settled` is that door's outward { x, z }, or true.
function M.solve_view(px, pz, tx, tz, yaw, pitch, distance, previous, settled)
  -- on a visit the front is shown, not a side wall, unless something is in the way
  if type(settled) == "table" and settled.visit then
    local offset, p, d = M.solve_side(px, pz, tx, tz, yaw, pitch, distance, previous, settled, FACING)
    if p <= M.COMFORT_PITCH then return offset, p, d end
  end
  return M.solve_side(px, pz, tx, tz, yaw, pitch, distance, previous, settled, BESIDE)
end

function M.solve_side(px, pz, tx, tz, yaw, pitch, distance, previous, settled, front)
  local function in_front(offset)
    if type(settled) ~= "table" then return true end
    return math.sin(yaw + offset) * settled.x + math.cos(yaw + offset) * settled.z > front
  end
  local function open(ax, az, offset, q, e)
    local ex, ey, ez = view.eye(ax, view.TARGET_HEIGHT, az, yaw + offset, q, e)
    return M.openness(px, pz, ex, ey, ez, yaw + offset)
  end
  local p, d, ok = M.solve(px, pz, tx, tz, yaw, pitch, distance)
  local best, best_open
  if ok and not (settled and (p > M.COMFORT_PITCH or not in_front(0))) then
    if not settled then return 0, p, d end
    best, best_open = { 0, p, d }, open(tx, tz, 0, p, d)
    if best_open >= M.OPEN_VIEW then return 0, p, d end
  end
  if settled then
    local function try(offset)
      if not in_front(offset) then return nil end
      -- the look-at point sits beside the student on screen, so it turns too
      local sx, sz = tx - px, tz - pz
      local c, s = math.cos(offset), math.sin(offset)
      local ax, az = px + sx * c + sz * s, pz - sx * s + sz * c
      local q, e, clear = M.solve(px, pz, ax, az, yaw + offset, pitch, distance)
      if not clear or q > M.COMFORT_PITCH then return nil end
      local much = open(ax, az, offset, q, e)
      if not best or much > best_open + 0.01 then best, best_open = { offset, q, e }, much end
      if much >= M.OPEN_VIEW then return offset, q, e end
    end
    if previous and previous ~= 0 then
      local a, b, c = try(previous)
      if a then return a, b, c end
    end
    for k = 1, 9 do
      for _, sign in ipairs({ 1, -1 }) do
        local a, b, c = try(sign * k * YAW_STEP)
        if a then return a, b, c end
      end
    end
    if best then return best[1], best[2], best[3] end
  end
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
