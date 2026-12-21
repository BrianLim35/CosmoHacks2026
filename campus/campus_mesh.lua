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
  local frame = tint(CREAM, 0.95)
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
    for floor = 1, floors do
      local v = 1.9 + (floor - 1) * FLOOR_HEIGHT + (opts.window_lift or 0)
      if v + WINDOW_H / 2 < wall_top - 0.45 then
        for i = 1, count do
          local u = centre + (i - (count + 1) / 2) * WINDOW_SPACING
          local is_door_slot = face == place.door and floor == 1 and math.abs(u - centre) < 1.9
          if not is_door_slot then
            local lit = lit_left > 0
            if lit then lit_left = lit_left - 1 end
            framed_window(b, face, plane, u, v, WINDOW_W, WINDOW_H, lit and C.window_lit or C.window)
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
  g.block(b, place.x, place.z, place.w + 0.36, place.d + 0.36, 0, 0.55, tint(place.wall, 0.78))
  local quoin = tint(place.wall, 1.07)
  for _, sx in ipairs({ -1, 1 }) do
    for _, sz in ipairs({ -1, 1 }) do
      g.block(b, place.x + sx * place.w / 2, place.z + sz * place.d / 2, 0.62, 0.62, 0.55, wall_top, quoin)
    end
  end
end

-- A band under the roof line.
local function cornice(b, place, y, colour)
  g.block(b, place.x, place.z, place.w + 0.7, place.d + 0.7, y - 0.35, y, colour or tint(place.wall, 0.88))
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
  g.panel(b, place.door, plane, centre - 0.57, 1.9, 0.8, 0.9, C.window, 0.075) -- door lights
  g.panel(b, place.door, plane, centre + 0.57, 1.9, 0.8, 0.9, C.window, 0.075)
  g.panel(b, place.door, plane, centre - 0.18, 1.1, 0.08, 0.28, C.window_lit, 0.09) -- handles
  g.panel(b, place.door, plane, centre + 0.18, 1.1, 0.08, 0.28, C.window_lit, 0.09)
  -- awning in the roof colour on two slim posts
  local dx, dz = locations.face_direction(place.door)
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

---------------------------------------------------------------------------
-- Building styles. Each returns the height of its highest roof feature.
---------------------------------------------------------------------------
local STYLES = {}

function STYLES.dorm(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.gable(b, place.x, place.z, place.w + 0.9, place.d + 0.9, place.h, 2.6, place.roof, "z", place.wall)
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
      framed_window(b, dx > 0 and "+x" or "-x", x + dx * 0.65, place.z + sz, slope_y + 0.55, 0.75, 0.7, C.window_lit)
    end
  end
  windows(b, place, place.h, level, { always_lit = 1, shutters = tint(place.roof, 1.0) })
  return place.h + 3.9
end

function STYLES.library(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h, tint(place.wall, 0.92))
  g.block(b, place.x, place.z, place.w + 1.2, place.d + 1.2, place.h, place.h + 0.6, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.8, d = place.d + 0.8 }, place.h + 0.6, tint(place.wall, 0.95))
  -- glazed skylight and a rooftop unit
  g.gable(b, place.x - 2, place.z, 4.2, 3.0, place.h + 0.6, 1.2, { 0.55, 0.78, 0.88, 1 }, "x", { 0.50, 0.72, 0.82, 1 })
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
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h)
  g.gable(b, place.x, place.z, place.w + 0.9, place.d + 0.9, place.h, 3.4, place.roof, "x", place.wall)
  g.box(b, place.x, place.h + 3.42, place.z, place.w + 1.0, 0.22, 0.35, tint(place.roof, 0.82))
  -- cupola with a spire at the ridge
  g.block(b, place.x, place.z, 1.9, 1.9, place.h + 3.2, place.h + 5.0, place.wall)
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
    dx ~= 0 and "x" or "z", tint(place.wall, 1.04))
  local front = dx ~= 0 and gx + dx * 0.8 or gz + dz * 0.8
  local centre = dx ~= 0 and place.z or place.x
  g.panel(b, place.door, front, centre, place.h + 0.75, 1.15, 1.15, tint(CREAM, 0.88), 0.04)
  g.panel(b, place.door, front, centre, place.h + 0.75, 0.95, 0.95, CREAM, 0.07)
  g.panel(b, place.door, front, centre, place.h + 0.95, 0.08, 0.4, C.board, 0.09)
  g.panel(b, place.door, front, centre + 0.15, place.h + 0.75, 0.3, 0.08, C.board, 0.09)
  g.block(b, place.x + dx * (place.w / 2 + 0.6), place.z + dz * (place.d / 2 + 0.6), dx ~= 0 and 1.2 or 6,
    dz ~= 0 and 1.2 or 6, 0, 0.3, C.plaza_ring)
  windows(b, place, place.h, level)
  return place.h + 7.2
end

function STYLES.centre(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  base_and_corners(b, place, place.h)
  cornice(b, place, place.h, tint(place.wall, 0.92))
  g.block(b, place.x, place.z, place.w + 0.8, place.d + 0.8, place.h, place.h + 0.5, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.4, d = place.d + 0.4 }, place.h + 0.5, tint(place.wall, 0.95))
  for _, side in ipairs({ -1, 1 }) do
    local fx = place.x + side * place.w * 0.35
    g.box(b, fx, place.h + 2.2, place.z, 0.12, 3.0, 0.12, C.lamp_post)
    g.box(b, fx + 0.55, place.h + 3.3, place.z, 1.0, 0.6, 0.08, side < 0 and C.flower or { 0.36, 0.64, 0.86, 1 })
  end
  roof_unit(b, place.x, place.h + 0.5, place.z + 2.4)
  -- a wide shopfront-style window band either side of the door
  local plane, centre, length = face_info(place, place.door)
  for _, side in ipairs({ -1, 1 }) do
    local u = centre + side * length * 0.27
    g.panel(b, place.door, plane, u, 1.9, length * 0.2, 1.7, tint(CREAM, 0.95), 0.03)
    g.panel(b, place.door, plane, u, 1.7, length * 0.2 - 0.3, 1.3, C.window, 0.06)
    g.panel(b, place.door, plane, u, 2.35, length * 0.2 - 0.3, 0.45, tint(C.window, 1.25), 0.06)
  end
  windows(b, place, place.h, level)
  return place.h + 3.6
end

function STYLES.tower(b, place, level)
  local lower = place.h * 0.55
  g.block(b, place.x, place.z, place.w, place.d, 0, lower, place.wall)
  base_and_corners(b, place, lower)
  g.block(b, place.x, place.z, place.w + 0.6, place.d + 0.6, lower, lower + 0.4, tint(place.wall, 0.86)) -- ledge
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
      g.panel(b, face, plane, centre, v, length - 0.6, 0.8, C.window, 0.03)
      g.panel(b, face, plane, centre, v + 0.25, length - 0.6, 0.3, tint(C.window, 1.25), 0.035)
    end
  end
  windows(b, place, lower, level)
  return place.h + 3.7
end

function STYLES.cafe(b, place, level)
  g.block(b, place.x, place.z, place.w, place.d, 0, place.h, place.wall)
  base_and_corners(b, place, place.h)
  g.block(b, place.x, place.z, place.w + 0.6, place.d + 0.6, place.h, place.h + 0.4, place.roof)
  parapet(b, { x = place.x, z = place.z, w = place.w + 0.2, d = place.d + 0.2 }, place.h + 0.4, tint(place.roof, 0.9))
  -- little chimney vent
  g.block(b, place.x + 2.0, place.z + 1.4, 0.8, 0.8, place.h + 0.4, place.h + 1.8, tint(place.wall, 0.8))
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
  for _, side in ipairs({ -1, 1 }) do
    local tx = place.x + (dz ~= 0 and side * 3.2 or dx * (place.w / 2 + 2.8))
    local tz = place.z + (dx ~= 0 and side * 3.2 or dz * (place.d / 2 + 2.8))
    g.prism(b, tx, tz, 0.12, 0, 0.75, 6, C.lamp_post)
    g.prism(b, tx, tz, 0.6, 0.75, 0.85, 10, CREAM)
    -- two stools per table
    for _, o in ipairs({ -1, 1 }) do
      g.prism(b, tx + o * 0.8, tz, 0.22, 0, 0.45, 6, place.roof)
    end
  end
  windows(b, place, place.h, level, { always_lit = 1 })
  return place.h + 1.8
end

function STYLES.dome(b, place, level)
  local radius = place.w / 2
  g.prism(b, place.x, place.z, radius + 0.25, 0, 0.55, 14, tint(place.wall, 0.78))
  g.prism(b, place.x, place.z, radius, 0.55, place.h, 14, place.wall)
  g.prism(b, place.x, place.z, radius + 0.3, place.h - 0.45, place.h, 14, tint(place.wall, 0.9)) -- cornice ring
  g.cone(b, place.x, place.z, radius + 0.5, place.h, place.h + 3.2, 14, place.roof)
  g.cone(b, place.x, place.z, radius * 0.62, place.h + 2.2, place.h + 4.6, 14, tint(place.roof, 1.08))
  -- skylight lantern and finial
  g.prism(b, place.x, place.z, 0.9, place.h + 3.6, place.h + 4.6, 8, { 0.78, 0.92, 0.94, 1 })
  g.cone(b, place.x, place.z, 1.15, place.h + 4.6, place.h + 5.6, 8, place.roof)
  g.box(b, place.x, place.h + 6.1, place.z, 0.08, 1.0, 0.08, C.lamp_post)
  -- playing field with markings beside the centre
  g.flat(b, place.x - 13, place.z - 6, place.x - 7, place.z + 6, 0.025, C.grass_light)
  g.strip(b, place.x - 13, place.z, place.x - 7, place.z, 0.15, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z - 6, place.x - 13, place.z + 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 7, place.z - 6, place.x - 7, place.z + 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z - 6, place.x - 7, place.z - 6, 0.12, 0.04, CREAM)
  g.strip(b, place.x - 13, place.z + 6, place.x - 7, place.z + 6, 0.12, 0.04, CREAM)
  for _, side in ipairs({ -1, 1 }) do -- goal posts
    g.box(b, place.x - 10 + side * 3.2, 1.0, place.z - 6.6, 0.1, 2.0, 0.1, CREAM)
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
    g.box(b, wx, 2.9, wz, 0.95, 1.2, 0.95, lit and C.window_lit or C.window)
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
      g.flat(b, x, z, x + sx, z + sz, 0, mix(C.grass, C.grass_light, t))
    end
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
  g.box(b, x, 3.4, z, 0.42, 0.45, 0.42, lit and C.lamp_on or C.lamp_off)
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

-- Soft shadow thrown to the north-east of each building (the sun is south-west).
local function building_shadow(b, place)
  local len = place.h * 0.28
  g.flat(b, place.x - place.w / 2 + 0.6, place.z - place.d / 2 - len * 0.7, place.x + place.w / 2 + len, place.z + place.d / 2 - 0.6,
    0.02, SHADOW)
end

-- progress: { levels = {place_id = 0..3}, lamps_lit = n, garden = n }
function M.build(progress)
  progress = progress or {}
  local levels = progress.levels or {}
  local b = g.builder()
  local bounds = locations.BOUNDS
  local margin = 4
  ground(b, bounds, margin)
  g.block(b, 0, (bounds.min_z + bounds.max_z) / 2, bounds.max_x - bounds.min_x + margin * 2,
    bounds.max_z - bounds.min_z + margin * 2, -4, -0.01, C.island_side)

  -- plaza: kerb ring, paving, and an inlaid band
  g.disc(b, 0, 0.03, 0, locations.PLAZA_RADIUS + 0.7, 28, tint(C.plaza_ring, 1.0))
  g.disc(b, 0, 0.05, 0, locations.PLAZA_RADIUS, 28, C.plaza)
  g.disc(b, 0, 0.07, 0, locations.PLAZA_RADIUS * 0.72, 24, tint(C.plaza, 0.9))
  g.disc(b, 0, 0.09, 0, locations.PLAZA_RADIUS * 0.72 - 0.35, 24, C.plaza)
  for _, place in ipairs(locations.list) do
    local dx, dz = locations.door_point(place)
    local len = math.sqrt(dx * dx + dz * dz)
    local sx, sz = dx / len * (locations.PLAZA_RADIUS - 0.5), dz / len * (locations.PLAZA_RADIUS - 0.5)
    g.strip(b, sx, sz, dx, dz, PATH_WIDTH, 0.036, C.path)
    local fx, fz = locations.face_direction(place.door)
    local half = fx ~= 0 and place.w / 2 or place.d / 2
    local wx, wz = place.x + fx * half, place.z + fz * half
    g.strip(b, dx, dz, wx, wz, PATH_WIDTH, 0.036, C.path)
    kerbs(b, dx / len * (locations.PLAZA_RADIUS + 1.0), dz / len * (locations.PLAZA_RADIUS + 1.0), dx, dz)
    kerbs(b, dx, dz, wx + fx * -0.2, wz + fz * -0.2)
  end

  for _, place in ipairs(locations.list) do building_shadow(b, place) end
  for _, place in ipairs(locations.list) do
    local level = math.max(0, math.min(3, levels[place.id] or 0))
    local style = STYLES[place.style]
    if not style then error("campus/locations.lua: unknown style '" .. tostring(place.style) .. "'") end
    local top = style(b, place, level)
    if place.style ~= "dome" then door(b, place) end
    level_features(b, place, top, level)
  end

  board(b)
  for _, p in ipairs(locations.planters) do planter(b, p) end
  for _, t in ipairs(locations.trees) do tree(b, t[1], t[2]) end
  tree_line(b, bounds)
  for i, l in ipairs(locations.lamps) do lamp(b, l[1], l[2], i <= (progress.lamps_lit or 0)) end
  garden(b, progress.garden or 0)
  return b
end

return M
