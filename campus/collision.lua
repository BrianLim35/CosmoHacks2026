-- Ground-plane collision for the explorable campus: the player is a circle that
-- is pushed out of building footprints and tree trunks and kept inside the
-- campus bounds. Pure Lua, so it is covered by headless tests.
local locations = require "campus.locations"

local M = {}

local BUILDING_MARGIN = 0.3
local TREE_RADIUS = 0.7
local PLANTER_RADIUS = 1.0
local LAMP_RADIUS = 0.25
local BENCH_RADIUS, SIGN_RADIUS = 0.8, 0.6
local RESOLVE_PASSES = 3

-- Builds the static collision world from campus/locations.lua.
function M.world()
  local boxes, circles = {}, {}
  for _, place in ipairs(locations.list) do
    boxes[#boxes + 1] = {
      min_x = place.x - place.w / 2 - BUILDING_MARGIN, max_x = place.x + place.w / 2 + BUILDING_MARGIN,
      min_z = place.z - place.d / 2 - BUILDING_MARGIN, max_z = place.z + place.d / 2 + BUILDING_MARGIN,
      id = place.id,
    }
  end
  local board = locations.board
  boxes[#boxes + 1] = { min_x = board.x - board.w / 2, max_x = board.x + board.w / 2,
    min_z = board.z - board.d / 2, max_z = board.z + board.d / 2, id = board.id }
  for _, t in ipairs(locations.trees) do circles[#circles + 1] = { x = t[1], z = t[2], r = TREE_RADIUS } end
  for _, l in ipairs(locations.lamps) do circles[#circles + 1] = { x = l[1], z = l[2], r = LAMP_RADIUS } end
  for _, p in ipairs(locations.benches) do circles[#circles + 1] = { x = p.x, z = p.z, r = BENCH_RADIUS } end
  for _, place in ipairs(locations.list) do
    local x, z = locations.sign_point(place)
    circles[#circles + 1] = { x = x, z = z, r = SIGN_RADIUS }
  end
  for _, p in ipairs(locations.props) do circles[#circles + 1] = { x = p.x, z = p.z, r = p.r } end
  for _, p in ipairs(locations.planters) do circles[#circles + 1] = { x = p.x, z = p.z, r = PLANTER_RADIUS } end
  return { bounds = locations.BOUNDS, boxes = boxes, circles = circles }
end

local function push_out_of_box(x, z, r, box)
  local cx = math.max(box.min_x, math.min(x, box.max_x))
  local cz = math.max(box.min_z, math.min(z, box.max_z))
  local dx, dz = x - cx, z - cz
  local d2 = dx * dx + dz * dz
  if d2 > r * r then return x, z, false end
  if d2 > 1e-12 then
    local d = math.sqrt(d2)
    return cx + dx / d * r, cz + dz / d * r, true
  end
  -- Centre is inside the box: leave through the nearest side.
  local left, right = x - box.min_x, box.max_x - x
  local top, bottom = z - box.min_z, box.max_z - z
  local m = math.min(left, right, top, bottom)
  if m == left then return box.min_x - r, z, true end
  if m == right then return box.max_x + r, z, true end
  if m == top then return x, box.min_z - r, true end
  return x, box.max_z + r, true
end

local function push_out_of_circle(x, z, r, c)
  local dx, dz = x - c.x, z - c.z
  local min = r + c.r
  local d2 = dx * dx + dz * dz
  if d2 >= min * min then return x, z, false end
  if d2 < 1e-12 then return c.x + min, z, true end
  local d = math.sqrt(d2)
  return c.x + dx / d * min, c.z + dz / d * min, true
end

-- Returns a position at most `r` from no obstacle, and whether it was adjusted.
function M.resolve(world, x, z, r)
  local hit = false
  for _ = 1, RESOLVE_PASSES do
    local moved = false
    for _, box in ipairs(world.boxes) do
      local h
      x, z, h = push_out_of_box(x, z, r, box)
      moved = moved or h
    end
    for _, c in ipairs(world.circles) do
      local h
      x, z, h = push_out_of_circle(x, z, r, c)
      moved = moved or h
    end
    local b = world.bounds
    local cx = math.max(b.min_x + r, math.min(x, b.max_x - r))
    local cz = math.max(b.min_z + r, math.min(z, b.max_z - r))
    if cx ~= x or cz ~= z then moved = true end
    x, z = cx, cz
    hit = hit or moved
    if not moved then break end
  end
  return x, z, hit
end

return M
