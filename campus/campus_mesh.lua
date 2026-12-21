-- Builds the static campus (ground, paths, buildings, trees, lamps) from
-- campus/locations.lua. Progress changes the scene: building level adds lit
-- windows, flower boxes, a roof flag and a banner; completed weekly reviews
-- light the path lamps; kept rest days grow the garden by the recreation
-- centre. Rebuilt only when that progress changes, never per frame.
local g = require "campus.geometry"
local locations = require "campus.locations"

local M = {}
local C = locations.colors

local WINDOW_W, WINDOW_H = 1.0, 1.2
local WINDOW_SPACING, FLOOR_HEIGHT = 2.6, 2.6
local PATH_WIDTH = 2.4
local MAX_GARDEN_FLOWERS = 14

local function face_info(place, face)
  -- plane coordinate, along-face centre, along-face length
  if face == "+x" then return place.x + place.w / 2, place.z, place.d end
  if face == "-x" then return place.x - place.w / 2, place.z, place.d end
  if face == "+z" then return place.z + place.d / 2, place.x, place.w end
  return place.z - place.d / 2, place.x, place.w
end

local FACES = { "+x", "-x", "+z", "-z" }

local function windows(b, place, wall_top, level, opts)
  opts = opts or {}
  local floors = math.max(1, math.floor((wall_top - 1.0) / FLOOR_HEIGHT))
  for _, face in ipairs(FACES) do
    local plane, centre, length = face_info(place, face)
    local count = math.max(1, math.floor((length - 1.2) / WINDOW_SPACING))
    local lit_left = face == place.door and level * 2 + (opts.always_lit or 0) or 0
    for floor = 1, floors do
      local v = 1.6 + (floor - 1) * FLOOR_HEIGHT + (opts.window_lift or 0)
      if v + WINDOW_H / 2 < wall_top - 0.3 then
        for i = 1, count do
          local u = centre + (i - (count + 1) / 2) * WINDOW_SPACING
          local is_door_slot = face == place.door and floor == 1 and math.abs(u - centre) < 1.6
          if not is_door_slot then
            local lit = lit_left > 0
            if lit then lit_left = lit_left - 1 end
            g.panel(b, face, plane, u, v, WINDOW_W, WINDOW_H, lit and C.window_lit or C.window)
          end
        end
      end
    end
  end
end

local function door(b, place)
  local plane, centre = face_info(place, place.door)
  g.panel(b, place.door, plane, centre, 1.15, 1.7, 2.3, C.door)
  -- small awning over the door in the roof colour
  local dx, dz = locations.face_direction(place.door)
  local ax, az = place.x + dx * (place.w / 2 + 0.45), place.z + dz * (place.d / 2 + 0.45)
  if dx ~= 0 then g.box(b, ax, 2.55, az, 0.9, 0.18, 2.4, place.roof) else g.box(b, ax, 2.55, az, 2.4, 0.18, 0.9, place.roof) end
end

-- Decorations unlocked by a building's level (0..3).
local function level_features(b, place, wall_top, level)
  local dx, dz = locations.face_direction(place.door)
  local px, pz = -dz, dx -- along the door face
  if level >= 1 then
    for _, side in ipairs({ -1, 1 }) do
      local fx = place.x + dx * (place.w / 2 + 0.6) + px * side * 2.2
      local fz = place.z + dz * (place.d / 2 + 0.6) + pz * side * 2.2
      g.box(b, fx, 0.25, fz, 1.0, 0.5, 1.0, { 0.55, 0.40, 0.30, 1 })
      g.box(b, fx, 0.6, fz, 0.8, 0.25, 0.8, side < 0 and C.flower or C.flower_alt)
    end
  end
  if level >= 2 then
    local fx, fz = place.x - dx * place.w * 0.2, place.z - dz * place.d * 0.2
    g.box(b, fx, wall_top + 1.6, fz, 0.12, 3.2, 0.12, C.lamp_post)
    g.box(b, fx + 0.6, wall_top + 2.8, fz, 1.1, 0.7, 0.08, place.roof)
  end
  if level >= 3 then
    local plane, centre = face_info(place, place.door)
    g.panel(b, place.door, plane, centre, wall_top - 1.0, math.min(4, (dx ~= 0 and place.d or place.w) - 2), 0.8,
      C.window_lit, 0.06)
  end
end

local STYLES = {}

function STYLES.dorm(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  g.gable(b, place.x, place.z, place.w + 0.8, place.d + 0.8, place.h, 2.4, place.roof, "z", place.wall)
  g.block(b, place.x - 2, place.z - 3, 0.8, 0.8, place.h, place.h + 2.6, { 0.55, 0.40, 0.33, 1 })
  windows(b, place, place.h, level, { always_lit = 1 })
  return place.h
end

function STYLES.library(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  g.block(b, place.x, place.z, place.w + 1.2, place.d + 1.2, place.h, place.h + 0.6, place.roof)
  local plane, centre, length = face_info(place, place.door)
  local dx, dz = locations.face_direction(place.door)
  for i = -2, 2 do
    if i ~= 0 then
      local u = centre + i * length / 5.5
      local cx = dx ~= 0 and plane + dx * 0.6 or u
      local cz = dz ~= 0 and plane + dz * 0.6 or u
      g.prism(b, cx, cz, 0.3, 0, place.h, 8, place.wall)
    end
  end
  windows(b, place, place.h, level)
  return place.h + 0.6
end

function STYLES.hall(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  g.gable(b, place.x, place.z, place.w + 0.8, place.d + 0.8, place.h, 3.2, place.roof, "x", place.wall)
  local plane, centre = face_info(place, place.door)
  g.panel(b, place.door, plane, centre, place.h + 1.3, 1.4, 1.4, { 0.98, 0.97, 0.92, 1 }, 0.45)
  g.panel(b, place.door, plane, centre, place.h + 1.3, 0.12, 0.9, C.board, 0.47)
  local dx, dz = locations.face_direction(place.door)
  g.block(b, place.x + dx * (place.w / 2 + 0.6), place.z + dz * (place.d / 2 + 0.6), dx ~= 0 and 1.2 or 6,
    dz ~= 0 and 1.2 or 6, 0, 0.3, C.plaza_ring)
  windows(b, place, place.h, level)
  return place.h + 3.2
end

function STYLES.centre(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  g.block(b, place.x, place.z, place.w + 0.6, place.d + 0.6, place.h, place.h + 0.5, place.roof)
  for _, side in ipairs({ -1, 1 }) do
    local fx = place.x + side * place.w * 0.35
    g.box(b, fx, place.h + 1.8, place.z, 0.12, 3.0, 0.12, C.lamp_post)
    g.box(b, fx + 0.55, place.h + 2.9, place.z, 1.0, 0.6, 0.08, side < 0 and C.flower or { 0.36, 0.64, 0.86, 1 })
  end
  windows(b, place, place.h, level)
  return place.h + 0.5
end

function STYLES.tower(b, place, level)
  local lower = place.h * 0.55
  g.block(b, place.x, place.z, place.w, place.d, 0, lower, place.wall)
  g.block(b, place.x, place.z, place.w * 0.7, place.d * 0.7, lower, place.h, place.roof)
  g.block(b, place.x, place.z, place.w * 0.75, place.d * 0.75, place.h, place.h + 0.3, place.wall)
  g.box(b, place.x, place.h + 1.3, place.z, 0.1, 2.0, 0.1, C.lamp_post)
  local upper = { x = place.x, z = place.z, w = place.w * 0.7, d = place.d * 0.7, door = place.door }
  for _, face in ipairs(FACES) do
    local plane, centre, length = face_info(upper, face)
    for v = lower + 1.1, place.h - 0.6, 1.5 do
      g.panel(b, face, plane, centre, v, length - 0.6, 0.7, C.window)
    end
  end
  windows(b, place, lower, level)
  return place.h + 0.3
end

function STYLES.cafe(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  g.block(b, place.x, place.z, place.w + 0.4, place.d + 0.4, place.h, place.h + 0.4, place.roof)
  local dx, dz = locations.face_direction(place.door)
  for i = -3, 3 do
    local stripe = (i % 2 == 0) and place.roof or { 0.98, 0.97, 0.92, 1 }
    local u = i * 1.1
    if dx ~= 0 then
      g.box(b, place.x + dx * (place.w / 2 + 0.7), 3.3, place.z + u, 1.4, 0.2, 1.1, stripe)
    else
      g.box(b, place.x + u, 3.3, place.z + dz * (place.d / 2 + 0.7), 1.1, 0.2, 1.4, stripe)
    end
  end
  for _, side in ipairs({ -1, 1 }) do
    local tx = place.x + (dz ~= 0 and side * 3.2 or dx * (place.w / 2 + 2.8))
    local tz = place.z + (dx ~= 0 and side * 3.2 or dz * (place.d / 2 + 2.8))
    g.prism(b, tx, tz, 0.12, 0, 0.75, 6, C.lamp_post)
    g.prism(b, tx, tz, 0.6, 0.75, 0.85, 10, { 0.98, 0.97, 0.92, 1 })
  end
  windows(b, place, place.h, level, { always_lit = 1 })
  return place.h + 0.4
end

function STYLES.dome(b, place, level)
  local radius = place.w / 2
  g.prism(b, place.x, place.z, radius, 0, place.h, 12, place.wall)
  g.cone(b, place.x, place.z, radius + 0.4, place.h, place.h + 4.0, 12, place.roof)
  -- playing field beside the centre
  g.flat(b, place.x - 13, place.z - 6, place.x - 7, place.z + 6, 0.025, C.grass_light)
  g.strip(b, place.x - 13, place.z, place.x - 7, place.z, 0.15, 0.03, { 0.98, 0.97, 0.92, 1 })
  local plane, centre = face_info(place, place.door)
  g.panel(b, place.door, plane, centre, 1.15, 1.7, 2.3, C.door, 0.08)
  for i = 1, 4 do
    local a = (i - 0.5) / 4 * math.pi * 2 + math.pi / 4
    local wx, wz = place.x + math.cos(a) * (radius + 0.02), place.z + math.sin(a) * (radius + 0.02)
    local lit = i <= level
    g.box(b, wx, 2.6, wz, 0.9, 1.1, 0.9, lit and C.window_lit or C.window)
  end
  return place.h + 4.0
end

local function tree(b, x, z)
  g.block(b, x, z, 0.5, 0.5, 0, 1.6, C.trunk)
  g.cone(b, x, z, 1.7, 1.3, 3.6, 7, C.tree)
  g.cone(b, x, z, 1.25, 2.6, 4.6, 7, C.tree_light)
end

local function lamp(b, x, z, lit)
  g.prism(b, x, z, 0.1, 0, 3.0, 6, C.lamp_post)
  g.box(b, x, 3.15, z, 0.45, 0.35, 0.45, lit and C.lamp_on or C.lamp_off)
end

local function board(b)
  local p = locations.board
  for _, side in ipairs({ -1, 1 }) do
    g.block(b, p.x + side * (p.w / 2 - 0.2), p.z, 0.25, 0.25, 0, 2.8, C.lamp_post)
  end
  g.box(b, p.x, 2.0, p.z, p.w, 1.9, 0.18, C.board)
  -- A miniature of the rehearsal map: twelve destinations in its roof colours.
  local roofs = { { 0.38, 0.65, 0.86, 1 }, { 0.93, 0.59, 0.39, 1 }, { 0.93, 0.74, 0.36, 1 },
    { 0.33, 0.68, 0.52, 1 }, { 0.77, 0.60, 0.77, 1 }, { 0.44, 0.70, 0.72, 1 } }
  for i = 1, 12 do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    g.panel(b, "+z", p.z + 0.09, p.x - 1.5 + col * 1.0, 2.55 - row * 0.5, 0.7, 0.32, roofs[(i - 1) % #roofs + 1], 0.02)
  end
end

local function garden(b, flowers)
  local rec = locations.get("rec")
  for i = 1, math.min(flowers, MAX_GARDEN_FLOWERS) do
    local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
    local fx, fz = rec.x + 7.5 + col * 0.9, rec.z - 2 + row * 1.1
    g.box(b, fx, 0.15, fz, 0.18, 0.3, 0.18, C.tree_light)
    g.box(b, fx, 0.4, fz, 0.42, 0.2, 0.42, i % 2 == 0 and C.flower or C.flower_alt)
  end
end

-- progress: { levels = {place_id = 0..3}, lamps_lit = n, garden = n }
function M.build(progress)
  progress = progress or {}
  local levels = progress.levels or {}
  local b = g.builder()
  local bounds = locations.BOUNDS
  local margin = 4
  g.flat(b, bounds.min_x - margin, bounds.min_z - margin, bounds.max_x + margin, bounds.max_z + margin, 0, C.grass)
  g.block(b, 0, (bounds.min_z + bounds.max_z) / 2, bounds.max_x - bounds.min_x + margin * 2,
    bounds.max_z - bounds.min_z + margin * 2, -4, -0.01, C.island_side)

  g.disc(b, 0, 0.03, 0, locations.PLAZA_RADIUS + 0.6, 24, C.plaza_ring)
  g.disc(b, 0, 0.04, 0, locations.PLAZA_RADIUS, 24, C.plaza)
  for _, place in ipairs(locations.list) do
    local dx, dz = locations.door_point(place)
    local len = math.sqrt(dx * dx + dz * dz)
    local sx, sz = dx / len * (locations.PLAZA_RADIUS - 0.5), dz / len * (locations.PLAZA_RADIUS - 0.5)
    g.strip(b, sx, sz, dx, dz, PATH_WIDTH, 0.035, C.path)
    local fx, fz = locations.face_direction(place.door)
    local half = fx ~= 0 and place.w / 2 or place.d / 2
    g.strip(b, dx, dz, place.x + fx * half, place.z + fz * half, PATH_WIDTH, 0.035, C.path)
  end

  for _, place in ipairs(locations.list) do
    local level = math.max(0, math.min(3, levels[place.id] or 0))
    local style = STYLES[place.style]
    if not style then error("campus/locations.lua: unknown style '" .. tostring(place.style) .. "'") end
    local top = style(b, place, level)
    if place.style ~= "dome" then door(b, place) end
    level_features(b, place, top, level)
  end

  board(b)
  for _, t in ipairs(locations.trees) do tree(b, t[1], t[2]) end
  for i, l in ipairs(locations.lamps) do lamp(b, l[1], l[2], i <= (progress.lamps_lit or 0)) end
  garden(b, progress.garden or 0)
  return b
end

return M
