-- Builds the static campus (ground, paths, buildings, trees, lamps) from
-- campus/locations.lua. Progress changes the scene: building level adds lit
-- windows, flower boxes, a roof flag and a banner; completed weekly reviews
-- light the path lamps; kept rest days grow the garden by the recreation
-- centre. Rebuilt only when that progress changes, never per frame.
--
-- Visual pass: buildings get plinths, corner quoins, cornices or parapets,
-- framed windows with sills and glass reflections, steps and doorframes, and a
-- silhouette detail each; the ground is mottled grass tiles with kerbed paths,
-- planters, rounded trees of three kinds with shadows, and a tree line that
-- frames the campus. Layout, collision and gameplay are unchanged.
local g = require "campus.geometry"
local locations = require "campus.locations"

local M = {}
local C = locations.colors

local WINDOW_W, WINDOW_H = 1.0, 1.3
local WINDOW_SPACING, FLOOR_HEIGHT = 2.6, 2.6
local PATH_WIDTH = 2.4
local MAX_GARDEN_FLOWERS = 14
local GROUND_TILE = 3
local CREAM = { 0.98, 0.97, 0.92, 1 }
local STONE = { 0.74, 0.71, 0.64, 1 }
local SHADOW = { 0.30, 0.52, 0.38, 1 } -- grass in shade: darker and cooler, not black
local WOOD = { 0.55, 0.40, 0.30, 1 }

local function tint(c, k)
  return { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), c[4] or 1 }
end

-- Deterministic 0..1 value for a position, so scenery varies but never changes.
local function hash(x, z)
  local s = math.sin(x * 127.1 + z * 311.7) * 43758.5453
  return s - math.floor(s)
end

-- Window glass. Most rooms are lit after dark; a few stay dim, always the same
-- ones. A lit window (from progress) is warm by day as well.
local function glass_for(x, z, lit)
  local c = lit and C.window_lit or C.window
  local h = hash(x * 0.37, z * 0.61)
  return { c[1], c[2], c[3], (lit and 0.04) or (h < 0.62 and 0.05 + h * 0.6 or 0.80) } -- the alpha also sets when it comes on
end

local function face_info(place, face)
  -- plane coordinate, along-face centre, along-face length
  if face == "+x" then return place.x + place.w / 2, place.z, place.d end
  if face == "-x" then return place.x - place.w / 2, place.z, place.d end
  if face == "+z" then return place.z + place.d / 2, place.x, place.w end
  return place.z - place.d / 2, place.x, place.w
end

local FACES = { "+x", "-x", "+z", "-z" }

---------------------------------------------------------------------------
-- Architectural details shared by every style
---------------------------------------------------------------------------

-- Window with a light frame, a two-tone glass pane (sky reflection above),
-- a cross bar and a projecting sill.
local function framed_window(b, face, plane, u, v, w, h, glass)
  local frame = CREAM
  g.panel(b, face, plane, u, v, w + 0.34, h + 0.34, frame, 0.03)
  g.panel(b, face, plane, u, v - h / 4, w, h / 2, glass, 0.06)
  g.panel(b, face, plane, u, v + h / 4, w, h / 2, tint(glass, 1.22), 0.06)
  g.panel(b, face, plane, u, v, w, 0.07, frame, 0.075)
  g.panel(b, face, plane, u, v, 0.07, h, frame, 0.075)
  local sx, sz = 0, 0
  if face == "+x" then sx = 0.13 elseif face == "-x" then sx = -0.13 elseif face == "+z" then sz = 0.13 else sz = -0.13 end
  local x, z
  if face == "+x" or face == "-x" then x, z = plane + sx, u else x, z = u, plane + sz end
  if face == "+x" or face == "-x" then
    g.box(b, x, v - h / 2 - 0.09, z, 0.3, 0.1, w + 0.5, STONE)
  else
    g.box(b, x, v - h / 2 - 0.09, z, w + 0.5, 0.1, 0.3, STONE)
  end
end

local function windows(b, place, wall_top, level, opts)
  opts = opts or {}
  local floors = math.max(1, math.floor((wall_top - 1.0) / FLOOR_HEIGHT))
  for _, face in ipairs(FACES) do
    local plane, centre, length = face_info(place, face)
    local count = math.max(1, math.floor((length - 1.2) / WINDOW_SPACING))
    local lit_left = face == place.door and level * 2 + (opts.always_lit or 0) or 0
    for floor = 1, face == place.door and place.no_front and 0 or floors do
      local v = 1.9 + (floor - 1) * FLOOR_HEIGHT + (opts.window_lift or 0)
      if v + WINDOW_H / 2 < wall_top - 0.45 then
        for i = 1, count do
          local u = centre + (i - (count + 1) / 2) * WINDOW_SPACING
          local is_door_slot = face == place.door and floor == 1 and math.abs(u - centre) < 1.9
          if not is_door_slot then
            local lit = lit_left > 0
            if lit then lit_left = lit_left - 1 end
            framed_window(b, face, plane, u, v, WINDOW_W, WINDOW_H, glass_for(plane + v * 3.1, u, lit))
            if opts.shutters then
              local sw = 0.38
              g.panel(b, face, plane, u - WINDOW_W / 2 - 0.5, v, sw, WINDOW_H + 0.34, opts.shutters, 0.04)
              g.panel(b, face, plane, u + WINDOW_W / 2 + 0.5, v, sw, WINDOW_H + 0.34, opts.shutters, 0.04)
            end
          end
        end
      end
    end
  end
end

-- Stone plinth and light corner quoins give every building weight at its base
-- and crisp vertical edges.
local function base_and_corners(b, place, wall_top)
  g.block(b, place.x, place.z, place.w + 0.36, place.d + 0.36, 0, 0.55, tint(STONE, 0.92))
  local quoin = place.trim
  -- a course of stone at every floor
  for y = 1.9 + FLOOR_HEIGHT / 2, wall_top - 1.4, FLOOR_HEIGHT do
    g.block(b, place.x, place.z, place.w + 0.16, place.d + 0.16, y - 0.09, y + 0.09, tint(place.trim, 0.96))
  end
  for _, sx in ipairs({ -1, 1 }) do
    for _, sz in ipairs({ -1, 1 }) do
      g.block(b, place.x + sx * place.w / 2, place.z + sz * place.d / 2, 0.62, 0.62, 0.55, wall_top, quoin)
    end
  end
end

-- A band under the roof line.
local function cornice(b, place, y, colour)
  g.block(b, place.x, place.z, place.w + 0.7, place.d + 0.7, y - 0.35, y, colour or tint(place.trim, 0.94))
end

-- Two stone steps in front of the door.
local function steps(b, place)
  local dx, dz = locations.face_direction(place.door)
  local half = dx ~= 0 and place.w / 2 or place.d / 2
  local plane = dx ~= 0 and (place.x + dx * half) or (place.z + dz * half)
  local function step(depth, width, top)
    local cx = dx ~= 0 and plane + dx * depth / 2 or place.x
    local cz = dz ~= 0 and plane + dz * depth / 2 or place.z
    g.box(b, cx, top / 2, cz, dx ~= 0 and depth or width, top, dx ~= 0 and width or depth, STONE)
  end
  step(1.3, 4.0, 0.14)
  step(0.8, 3.2, 0.28)
end

local function door(b, place)
  local plane, centre = face_info(place, place.door)
  local trim = tint(CREAM, 0.92)
  g.panel(b, place.door, plane, centre, 1.3, 2.9, 2.7, trim, 0.03) -- frame
  g.panel(b, place.door, plane, centre - 0.57, 1.15, 1.08, 2.3, C.door, 0.06)
  g.panel(b, place.door, plane, centre + 0.57, 1.15, 1.08, 2.3, C.door, 0.06)
  g.panel(b, place.door, plane, centre - 0.57, 1.9, 0.8, 0.9, glass_for(1, 1, true), 0.075) -- door lights
  g.panel(b, place.door, plane, centre + 0.57, 1.9, 0.8, 0.9, glass_for(1, 1, true), 0.075)
  g.panel(b, place.door, plane, centre - 0.18, 1.1, 0.08, 0.28, C.window_lit, 0.09) -- handles
  g.panel(b, place.door, plane, centre + 0.18, 1.1, 0.08, 0.28, C.window_lit, 0.09)
  -- awning in the roof colour on two slim posts
  local dx, dz = locations.face_direction(place.door)
  -- light from the doorway falls on the step after dark
  local gx, gz = place.x + dx * (place.w / 2 + 2.0), place.z + dz * (place.d / 2 + 2.0)
  g.disc(b, gx, 0.045, gz, 1.5, 12, { C.path[1], C.path[2], C.path[3], 0.72 })
  local ax, az = place.x + dx * (place.w / 2 + 0.55), place.z + dz * (place.d / 2 + 0.55)
  if dx ~= 0 then
    g.box(b, ax, 2.7, az, 1.1, 0.16, 3.4, place.roof)
    for _, s in ipairs({ -1, 1 }) do g.box(b, ax + dx * 0.4, 1.35, az + s * 1.55, 0.1, 2.7, 0.1, C.lamp_post) end
  else
    g.box(b, ax, 2.7, az, 3.4, 0.16, 1.1, place.roof)
    for _, s in ipairs({ -1, 1 }) do g.box(b, ax + s * 1.55, 1.35, az + dz * 0.4, 0.1, 2.7, 0.1, C.lamp_post) end
  end
  steps(b, place)
end

-- Decorations unlocked by a building's level (0..3).
local function level_features(b, place, wall_top, level)
  local dx, dz = locations.face_direction(place.door)
  local px, pz = -dz, dx -- along the door face
  if level >= 1 then
    for _, side in ipairs({ -1, 1 }) do
      local fx = place.x + dx * (place.w / 2 + 1.0) + px * side * 2.9
      local fz = place.z + dz * (place.d / 2 + 1.0) + pz * side * 2.9
      g.box(b, fx, 0.25, fz, 1.1, 0.5, 1.1, WOOD)
      g.blob(b, fx, 0.75, fz, 0.55, 0.3, 0.55, 6, C.tree, C.tree_light, side)
      g.box(b, fx - 0.2, 0.95, fz, 0.22, 0.2, 0.22, side < 0 and C.flower or C.flower_alt)
      g.box(b, fx + 0.2, 0.9, fz + 0.15, 0.22, 0.2, 0.22, side < 0 and C.flower_alt or C.flower)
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

-- Low parapet around a flat roof.
local function parapet(b, place, y0, colour)
  local hw, hd, t = place.w / 2 + 0.2, place.d / 2 + 0.2, 0.3
  g.block(b, place.x, place.z - hd, place.w + 0.4 + t, t, y0, y0 + 0.5, colour)
  g.block(b, place.x, place.z + hd, place.w + 0.4 + t, t, y0, y0 + 0.5, colour)
  g.block(b, place.x - hw, place.z, t, place.d + 0.4, y0, y0 + 0.5, colour)
  g.block(b, place.x + hw, place.z, t, place.d + 0.4, y0, y0 + 0.5, colour)
end

-- Small rooftop plant (air handler) with a louvre.
local function roof_unit(b, x, y, z)
  g.box(b, x, y + 0.45, z, 1.6, 0.9, 1.1, { 0.62, 0.66, 0.68, 1 })
  g.box(b, x, y + 1.0, z, 1.7, 0.12, 1.2, { 0.50, 0.55, 0.58, 1 })
end

-- A wall of glass in a light grid: w wide from v0 up to v1, cut into columns
-- and rows; some panes are lit after dark.
local function glass_wall(b, face, plane, u, v0, v1, w, columns, rows)
  local h = v1 - v0
  g.panel(b, face, plane, u, (v0 + v1) / 2, w, h, CREAM, 0.05)
  local pw, ph = w / columns, h / rows
  for i = 1, columns do
    for j = 1, rows do
      local pu, pv = u - w / 2 + (i - 0.5) * pw, v0 + (j - 0.5) * ph
      local glass = glass_for(pu + plane, pv, false)
      g.panel(b, face, plane, pu, pv, pw - 0.14, ph - 0.14, tint(glass, 0.9 + j * 0.12), 0.08)
    end
  end
end

-- Round-headed stone surround for a door, standing out from the wall.
local function arch(b, place, width, spring, top)
  local plane, centre = face_info(place, place.door)
  local r, rise = width / 2 + 0.35, top - spring
  g.panel(b, place.door, plane, centre, spring / 2, width + 0.7, spring, place.trim, 0.02)
  local dx, dz = locations.face_direction(place.door)
  local out = 0.03
  local function at(a, k)
    local u, v = centre + math.cos(a) * r * k, spring + math.sin(a) * rise * k
    if dx ~= 0 then return { plane + dx * out, v, u } end
    return { u, v, plane + dz * out }
  end
  for i = 0, 7 do
    local a, c = i / 8 * math.pi, (i + 1) / 8 * math.pi
    out = 0.03
    g.triangle(b, at(a, 1), at(c, 1), at(0, 0), dx, 0, dz, place.trim)
    out = 0.06
    g.triangle(b, at(a, 0.74), at(c, 0.74), at(0, 0), dx, 0, dz, glass_for(1, 1, true))
    out = 0.08
    g.triangle(b, at(a, 0.74), at(a + 0.05, 0.74), at(0, 0), dx, 0, dz, CREAM) -- glazing bars
  end
end

-- What makes a flat roof worth looking down on: solar panels, a skylight and
-- a few pots of green round a deck.
local function roof_garden(b, place, y)
  local panel = { 0.16, 0.26, 0.42, 1 }
  for i = 0, 2 do
    for j = 0, 1 do
      local x, z = place.x + 1.6 + i * 1.7, place.z - 3.2 + j * 2.1
      g.box(b, x, y + 0.45, z, 1.5, 0.07, 1.5, tint(CREAM, 0.9), { rotation = g.rot_x(0.42), top = panel })
      g.box(b, x, y + 0.2, z - 0.45, 0.08, 0.4, 0.08, C.lamp_post)
    end
  end
  g.block(b, place.x - 2.6, place.z - 0.2, 5.6, 6.4, y, y + 0.06, g.surface({ 0.76, 0.58, 0.42, 1 }, "boards"))
  for i, p in ipairs({ { -5, -2.8 }, { -5, 2.4 }, { -0.4, 2.4 }, { -0.4, -2.8 } }) do
    g.block(b, place.x + p[1], place.z + p[2], 0.8, 0.8, y, y + 0.5, tint(CREAM, 0.9))
    g.blob(b, place.x + p[1], y + 0.8, place.z + p[2], 0.55, 0.45, 0.55, 6, C.tree, C.tree_light, i)
  end
  for _, s in ipairs({ -1, 1 }) do g.box(b, place.x - 2.7, y + 0.3, place.z + s * 1.1, 1.8, 0.12, 0.45, WOOD) end
  g.box(b, place.x - 2.7, y + 0.45, place.z, 1.8, 0.1, 0.9, tint(WOOD, 1.2))
  roof_unit(b, place.x + 4.2, y, place.z + 3.2)
end

---------------------------------------------------------------------------
-- Building styles. Each returns the height of its highest roof feature.
---------------------------------------------------------------------------
local STYLES = {}

function STYLES.dorm(b, place, level)
  g.walls(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall, 0.80)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.tiled_gable(b, place.x, place.z, place.w + 0.9, place.d + 0.9, place.h, 2.6, place.roof, "z", place.wall)
  -- ridge cap and chimney with a cap and a pot
  g.box(b, place.x, place.h + 2.62, place.z, 0.35, 0.22, place.d + 1.0, tint(place.roof, 0.82))
  g.block(b, place.x - 2, place.z - 3, 1.0, 1.0, place.h, place.h + 3.2, { 0.58, 0.40, 0.33, 1 })
  g.block(b, place.x - 2, place.z - 3, 1.3, 1.3, place.h + 3.2, place.h + 3.45, STONE)
  g.prism(b, place.x - 2, place.z - 3, 0.18, place.h + 3.45, place.h + 3.9, 6, { 0.45, 0.30, 0.26, 1 })
  -- two dormers on the door side
  local dx = locations.face_direction(place.door)
  if dx ~= 0 then
    for _, sz in ipairs({ -2.8, 2.8 }) do
      local hw = (place.w + 0.9) / 2
      local q = hw * 0.5
      local slope_y = place.h + 2.6 * (1 - q / hw)
      local x = place.x + dx * q
      g.box(b, x, slope_y + 0.55, place.z + sz, 1.3, 1.1, 1.7, place.wall)
      g.box(b, x, slope_y + 1.2, place.z + sz, 1.7, 0.16, 2.1, place.roof)
      framed_window(b, dx > 0 and "+x" or "-x", x + dx * 0.65, place.z + sz, slope_y + 0.55, 0.75, 0.7, glass_for(1, 1, true))
    end
  end
  windows(b, place, place.h, level, { always_lit = 1, shutters = tint(place.roof, 1.0) })
  return place.h + 3.9
end

function STYLES.library(b, place, level)
  g.walls(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall, 0.80)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.block(b, place.x, place.z, place.w + 1.2, place.d + 1.2, place.h, place.h + 0.6, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.8, d = place.d + 0.8 }, place.h + 0.6, place.trim)
  -- glazed skylight and a rooftop unit
  g.gable(b, place.x - 2, place.z, 4.2, 3.0, place.h + 0.6, 1.2, { 0.55, 0.78, 0.88, 0.35 }, "x", { 0.50, 0.72, 0.82, 0.35 })
  roof_unit(b, place.x + 3.5, place.h + 0.6, place.z + 1.2)
  local plane, centre, length = face_info(place, place.door)
  local dx, dz = locations.face_direction(place.door)
  for i = -2, 2 do
    if i ~= 0 then
      local u = centre + i * length / 5.5
      local cx = dx ~= 0 and plane + dx * 0.85 or u
      local cz = dz ~= 0 and plane + dz * 0.85 or u
      g.box(b, cx, 0.35, cz, 0.85, 0.3, 0.85, STONE) -- column base
      g.prism(b, cx, cz, 0.28, 0.3, place.h - 0.2, 10, CREAM)
      g.box(b, cx, place.h - 0.1, cz, 0.85, 0.25, 0.85, STONE) -- capital
    end
  end
  -- entablature and pediment across the front
  local front = dx ~= 0 and plane + dx * 0.85 or place.x
  local frontz = dz ~= 0 and plane + dz * 0.85 or place.z
  if dx ~= 0 then g.box(b, front, place.h + 0.1, place.z, 1.2, 0.5, length * 0.8, tint(CREAM, 0.95))
  else g.box(b, place.x, place.h + 0.1, frontz, length * 0.8, 0.5, 1.2, tint(CREAM, 0.95)) end
  g.gable(b, dx ~= 0 and front or place.x, dz ~= 0 and frontz or place.z, dx ~= 0 and 1.2 or length * 0.8,
    dz ~= 0 and 1.2 or length * 0.8, place.h + 0.35, 1.5, tint(CREAM, 0.92), dx ~= 0 and "x" or "z", place.roof)
  windows(b, place, place.h, level)
  return place.h + 1.8
end

function STYLES.hall(b, place, level)
  g.walls(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall, 0.80)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.tiled_gable(b, place.x, place.z, place.w + 0.9, place.d + 0.9, place.h, 3.4, place.roof, "x", place.wall, 8)
  g.box(b, place.x, place.h + 3.42, place.z, place.w + 1.0, 0.22, 0.35, tint(place.roof, 0.82))
  -- cupola with a spire at the ridge
  g.block(b, place.x, place.z, 1.9, 1.9, place.h + 3.2, place.h + 5.0, place.trim)
  g.block(b, place.x, place.z, 2.3, 2.3, place.h + 5.0, place.h + 5.25, tint(place.roof, 0.85))
  g.cone(b, place.x, place.z, 1.3, place.h + 5.25, place.h + 7.2, 4, place.roof)
  for _, face in ipairs(FACES) do
    local plane = (face == "+x" and place.x + 0.95) or (face == "-x" and place.x - 0.95)
      or (face == "+z" and place.z + 0.95) or (place.z - 0.95)
    local u = (face == "+x" or face == "-x") and place.z or place.x
    g.panel(b, face, plane, u, place.h + 4.1, 0.8, 1.1, C.window, 0.04)
  end
  -- front gable over the door with a clock
  local dx, dz = locations.face_direction(place.door)
  local gx, gz = place.x + dx * (place.w / 2 + 0.6), place.z + dz * (place.d / 2 + 0.6)
  g.gable(b, gx, gz, dx ~= 0 and 1.6 or 5.2, dz ~= 0 and 1.6 or 5.2, place.h - 0.2, 2.6, place.roof,
    dx ~= 0 and "x" or "z", place.trim)
  -- stone pilasters between the windows of the front, and an arch over the door
  local plane, middle, length = face_info(place, place.door)
  for i = -3, 3 do
    if i ~= 0 then g.panel(b, place.door, plane, middle + i * WINDOW_SPACING - (i > 0 and 1 or -1) * WINDOW_SPACING / 2 + (i > 0 and 1 or -1) * WINDOW_SPACING / 2 * (math.abs(i) == 1 and 0.55 or 0), place.h / 2, 0.42, place.h - 0.6, place.trim, 0.05) end
  end
  arch(b, place, 3.0, 2.7, 4.3)
  local front = dx ~= 0 and gx + dx * 0.8 or gz + dz * 0.8
  local centre = dx ~= 0 and place.z or place.x
  g.panel(b, place.door, front, centre, place.h + 0.75, 1.15, 1.15, tint(CREAM, 0.88), 0.04)
  g.panel(b, place.door, front, centre, place.h + 0.75, 0.95, 0.95, { CREAM[1], CREAM[2], CREAM[3], 0.35 }, 0.07)
  g.panel(b, place.door, front, centre, place.h + 0.95, 0.08, 0.4, C.board, 0.09)
  g.panel(b, place.door, front, centre + 0.15, place.h + 0.75, 0.3, 0.08, C.board, 0.09)
  g.block(b, place.x + dx * (place.w / 2 + 0.6), place.z + dz * (place.d / 2 + 0.6), dx ~= 0 and 1.2 or 6,
    dz ~= 0 and 1.2 or 6, 0, 0.3, C.plaza_ring)
  windows(b, place, place.h, level)
  return place.h + 7.2
end

function STYLES.centre(b, place, level)
  g.walls(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall, 0.80)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.block(b, place.x, place.z, place.w + 0.8, place.d + 0.8, place.h, place.h + 0.5, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.4, d = place.d + 0.4 }, place.h + 0.5, place.trim)
  roof_garden(b, place, place.h + 0.5)
  for _, side in ipairs({ -1, 1 }) do
    local fx = place.x + side * place.w * 0.35
    g.box(b, fx, place.h + 2.2, place.z, 0.12, 3.0, 0.12, C.lamp_post)
    g.box(b, fx + 0.55, place.h + 3.3, place.z, 1.0, 0.6, 0.08, side < 0 and C.flower or { 0.36, 0.64, 0.86, 1 })
  end
  -- a wide shopfront-style window band either side of the door
  local plane, centre, length = face_info(place, place.door)
  for _, side in ipairs({ -1, 1 }) do
    -- two storeys of glass either side of the door: the busiest room on campus
    glass_wall(b, place.door, plane, centre + side * length * 0.315, 0.75, place.h - 0.7, length * 0.28, 3, 3)
  end
  windows(b, { x = place.x, z = place.z, w = place.w, d = place.d, door = place.door, no_front = true }, place.h, level)
  return place.h + 3.6
end

function STYLES.tower(b, place, level)
  local lower = place.h * 0.55
  g.walls(b, place.x, place.z, place.w, place.d, 0, lower, place.wall, 0.80)
  base_and_corners(b, place, lower)
  g.block(b, place.x, place.z, place.w + 0.6, place.d + 0.6, lower, lower + 0.4, place.trim) -- ledge
  g.block(b, place.x, place.z, place.w * 0.7, place.d * 0.7, lower + 0.4, place.h, place.roof)
  for _, sx in ipairs({ -1, 1 }) do
    for _, sz in ipairs({ -1, 1 }) do
      g.block(b, place.x + sx * place.w * 0.35, place.z + sz * place.d * 0.35, 0.5, 0.5, lower + 0.4, place.h,
        tint(place.roof, 0.82))
    end
  end
  g.block(b, place.x, place.z, place.w * 0.8, place.d * 0.8, place.h, place.h + 0.4, place.wall)
  -- crown pillars and a mast
  for _, sx in ipairs({ -1, 1 }) do
    for _, sz in ipairs({ -1, 1 }) do
      g.block(b, place.x + sx * place.w * 0.34, place.z + sz * place.d * 0.34, 0.45, 0.45, place.h + 0.4, place.h + 1.4,
        place.wall)
    end
  end
  g.box(b, place.x, place.h + 2.2, place.z, 0.1, 2.8, 0.1, C.lamp_post)
  g.box(b, place.x, place.h + 3.5, place.z, 0.3, 0.3, 0.3, C.lamp_on)
  local upper = { x = place.x, z = place.z, w = place.w * 0.7, d = place.d * 0.7, door = place.door }
  for _, face in ipairs(FACES) do
    local plane, centre, length = face_info(upper, face)
    for v = lower + 1.3, place.h - 0.8, 1.5 do
      g.panel(b, face, plane, centre, v, length - 0.6, 0.8, glass_for(v * 2.3, plane, false), 0.03)
      g.panel(b, face, plane, centre, v + 0.25, length - 0.6, 0.3, tint(C.window, 1.25), 0.035)
    end
  end
  windows(b, place, lower, level)
  return place.h + 3.7
end

function STYLES.cafe(b, place, level)
  g.walls(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall, 0.80)
  base_and_corners(b, place, place.h)
  g.block(b, place.x, place.z, place.w + 0.6, place.d + 0.6, place.h, place.h + 0.4, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.2, d = place.d + 0.2 }, place.h + 0.4, tint(place.roof, 0.9))
  -- a great cup on the roof, steaming: nobody asks which building is the cafe
  local cy = place.h + 0.4
  g.lathe(b, place.x, cy, place.z, g.IDENTITY, { { 0, 1.5, 1.5 }, { 0.16, 1.75, 1.75 }, { 0.22, 0.9, 0.9 } }, 14, CREAM) -- saucer
  g.lathe(b, place.x, cy + 0.2, place.z, g.IDENTITY, { { 0, 0.55, 0.55 }, { 0.5, 1.0, 1.0 }, { 1.5, 1.2, 1.2 } }, 14, CREAM)
  g.disc(b, place.x, cy + 1.62, place.z, 1.08, 14, { 0.42, 0.27, 0.18, 1 })
  for i, o in ipairs({ { 1.30, 1.42, 0.5, 0.18 }, { 1.62, 1.05, 0.18, 0.9 }, { 1.30, 0.70, 0.5, 0.18 } }) do -- handle
    g.box(b, place.x + o[1], cy + o[2], place.z, o[3], o[4], 0.22, CREAM)
  end
  local dx, dz = locations.face_direction(place.door)
  for i = -3, 3 do
    local stripe = (i % 2 == 0) and place.roof or CREAM
    local u = i * 1.1
    if dx ~= 0 then
      g.box(b, place.x + dx * (place.w / 2 + 0.9), 3.35, place.z + u, 1.7, 0.2, 1.1, stripe)
    else
      g.box(b, place.x + u, 3.35, place.z + dz * (place.d / 2 + 0.9), 1.1, 0.2, 1.7, stripe)
    end
  end
  -- the terrace, with small lights strung over it
  local tx = place.x + place.w / 2 + 3.2
  g.flat(b, tx - 2.7, place.z - 4.6, tx + 2.7, place.z + 4.2, 0.03, g.surface(C.plaza, "paving"))
  local posts = { { tx - 2.6, place.z - 4.5 }, { tx + 2.6, place.z - 4.5 }, { tx + 2.6, place.z + 4.1 }, { tx - 2.6, place.z + 4.1 } }
  for i, p in ipairs(posts) do
    g.box(b, p[1], 1.6, p[2], 0.1, 3.2, 0.1, C.lamp_post)
    local q = posts[i % 4 + 1]
    for k = 0, 8 do
      local t = k / 8
      g.box(b, p[1] + (q[1] - p[1]) * t, 3.15 - 1.6 * t * (1 - t), p[2] + (q[2] - p[2]) * t, 0.13, 0.16, 0.13, { C.lamp_on[1], C.lamp_on[2], C.lamp_on[3], 0 })
    end
  end
  windows(b, place, place.h, level, { always_lit = 1 })
  return place.h + 1.8
end

function STYLES.dome(b, place, level)
  local radius = place.w / 2
  g.prism(b, place.x, place.z, radius + 0.25, 0, 0.55, 14, tint(STONE, 0.92))
  g.prism(b, place.x, place.z, radius, 0.55, place.h, 14, { place.wall[1], place.wall[2], place.wall[3], 1 })
  g.prism(b, place.x, place.z, radius + 0.06, 1.0, 1.5, 14, place.roof) -- a stripe right round, like a sports shirt
  g.prism(b, place.x, place.z, radius + 0.06, 1.62, 1.76, 14, C.flower_alt)
  g.prism(b, place.x, place.z, radius + 0.3, place.h - 0.45, place.h, 14, place.trim) -- cornice ring
  g.cone(b, place.x, place.z, radius + 0.5, place.h, place.h + 3.2, 14, place.roof)
  g.cone(b, place.x, place.z, radius * 0.62, place.h + 2.2, place.h + 4.6, 14, tint(place.roof, 1.08))
  -- skylight lantern and finial
  g.prism(b, place.x, place.z, 0.9, place.h + 3.6, place.h + 4.6, 8, { 0.78, 0.92, 0.94, 0.15 })
  g.cone(b, place.x, place.z, 1.15, place.h + 4.6, place.h + 5.6, 8, place.roof)
  g.box(b, place.x, place.h + 6.1, place.z, 0.08, 1.0, 0.08, C.lamp_post)
  -- playing field with markings beside the centre
  for i = 0, 5 do -- mown in bands
    g.flat(b, place.x - 13, place.z - 6 + i * 2, place.x - 7, place.z - 4 + i * 2, 0.025, g.surface(tint(C.grass_light, i % 2 == 0 and 1.08 or 0.95), "grass"))
  end
  g.disc(b, place.x - 10, 0.034, place.z, 1.3, 18, CREAM)
  g.disc(b, place.x - 10, 0.040, place.z, 1.15, 18, C.grass_light)
  g.strip(b, place.x - 13, place.z, place.x - 7, place.z, 0.15, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z - 6, place.x - 13, place.z + 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 7, place.z - 6, place.x - 7, place.z + 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z - 6, place.x - 7, place.z - 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z + 6, place.x - 7, place.z + 6, 0.12, 0.04, CREAM)
  for _, side in ipairs({ -1, 1 }) do -- goal posts
    local z = place.z + side * 6.1
    for _, s in ipairs({ -1.4, 1.4 }) do g.box(b, place.x - 10 + s, 0.9, z, 0.1, 1.8, 0.1, CREAM) end
    g.box(b, place.x - 10, 1.8, z, 2.9, 0.1, 0.1, CREAM)
    for i = -5, 5 do g.box(b, place.x - 10 + i * 0.25, 0.9, z + side * 0.55, 0.03, 1.8, 0.03, tint(CREAM, 0.9)) end
    for i = 0, 5 do g.box(b, place.x - 10, 0.15 + i * 0.32, z + side * 0.55, 2.8, 0.03, 0.03, tint(CREAM, 0.9)) end
  end
  local plane, centre = face_info(place, place.door)
  g.panel(b, place.door, plane, centre, 1.3, 2.9, 2.7, tint(CREAM, 0.92), 0.08)
  g.panel(b, place.door, plane, centre - 0.57, 1.15, 1.08, 2.3, C.door, 0.11)
  g.panel(b, place.door, plane, centre + 0.57, 1.15, 1.08, 2.3, C.door, 0.11)
  g.panel(b, place.door, plane, centre - 0.57, 1.9, 0.8, 0.9, C.window, 0.12)
  g.panel(b, place.door, plane, centre + 0.57, 1.9, 0.8, 0.9, C.window, 0.12)
  for i = 1, 6 do
    local a = (i - 0.5) / 6 * math.pi * 2 + math.pi / 4
    local wx, wz = place.x + math.cos(a) * (radius + 0.02), place.z + math.sin(a) * (radius + 0.02)
    local lit = i <= level * 2
    g.box(b, wx, 2.9, wz, 0.95, 1.2, 0.95, glass_for(i, 2, lit))
    g.box(b, wx, 3.6, wz, 1.15, 0.12, 1.15, STONE)
  end
  return place.h + 6.6
end

---------------------------------------------------------------------------
-- Landscape
---------------------------------------------------------------------------
local function mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, 1 } end

-- Grass is laid as mottled tiles instead of one flat colour.
local function ground(b, bounds, margin)
  local x0, x1 = bounds.min_x - margin, bounds.max_x + margin
  local z0, z1 = bounds.min_z - margin, bounds.max_z + margin
  local nx, nz = math.ceil((x1 - x0) / GROUND_TILE), math.ceil((z1 - z0) / GROUND_TILE)
  local sx, sz = (x1 - x0) / nx, (z1 - z0) / nz
  for i = 0, nx - 1 do
    for j = 0, nz - 1 do
      local x, z = x0 + i * sx, z0 + j * sz
      local soft = 0.5 + 0.28 * math.sin(x * 0.13 + 1.3) * math.cos(z * 0.11) + 0.22 * math.sin((x + z) * 0.05)
      local t = math.max(0, math.min(1, soft * 0.75 + hash(i, j) * 0.3))
      g.flat(b, x, z, x + sx, z + sz, 0, g.surface(mix(C.grass, C.grass_light, t), "grass"))
    end
  end
end

-- The campus is an island: a beach at its foot, the sea, and a few far islets,
-- so that looking outwards shows somewhere rather than an edge.
local function sea(b, bounds, margin)
  local x0, x1 = bounds.min_x - margin, bounds.max_x + margin
  local z0, z1 = bounds.min_z - margin, bounds.max_z + margin
  local far, deep, shallow = 150, { 0.27, 0.55, 0.72, 1 }, { 0.45, 0.76, 0.80, 1 }
  g.flat(b, x0 - far, z0 - far, x1 + far, z1 + far, -3.6, g.surface(deep, "water"))
  g.flat(b, x0 - 7, z0 - 7, x1 + 7, z1 + 7, -3.55, g.surface(shallow, "water"))
  g.flat(b, x0 - 2.6, z0 - 2.6, x1 + 2.6, z1 + 2.6, -3.5, { 0.93, 0.85, 0.66, 1 })
  for i, p in ipairs({ { -96, -70, 17 }, { -62, -112, 24 }, { 30, -118, 18 }, { 92, -92, 26 }, { 118, -10, 16 }, { -118, 14, 20 }, { -84, 92, 18 }, { 88, 86, 22 } }) do
    local r = p[3]
    g.blob(b, p[1], -4, p[2], r, r * 0.42, r * 0.8, 9, C.island_side, C.grass, i * 1.7)
    g.blob(b, p[1] + r * 0.55, -4, p[2] + r * 0.2, r * 0.6, r * 0.26, r * 0.5, 8, C.island_side, C.grass_light, i)
    g.disc(b, p[1], -3.45, p[2], r * 1.12, 12, { 0.93, 0.85, 0.66, 1 }, r * 0.92)
  end
end

-- Low kerbs along a path segment (decorative; the path stays walkable).
local function kerbs(b, x1, z1, x2, z2)
  local dx, dz = x2 - x1, z2 - z1
  local len = math.sqrt(dx * dx + dz * dz)
  if len < 1.0 then return end
  local ux, uz = dx / len, dz / len
  local rot = g.rot_y(math.atan2(dx, dz))
  local mx, mz = (x1 + x2) / 2, (z1 + z2) / 2
  local off = PATH_WIDTH / 2 + 0.1
  for _, side in ipairs({ -1, 1 }) do
    g.box(b, mx - uz * off * side, 0.07, mz + ux * off * side, 0.2, 0.14, len, tint(C.plaza_ring, 1.1), { rotation = rot })
  end
end

local function tree_shadow(b, x, z, radius)
  g.disc(b, x + radius * 0.35, 0.02, z - radius * 0.25, radius, 10, SHADOW, radius * 0.8)
end

-- Three kinds: round (broadleaf), pine (stacked cones), blossom (pink-tinted).
local function tree(b, x, z, scale, simple)
  local h = hash(x, z)
  local kind = h < 0.45 and "round" or (h < 0.78 and "pine" or "blossom")
  -- Keep the bright blossom out of the foreground of the starting view.
  local start = locations.PLAYER_START
  if kind == "blossom" and (x - start.x) ^ 2 + (z - start.z) ^ 2 < 15 * 15 then kind = "round" end
  scale = (scale or 1) * (0.85 + hash(z, x) * 0.4)
  -- `simple` (the distant tree line) skips the shadow, root flare and second canopy mass.
  if not simple then
    tree_shadow(b, x, z, 2.1 * scale)
    g.box(b, x, 0.12, z, 0.85 * scale, 0.24, 0.85 * scale, C.trunk)
  end
  g.prism(b, x, z, 0.28 * scale, 0, 1.9 * scale, 5, C.trunk)
  if kind == "pine" then
    g.cone(b, x, z, 1.9 * scale, 1.3 * scale, 3.5 * scale, simple and 7 or 9, C.tree)
    g.cone(b, x, z, 1.5 * scale, 2.5 * scale, 4.6 * scale, simple and 7 or 9, tint(C.tree, 1.12))
    if not simple then g.cone(b, x, z, 1.05 * scale, 3.6 * scale, 5.9 * scale, 9, C.tree_light) end
  elseif kind == "blossom" then
    g.blob(b, x, 3.5 * scale, z, 1.9 * scale, 1.6 * scale, 1.9 * scale, 8, { 0.60, 0.50, 0.46, 1 }, { 0.90, 0.72, 0.74, 1 }, h * 9)
    if not simple then
      g.blob(b, x + 0.9 * scale, 3.1 * scale, z - 0.5 * scale, 1.1 * scale, 1.0 * scale, 1.1 * scale, 7,
        { 0.84, 0.62, 0.68, 1 }, { 0.94, 0.80, 0.82, 1 }, h * 5)
    end
  else
    g.blob(b, x, 3.7 * scale, z, 2.0 * scale, 1.8 * scale, 2.0 * scale, 8, C.tree, C.tree_light, h * 9)
    if not simple then
      g.blob(b, x - 1.0 * scale, 3.0 * scale, z + 0.7 * scale, 1.2 * scale, 1.1 * scale, 1.2 * scale, 7,
        tint(C.tree, 0.95), tint(C.tree_light, 0.95), h * 4)
    end
  end
end

local function lamp(b, x, z, lit)
  g.prism(b, x, z, 0.26, 0, 0.35, 8, { 0.22, 0.30, 0.35, 1 })
  g.prism(b, x, z, 0.1, 0.35, 3.0, 6, C.lamp_post)
  g.box(b, x, 3.12, z, 0.5, 0.12, 0.5, C.lamp_post) -- collar
  local c = lit and C.lamp_on or C.lamp_off
  g.box(b, x, 3.4, z, 0.42, 0.45, 0.42, { c[1], c[2], c[3], 0 })
  -- the pool of light under it, brighter towards the middle; grass by day
  local lawn = mix(C.grass, C.grass_light, 0.45)
  g.pool(b, x, 0.02, z, 3.6, 20, lawn, 0.55)
  g.cone(b, x, z, 0.42, 3.62, 3.95, 4, C.lamp_post)
end

local function planter(b, p)
  local rot = g.rot_y(p.yaw)
  g.box(b, p.x, 0.25, p.z, 2.2, 0.5, 1.0, WOOD, { rotation = rot })
  g.box(b, p.x, 0.52, p.z, 2.0, 0.08, 0.8, { 0.30, 0.22, 0.18, 1 }, { rotation = rot })
  for i, o in ipairs({ -0.6, 0, 0.6 }) do
    local fx, fz = p.x + math.cos(p.yaw) * o, p.z - math.sin(p.yaw) * o
    if i == 2 then
      g.blob(b, fx, 0.95, fz, 0.6, 0.5, 0.6, 6, C.tree, C.tree_light, p.x)
    else
      g.blob(b, fx, 0.7, fz, 0.32, 0.22, 0.32, 5, C.tree, C.tree_light, i)
      g.box(b, fx, 0.88, fz, 0.2, 0.18, 0.2, (i + (p.x > 0 and 1 or 0)) % 2 == 0 and C.flower or C.flower_alt)
    end
  end
end

local function board(b)
  local p = locations.board
  for _, side in ipairs({ -1, 1 }) do
    g.block(b, p.x + side * (p.w / 2 - 0.2), p.z, 0.25, 0.25, 0, 2.8, C.lamp_post)
  end
  g.box(b, p.x, 2.0, p.z, p.w + 0.2, 2.1, 0.22, tint(WOOD, 0.9)) -- frame
  g.box(b, p.x, 2.0, p.z + 0.02, p.w, 1.9, 0.2, C.board)
  g.box(b, p.x, 3.12, p.z, p.w + 0.5, 0.18, 0.5, tint(C.lamp_post, 1.2)) -- little roof
  -- A miniature of the rehearsal map: twelve destinations in its roof colours.
  local roofs = { { 0.38, 0.65, 0.86, 1 }, { 0.93, 0.59, 0.39, 1 }, { 0.93, 0.74, 0.36, 1 },
    { 0.33, 0.68, 0.52, 1 }, { 0.77, 0.60, 0.77, 1 }, { 0.44, 0.70, 0.72, 1 } }
  for i = 1, 12 do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    g.panel(b, "+z", p.z + 0.12, p.x - 1.5 + col * 1.0, 2.55 - row * 0.5, 0.7, 0.32, roofs[(i - 1) % #roofs + 1], 0.02)
  end
end

local function garden(b, flowers)
  local rec = locations.get("rec")
  for i = 1, math.min(flowers, MAX_GARDEN_FLOWERS) do
    local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
    local fx, fz = rec.x + 7.5 + col * 0.9, rec.z - 2 + row * 1.1
    g.box(b, fx, 0.15, fz, 0.14, 0.3, 0.14, C.tree_light)
    g.box(b, fx, 0.4, fz, 0.42, 0.2, 0.42, i % 2 == 0 and C.flower or C.flower_alt)
    g.box(b, fx, 0.52, fz, 0.16, 0.12, 0.16, CREAM)
  end
end

-- A tree line just outside the walkable area frames the island.
local function tree_line(b, bounds)
  local function ring(x, z) tree(b, x, z, 1.15, true) end
  for z = bounds.min_z - 3, bounds.max_z + 3, 6 do
    ring(bounds.min_x - 2.5 - hash(z, 1) * 1.5, z + hash(z, 2) * 2)
    ring(bounds.max_x + 2.5 + hash(z, 3) * 1.5, z + hash(z, 4) * 2)
  end
  for x = bounds.min_x + 3, bounds.max_x - 3, 6 do
    ring(x + hash(x, 5) * 2, bounds.min_z - 2.5 - hash(x, 6) * 1.5)
    ring(x + hash(x, 7) * 2, bounds.max_z + 2.5 + hash(x, 8) * 1.5)
  end
end

-- Shadow of a box standing on the ground: its footprint swept away from the
-- sun (south-west), with a lighter outer edge so it does not look cut out.
local function building_shadow(b, place)
  local soft = mix(C.grass, SHADOW, 0.55)
  for _, layer in ipairs({ { 0.35, soft, 0.010 }, { 0, SHADOW, 0.022 } }) do
    local grow = layer[1]
    local hw, hd = place.w / 2 + grow, place.d / 2 + grow
    local sx, sz = place.h * 0.43 + grow, place.h * 0.49 + grow
    local x, z = place.x, place.z
    g.polygon(b, { { x - hw, z + hd }, { x - hw, z - hd }, { x - hw + sx, z - hd - sz }, { x + hw + sx, z - hd - sz },
      { x + hw + sx, z + hd - sz }, { x + hw, z + hd } }, layer[3], layer[2])
  end
end

-- Is there room on the lawn here (no path, plaza, building or field)?
local function open_lawn(x, z, room)
  if x * x + z * z < (locations.PLAZA_RADIUS + 2.4) ^ 2 then return false end
  for _, p in ipairs(locations.list) do
    if math.abs(x - p.x) < p.w / 2 + room and math.abs(z - p.z) < p.d / 2 + room then return false end
    if p.style == "dome" and x < p.x and x > p.x - 14 and math.abs(z - p.z) < 7 then return false end
    local dx, dz = locations.door_point(p)
    local len2 = dx * dx + dz * dz
    local t = math.max(0, math.min(1, (x * dx + z * dz) / len2))
    if (x - dx * t) ^ 2 + (z - dz * t) ^ 2 < (PATH_WIDTH / 2 + room * 0.5) ^ 2 then return false end
  end
  return true
end

-- Tufts of longer grass and small wild flowers scattered over the lawns.
local function meadow(b, bounds)
  local blade = tint(C.grass, 0.86)
  local petals = { CREAM, C.flower_alt, C.flower, { 0.72, 0.62, 0.90, 1 } }
  for i = 1, 420 do
    local x = bounds.min_x + 1 + hash(i, 11) * (bounds.max_x - bounds.min_x - 2)
    local z = bounds.min_z + 1 + hash(i, 23) * (bounds.max_z - bounds.min_z - 2)
    if open_lawn(x, z, 1.4) then
      local h = 0.22 + hash(i, 3) * 0.2
      if i % 4 == 0 then
        -- a drift of three flowers
        local c = petals[math.floor(hash(i, 5) * 4) + 1]
        for k = 0, 2 do
          local fx, fz = x + math.cos(k * 2.1 + i) * 0.35, z + math.sin(k * 2.1 + i) * 0.35
          g.disc(b, fx, 0.16 + k * 0.03, fz, 0.13, 5, c)
        end
      end
      for k = 0, 2 do
        local a = i + k * 2.1
        local bx, bz = x + math.cos(a) * 0.12, z + math.sin(a) * 0.12
        -- both windings, so a blade never vanishes as the camera turns
        for _, n in ipairs({ 1, -1 }) do
          g.triangle(b, { bx - 0.06, 0, bz }, { bx + 0.06, 0, bz }, { bx + math.cos(a) * 0.12, h, bz + math.sin(a) * 0.1 },
            0, 0.6, n * 0.8, k == 1 and C.grass_light or blade)
        end
      end
    end
  end
end

-- Low shrubs against the walls, broken by the door, soften where the building
-- meets the lawn.
local function foundation(b, place)
  if place.style == "dome" then return end
  for _, face in ipairs(FACES) do
    local plane, centre, length = face_info(place, face)
    local out = (face == "+x" or face == "+z") and 0.55 or -0.55
    local n = math.floor((length - 1) / 1.5)
    for i = 1, n do
      local u = centre + (i - (n + 1) / 2) * 1.5
      local keep = hash(u, plane) < 0.8 and not (face == place.door and math.abs(u - centre) < (place.style == "hall" and 3.6 or 4.2))
      if keep then
        local x, z = plane + out, u
        if face == "+z" or face == "-z" then x, z = u, plane + out end
        local s = 0.42 + hash(x, z) * 0.22
        g.blob(b, x, s * 0.7, z, s * 1.35, s, s * 1.35, 5, tint(C.tree, 0.95), C.tree_light, u)
      end
    end
  end
end

local function bench(b, p)
  local rot = g.rot_y(p.yaw)
  local function part(ox, oy, oz, w, h, d, c)
    local x, y, z = g.apply(rot, ox, oy, oz)
    g.box(b, p.x + x, y, p.z + z, w, h, d, c, { rotation = rot })
  end
  for _, s in ipairs({ -0.8, 0.8 }) do part(s, 0.22, 0, 0.1, 0.44, 0.5, C.lamp_post) end
  for i = -1, 1 do part(0, 0.47, i * 0.18, 2.0, 0.07, 0.15, WOOD) end
  part(0, 0.72, -0.28, 2.0, 0.13, 0.07, WOOD)
  part(0, 0.92, -0.31, 2.0, 0.13, 0.07, WOOD)
end

-- Small landmarks (locations.props), each near the building it belongs to.
local PROPS = {}

-- Builds parts in the prop's own frame.
local function placed(b, p)
  local rot = g.rot_y(p.yaw or 0)
  return function(ox, oy, oz, w, h, d, c, turn, top)
    local x, y, z = g.apply(rot, ox, oy, oz)
    g.box(b, p.x + x, y, p.z + z, w, h, d, c, { rotation = turn and g.mul(rot, turn) or rot, top = top })
  end, rot
end

-- A rack of bicycles standing side by side, nose to the rail.
function PROPS.bikes(b, p)
  local part, rot = placed(b, p)
  part(0.55, 0.75, 0, 0.07, 0.07, 2.6, C.lamp_post)
  for _, s in ipairs({ -1.25, 1.25 }) do part(0.55, 0.38, s, 0.07, 0.76, 0.07, C.lamp_post) end
  for i, c in ipairs(p.colors) do
    local z = (i - 2) * 0.8
    for _, wheel in ipairs({ -0.55, 0.45 }) do -- wheels: a thin ring, seen from both sides
      for k = 0, 9 do
        local a0, a1 = k / 10 * math.pi * 2, (k + 1) / 10 * math.pi * 2
        local function at(a, r)
          local x, y, zz = g.apply(rot, wheel + math.cos(a) * r, 0.36 + math.sin(a) * r, z)
          return { p.x + x, y, p.z + zz }
        end
        local nx, _, nz = g.apply(rot, 0, 0, 1)
        for _, s in ipairs({ 1, -1 }) do g.quad(b, at(a0, 0.36), at(a1, 0.36), at(a1, 0.28), at(a0, 0.28), nx * s, 0, nz * s, C.board) end
      end
    end
    part(-0.05, 0.62, z, 0.72, 0.07, 0.07, c)
    part(-0.28, 0.50, z, 0.07, 0.62, 0.07, c)
    part(0.02, 0.44, z, 0.62, 0.06, 0.06, c, g.mul(g.rot_y(math.pi / 2), g.mul(g.rot_x(0.55), g.rot_y(-math.pi / 2))))
    part(0.36, 0.62, z, 0.07, 0.62, 0.07, c)
    part(-0.28, 0.84, z, 0.28, 0.07, 0.14, C.board) -- saddle
    part(0.38, 0.94, z, 0.07, 0.07, 0.5, C.board) -- handlebar
  end
end

-- An open book in stone and bronze on the library's lawn.
function PROPS.book(b, p)
  local part = placed(b, p)
  part(0, 0.2, 0, 2.4, 0.4, 1.6, STONE)
  part(0, 0.65, 0, 1.5, 0.5, 0.9, tint(STONE, 0.92))
  for _, s in ipairs({ -1, 1 }) do
    local lean = g.mul(g.rot_y(math.pi / 2), g.mul(g.rot_x(-s * 0.32), g.rot_y(-math.pi / 2)))
    part(s * 0.72, 1.20, 0, 1.5, 0.12, 1.7, { 0.32, 0.52, 0.72, 1 }, lean)
    part(s * 0.70, 1.33, 0, 1.4, 0.16, 1.56, CREAM, lean)
    for i = -2, 2 do part(s * 0.72, 1.425, i * 0.26, 0.95, 0.02, 0.06, tint(STONE, 0.8), lean) end
  end
end

-- A cafe table for two under a striped parasol.
function PROPS.parasol(b, p)
  g.prism(b, p.x, p.z, 0.06, 0, 2.5, 6, WOOD)
  g.prism(b, p.x, p.z, 0.62, 0.72, 0.80, 10, CREAM)
  for k = 0, 7 do
    local a0, a1 = k / 8 * math.pi * 2, (k + 1) / 8 * math.pi * 2
    local c = k % 2 == 0 and CREAM or { 0.33, 0.68, 0.52, 1 }
    local am = (a0 + a1) / 2
    local e0, e1 = { p.x + math.cos(a0) * 1.5, 2.15, p.z + math.sin(a0) * 1.5 }, { p.x + math.cos(a1) * 1.5, 2.15, p.z + math.sin(a1) * 1.5 }
    g.triangle(b, e0, e1, { p.x, 2.75, p.z }, math.cos(am) * 0.37, 0.93, math.sin(am) * 0.37, c)
    g.quad(b, e0, e1, { e1[1], 1.97, e1[3] }, { e0[1], 1.97, e0[3] }, math.cos(am), 0, math.sin(am), c)
  end
  g.disc(b, p.x + 0.7, 0.05, p.z - 0.6, 1.4, 10, SHADOW)
  for _, o in ipairs({ -1, 1 }) do g.prism(b, p.x + o * 0.95, p.z, 0.24, 0, 0.45, 8, { 0.33, 0.68, 0.52, 1 }) end
end

-- The societies' noticeboard, thick with posters, outside the student centre.
function PROPS.notices(b, p)
  local part = placed(b, p)
  for _, s in ipairs({ -1.25, 1.25 }) do part(s, 1.1, 0, 0.14, 2.2, 0.14, C.lamp_post) end
  part(0, 1.45, 0, 2.6, 1.4, 0.12, tint(WOOD, 1.25))
  part(0, 2.24, 0, 2.9, 0.12, 0.5, C.flower_alt)
  local papers = { CREAM, C.flower, { 0.56, 0.76, 0.92, 1 }, C.flower_alt, { 0.66, 0.84, 0.62, 1 }, { 0.80, 0.70, 0.92, 1 } }
  for _, side in ipairs({ 1, -1 }) do
    for i = 0, 7 do
      local col, row = i % 4, math.floor(i / 4)
      part(-0.92 + col * 0.61 + (row - 0.5) * 0.12, 1.75 - row * 0.62 + hash(i, side) * 0.08, side * 0.07, 0.42, 0.5, 0.02, papers[(i * 5 + (side > 0 and 0 or 2)) % 6 + 1])
      part(-0.92 + col * 0.61 + (row - 0.5) * 0.12, 1.85 - row * 0.62 + hash(i, side) * 0.08, side * 0.082, 0.28, 0.07, 0.02, C.board)
    end
  end
end

-- An arrow climbing in steps, by the career centre.
function PROPS.arrow(b, p)
  local part = placed(b, p)
  part(0, 0.15, 0, 1.9, 0.3, 0.9, STONE)
  for i = 0, 3 do part(-0.6 + i * 0.4, 0.3 + (0.4 + i * 0.45) / 2, 0, 0.34, 0.4 + i * 0.45, 0.34, { 0.36, 0.66, 0.70, 1 }) end
  local up = g.mul(g.rot_y(math.pi / 2), g.mul(g.rot_x(0.78), g.rot_y(-math.pi / 2)))
  part(0.05, 1.75, 0, 1.7, 0.16, 0.2, C.flower_alt, up)
  part(0.42, 2.32, 0, 0.6, 0.16, 0.2, C.flower_alt)
  part(0.65, 2.10, 0, 0.16, 0.6, 0.2, C.flower_alt)
end

-- Signs beside the doors: each building's picture on its own colour, so a
-- place can be recognised before its label is read. Pictures are rectangles
-- { across, up, width, height, colour } on a board 1.7 wide and 1.3 high.
local INK = { 0.13, 0.20, 0.30, 1 }
local PICTURES = {
  dorm = { { 0, -0.12, 0.8, 0.5, CREAM }, { 0, 0.2, 1.0, 0.14, INK }, { 0, 0.32, 0.6, 0.12, INK }, { 0, -0.22, 0.2, 0.3, INK } },
  library = { { -0.28, 0, 0.5, 0.7, CREAM }, { 0.28, 0, 0.5, 0.7, CREAM }, { 0, 0, 0.06, 0.76, INK }, { -0.28, 0.12, 0.34, 0.06, INK },
    { -0.28, -0.06, 0.34, 0.06, INK }, { 0.28, 0.12, 0.34, 0.06, INK }, { 0.28, -0.06, 0.34, 0.06, INK } },
  hall = { { 0, 0.14, 1.1, 0.16, INK }, { 0, 0.28, 0.6, 0.12, INK }, { 0, -0.08, 0.6, 0.28, INK }, { 0.48, -0.1, 0.06, 0.34, C.flower_alt } },
  centre = { { -0.2, 0.12, 0.8, 0.46, CREAM }, { -0.42, -0.18, 0.14, 0.16, CREAM }, { 0.32, -0.12, 0.62, 0.36, INK }, { 0.48, -0.34, 0.12, 0.12, INK } },
  tower = { { 0, -0.06, 1.0, 0.56, INK }, { 0, 0.3, 0.4, 0.08, INK }, { -0.17, 0.25, 0.08, 0.12, INK }, { 0.17, 0.25, 0.08, 0.12, INK }, { 0, -0.02, 1.0, 0.06, CREAM },
    { 0, -0.02, 0.16, 0.16, C.flower_alt } },
  cafe = { { -0.08, -0.08, 0.62, 0.5, CREAM }, { 0.34, -0.04, 0.22, 0.08, CREAM }, { 0.4, 0.06, 0.08, 0.26, CREAM }, { 0.34, 0.16, 0.2, 0.08, CREAM },
    { -0.22, 0.3, 0.06, 0.16, CREAM }, { 0.02, 0.34, 0.06, 0.16, CREAM } },
  dome = { { 0, 0, 0.56, 0.7, CREAM }, { 0, 0, 0.74, 0.44, CREAM }, { 0, 0, 0.24, 0.24, INK }, { -0.28, 0.22, 0.12, 0.12, INK },
    { 0.28, 0.22, 0.12, 0.12, INK }, { -0.26, -0.24, 0.12, 0.12, INK }, { 0.26, -0.24, 0.12, 0.12, INK } },
}

local function sign(b, place)
  local x, z = locations.sign_point(place)
  local dx = locations.face_direction(place.door)
  local wide_x = dx == 0
  for _, s in ipairs({ -0.75, 0.75 }) do
    g.box(b, x + (wide_x and s or 0), 1.0, z + (wide_x and 0 or s), 0.1, 2.0, 0.1, C.lamp_post)
  end
  local w, d = wide_x and 1.7 or 0.16, wide_x and 0.16 or 1.7
  g.box(b, x, 1.75, z, w + (wide_x and 0.12 or -0.04), 1.42, d + (wide_x and -0.04 or 0.12), tint(CREAM, 0.94))
  g.box(b, x, 1.75, z, w, 1.3, d, tint(place.roof, 0.95))
  for _, side in ipairs({ 1, -1 }) do
    local face = (side > 0 and "+" or "-") .. (wide_x and "z" or "x")
    local plane, u = (wide_x and z or x) + side * 0.08, wide_x and x or z
    -- mirrored so the picture reads the same way round from both sides
    local flip = (face == "+z" or face == "-x") and 1 or -1
    for i, r in ipairs(PICTURES[place.style]) do
      g.panel(b, face, plane, u + r[1] * flip, 1.75 + r[2], r[3], r[4], r[5], 0.01 + i * 0.006)
    end
  end
end

-- The plaza: rings of paving and, at its centre, an inlaid compass star. This
-- is the Atlas; every path is one of its directions.
local function plaza(b)
  local R = locations.PLAZA_RADIUS
  g.disc(b, 0, 0.024, 0, R + 0.7, 36, tint(C.plaza_ring, 1.0))
  local sides = 36
  for ring, span in ipairs({ { R, R * 0.74 }, { R * 0.74 - 0.35, R * 0.46 }, { R * 0.46, 0 } }) do
    for i = 0, sides - 1 do
      local a, c = (i + (ring % 2) * 0.5) / sides * math.pi * 2, (i + 1 + (ring % 2) * 0.5) / sides * math.pi * 2
      local shade = g.surface(tint(C.plaza, 0.955 + hash(i, ring) * 0.06), "paving")
      local function at(angle, rad) return { math.cos(angle) * rad, 0.052, math.sin(angle) * rad } end
      if span[2] > 0 then g.quad(b, at(a, span[1]), at(c, span[1]), at(c, span[2]), at(a, span[2]), 0, 1, 0, shade)
      else g.triangle(b, at(a, span[1]), at(c, span[1]), { 0, 0.052, 0 }, 0, 1, 0, shade) end
    end
  end
  g.disc(b, 0, 0.040, 0, R * 0.74, 36, tint(C.plaza, 0.84)) -- the band between the rings
  local blue, gold, pale = { 0.25, 0.42, 0.58, 1 }, { 0.90, 0.70, 0.34, 1 }, tint(CREAM, 0.95)
  g.disc(b, 0, 0.064, 0, 3.7, 32, blue)
  g.disc(b, 0, 0.080, 0, 3.45, 32, pale)
  for i = 0, 15 do
    -- sixteen half-points: long at the quarters, shorter between; each point is
    -- half light, half dark, the way a compass rose is drawn
    local long = i % 4 == 0 and 3.3 or (i % 4 == 2 and 2.3 or nil)
    if long then
      local a = i / 16 * math.pi * 2
      for _, s in ipairs({ -1, 1 }) do
        g.triangle(b, { 0, 0.096 + (long > 3 and 0.012 or 0), 0 }, { math.cos(a) * long, 0.096 + (long > 3 and 0.012 or 0), math.sin(a) * long },
          { math.cos(a + s * 0.39) * 0.85, 0.096 + (long > 3 and 0.012 or 0), math.sin(a + s * 0.39) * 0.85 }, 0, 1, 0,
          long > 3 and (s > 0 and blue or tint(blue, 1.35)) or (s > 0 and gold or tint(gold, 1.12)))
      end
    end
  end
  g.disc(b, 0, 0.124, 0, 0.42, 12, gold)
end

-- progress: { levels = {place_id = 0..3}, lamps_lit = n, garden = n }
function M.build(progress)
  progress = progress or {}
  local levels = progress.levels or {}
  -- The ground is made first but drawn last: what stands on it already covers
  -- much of it, and covered pixels are not shaded.
  local b = g.builder()
  local bounds = locations.BOUNDS
  local margin = 4
  ground(b, bounds, margin)
  g.block(b, 0, (bounds.min_z + bounds.max_z) / 2, bounds.max_x - bounds.min_x + margin * 2,
    bounds.max_z - bounds.min_z + margin * 2, -4, -0.01, C.island_side)
  sea(b, bounds, margin)

  plaza(b)
  for _, place in ipairs(locations.list) do
    local dx, dz = locations.door_point(place)
    local len = math.sqrt(dx * dx + dz * dz)
    local sx, sz = dx / len * (locations.PLAZA_RADIUS - 0.5), dz / len * (locations.PLAZA_RADIUS - 0.5)
    local paved = g.surface(C.path, "paving")
    g.strip(b, sx, sz, dx, dz, PATH_WIDTH, 0.036, paved)
    local fx, fz = locations.face_direction(place.door)
    local half = fx ~= 0 and place.w / 2 or place.d / 2
    local wx, wz = place.x + fx * half, place.z + fz * half
    g.strip(b, dx, dz, wx, wz, PATH_WIDTH, 0.036, paved)
    kerbs(b, dx / len * (locations.PLAZA_RADIUS + 1.0), dz / len * (locations.PLAZA_RADIUS + 1.0), dx, dz)
    kerbs(b, dx, dz, wx + fx * -0.2, wz + fz * -0.2)
  end

  for _, place in ipairs(locations.list) do building_shadow(b, place) end
  local floor = b
  b = g.builder()
  for _, place in ipairs(locations.list) do
    local level = math.max(0, math.min(3, levels[place.id] or 0))
    -- the same place with its walls in their material and stone to trim them
    place = setmetatable({ wall = g.surface(place.wall, place.surface), trim = mix(CREAM, place.wall, 0.25) }, { __index = place })
    local style = STYLES[place.style]
    if not style then error("campus/locations.lua: unknown style '" .. tostring(place.style) .. "'") end
    local top = style(b, place, level)
    if place.style ~= "dome" then door(b, place) end
    foundation(b, place)
    sign(b, place)
    level_features(b, place, top, level)
  end

  board(b)
  for _, p in ipairs(locations.planters) do planter(b, p) end
  for _, t in ipairs(locations.trees) do tree(b, t[1], t[2]) end
  tree_line(b, bounds)
  meadow(b, bounds)
  for _, p in ipairs(locations.benches) do bench(b, p) end
  for _, p in ipairs(locations.props) do PROPS[p.kind](b, p) end
  for i, l in ipairs(locations.lamps) do lamp(b, l[1], l[2], i <= (progress.lamps_lit or 0)) end
  garden(b, progress.garden or 0)
  g.append(b, floor)
  return b
end

return M
