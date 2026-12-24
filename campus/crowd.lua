-- The other students: people walking between buildings, sitting on benches and
-- the lawn, talking in a group, out for a run. Scenery only: they have no names
-- or labels, block nothing, use no game time, and nothing depends on them. How
-- many are about follows the time of day. Pure Lua; campus/crowd.script draws
-- them.
local locations = require "campus.locations"

local M = {}

M.SIZE = 16            -- people kept ready
M.WALKERS = 7          -- of which these walk (the last one runs)
M.FRAMES = 14          -- poses per stride
local WALK, RUN = 2.1, 3.9 -- metres per second
local STRIDE, RUN_STRIDE = 4.3, 3.2 -- walk-cycle radians per metre
local RING = 6.4       -- way round the plaza, clear of the board and planters
local KEEP_RIGHT, GIVE_WAY = 0.55, 1.35 -- metres beside the middle of the path
local NEAR = 2.2       -- closer than this to the student they step further aside

-- { look, shirt }: a person always looks the same.
M.PEOPLE = {
  { 3, { 0.90, 0.62, 0.30, 1 } }, { 5, { 0.36, 0.60, 0.72, 1 } }, { 8, { 0.62, 0.44, 0.68, 1 } }, { 2, { 0.30, 0.55, 0.45, 1 } },
  { 9, { 0.88, 0.80, 0.62, 1 } }, { 7, { 0.78, 0.40, 0.38, 1 } }, { 4, { 0.92, 0.46, 0.34, 1 } }, { 6, { 0.44, 0.56, 0.80, 1 } },
  { 8, { 0.30, 0.52, 0.60, 1 } }, { 5, { 0.86, 0.52, 0.56, 1 } }, { 2, { 0.56, 0.62, 0.36, 1 } }, { 9, { 0.42, 0.42, 0.62, 1 } },
  { 3, { 0.46, 0.70, 0.60, 1 } }, { 6, { 0.86, 0.66, 0.40, 1 } }, { 7, { 0.40, 0.48, 0.44, 1 } }, { 5, { 0.72, 0.56, 0.78, 1 } },
}

local function seat(bench, side, pose)
  local p = locations.benches[bench]
  local c, s = math.cos(p.yaw), math.sin(p.yaw)
  return { x = p.x + c * side, z = p.z - s * side, yaw = p.yaw, pose = pose }
end

local function friend(i)
  local a = i / 3 * 2 * math.pi
  return { x = 13.6 + math.sin(a) * 0.85, z = -8.0 + math.cos(a) * 0.85, yaw = a + math.pi, pose = "talk", group = i }
end

-- Where people settle, and between which hours: { from, to, spot }.
M.SPOTS = {
  { 8, 18, seat(1, 0.45, "sit_read") }, { 11, 20, seat(4, -0.4, "sit_phone") }, { 10, 17, seat(6, 0, "sit_read") },
  -- three friends in a ring on the lawn before the student centre
  { 9.5, 21, friend(1) }, { 9.5, 21, friend(2) }, { 11, 19, friend(3) },
  { 11.5, 18.5, { x = -7.6, z = 17.6, yaw = 2.6, pose = "lawn" } },
  { 8, 21.5, { x = 20.65, z = 24.6, yaw = math.pi / 2, pose = "cafe" } }, { 11, 21.5, { x = 22.55, z = 24.6, yaw = -math.pi / 2, pose = "cafe" } },
}

-- How many of the walkers are out, and whether the runner is.
function M.about(minute, weekend)
  local h = minute / 60
  local n = h < 7 and 1 or h < 8 and 3 or h < 18 and 6 or h < 21 and 4 or h < 23 and 2 or 1
  if weekend then n = math.min(n, 4) end
  return n, (h >= 6.5 and h < 9.5) or (h >= 16 and h < 20) or (weekend and h >= 9 and h < 13)
end

function M.spot_taken(entry, minute, weekend)
  local h = minute / 60
  return h >= entry[1] + (weekend and 1 or 0) and h < entry[2]
end

-- A small repeatable random sequence, apart from the game's own.
function M.random(state)
  state.seed = (state.seed * 16807) % 2147483647
  return state.seed / 2147483647
end

-- From one doorway to another: out of the door, along its path, round the
-- plaza the shorter way, along the other path and in.
function M.way(from, to)
  local pts = {}
  local function add(x, z) pts[#pts + 1] = { x = x, z = z } end
  local function door(p)
    local fx, fz = locations.face_direction(p.door)
    return p.x + fx * ((fx ~= 0 and p.w or 0) / 2 - 0.4), p.z + fz * ((fz ~= 0 and p.d or 0) / 2 - 0.4)
  end
  local ax, az = locations.door_point(from)
  local bx, bz = locations.door_point(to)
  local a, b = math.atan2(az, ax), math.atan2(bz, bx)
  local turn = (b - a + math.pi) % (2 * math.pi) - math.pi
  add(door(from)); add(ax, az)
  local n = math.max(1, math.ceil(math.abs(turn) / 0.35))
  for i = 0, n do add(math.cos(a + turn * i / n) * RING, math.sin(a + turn * i / n) * RING) end
  add(bx, bz); add(door(to))
  return pts
end

local function set_out(crowd, w)
  local list = locations.list
  local from = w.to or list[math.floor(M.random(crowd) * #list) + 1]
  local k = math.floor(M.random(crowd) * (#list - 1)) + 1
  local to = list[k]
  if to == from then to = list[#list] end
  w.to, w.way, w.leg, w.wait = to, M.way(from, to), 2, nil
  w.x, w.z = w.way[1].x, w.way[1].z
  w.yaw = math.atan2(w.way[2].x - w.x, w.way[2].z - w.z)
  w.side = KEEP_RIGHT
end

function M.new(seed)
  local crowd = { seed = seed or 12345, walkers = {} }
  for i = 1, M.WALKERS do
    local w = { runs = i == M.WALKERS, phase = i * 1.3, x = 0, z = 0, yaw = 0, side = KEEP_RIGHT }
    set_out(crowd, w)
    -- already on their way when the campus is first seen
    w.head = 4 + M.random(crowd) * 22
    crowd.walkers[i] = w
  end
  return crowd
end

local function advance(w, step)
  while step > 0 do
    local p = w.way[w.leg]
    if not p then return false end
    local dx, dz = p.x - w.x, p.z - w.z
    local d = math.sqrt(dx * dx + dz * dz)
    if d <= step then w.x, w.z, w.leg, step = p.x, p.z, w.leg + 1, step - d
    else
      w.x, w.z, step = w.x + dx / d * step, w.z + dz / d * step, 0
      w.goal = math.atan2(dx, dz)
    end
  end
  return true
end

-- Moves the first `count` walkers (and the runner) on by dt. Sets on each:
-- shown, draw_x, draw_z (beside the middle of the path), yaw, phase.
function M.step(crowd, dt, count, runner, px, pz)
  for _, w in ipairs(crowd.walkers) do
    local wanted
    if w.runs then wanted = runner else wanted = _ <= count end
    if w.wait then
      w.wait = w.wait - dt
      w.shown = false
      if w.wait <= 0 and wanted then set_out(crowd, w); w.shown = true end
    elseif w.shown == nil and not wanted then
      w.wait, w.shown = 0, false -- not out yet
    else
      w.shown = true
      if w.head then advance(w, w.head); w.head = nil end
      local step = (w.runs and RUN or WALK) * dt
      w.phase = w.phase + step * (w.runs and RUN_STRIDE or STRIDE)
      if not advance(w, step) then
        w.wait, w.shown = 2 + M.random(crowd) * 7, false -- gone in
      end
    end
    if w.shown then
      local turn = ((w.goal or w.yaw) - w.yaw + math.pi) % (2 * math.pi) - math.pi
      w.yaw = w.yaw + turn * math.min(1, 7 * dt)
      local rx, rz = -math.cos(w.yaw), math.sin(w.yaw) -- to their right
      local close = px and (w.x - px) ^ 2 + (w.z - pz) ^ 2 < NEAR * NEAR
      w.side = w.side + ((close and GIVE_WAY or KEEP_RIGHT) - w.side) * math.min(1, 5 * dt)
      w.draw_x, w.draw_z = w.x + rx * w.side, w.z + rz * w.side
    end
  end
end

-- The pose of someone settled: which one of the friends is speaking changes
-- every few seconds. Returns the pose name and its frame.
function M.settled_pose(spot, clock)
  if spot.pose ~= "talk" then return spot.pose, 0 end
  local turn = math.floor(clock / 3.7) % 3 + 1
  if turn ~= spot.group then return "listen", 0 end
  return "talk", math.floor(clock * 9) % M.TALK_FRAMES
end
M.TALK_FRAMES = 12

return M
