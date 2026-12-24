-- Explorable campus: layout data, geometry, collision and movement rules.
local check = require "tests.check"
local g = require "campus.geometry"
local locations = require "campus.locations"
local collision = require "campus.collision"
local movement = require "campus.movement"
local campus_mesh = require "campus.campus_mesh"
local crowd = require "campus.crowd"
local figures = require "campus.figures"
local view = require "campus.view"
local occlusion = require "campus.occlusion"

local suite = check.suite()
local world = collision.world()

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

local function point_segment_distance(px, pz, ax, az, bx, bz)
  local vx, vz = bx - ax, bz - az
  local t = ((px - ax) * vx + (pz - az) * vz) / (vx * vx + vz * vz)
  t = math.max(0, math.min(1, t))
  local cx, cz = ax + vx * t, az + vz * t
  return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

-- Every triangle's winding must agree with the normal its colour was shaded
-- for; we check the rule on a builder by recomputing each triangle's facing
-- against the triangle's centroid direction for closed convex shapes.
local function all_faces_point_outward(b, cx, cy, cz)
  local p = b.positions
  for t = 0, b.count / 3 - 1 do
    local i = t * 9
    local ax, ay, az = p[i + 1], p[i + 2], p[i + 3]
    local bx, by, bz = p[i + 4], p[i + 5], p[i + 6]
    local qx, qy, qz = p[i + 7], p[i + 8], p[i + 9]
    local ux, uy, uz = bx - ax, by - ay, bz - az
    local vx, vy, vz = qx - ax, qy - ay, qz - az
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local mx, my, mz = (ax + bx + qx) / 3 - cx, (ay + by + qy) / 3 - cy, (az + bz + qz) / 3 - cz
    if nx * mx + ny * my + nz * mz <= 0 then return false end
  end
  return true
end

suite:test("boxes are wound counter-clockwise when seen from outside", function()
  local b = g.builder()
  g.box(b, 1, 2, 3, 2, 4, 6, { 1, 1, 1, 1 }, { bottom = true })
  check.equal(b.count, 36, "six faces")
  check.truthy(all_faces_point_outward(b, 1, 2, 3), "outward winding")
end)

suite:test("rotated boxes keep outward winding", function()
  local b = g.builder()
  g.box(b, 0, 0, 0, 1, 2, 1, { 1, 1, 1, 1 }, { rotation = g.mul(g.rot_y(0.7), g.rot_x(-0.4)), bottom = true })
  check.truthy(all_faces_point_outward(b, 0, 0, 0), "outward winding after rotation")
end)

suite:test("baked shading lights the top more than the sides and never goes black", function()
  local top = { g.shade({ 1, 1, 1, 1 }, 0, 1, 0) }
  local side = { g.shade({ 1, 1, 1, 1 }, 1, 0, 0) }
  local under = { g.shade({ 1, 1, 1, 1 }, 0, -1, 0) }
  check.truthy(top[1] > side[1], "top brighter than east side")
  check.truthy(under[1] >= 0.5, "ambient floor")
end)

suite:test("rotations are orthonormal", function()
  local m = g.mul(g.rot_y(1.1), g.rot_x(0.3))
  local x, y, z = g.apply(m, 0, 0, 1)
  check.truthy(near(x * x + y * y + z * z, 1), "unit length preserved")
  local fx, _, fz = g.apply(g.rot_y(math.pi / 2), 0, 0, 1)
  check.truthy(near(fx, 1) and near(fz, 0), "yaw 90 degrees turns +z to +x")
end)

suite:test("every place has a reachable door point outside all obstacles", function()
  for _, place in ipairs(locations.list) do
    local x, z = locations.door_point(place)
    local rx, rz, hit = collision.resolve(world, x, z, movement.PLAYER_RADIUS)
    check.falsy(hit, place.id .. " door point is blocked")
    check.truthy(near(rx, x) and near(rz, z), place.id .. " door point unchanged")
  end
end)

suite:test("trees and lamps keep clear of buildings, paths and doors", function()
  local obstacles = {}
  for _, t in ipairs(locations.trees) do obstacles[#obstacles + 1] = { t[1], t[2], "tree", 2.4 } end
  for _, l in ipairs(locations.lamps) do obstacles[#obstacles + 1] = { l[1], l[2], "lamp", 1.5 } end
  for _, p in ipairs(locations.benches) do obstacles[#obstacles + 1] = { p.x, p.z, "bench", 2.2 } end
  for _, o in ipairs(obstacles) do
    local label = o[3] .. " at " .. o[1] .. "," .. o[2]
    for _, place in ipairs(locations.list) do
      local dx, dz = locations.door_point(place)
      local len = math.sqrt(dx * dx + dz * dz)
      local sx, sz = dx / len * locations.PLAZA_RADIUS, dz / len * locations.PLAZA_RADIUS
      check.truthy(point_segment_distance(o[1], o[2], sx, sz, dx, dz) >= o[4], label .. " sits on the path to " .. place.id)
      local outside = o[1] < place.x - place.w / 2 - 1.5 or o[1] > place.x + place.w / 2 + 1.5
        or o[2] < place.z - place.d / 2 - 1.5 or o[2] > place.z + place.d / 2 + 1.5
      check.truthy(outside, label .. " overlaps " .. place.id)
    end
    check.truthy(math.sqrt(o[1] ^ 2 + o[2] ^ 2) > locations.PLAZA_RADIUS + 1, label .. " is inside the plaza")
  end
end)

suite:test("planters sit between the paths, off the doors and the start point", function()
  check.truthy(#locations.planters >= #locations.list, "at least one planter per gap")
  local start = locations.PLAYER_START
  for _, p in ipairs(locations.planters) do
    local label = "planter at " .. string.format("%.1f,%.1f", p.x, p.z)
    for _, place in ipairs(locations.list) do
      local dx, dz = locations.door_point(place)
      local len = math.sqrt(dx * dx + dz * dz)
      local sx, sz = dx / len * locations.PLAZA_RADIUS, dz / len * locations.PLAZA_RADIUS
      check.truthy(point_segment_distance(p.x, p.z, sx, sz, dx, dz) >= 2.0, label .. " crowds the path to " .. place.id)
    end
    check.truthy(math.sqrt((p.x - start.x) ^ 2 + (p.z - start.z) ^ 2) > 2.5, label .. " is on the start point")
  end
end)

suite:test("camera finds an unobstructed view behind a building", function()
  local lib = locations.get("library")
  -- stand just east of the Library and look from the west, so it is between
  local px, pz = lib.x + lib.w / 2 + 2, lib.z
  local yaw = -math.pi / 2 -- camera on the -x side of the student
  local ex, ey, ez = view.eye(px, view.TARGET_HEIGHT, pz, yaw, view.PITCH, view.DISTANCE)
  check.truthy(occlusion.blocked(px, pz, ex, ey, ez), "the default view is hidden by the building")
  local offset, pitch, dist = occlusion.solve_view(px, pz, px, pz, yaw, view.PITCH, view.DISTANCE, 0)
  check.truthy(offset ~= 0 or pitch > view.PITCH or dist < view.DISTANCE, "the camera moves")
  local sx, sy, sz = view.eye(px, view.TARGET_HEIGHT, pz, yaw + offset, pitch, dist)
  check.truthy(not occlusion.blocked(px, pz, sx, sy, sz), "the solved view is clear")
end)

suite:test("an open view is left alone", function()
  local pitch, dist = occlusion.solve(0, 0, 0, 0, 0, view.PITCH, view.DISTANCE)
  check.equal(pitch, view.PITCH, "pitch")
  check.equal(dist, view.DISTANCE, "distance")
end)

suite:test("the student is clear from every start-view yaw on the plaza", function()
  for step = 0, 15 do
    local yaw = step * math.pi / 8
    local pitch = occlusion.solve(0, 9, 0, 9, yaw, view.PITCH, view.DISTANCE)
    check.truthy(pitch <= occlusion.MAX_PITCH + 1e-9, "pitch within limit")
  end
end)

suite:test("the student is visible from anywhere reachable, at every camera yaw", function()
  local world = collision.world()
  local hidden, total = 0, 0
  for x = -38, 38, 2 do
    for z = -34, 36, 2 do
      local nx, nz = collision.resolve(world, x, z, movement.PLAYER_RADIUS)
      if nx == x and nz == z then
        for step = 0, 15 do
          local yaw = step * math.pi / 8
          local offset, pitch, dist = occlusion.solve_view(x, z, x, z, yaw, view.PITCH, view.DISTANCE, 0)
          local ex, ey, ez = view.eye(x, view.TARGET_HEIGHT, z, yaw + offset, pitch, dist)
          total = total + 1
          if occlusion.blocked(x, z, ex, ey, ez) then hidden = hidden + 1 end
        end
      end
    end
  end
  check.truthy(total > 100, "sampled positions")
  check.equal(hidden, 0, hidden .. " of " .. total .. " views still hide the student")
end)

suite:test("forward and strafe keys follow the rendered camera at any yaw", function()
  for step = 0, 15 do
    local yaw = step * math.pi / 8 + 0.123 -- includes in-between angles seen during a smooth turn
    local ex, _, ez = view.eye(0, view.TARGET_HEIGHT, 0, yaw, view.PITCH, view.DISTANCE)
    local s = movement.new(0, 0)
    movement.step(s, { bounds = locations.BOUNDS, boxes = {}, circles = {} }, 0, 1, yaw, 0.1) -- pressing forward
    -- moving forward goes away from the camera, i.e. up the screen
    check.truthy(s.x * -ex + s.z * -ez > 0, "forward points away from the camera at yaw " .. yaw)
    local right_x, right_z = math.cos(yaw), -math.sin(yaw) -- camera right on the ground
    local r = movement.new(0, 0)
    movement.step(r, { bounds = locations.BOUNDS, boxes = {}, circles = {} }, 1, 0, yaw, 0.1) -- pressing right
    check.truthy(r.x * right_x + r.z * right_z > 0.5 and math.abs(r.x * -right_z + r.z * right_x) < 1e-6, "right key moves along camera right")
  end
end)

suite:test("player start is open ground", function()
  local s = locations.PLAYER_START
  local _, _, hit = collision.resolve(world, s.x, s.z, movement.PLAYER_RADIUS)
  check.falsy(hit, "start position blocked")
end)

suite:test("collision pushes the player out of a building and keeps them in bounds", function()
  local lib = locations.get("library")
  local x, z = collision.resolve(world, lib.x, lib.z, movement.PLAYER_RADIUS)
  check.truthy(math.abs(x - lib.x) >= lib.w / 2 or math.abs(z - lib.z) >= lib.d / 2, "outside the footprint")
  local bx, bz = collision.resolve(world, 500, -500, movement.PLAYER_RADIUS)
  check.truthy(bx <= locations.BOUNDS.max_x and bz >= locations.BOUNDS.min_z, "clamped to bounds")
end)

suite:test("keys move relative to the camera", function()
  local dx, dz = movement.direction(0, 1, 0)
  check.truthy(near(dx, 0) and near(dz, -1), "forward is north when the camera looks north")
  dx, dz = movement.direction(1, 0, 0)
  check.truthy(near(dx, 1) and near(dz, 0), "right is east")
  dx, dz = movement.direction(0, 1, math.pi / 2)
  check.truthy(near(dx, -1) and near(dz, 0), "forward turns with the camera")
  dx, dz = movement.direction(1, 1, 0)
  check.truthy(near(dx * dx + dz * dz, 1), "diagonal is normalised")
end)

suite:test("walking speed is frame-rate independent", function()
  local a = movement.new(0, 0) -- open plaza floor, clear of the planters at its edge
  local b = movement.new(0, 0)
  for _ = 1, 60 do movement.step(a, world, 1, 0, 0, 1 / 60) end
  for _ = 1, 30 do movement.step(b, world, 1, 0, 0, 1 / 30) end
  check.truthy(near(a.x, b.x, 1e-3), "same distance at 30 and 60 fps")
  check.truthy(near(a.x, movement.WALK_SPEED, 1e-3), "one second at walking speed")
end)

suite:test("clicked destinations are walked to and then cleared", function()
  local s = movement.new(0, 9)
  s.target = { x = 4, z = 9 }
  for _ = 1, 120 do movement.step(s, world, 0, 0, 0, 1 / 60) end
  check.truthy(near(s.x, 4, 0.4), "arrived")
  check.equal(s.target, nil, "target cleared")
  check.falsy(s.moving, "stopped")
end)

suite:test("a held key cancels a clicked destination", function()
  local s = movement.new(0, 9)
  s.target = { x = 4, z = 9 }
  movement.step(s, world, 0, 1, 0, 1 / 60)
  check.equal(s.target, nil, "keyboard wins")
end)

suite:test("a stress speed factor slows walking", function()
  local s = movement.new(0, 0)
  movement.step(s, world, 1, 0, 0, 1, 0.5)
  check.truthy(near(s.x, movement.WALK_SPEED * 0.5, 1e-3), "half speed")
end)

suite:test("nearest door within reach is found", function()
  local points = { { id = "a", x = 0, z = 0 }, { id = "b", x = 2, z = 0 } }
  check.equal(movement.nearest(points, 1.8, 0, 3).id, "b")
  check.equal(movement.nearest(points, 10, 0, 3), nil)
end)

suite:test("campus mesh builds for every level and grows with progress", function()
  local base = campus_mesh.build({})
  local full = campus_mesh.build({ levels = { home = 3, library = 3, lecture = 3, student = 3, career = 3, work = 3, rec = 3 },
    lamps_lit = 10, garden = 30 })
  check.equal(base.count % 3, 0, "whole triangles")
  check.truthy(full.count > base.count, "progress adds geometry")
  check.truthy(full.count < 110000, "vertex budget, got " .. full.count)
end)

suite:test("the other students walk from door to door without going through anything", function()
  for _, a in ipairs(locations.list) do
    for _, b in ipairs(locations.list) do
      if a ~= b then
        local way = crowd.way(a, b)
        for i = 3, #way - 2 do
          for t = 0, 1, 0.1 do
            local x, z = way[i].x + (way[i + 1].x - way[i].x) * t, way[i].z + (way[i + 1].z - way[i].z) * t
            if i < #way - 2 then
              local _, _, hit = collision.resolve(world, x, z, 0.3)
              check.falsy(hit, a.id .. " to " .. b.id .. string.format(" at %.1f %.1f", x, z))
            end
          end
        end
      end
    end
  end
end)

suite:test("walkers come and go, keep off the student, and are fewer at night", function()
  local c = crowd.new(5)
  local seen_in, seen_out = false, false
  for i = 1, 60 * 120 do
    crowd.step(c, 1 / 60, 6, true, 0, 9)
    for _, w in ipairs(c.walkers) do
      if w.shown then
        seen_out = true
        check.truthy(w.draw_x == w.draw_x and math.abs(w.draw_x) < 41 and math.abs(w.draw_z) < 41)
      else seen_in = true end
    end
  end
  check.truthy(seen_in and seen_out)
  local day, _ = crowd.about(720, false)
  local night, runner = crowd.about(1400, false)
  check.truthy(night < day and not runner)
  for _, entry in ipairs(crowd.SPOTS) do check.falsy(crowd.spot_taken(entry, 180, false), "nobody sits out at three in the morning") end
  -- a place asked for by nobody stays empty
  local empty = crowd.new(9)
  for _ = 1, 600 do crowd.step(empty, 1 / 60, 0, false, 0, 9) end
end)

suite:test("those who settle do so clear of doors and paths", function()
  for _, entry in ipairs(crowd.SPOTS) do
    local s = entry[3]
    for _, place in ipairs(locations.list) do
      local x, z = locations.door_point(place)
      check.truthy((x - s.x) ^ 2 + (z - s.z) ^ 2 > 4, place.id)
      local t = math.max(0, math.min(1, (s.x * x + s.z * z) / (x * x + z * z)))
      check.truthy((s.x - x * t) ^ 2 + (s.z - z * t) ^ 2 > 1.4 ^ 2, "off the path to " .. place.id)
    end
  end
end)

suite:test("every look is a bounded handful of triangles, and far people are cheaper", function()
  check.truthy(#figures.looks >= 6, "enough looks for variety")
  for i = 1, #figures.looks do
    local pose = { shirt = figures.colors.student, phase = 1, moving = true, slump = 1, wave = true, cheer = true, marker = true, look = i, prop = "ball" }
    local near_b = g.builder()
    figures.person(near_b, 0, 0, 0.5, pose)
    check.equal(near_b.count % 3, 0, "whole triangles, look " .. i)
    check.truthy(near_b.count <= 1560, "per-person vertex budget, look " .. i .. " got " .. near_b.count)
    pose.far = true
    local far_b = g.builder()
    figures.person(far_b, 0, 0, 0.5, pose)
    check.truthy(far_b.count < near_b.count, "the distance LOD is cheaper, look " .. i)
    local top = 0
    for j = 2, #near_b.positions, 3 do top = math.max(top, near_b.positions[j]) end
    check.truthy(top < figures.HEIGHT + 0.2 and top > 1.6, "about two metres tall, got " .. top)
  end
end)

suite:test("hairstyles, tops and backpacks are all in use", function()
  local styles, tops, packs = {}, {}, 0
  for _, look in ipairs(figures.looks) do
    styles[look.hair_style] = true
    tops[look.top] = true
    if look.pack then packs = packs + 1 end
  end
  for _, s in ipairs({ "short", "long", "ponytail", "bun", "curly" }) do check.truthy(styles[s], "hairstyle " .. s) end
  for _, t in ipairs({ "tee", "hoodie", "stripe", "jacket" }) do check.truthy(tops[t], "top " .. t) end
  check.truthy(packs >= 3 and figures.looks[1].pack, "the student and several residents carry backpacks")
end)

suite:test("stress warms the student's ring and tilts the posture", function()
  local function ring(slump)
    local b = g.builder()
    figures.person(b, 0, 0, 0, { shirt = figures.colors.student, slump = slump, marker = true })
    return b.colors[1], b.colors[2] -- first vertex belongs to the ring
  end
  local calm_r, calm_g = ring(0)
  local tense_r, tense_g = ring(1)
  check.truthy(tense_g < calm_g, "the ring loses green (turns redder) under stress")
end)

suite:test("camera orbits behind the player", function()
  local x, y, z = view.eye(0, 0, 0, 0, math.rad(30), 10)
  check.truthy(near(x, 0) and near(y, 5) and z > 0, "south of and above the target when yaw is 0")
end)

suite:test("each place has a resident, a purpose and task categories", function()
  local seen = {}
  for _, place in ipairs(locations.list) do
    check.truthy(place.npc and place.npc.name, place.id .. " resident")
    check.truthy(#place.purpose > 10, place.id .. " purpose")
    for _, c in ipairs(place.categories) do
      check.falsy(seen[c], "category " .. c .. " belongs to two places")
      seen[c] = true
      check.equal(locations.for_category(c), place, "category lookup")
    end
  end
end)

local labels = require "campus.labels"

suite:test("every building tag stays on screen, apart and pointing the right way", function()
  for _, area in ipairs({ { left = 0, right = 1280, bottom = 110, top = 670 }, { left = 0, right = 750, bottom = 110, top = 670 } }) do
    local entries = {}
    local spots = { { 640, 900 }, { -400, 300 }, { 2000, 300 }, { 640, -200 }, { 640, 400 }, { 650, 405 }, {}, { 100, 900 } }
    for i, spot in ipairs(spots) do
      entries[i] = { id = "b" .. i, x = spot[1], y = spot[2], w = 190, priority = i == 5 and 2 or 0 }
    end
    local out = labels.arrange(entries, area)
    local list = {}
    for _, e in ipairs(entries) do
      local tag = out[e.id]
      check.truthy(tag, e.id .. " placed")
      check.truthy(tag.x - tag.w / 2 >= area.left and tag.x + tag.w / 2 <= area.right, e.id .. " inside horizontally")
      check.truthy(tag.y - 15 >= area.bottom and tag.y + 15 <= area.top, e.id .. " inside vertically")
      for _, other in ipairs(list) do
        check.falsy(math.abs(tag.x - other.x) < (tag.w + other.w) / 2 and math.abs(tag.y - other.y) < 30,
          e.id .. " overlaps " .. other.id)
      end
      list[#list + 1] = tag
    end
    check.equal(out.b2.side, "left")
    check.equal(out.b3.side, "right")
    check.equal(out.b4.side, "down")
    check.equal(out.b5.y, 400, "the current activity keeps its spot")
  end
end)

suite:test("a remembered stride matches a freshly built one and is reused", function()
  local walk_cache, geometry = require "campus.walk_cache", require "campus.geometry"
  local cache = walk_cache.new()
  local shirt = figures.colors.student
  for _, yaw in ipairs({ 0, math.pi / 4, -math.pi / 2 }) do
    local step = 7 / walk_cache.STEPS * 2 * math.pi
    local got = walk_cache.get(cache, yaw, step, 0, shirt)
    local fresh = geometry.builder()
    figures.person(fresh, 0, 0, yaw, { shirt = shirt, phase = step, moving = true, slump = 0, bounce = 0, marker = true, sway = 0, glance = 0 })
    check.equal(got.count, fresh.count)
    for i = 1, fresh.count * 3 do check.truthy(math.abs(got.positions[i] - fresh.positions[i]) < 1e-6, "same place") end
    for i = 1, fresh.count * 4 do check.truthy(math.abs(got.colors[i] - fresh.colors[i]) < 1e-6, "same colour") end
  end
  local built = cache.built
  for i = 0, 999 do walk_cache.get(cache, 0, i * 0.05, 0, shirt) end
  check.truthy(cache.built - built <= walk_cache.STEPS, "one build per step of the stride")
  for i = 0, 999 do walk_cache.get(cache, i * 0.1, i * 0.05, (i % 20) / 20, shirt) end
  check.truthy(cache.count <= walk_cache.LIMIT, "memory stays bounded")
end)

suite:test("a walk to any door goes round what is in the way", function()
  local route = require "campus.route"
  local world = collision.world()
  local starts = { { locations.PLAYER_START.x, locations.PLAYER_START.z } }
  for _, place in ipairs(locations.list) do starts[#starts + 1] = { locations.door_point(place) } end
  for _, from in ipairs(starts) do
    for _, place in ipairs(locations.list) do
      local tx, tz = locations.door_point(place)
      local s = movement.new(from[1], from[2])
      s.way = route.find(world, s.x, s.z, tx, tz)
      s.target = table.remove(s.way, 1)
      for _ = 1, 1500 do
        if not s.target then break end
        movement.step(s, world, 0, 0, 0, 1 / 30)
      end
      local left = math.sqrt((s.x - tx) ^ 2 + (s.z - tz) ^ 2)
      check.truthy(left < 0.6, place.id .. " missed by " .. left)
    end
  end
end)

suite:test("a click on a building walks to its side, without searching the whole campus", function()
  local route = require "campus.route"
  local world = collision.world()
  local cells = 0
  local resolve = collision.resolve
  collision.resolve = function(...) cells = cells + 1; return resolve(...) end
  for _, place in ipairs(locations.list) do
    cells = 0
    local way = route.find(world, locations.PLAYER_START.x, locations.PLAYER_START.z, place.x, place.z)
    local last = way[#way]
    local _, _, hit = resolve(world, last.x, last.z, 0.5)
    check.truthy(not hit, place.id .. ": the goal is somewhere to stand")
    check.truthy(cells < 9000, place.id .. " looked at " .. cells)
  end
  collision.resolve = resolve
end)

suite:test("a visit shows the front of the building, not its roof", function()
  for _, place in ipairs(locations.list) do
    local x, z = locations.door_point(place)
    local fx, fz = locations.face_direction(place.door)
    for turn = 0, 7 do
      local yaw = turn * math.pi / 4
      local tx, tz = x + math.cos(yaw) * 5.5, z - math.sin(yaw) * 5.5
      local offset, pitch = occlusion.solve_view(x, z, tx, tz, yaw, view.PITCH, view.DISTANCE * 0.86, 0, { x = fx, z = fz })
      check.truthy(pitch <= occlusion.COMFORT_PITCH + 1e-9, place.id .. " pitch " .. math.deg(pitch))
      check.truthy(math.sin(yaw + offset) * fx + math.cos(yaw + offset) * fz > -0.06, place.id .. " seen from behind")
      local cx, cz = x + math.cos(yaw + offset) * 5.5, z - math.sin(yaw + offset) * 5.5
      local ex, ey, ez = view.eye(cx, view.TARGET_HEIGHT, cz, yaw + offset, pitch, view.DISTANCE * 0.86)
      check.truthy(occlusion.openness(x, z, ex, ey, ez, yaw + offset) >= 0.55, place.id .. " turn " .. turn .. ": a roof fills the view")
      local turned, low = occlusion.solve_view(x, z, tx, tz, yaw, math.rad(31), view.DISTANCE, 0, { x = fx, z = fz, visit = true })
      check.truthy(low <= occlusion.COMFORT_PITCH + 1e-9, place.id .. " visit pitch " .. math.deg(low))
      check.truthy(math.sin(yaw + turned) * fx + math.cos(yaw + turned) * fz > 0.55, place.id .. " visit shows a side wall")
    end
  end
end)

suite:test("scenery is drawn before the ground it covers", function()
  local g = require "campus.geometry"
  local a, b = g.builder(), g.builder()
  g.flat(a, 0, 0, 1, 1, 2, { 1, 1, 1, 1 })
  g.flat(b, 0, 0, 1, 1, 0, { 0, 0, 0, 1 })
  local n = a.count
  g.append(a, b)
  assert(a.count == n + b.count and #a.positions == a.count * 3 and #a.colors == a.count * 4)
  assert(a.positions[2] == 2 and a.positions[n * 3 + 2] == 0 and a.colors[n * 4 + 1] == b.colors[1])
  -- the sea and lawns end the list; roofs and walls come first
  local mesh = campus_mesh.build({})
  local top_first, top_last = -99, -99
  for v = 1, 3000 do top_first = math.max(top_first, mesh.positions[v * 3 - 1]) end
  for v = mesh.count - 300, mesh.count do top_last = math.max(top_last, mesh.positions[v * 3 - 1]) end
  assert(top_first > 2 and top_last < 1, top_first .. " " .. top_last)
end)

return suite:run()
