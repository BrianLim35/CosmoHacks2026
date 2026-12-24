-- The timetable as a picture: one column a day, hours running down, a colour
-- for each piece of work. Used while planning, before locking and afterwards;
-- M.strip shows a single day lying on its side.
local theme = require "ui.theme"
local layout = require "ui.layout"
local clock = require "story.clock"
local timetable = require "story.timetable"

local M = {}

local FROM, TO = clock.WAKE, clock.MIDNIGHT

local TASKS = {
  -- each dark enough for white letters (4.5 to 1)
  vmath.vector4(0.27, 0.45, 0.76, 1), vmath.vector4(0.56, 0.37, 0.73, 1), vmath.vector4(0.13, 0.50, 0.50, 1),
  vmath.vector4(0.71, 0.35, 0.32, 1), vmath.vector4(0.44, 0.47, 0.17, 1), vmath.vector4(0.67, 0.35, 0.54, 1),
}
local KIND = {
  fixed = vmath.vector4(0.40, 0.46, 0.52, 1), buffer = vmath.vector4(0.97, 0.76, 0.36, 1),
  free = vmath.vector4(0.62, 0.82, 0.62, 1), optional = vmath.vector4(0.38, 0.74, 0.49, 1),
}
local PAPER = vmath.vector4(1, 1, 1, 0.75)
local SURPRISE = vmath.vector4(0.93, 0.50, 0.20, 1)
local EXTRA = vmath.vector4(0.20, 0.30, 0.55, 1) -- work that turned up after the plan was locked
local CHOSEN = vmath.vector4(1.0, 0.91, 0.70, 1)

M.ADDED = EXTRA

function M.color(plan, key)
  local n = 0
  for _, item in ipairs(plan.items) do
    if item.kind == "task" then n = n + 1 end
    if item.key == key then return item.kind == "task" and TASKS[(n - 1) % #TASKS + 1] or KIND[item.kind] or KIND.fixed end
  end
  return KIND.fixed
end

local LINE = vmath.vector4(0.09, 0.18, 0.29, 0.16)
-- Faint lines at noon and 18:00 on a tall timetable.
local function hours(ui, y, h)
  if h < 90 then return end
  for _, m in ipairs({ 720, 1080 }) do ui:box(layout.LEFT + layout.WIDTH / 2, y - (m - FROM) / (TO - FROM) * h, layout.WIDTH, 1, LINE) end
end

-- The day and minute under a point of a timetable drawn at `y`, `h` tall.
function M.at(px, py, days, y, h)
  local day = math.floor((px - layout.LEFT) / (layout.WIDTH + 2) * days) + 1
  local minute = FROM + (y - py) / h * (TO - FROM)
  return math.max(1, math.min(days, day)), math.max(FROM, math.min(TO, minute))
end

-- Whole timetable. opts: day (chosen), today, numbers, ghost (a block about to
-- be booked: start, finish), pick (called with the day and minute clicked).
-- Returns the next y.
function M.draw(ui, plan, days, y, h, opts)
  opts = opts or {}
  local gap = 2
  if opts.numbers then
    for day = 1, days do
      ui:text(layout.LEFT + (day - 0.5) * (layout.WIDTH + gap) / days - gap / 2, y - 6, tostring(day), { font = "small", color = theme.muted })
    end
    y = y - 18
  end
  local w = (layout.WIDTH - gap * (days - 1)) / days
  for day = 1, days do
    local x = layout.LEFT + (day - 1) * (w + gap) + w / 2
    ui:box(x, y - h / 2, w, h, day == opts.day and CHOSEN or PAPER)
    for _, s in ipairs(timetable.slots_on(plan, day)) do
      local top, bottom = (math.max(FROM, s.start) - FROM) / (TO - FROM), (math.min(TO, s.finish) - FROM) / (TO - FROM)
      if bottom > top then
        ui:box(x, y - (top + bottom) / 2 * h, w - 4, math.max(2, (bottom - top) * h - 1), M.color(plan, s.item))
      end
    end
    for _, item in ipairs(plan.items) do
      if item.kind == "task" and item.due == day then ui:box(x, y - h - 2, w, 3, theme.red) end
    end
    if day == opts.today then ui:box(x, y + 2, w, 3, theme.story) end
    if day == opts.day and opts.ghost then
      local top = (math.max(FROM, opts.ghost.start) - FROM) / (TO - FROM) * h
      local bottom = (math.min(TO, opts.ghost.finish) - FROM) / (TO - FROM) * h
      if bottom > top then -- an outline, since nothing is booked yet
        for _, at in ipairs({ top, bottom }) do ui:box(x, y - at, w, 2, theme.story) end
        for _, side in ipairs({ -1, 1 }) do ui:box(x + side * (w / 2 - 1), y - (top + bottom) / 2, 2, bottom - top, theme.story) end
      end
    end
  end
  hours(ui, y, h)
  if opts.pick then
    ui:spot(layout.LEFT + layout.WIDTH / 2, y - h / 2, layout.WIDTH, h, "calendar", function(px, py) opts.pick(M.at(px, py, days, y, h)) end)
  end
  return y - h - 8
end

-- The semester as it was lived, drawn like the plan so the two can be laid one
-- under the other: work and commitments where they really happened.
function M.lived(ui, story, y, h)
  local plan, gap, days = story.baseline, 2, story.days
  local w = (layout.WIDTH - gap * (days - 1)) / days
  for day = 1, days do ui:box(layout.LEFT + (day - 1) * (w + gap) + w / 2, y - h / 2, w, h, PAPER) end
  for _, s in ipairs(story.exec.segments) do
    if s.day <= days and (s.type == "work" or s.type == "fixed" or s.type == "rest" or s.type == "event") then
      local top, bottom = (math.max(FROM, s.start) - FROM) / (TO - FROM), (math.min(TO, s.finish) - FROM) / (TO - FROM)
      if bottom > top then
        local color = s.type == "work" and (timetable.find(plan, s.key) and M.color(plan, s.key) or EXTRA)
          or (s.type == "event" and SURPRISE or (s.type == "rest" and KIND.free or KIND.fixed))
        ui:box(layout.LEFT + (s.day - 1) * (w + gap) + w / 2, y - (top + bottom) / 2 * h, w - 4, math.max(2, (bottom - top) * h - 1), color)
      end
    end
  end
  for _, item in ipairs(plan.items) do
    if item.kind == "task" then ui:box(layout.LEFT + (item.due - 1) * (w + gap) + w / 2, y - h - 2, w, 3, theme.red) end
  end
  hours(ui, y, h)
  return y - h - 8
end

-- One line explaining the colours.
function M.legend(ui, y, lived)
  local x = layout.LEFT
  local entries = { { KIND.fixed, "Fixed" }, { TASKS, "Work" }, { KIND.buffer, "Contingency" }, { KIND.free, "Free" }, { theme.red, "Due" } }
  if lived then table.insert(entries, 5, { SURPRISE, "Surprise" }); table.insert(entries, 6, { EXTRA, "Added" }) end
  for _, e in ipairs(entries) do
    if e[1] == TASKS then for i = 1, 3 do ui:box(x - 1 + i * 4, y - 9, 4, 10, TASKS[i]) end -- a colour for each piece of work
    else ui:box(x + 5, y - 9, 10, 10, e[1]) end
    ui:text(x + 15, y - 9, e[2], { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
    x = x + 15 + #e[2] * theme.char_width.small + (lived and 8 or 18)
  end
  return y - 22
end

-- Today, left to right, with a marker at `minute`. Returns the next y.
function M.strip(ui, plan, day, minute, overlays, y)
  local h, w = 16, layout.WIDTH
  local function at(m) return layout.LEFT + (math.max(FROM, math.min(TO, m)) - FROM) / (TO - FROM) * w end
  ui:box(layout.X, y - h / 2, w, h, PAPER)
  local function block(s, color)
    local a, b = at(s.start), at(s.finish)
    if b > a then ui:box((a + b) / 2, y - h / 2, math.max(2, b - a - 1), h - 4, color) end
  end
  for _, s in ipairs(timetable.slots_on(plan, day)) do block(s, M.color(plan, s.item)) end
  for _, o in ipairs(overlays or {}) do if o.day == day then block(o, theme.red) end end
  local now = at(minute)
  if now > layout.LEFT then ui:box((layout.LEFT + now) / 2, y - h / 2, now - layout.LEFT, h, vmath.vector4(0.09, 0.18, 0.29, 0.28)) end
  ui:box(now, y - h / 2, 3, h + 6, theme.ink)
  return y - h - 8
end

return M
