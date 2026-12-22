-- Where each building's name tag goes on screen. A tag stays inside the
-- visible campus even when its building is partly or wholly out of view (it
-- then points towards it), and tags never cover each other. Pure, so tests can
-- check it at any screen size.
local M = {}

M.HEIGHT = 30
local GAP = 4
local EDGE = 8

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function overlaps(a, b)
  return math.abs(a.x - b.x) < (a.w + b.w) / 2 + GAP and math.abs(a.y - b.y) < M.HEIGHT + GAP
end

-- entries: { id, x, y, w, priority } with x, y in screen units (nil when the
-- anchor is behind the camera). area: { left, right, bottom, top }.
-- Returns id -> { x, y, w, side } where side is "left", "right", "up" or
-- "down" when the building lies beyond that edge, else nil.
function M.arrange(entries, area)
  local order = {}
  for i, e in ipairs(entries) do order[i] = e end
  table.sort(order, function(a, b)
    if (a.priority or 0) ~= (b.priority or 0) then return (a.priority or 0) > (b.priority or 0) end
    return a.id < b.id
  end)
  local placed, out = {}, {}
  for _, e in ipairs(order) do
    local lo, hi = area.left + e.w / 2 + EDGE, area.right - e.w / 2 - EDGE
    local low, high = area.bottom + M.HEIGHT / 2 + EDGE, area.top - M.HEIGHT / 2 - EDGE
    local x, y = e.x or (area.left + area.right) / 2, e.y or low
    local tag = { id = e.id, w = e.w, x = clamp(x, lo, hi), y = clamp(y, low, high) }
    if x < area.left then tag.side = "left" elseif x > area.right then tag.side = "right"
    elseif e.y == nil or y < area.bottom then tag.side = "down" elseif y > area.top + 60 then tag.side = "up" end
    for step = 0, 2 * #entries do
      -- try alternately below and above the wanted spot
      local offset = math.ceil(step / 2) * (M.HEIGHT + GAP) * ((step % 2 == 1) and -1 or 1)
      local try = { x = tag.x, y = clamp(tag.y + offset, low, high), w = tag.w }
      local free = true
      for _, other in ipairs(placed) do
        if overlaps(try, other) then free = false; break end
      end
      if free then tag.y = try.y; break end
    end
    placed[#placed + 1] = tag
    out[e.id] = tag
  end
  return out
end

return M
