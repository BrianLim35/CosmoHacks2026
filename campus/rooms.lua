-- The insides of the campus buildings: one cut-away room each, seen when the
-- player goes in or does something there. Pure Lua: geometry for the room and
-- the people already in it, where the player sits or stands for each kind of
-- activity, and a line about it. campus/room.script shows them, far away from
-- the campus itself.
local g = require "campus.geometry"
local figures = require "campus.figures"
local locations = require "campus.locations"

local M = {}

M.Z = 500 -- how far from the campus the rooms are
M.W, M.D, M.H = 13, 8, 4.4
local FLOOR = 0.1 -- the figures' feet stand a little above zero

local WOOD, WOOD_DARK = { 0.66, 0.46, 0.30, 1 }, { 0.45, 0.31, 0.21, 1 }
local WHITE, PAPER, METAL = { 0.95, 0.94, 0.90, 1 }, { 0.98, 0.97, 0.92, 1 }, { 0.45, 0.49, 0.53, 1 }
local GREEN, DARK = { 0.24, 0.55, 0.34, 1 }, { 0.16, 0.20, 0.27, 1 }
local BOOKS = { { 0.72, 0.30, 0.28, 1 }, { 0.26, 0.45, 0.66, 1 }, { 0.86, 0.68, 0.34, 1 }, { 0.32, 0.56, 0.42, 1 }, { 0.52, 0.38, 0.62, 1 }, { 0.90, 0.86, 0.76, 1 } }
local SHIRTS = { { 0.83, 0.42, 0.35, 1 }, { 0.36, 0.62, 0.52, 1 }, { 0.90, 0.72, 0.36, 1 }, { 0.48, 0.42, 0.70, 1 }, { 0.35, 0.55, 0.75, 1 }, { 0.80, 0.56, 0.68, 1 } }

local LEFT, RIGHT, TO_CAMERA, AWAY = -math.pi / 2, math.pi / 2, 0, math.pi

-- Furniture ------------------------------------------------------------------
local function table_at(b, x, z, w, d, colour, high)
  local top = high or 0.84
  g.box(b, x, top, z, w, 0.09, d, colour or WOOD)
  for _, sx in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
    g.block(b, x + sx * (w / 2 - 0.09), z + sz * (d / 2 - 0.09), 0.09, 0.09, FLOOR, top - 0.04, WOOD_DARK)
  end end
end
-- a chair whose sitter looks towards `yaw`
local function chair(b, x, z, yaw, colour)
  local dx, dz = math.sin(yaw), math.cos(yaw)
  g.block(b, x, z, 0.52, 0.52, 0.42, 0.5, colour or METAL)
  g.block(b, x, z, 0.12, 0.12, FLOOR, 0.42, DARK)
  g.box(b, x - dx * 0.29, 0.86, z - dz * 0.29, math.abs(dx) > 0.5 and 0.07 or 0.52, 0.62, math.abs(dx) > 0.5 and 0.52 or 0.07, colour or METAL)
end
local function person(b, x, z, yaw, look, shirt, pose)
  pose = pose or {}
  pose.look, pose.shirt = look, shirt or SHIRTS[look % #SHIRTS + 1]
  pose.phase = pose.phase or x * 1.7 + z
  figures.person(b, x, z, yaw, pose)
end
local function window(b, x, w, night, face)
  local glass = night and { 0.13, 0.19, 0.34, 1 } or { 0.66, 0.85, 0.95, 1 }
  if face == "side" then
    g.block(b, -M.W / 2 + 0.06, x, 0.12, w + 0.24, 1.4, 3.4, WHITE)
    g.block(b, -M.W / 2 + 0.10, x, 0.12, w, 1.52, 3.28, glass)
    g.block(b, -M.W / 2 + 0.14, x, 0.10, 0.08, 1.52, 3.28, WHITE)
  else
    g.block(b, x, -M.D / 2 + 0.06, w + 0.24, 0.12, 1.4, 3.4, WHITE)
    g.block(b, x, -M.D / 2 + 0.10, w, 0.12, 1.52, 3.28, glass)
    g.block(b, x, -M.D / 2 + 0.14, 0.08, 0.10, 1.52, 3.28, WHITE)
  end
end
local function shelf(b, x, w, levels, seed)
  local z, tall = -M.D / 2 + 0.3, levels * 0.62 + 0.12
  g.block(b, x, z, w, 0.5, FLOOR, tall, WOOD_DARK)
  for level = 0, levels - 1 do
    local at, i = x - w / 2 + 0.12, seed * 7 + level * 3
    while at < x + w / 2 - 0.2 do
      i = i + 1
      local thick, high = 0.10 + (i * 37 % 5) * 0.025, 0.34 + (i * 53 % 4) * 0.035
      if i * 29 % 9 > 0 then g.block(b, at + thick / 2, z + 0.12, thick - 0.015, 0.42, level * 0.62 + 0.2, level * 0.62 + 0.2 + high, BOOKS[i % #BOOKS + 1]) end
      at = at + thick
    end
  end
end
local function plant(b, x, z)
  g.prism(b, x, z, 0.26, FLOOR, 0.55, 8, { 0.78, 0.46, 0.34, 1 }, DARK)
  g.blob(b, x, 1.05, z, 0.48, 0.62, 0.48, 7, GREEN, { 0.36, 0.68, 0.42, 1 }, 3)
end
local function poster(b, x, y, w, h, colour, mark)
  g.box(b, x, y, -M.D / 2 + 0.08, w, h, 0.06, PAPER)
  g.box(b, x, y + h * 0.16, -M.D / 2 + 0.12, w * 0.8, h * 0.5, 0.05, colour)
  g.box(b, x, y - h * 0.3, -M.D / 2 + 0.12, w * 0.6, h * 0.07, 0.05, mark or DARK)
end
local function rug(b, x, z, rx, rz, colour, inner)
  g.disc(b, x, FLOOR + 0.012, z, rx, 22, colour, rz)
  g.disc(b, x, FLOOR + 0.022, z, rx * 0.8, 22, inner, rz * 0.8)
end
local function book(b, x, y, z, i) g.box(b, x, y, z, 0.34, 0.07, 0.25, BOOKS[i], { top = PAPER }) end
local function laptop(b, x, y, z, away) -- away: 1 when its lid is on the far side
  g.box(b, x, y, z, 0.42, 0.03, 0.30, METAL)
  g.box(b, x, y + 0.16, z + 0.15 * (away or -1), 0.42, 0.30, 0.03, DARK)
end

-- The rooms ------------------------------------------------------------------
-- floor, wall: colours; build(b, night): what is in it; spots: where the player
-- is for an activity of that kind ("in" is for just having walked in).
local ROOMS = {}

ROOMS.lecture = { floor = { 0.60, 0.44, 0.32, 1 }, wall = { 0.90, 0.84, 0.76, 1 },
  build = function(b, night)
    -- the board is on the left wall, so the listeners are seen from the side
    g.block(b, -M.W / 2 + 0.08, -0.6, 0.14, 4.6, 1.2, 3.5, WOOD_DARK)
    g.block(b, -M.W / 2 + 0.14, -0.6, 0.12, 4.3, 1.32, 3.38, { 0.15, 0.34, 0.29, 1 })
    for i, line in ipairs({ { -1.6, 1.5 }, { -1.2, 2.3 }, { -1.9, 0.9 }, { 0.9, 1.2 } }) do
      g.block(b, -M.W / 2 + 0.21, line[1], 0.04, line[2], 3.1 - i * 0.36, 3.15 - i * 0.36, PAPER)
    end
    g.block(b, -4.9, 1.0, 0.7, 0.9, FLOOR, 1.15, WOOD_DARK, WOOD)
    book(b, -4.9, 1.2, 1.0, 2)
    window(b, 0.4, 2, night); window(b, 3.9, 2, night)
    for row = 0, 2 do
      local x = -1.6 + row * 2.5
      for i, z in ipairs({ -2.6, -0.8, 1.0 }) do
        table_at(b, x - 0.72, z, 0.55, 1.5)
        chair(b, x, z, LEFT, { 0.36, 0.42, 0.55, 1 })
        book(b, x - 0.72, 0.91, z, (row * 3 + i) % #BOOKS + 1)
        if not (row == 1 and i == 3) and (row + i) % 4 ~= 0 then
          person(b, x, z, LEFT, 2 + (row * 3 + i) % 7, nil, { sit = "seat", act = i == 2 and "read" or nil, glance = (i - 2) * 0.25 })
        end
      end
    end
  end,
  host = { x = -4.7, z = -1.1, yaw = RIGHT, act = "talk", prop = "folder" },
  spots = { ["in"] = { x = -3.4, z = 1.4, yaw = 0.5 }, office_hour = { x = -3.4, z = -0.9, yaw = LEFT, act = "talk", prop = "folder" }, attend = { x = 0.9, z = 1.0, yaw = LEFT, sit = "seat", act = "read", prop = "book" } },
}

ROOMS.library = { floor = { 0.42, 0.50, 0.55, 1 }, wall = { 0.86, 0.87, 0.82, 1 },
  build = function(b, night)
    shelf(b, -4.6, 3.2, 6, 1); shelf(b, -1.1, 3.2, 6, 2); shelf(b, 4.8, 2.8, 6, 3)
    window(b, 2.0, 1.8, night)
    window(b, -0.4, 2.2, night, "side")
    rug(b, 0, 0.9, 5.4, 2.5, { 0.30, 0.42, 0.56, 1 }, { 0.36, 0.50, 0.64, 1 })
    for i, x in ipairs({ -3.4, 0.2, 3.8 }) do
      chair(b, x, 0.2, TO_CAMERA, WOOD_DARK)
      table_at(b, x, 1.05, 2.3, 0.95)
      g.block(b, x - 0.9, 0.95, 0.07, 0.07, 0.88, 1.28, METAL)
      g.prism(b, x - 0.9, 0.95, 0.2, 1.26, 1.44, 8, { 0.30, 0.60, 0.45, 1 })
      book(b, x + 0.75, 0.92, 0.95, i); book(b, x + 0.78, 0.99, 0.97, i + 2)
    end
    person(b, -3.4, 0.2, TO_CAMERA, 4, nil, { sit = "seat", act = "read", prop = "book" })
    person(b, 3.8, 0.2, TO_CAMERA, 6, nil, { sit = "seat", glance = 0.3 })
    laptop(b, 3.8, 0.9, 1.05, 1)
  end,
  host = { x = -5.2, z = -2.3, yaw = 0.5, prop = "book" },
  spots = { ["in"] = { x = -1.6, z = 1.5, yaw = 0.4 }, work = { x = 0.2, z = 0.2, yaw = TO_CAMERA, sit = "seat", act = "read", prop = "book" } },
}

ROOMS.home = { floor = { 0.70, 0.55, 0.40, 1 }, wall = { 0.80, 0.86, 0.90, 1 },
  build = function(b, night)
    -- bed along the left wall, desk under the window
    g.block(b, -4.9, -1.2, 2.2, 4.2, FLOOR, 0.45, WOOD_DARK)
    g.block(b, -4.9, -1.2, 2.1, 4.1, 0.45, 0.68, WHITE)
    g.block(b, -4.88, -0.5, 2.16, 2.7, 0.52, 0.74, { 0.42, 0.50, 0.75, 1 })
    g.block(b, -4.9, -2.8, 1.5, 0.7, 0.68, 0.9, PAPER)
    g.block(b, -4.9, -3.35, 2.2, 0.12, FLOOR, 1.35, WOOD_DARK)
    window(b, 0.4, 2.6, night)
    poster(b, -2.6, 2.6, 1.1, 1.5, { 0.93, 0.62, 0.35, 1 }); poster(b, -4.2, 2.9, 0.9, 1.1, { 0.45, 0.68, 0.60, 1 })
    rug(b, -0.8, 1.6, 2.4, 1.5, { 0.88, 0.62, 0.42, 1 }, { 0.95, 0.80, 0.58, 1 })
    chair(b, 1.2, -1.4, TO_CAMERA, { 0.36, 0.42, 0.55, 1 })
    table_at(b, 1.2, -0.5, 2.4, 1.0)
    laptop(b, 1.0, 0.9, -0.42, 1); book(b, 1.95, 0.92, -0.5, 3); book(b, 1.95, 0.99, -0.48, 1)
    g.block(b, 0.3, -0.6, 0.07, 0.07, 0.88, 1.3, METAL); g.prism(b, 0.3, -0.6, 0.18, 1.28, 1.46, 8, { 0.96, 0.78, 0.40, 1 })
    -- the kitchen corner Sam cooks in
    g.block(b, 5.0, -3.3, 2.8, 1.2, FLOOR, 1.05, { 0.60, 0.70, 0.66, 1 }, WOOD)
    g.prism(b, 4.6, -3.2, 0.26, 1.05, 1.32, 9, METAL, DARK)
    g.block(b, 5.0, -3.75, 2.8, 0.45, 2.3, 3.1, { 0.60, 0.70, 0.66, 1 })
    plant(b, 3.0, -3.3)
  end,
  host = { x = 4.2, z = -1.9, yaw = LEFT + 1.0, prop = "mug", act = "drink" },
  spots = { ["in"] = { x = -1.4, z = 1.3, yaw = 0.4 }, work = { x = 1.2, z = -1.4, yaw = TO_CAMERA, sit = "seat", act = "read", prop = "book" },
    cook = { x = 3.0, z = -1.9, yaw = RIGHT - 0.5, act = "talk" },
    rest = { x = -3.75, z = 0.1, yaw = RIGHT, sit = "seat", act = "drink", prop = "mug", lift = 0.1 } },
}

ROOMS.student = { floor = { 0.72, 0.60, 0.46, 1 }, wall = { 0.96, 0.84, 0.66, 1 },
  build = function(b, night)
    window(b, -4.4, 2.2, night); window(b, 4.4, 2.2, night)
    poster(b, -1.8, 2.7, 1.2, 1.5, { 0.55, 0.40, 0.72, 1 }); poster(b, 0, 2.6, 1.3, 1.7, { 0.90, 0.45, 0.38, 1 }); poster(b, 1.8, 2.8, 1.1, 1.3, { 0.30, 0.58, 0.70, 1 })
    g.block(b, -4.9, -2.6, 2.4, 1.0, FLOOR, 0.55, { 0.80, 0.42, 0.38, 1 }); g.block(b, -4.9, -3.2, 2.4, 0.4, 0.55, 1.15, { 0.72, 0.36, 0.33, 1 })
    g.block(b, 4.9, -2.6, 2.4, 1.0, FLOOR, 0.55, { 0.36, 0.60, 0.62, 1 }); g.block(b, 4.9, -3.2, 2.4, 0.4, 0.55, 1.15, { 0.30, 0.52, 0.54, 1 })
    person(b, 5.2, -2.4, TO_CAMERA, 7, nil, { sit = "seat", prop = "phone" })
    rug(b, 0, 0.5, 4.4, 2.6, { 0.42, 0.56, 0.74, 1 }, { 0.54, 0.66, 0.82, 1 })
    chair(b, -0.8, -0.75, TO_CAMERA); chair(b, 1.0, -0.75, TO_CAMERA)
    chair(b, -2.35, 0.5, RIGHT); chair(b, 2.45, 0.5, LEFT)
    table_at(b, 0.05, 0.5, 3.6, 1.5)
    person(b, 1.0, -0.75, TO_CAMERA, 5, nil, { sit = "seat", act = "talk", glance = -0.5 })
    person(b, -2.35, 0.5, RIGHT, 3, nil, { sit = "seat", glance = 0.3 })
    person(b, 2.45, 0.5, LEFT, 8, nil, { sit = "seat", prop = "phone" })
    g.box(b, 0.1, 0.9, 0.5, 1.2, 0.02, 0.8, PAPER)
    for i = 0, 3 do g.box(b, -0.3 + i * 0.27, 0.92, 0.35 + (i % 2) * 0.3, 0.2, 0.02, 0.2, BOOKS[i + 1]) end
    laptop(b, -1.2, 0.9, 0.35, 1)
  end,
  host = { x = 2.9, z = -1.6, yaw = LEFT + 1.1, act = "talk" },
  spots = { ["in"] = { x = -4.0, z = 1.4, yaw = 0.7 }, work = { x = -0.8, z = -0.75, yaw = TO_CAMERA, sit = "seat", act = "talk" } },
}

ROOMS.work = { floor = { 0.50, 0.40, 0.34, 1 }, wall = { 0.62, 0.78, 0.68, 1 },
  build = function(b, night)
    window(b, 4.6, 2.4, night)
    g.block(b, -1.4, -3.9, 4.6, 0.12, 2.3, 3.7, DARK) -- the menu
    for i = 0, 5 do g.block(b, -2.9 + (i % 3) * 1.5, -3.82, 1.0, 0.05, 3.25 - math.floor(i / 3) * 0.5, 3.33 - math.floor(i / 3) * 0.5, PAPER) end
    g.block(b, -1.4, -3.5, 5.4, 0.8, FLOOR, 1.05, WOOD_DARK, WOOD)
    g.block(b, -3.2, -3.5, 1.0, 0.6, 1.05, 1.75, METAL) -- the machine
    for i = 0, 4 do g.prism(b, -1.9 + i * 0.4, -3.5, 0.1, 1.05, 1.24, 7, PAPER) end
    g.block(b, -1.4, -0.4, 6.2, 0.9, FLOOR, 1.08, { 0.33, 0.60, 0.50, 1 }, WOOD)
    g.block(b, -3.7, -0.4, 1.1, 0.7, 1.08, 1.6, { 0.80, 0.90, 0.94, 1 })
    for i = 0, 2 do g.lathe(b, -4.0 + i * 0.3, 1.66, -0.4, g.rot_y(0), { { -0.05, 0.10, 0.10 }, { 0.06, 0.13, 0.13 }, { 0.1, 0, 0 } }, 7, { 0.83, 0.58, 0.32, 1 }) end
    g.prism(b, 0.6, -0.35, 0.1, 1.08, 1.27, 7, PAPER); g.prism(b, 0.9, -0.3, 0.1, 1.08, 1.27, 7, PAPER)
    person(b, -0.9, 0.95, AWAY, 6); person(b, 0.3, 1.5, AWAY - 0.3, 3, nil, { prop = "phone" })
    for _, x in ipairs({ 3.4, 5.4 }) do g.prism(b, x, 1.2, 0.55, 0.82, 0.9, 14, WOOD); g.prism(b, x, 1.2, 0.07, FLOOR, 0.82, 6, DARK) end
    chair(b, 3.4, 0.35, TO_CAMERA, WOOD_DARK); chair(b, 5.4, 0.35, TO_CAMERA, WOOD_DARK)
    person(b, 5.4, 0.35, TO_CAMERA, 4, nil, { sit = "seat", act = "drink", prop = "mug" })
  end,
  host = { x = -2.9, z = -2.2, yaw = RIGHT - 0.7, prop = "mug" },
  spots = { ["in"] = { x = 1.7, z = 1.5, yaw = -0.3 }, attend = { x = -0.9, z = -1.5, yaw = TO_CAMERA, act = "talk", prop = "mug" },
    work = { x = 3.4, z = 0.35, yaw = TO_CAMERA, sit = "seat", act = "read", prop = "book" }, rest = { x = 3.4, z = 0.35, yaw = TO_CAMERA, sit = "seat", act = "drink", prop = "mug" } },
}

ROOMS.career = { floor = { 0.45, 0.55, 0.58, 1 }, wall = { 0.88, 0.92, 0.93, 1 },
  build = function(b, night)
    window(b, -0.2, 3.4, night)
    shelf(b, 4.9, 2.6, 4, 5)
    poster(b, -3.4, 2.7, 1.2, 1.5, { 0.25, 0.60, 0.62, 1 }); poster(b, -5.0, 2.6, 1.0, 1.2, { 0.90, 0.70, 0.36, 1 })
    rug(b, 0, 0.3, 3.6, 2.2, { 0.30, 0.58, 0.60, 1 }, { 0.42, 0.70, 0.70, 1 })
    chair(b, -1.45, 0.2, RIGHT); chair(b, 1.55, 0.2, LEFT, DARK)
    table_at(b, 0.05, 0.2, 1.7, 1.5, WHITE)
    g.box(b, -0.25, 0.9, 0.3, 0.32, 0.02, 0.42, PAPER); laptop(b, 0.45, 0.9, -0.2)
    chair(b, -5.3, -1.2, RIGHT); chair(b, -5.3, 0.4, RIGHT)
    person(b, -5.3, -1.2, RIGHT, 5, nil, { sit = "seat", prop = "folder" })
    plant(b, -5.4, -3.2); plant(b, 3.0, -3.3)
  end,
  host = { x = 1.55, z = 0.2, yaw = LEFT, sit = "seat", act = "talk" },
  spots = { ["in"] = { x = -3.0, z = 1.5, yaw = 0.5 }, work = { x = -1.45, z = 0.2, yaw = RIGHT, sit = "seat", act = "talk", prop = "folder" } },
}

ROOMS.rec = { floor = { 0.80, 0.60, 0.38, 1 }, wall = { 0.80, 0.88, 0.88, 1 },
  build = function(b, night)
    local LINE = { 0.96, 0.95, 0.90, 1 }
    window(b, -3.4, 2.6, night); window(b, 3.4, 2.6, night)
    g.flat(b, -6.2, 2.5, 6.2, 2.6, FLOOR + 0.01, LINE); g.disc(b, 3.4, FLOOR + 0.01, 0.4, 1.5, 24, LINE); g.disc(b, 3.4, FLOOR + 0.015, 0.4, 1.4, 24, { 0.80, 0.60, 0.38, 1 })
    g.box(b, 0, 3.3, -3.85, 1.9, 1.2, 0.1, WHITE); g.box(b, 0, 3.15, -3.78, 0.7, 0.5, 0.04, { 0.88, 0.40, 0.32, 1 }); g.prism(b, 0, -3.45, 0.32, 2.72, 2.78, 12, { 0.90, 0.45, 0.25, 1 }, DARK)
    for i, x in ipairs({ -3.6, -1.1 }) do -- running machines, seen from the side
      g.block(b, x, 0.4 - (i - 1) * 2.0, 2.2, 0.95, FLOOR, 0.28, DARK, { 0.25, 0.27, 0.30, 1 })
      g.block(b, x - 1.05, 0.4 - (i - 1) * 2.0, 0.1, 0.85, 0.28, 1.35, METAL)
      g.box(b, x - 1.0, 1.42, 0.4 - (i - 1) * 2.0, 0.34, 0.12, 0.8, DARK)
    end
    person(b, -1.0, -1.6, LEFT, 4, nil, { moving = true, phase = 0.9, bounce = 0.16 })
    g.block(b, 5.0, -2.9, 2.2, 0.7, FLOOR, 0.5, WOOD)
    person(b, 5.0, -2.7, TO_CAMERA, 6, nil, { sit = "seat" })
    for i = 0, 2 do g.lathe(b, 2.0 + i * 0.5, 0.32, -3.3, g.rot_y(0), { { -0.2, 0, 0 }, { -0.12, 0.17, 0.17 }, { 0.08, 0.19, 0.19 }, { 0.2, 0, 0 } }, 9, BOOKS[i + 1]) end
  end,
  host = { x = 3.4, z = -0.2, yaw = LEFT + 0.9, prop = "ball" },
  spots = { ["in"] = { x = 0.9, z = 1.3, yaw = 0.3 }, match = { x = 1.6, z = 1.0, yaw = RIGHT - 0.3, act = "run" }, rest = { x = -3.5, z = 0.4, yaw = LEFT, act = "run", lift = 0.16 } },
}

M.places = ROOMS

function M.has(place) return ROOMS[place] ~= nil end

-- Where the player is in that room: kind is "in", "attend", "work" or "rest".
function M.spot(place, kind)
  local spots = ROOMS[place].spots
  return spots[kind] or (kind ~= "in" and (spots.work or spots.attend or spots.rest)) or spots["in"]
end

function M.build(place, night)
  local room, b = ROOMS[place], g.builder()
  local w, d = M.W / 2, M.D / 2
  g.block(b, 0, 0.25, M.W, M.D + 0.5, -0.5, FLOOR, WOOD_DARK, g.surface(room.floor, "boards"))
  g.block(b, 0, -d - 0.1, M.W + 0.4, 0.2, FLOOR, M.H, room.wall, WHITE)
  g.block(b, -w - 0.1, 0, 0.2, M.D, FLOOR, M.H, room.wall, WHITE)
  g.block(b, w + 0.1, 0, 0.2, M.D, FLOOR, M.H, room.wall, WHITE)
  g.block(b, 0, -d + 0.03, M.W, 0.06, FLOOR, 0.32, WHITE)
  room.build(b, night)
  local h, npc = room.host, locations.get(place).npc
  local look = 2
  for i, p in ipairs(locations.list) do if p.id == place then look = i + 1 end end
  person(b, h.x, h.z, h.yaw, look, npc.shirt, { sit = h.sit, act = h.act, prop = h.prop })
  return b
end

-- What is under way, in a line for the player.
local LINES = {
  lecture = { attend = { "You find a seat and start writing.", "Somebody asks the question you had.", "The good part is on the last slide." }, work = { "The room is empty now. Good light, no phone." } },
  library = { work = { "A quiet desk, and the whole piece in front of you.", "One paragraph, then the next.", "The page fills up." } },
  home = { work = { "Your own desk, and the door shut." }, rest = { "Kettle on. Nothing to do for a while." } },
  student = { work = { "Everybody around one table, all talking at once." }, rest = { "Friends, snacks, and nobody mentions deadlines." }, attend = { "Everybody around one table, all talking at once." } },
  work = { attend = { "The queue never quite ends.", "Two flat whites, one tea, no time to think about essays." }, rest = { "A warm cup, and ten minutes of people passing by." }, work = { "A corner table and a cup that goes cold." } },
  career = { work = { "A desk by the window, and somebody to ask." }, attend = { "Questions, answers, and one you are proud of." } },
  rec = { rest = { "Shoes on, thoughts off." }, attend = { "Shoes on, thoughts off." } },
}
-- For the small activities that are something of their own.
local OWN = {
  feedback = "She reads all of it, and circles two sentences.", polish = "You read it aloud, and three commas go.",
  office_hour = "Ten minutes in, the hard part makes sense.", cv = "Your CV on the table, and a pen going over it.",
  mock = "\"Tell me about a time when...\"", employers = "Name badges, small sandwiches, real questions.",
  society = "Somebody explains the rules. Somebody else explains them better.", coffee = "Jordan's break is ten minutes, and so is the story.",
  cook = "One of you chops, one of you tastes.", match = "You run for a ball you will never reach.",
  call_home = "They ask how you are, and wait for the answer.", exercise = "Shoes on, thoughts off.", social = "Friends, snacks, and nobody mentions deadlines.",
}
-- The place in the room for one of those, if it has its own.
function M.kind_of(place, kind, what) return what and ROOMS[place].spots[what] and what or kind end
function M.line(place, kind, n, what)
  if OWN[what] then return OWN[what] end
  local set = LINES[place] or {}
  local list = set[kind] or set.work or set.rest or set.attend or { "" }
  return list[(n or 0) % #list + 1]
end

return M
