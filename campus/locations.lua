-- Single source of truth for the explorable campus: buildings, what each place
-- is for, where its door and resident are, and the colours that identify it.
-- World units are metres: x runs east, z runs south (towards the default camera)
-- and y is up. Geometry, collision, GUI labels and task categories all read
-- this table.
local M = {}

M.BOUNDS = { min_x = -40, max_x = 40, min_z = -36, max_z = 38 }
M.PLAYER_START = { x = 0, z = 9 }
M.PLAZA_RADIUS = 9

-- Colours follow the rehearsal world's palette (main/world.script).
M.colors = {
  grass = { 0.40, 0.69, 0.45, 1 }, grass_light = { 0.49, 0.75, 0.48, 1 },
  island_side = { 0.23, 0.50, 0.36, 1 }, path = { 0.80, 0.76, 0.66, 1 },
  plaza = { 0.86, 0.82, 0.72, 1 }, plaza_ring = { 0.70, 0.66, 0.58, 1 },
  trunk = { 0.37, 0.28, 0.22, 1 }, tree = { 0.12, 0.48, 0.32, 1 }, tree_light = { 0.22, 0.61, 0.36, 1 },
  wall = { 0.94, 0.89, 0.76, 1 }, wall_side = { 0.70, 0.72, 0.66, 1 },
  window = { 0.18, 0.39, 0.57, 1 }, window_lit = { 1.00, 0.86, 0.45, 1 },
  door = { 0.28, 0.22, 0.20, 1 }, water = { 0.36, 0.64, 0.86, 1 },
  lamp_post = { 0.25, 0.34, 0.40, 1 }, lamp_off = { 0.62, 0.66, 0.66, 1 }, lamp_on = { 1.00, 0.88, 0.50, 1 },
  flower = { 0.95, 0.52, 0.55, 1 }, flower_alt = { 0.98, 0.80, 0.35, 1 },
  board = { 0.09, 0.18, 0.29, 1 }, track = { 0.80, 0.45, 0.35, 1 },
}

-- door: the side of the building that faces the plaza ("+x", "-x", "+z", "-z").
-- categories: kinds of real tasks this place holds (see planner/tasks.lua).
M.list = {
  {
    id = "home", name = "Dorm", style = "dorm",
    purpose = "Home: call family, cook with Sam.",
    x = -27, z = 8, w = 10, d = 12, h = 7, door = "+x",
    surface = "brick",
    wall = { 0.95, 0.75, 0.60, 1 }, roof = { 0.93, 0.59, 0.39, 1 },
    categories = { "personal", "family" },
    npc = { name = "Sam", prop = "mug", role = "Your flatmate", greeting = "Morning! A call home or an early night counts too.", shirt = { 0.55, 0.40, 0.78, 1 } },
  },
  {
    id = "library", name = "Library", style = "library",
    purpose = "Essays, lab reports and revision. Get feedback on a draft.",
    x = -24, z = -15, w = 14, d = 10, h = 7, door = "+x",
    surface = "stone",
    wall = { 0.92, 0.92, 0.88, 1 }, roof = { 0.38, 0.65, 0.86, 1 },
    categories = { "assignment", "study" },
    npc = { name = "Ms Ortega", prop = "book", role = "Librarian", greeting = "Quiet desks are free. Break a big assignment into sessions you can actually finish.", shirt = { 0.25, 0.47, 0.70, 1 } },
  },
  {
    id = "lecture", name = "Lecture Hall", style = "hall",
    purpose = "Lectures, problem sets and office hours.",
    x = 0, z = -26, w = 16, d = 10, h = 9, door = "+z",
    surface = "brick",
    wall = { 0.80, 0.49, 0.42, 1 }, roof = { 0.70, 0.56, 0.76, 1 },
    categories = { "class", "deadline" },
    npc = { name = "Dr Rahman", prop = "folder", role = "Course tutor", greeting = "Lectures are fixed. Plan your problem sets around them.", shirt = { 0.45, 0.32, 0.55, 1 } },
  },
  {
    id = "student", name = "Student Centre", style = "centre",
    purpose = "Group projects, societies and friends.",
    x = 24, z = -15, w = 14, d = 11, h = 6, door = "-x",
    surface = "boards",
    wall = { 0.90, 0.72, 0.50, 1 }, roof = { 0.93, 0.74, 0.36, 1 },
    categories = { "club", "event" },
    npc = { name = "Priya", prop = "phone", role = "Club organiser", greeting = "Clubs and events are great. Keep them in the plan so they don't crowd out rest.", shirt = { 0.93, 0.55, 0.30, 1 } },
  },
  {
    id = "career", name = "Career Centre", style = "tower",
    purpose = "CV clinic, practice interviews, meeting employers.",
    x = 28, z = 9, w = 9, d = 9, h = 12, door = "-x",
    surface = "stone",
    wall = { 0.80, 0.89, 0.93, 1 }, roof = { 0.36, 0.66, 0.70, 1 },
    categories = { "career" },
    npc = { name = "Mr Okafor", prop = "folder", role = "Careers adviser", greeting = "One small application step this week beats a perfect plan next month.", shirt = { 0.20, 0.55, 0.55, 1 } },
  },
  {
    id = "work", name = "Campus Cafe", style = "cafe",
    purpose = "Coffee, company and cafe shifts.",
    x = 14, z = 27, w = 9, d = 8, h = 5, door = "-z",
    surface = "boards",
    wall = { 0.97, 0.94, 0.85, 1 }, roof = { 0.33, 0.68, 0.52, 1 },
    categories = { "work" },
    npc = { name = "Jordan", prop = "mug", role = "Shift manager", greeting = "Shifts are fixed commitments. Swap them through me rather than just skipping.", shirt = { 0.30, 0.62, 0.40, 1 } },
  },
  {
    id = "rec", name = "Recreation Centre", style = "dome",
    purpose = "Exercise and weekend five-a-side.",
    x = -14, z = 27, w = 11, d = 11, h = 5, door = "-z",
    surface = "stone",
    wall = { 0.90, 0.96, 0.95, 1 }, roof = { 0.42, 0.72, 0.80, 1 },
    categories = { "rest", "exercise" },
    npc = { name = "Coach Lee", prop = "ball", role = "Recreation staff", greeting = "Protected rest isn't time lost. Book it like any other commitment.", shirt = { 0.85, 0.30, 0.30, 1 } },
  },
}

-- The plaza's map board opens the original semester rehearsal.
M.board = { id = "board", name = "Atlas Board", x = 0, z = -4, w = 4.4, d = 0.8, door = "+z",
  purpose = "Your semester: create a student, plan, continue or review." }

local DOOR_CLEARANCE = 2.2
local NPC_OFFSET = 2.4

local FACE_DIRECTION = { ["+x"] = { 1, 0 }, ["-x"] = { -1, 0 }, ["+z"] = { 0, 1 }, ["-z"] = { 0, -1 } }

function M.face_direction(face)
  local d = FACE_DIRECTION[face]
  if not d then error("unknown face " .. tostring(face)) end
  return d[1], d[2]
end

-- Ground point just outside the door, where the player stands to enter.
function M.door_point(place)
  local dx, dz = M.face_direction(place.door)
  local half = (dx ~= 0) and place.w / 2 or place.d / 2
  return place.x + dx * (half + DOOR_CLEARANCE), place.z + dz * (half + DOOR_CLEARANCE)
end

-- Where the building's resident stands: beside the door, facing out.
function M.npc_point(place)
  local x, z = M.door_point(place)
  local dx, dz = M.face_direction(place.door)
  return x - dz * NPC_OFFSET, z + dx * NPC_OFFSET, math.atan2(dx, dz)
end

-- The building's picture sign stands on the other side of its door.
function M.sign_point(place)
  local x, z = M.door_point(place)
  local dx, dz = M.face_direction(place.door)
  return x + dz * (NPC_OFFSET + 0.5) - dx * 0.4, z - dx * (NPC_OFFSET + 0.5) - dz * 0.4
end

local by_id = {}
for _, place in ipairs(M.list) do by_id[place.id] = place end
by_id[M.board.id] = M.board

function M.get(id) return by_id[id] end

-- Place that holds a task category, or nil.
function M.for_category(category)
  for _, place in ipairs(M.list) do
    for _, c in ipairs(place.categories) do
      if c == category then return place end
    end
  end
  return nil
end

-- Trees ring the campus; positions are fixed so the layout is stable.
M.trees = {
  { -34, -28 }, { -20, -30 }, { 13, -33 }, { -13, -33 }, { 20, -30 }, { 34, -28 },
  { -36, -4 }, { 36, -4 }, { -35, 20 }, { 37, 22 }, { -33, 32 }, { 33, 32 },
  { -2, 33 }, { 4, 34 }, { -12, -3 }, { 12, -3 }, { 16, 14 }, { -16, 14 },
  { 22, 18 }, { -22, -2 }, { 24, -2 }, { 0, 20 },
}

-- Lamp posts along the main paths; weekly reviews light them one by one.
M.lamps = {
  { -11, 0 }, { 11, 0 }, { -12, -6 }, { 12, -6 }, { -4, -14 }, { 4, -14 },
  { -18, 2 }, { 18, 2 }, { -6, 16 }, { 6, 16 },
}

-- Benches on the lawns, facing the plaza (yaw turns the seat to face out of it).
M.benches = {}
for _, p in ipairs({ { -14.5, 1.4 }, { 14.5, 1.4 }, { -7.5, -13.5 }, { 7.5, -13.5 }, { -2.8, 13.8 }, { 2.8, 13.8 } }) do
  M.benches[#M.benches + 1] = { x = p[1], z = p[2], yaw = math.atan2(-p[1], -p[2]) }
end

-- Things that stand about on the lawns: each belongs to the building it is near
-- and helps to tell it from the others. `r` is the room it takes on the ground.
M.props = {
  { kind = "bikes", x = -20.2, z = 12.9, yaw = 0, r = 1.3, colors = { { 0.90, 0.40, 0.32, 1 }, { 0.30, 0.55, 0.80, 1 }, { 0.95, 0.76, 0.32, 1 } } },
  { kind = "bikes", x = -6.4, z = -19.2, yaw = math.pi / 2, r = 1.3, colors = { { 0.36, 0.66, 0.50, 1 }, { 0.88, 0.50, 0.62, 1 }, { 0.30, 0.38, 0.55, 1 } } },
  { kind = "book", x = -13.2, z = -20.6, yaw = 0.7, r = 1.5 },
  { kind = "parasol", x = 21.6, z = 24.6, r = 0.9 },
  { kind = "parasol", x = 22.0, z = 28.8, r = 0.9 },
  { kind = "parasol", x = 9.0, z = 20.4, r = 0.9 },
  { kind = "notices", x = 13.6, z = -20.4, yaw = -math.pi / 2, r = 0.9 },
  { kind = "arrow", x = 19.4, z = 14.4, yaw = -0.9, r = 0.7 },
}

-- Planters ring the plaza in the gaps between the paths. They are scenery that
-- also blocks movement (campus/collision.lua), placed by angle so the layout of
-- places, paths and doors is untouched. Wide gaps get two planters, so the
-- student's starting point on the south side is flanked rather than blocked.
M.PLANTER_RADIUS_FROM_CENTRE = M.PLAZA_RADIUS + 0.9
do
  local angles = {}
  for _, place in ipairs(M.list) do
    local x, z = M.door_point(place)
    angles[#angles + 1] = math.atan2(z, x)
  end
  table.sort(angles)
  M.planters = {}
  for i, a in ipairs(angles) do
    local b = angles[i % #angles + 1]
    if b <= a then b = b + math.pi * 2 end
    local gap = b - a
    local spots = gap > math.rad(60) and { a + gap * 0.28, a + gap * 0.72 } or { a + gap * 0.5 }
    for _, angle in ipairs(spots) do
      local r = M.PLANTER_RADIUS_FROM_CENTRE
      -- yaw makes the planter's long side run along the plaza's edge
      M.planters[#M.planters + 1] = { x = math.cos(angle) * r, z = math.sin(angle) * r, yaw = math.atan2(-math.sin(angle), math.cos(angle)) + math.pi / 2 }
    end
  end
end

return M
