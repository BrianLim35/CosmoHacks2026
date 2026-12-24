-- A way across the campus: the shortest walk between two points that goes
-- round buildings, trees and the board instead of stopping against them.
-- Pure Lua: a grid search over the collision world, then straightened.
local collision = require "campus.collision"

local M = {}

local CELL = 1.0
local CLEAR = 0.55 -- a little more than the student's own radius
local REACH = 6000 -- cells looked at before giving up

local function free(world, x, z)
  local _, _, hit = collision.resolve(world, x, z, CLEAR)
  return not hit
end

-- True when the straight line between two points touches nothing.
function M.clear(world, ax, az, bx, bz)
  local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
  local n = math.max(1, math.ceil(len / 0.4))
  for i = 1, n - 1 do
    if not free(world, ax + (bx - ax) * i / n, az + (bz - az) * i / n) then return false end
  end
  return true
end

local STEPS = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.42 }, { 1, -1, 1.42 }, { -1, 1, 1.42 }, { -1, -1, 1.42 } }

local function push(heap, node)
  local i = #heap + 1
  heap[i] = node
  while i > 1 do
    local p = math.floor(i / 2)
    if heap[p].f <= heap[i].f then break end
    heap[p], heap[i], i = heap[i], heap[p], p
  end
end

local function pop(heap)
  local top, last = heap[1], table.remove(heap)
  if #heap > 0 then
    heap[1] = last
    local i = 1
    while true do
      local a, small = i * 2, i
      if heap[a] and heap[a].f < heap[small].f then small = a end
      if heap[a + 1] and heap[a + 1].f < heap[small].f then small = a + 1 end
      if small == i then break end
      heap[i], heap[small], i = heap[small], heap[i], small
    end
  end
  return top
end

-- Waypoints from (x, z) to (tx, tz), the last being the goal itself. Falls
-- back to the straight line when no way is found (the goal is inside a wall).
function M.find(world, x, z, tx, tz)
  -- a click on a building or past the edge means the nearest place to stand;
  -- without this every cell of the campus is searched in vain
  tx, tz = collision.resolve(world, tx, tz, CLEAR + 0.01)
  local goal = { x = tx, z = tz }
  if M.clear(world, x, z, tx, tz) then return { goal } end
  local gx, gz = math.floor(tx / CELL + 0.5), math.floor(tz / CELL + 0.5)
  local function key(i, j) return i * 1000 + j end
  local function far(i, j) return math.sqrt((i - gx) ^ 2 + (j - gz) ^ 2) end
  local si, sj = math.floor(x / CELL + 0.5), math.floor(z / CELL + 0.5)
  local start = { i = si, j = sj, g = 0, f = far(si, sj) }
  local heap, best, found = { start }, { [key(si, sj)] = 0 }, nil
  for _ = 1, REACH do
    local n = pop(heap)
    if not n then break end
    if math.abs(n.i - gx) <= 1 and math.abs(n.j - gz) <= 1 then found = n; break end
    if n.g <= best[key(n.i, n.j)] then
      for _, s in ipairs(STEPS) do
        local i, j, g = n.i + s[1], n.j + s[2], n.g + s[3]
        local k = key(i, j)
        if (not best[k] or g < best[k]) and free(world, i * CELL, j * CELL) then
          best[k] = g
          push(heap, { i = i, j = j, g = g, f = g + far(i, j), from = n })
        end
      end
    end
  end
  if not found then return { goal } end
  local cells = {}
  while found and found.from do table.insert(cells, 1, { x = found.i * CELL, z = found.j * CELL }); found = found.from end
  cells[#cells + 1] = goal
  -- keep only the corners that are needed
  local out, cx, cz, i = {}, x, z, 1
  while i <= #cells do
    local j = i
    for k = #cells, i + 1, -1 do
      if M.clear(world, cx, cz, cells[k].x, cells[k].z) then j = k; break end
    end
    out[#out + 1] = cells[j]
    cx, cz, i = cells[j].x, cells[j].z, j + 1
  end
  return out
end

return M
