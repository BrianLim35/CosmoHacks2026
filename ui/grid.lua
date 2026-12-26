-- The timetable as a workspace: a column a day, hours down the side. Click an
-- empty time to book, drag to choose how long, click a block to change it and
-- drag it to move it. The arrow keys do the same (see ui/screens/schedule.lua).
local theme = require "ui.theme"
local clock = require "story.clock"
local timetable = require "story.timetable"
local calendar = require "ui.calendar"
local budget = require "story.budget"

local M = {}

local FROM, TO = clock.PLAN_FROM, clock.MIDNIGHT
local AXIS, HEAD = 46, 40
local PAPER, WEEKEND = vmath.vector4(1, 1, 1, 0.80), vmath.vector4(0.93, 0.93, 0.92, 0.80)
local CHOSEN = vmath.vector4(1.0, 0.93, 0.75, 1)
local LINE = vmath.vector4(0.09, 0.18, 0.29, 0.13)
local TRACK = vmath.vector4(0.80, 0.80, 0.77, 1)
local GHOST = vmath.vector4(0.55, 0.30, 0.70, 0.35)
M.STRESS_AT, M.STRESS_ROOM = 37, 24 -- where the stress forecast stands below the days, and the room it takes
M.SNAP = 30 -- minutes the mouse and the arrow keys move by

-- Where everything is: `left`, `top`, `width` and `height` of the whole grid.
function M.new(left, top, width, height, days)
  return { left = left + AXIS, top = top - HEAD, w = (width - AXIS) / days, h = height - HEAD, days = days, x = left, width = width }
end
function M.x(g, day) return g.left + (day - 0.5) * g.w end
function M.y(g, minute) return g.top - (minute - FROM) / (TO - FROM) * g.h end
-- The day and minute under a point (not rounded), or nil outside the days.
function M.at(g, px, py)
  local day = math.floor((px - g.left) / g.w) + 1
  local minute = FROM + (g.top - py) / g.h * (TO - FROM)
  if day < 1 or day > g.days or minute < FROM or minute > TO then return nil end
  return day, minute
end
function M.snap(minute, step) step = step or M.SNAP; return math.floor(minute / step) * step end

-- A short sign for each piece of work, so colour is never the only difference.
function M.signs(plan)
  local out, used = {}, {}
  for _, item in ipairs(plan.items) do
    local sign
    for n = 1, 3 do
      sign = item.title:sub(1, n)
      if not used[sign] then break end
    end
    used[sign] = true
    out[item.key] = sign
  end
  return out
end

-- All letters are drawn after all blocks (`later` collects them): the engine
-- draws neighbours of one kind together, and in turns each would cost its own call.
local function block(ui, g, day, start, finish, color, sign, later)
  local a, b = M.y(g, math.max(FROM, start)), M.y(g, math.min(TO, finish))
  if a - b < 1 then return end
  local node = ui:card(M.x(g, day), (a + b) / 2, g.w - 6, math.max(3, a - b - 1), color)
  if sign and a - b >= 15 then later[#later + 1] = { M.x(g, day), (a + b) / 2, sign, { font = "small", color = theme.on(color) } } end
  return node
end

local function outline(ui, g, day, start, finish, color)
  local a, b, x, w = M.y(g, start), M.y(g, finish), M.x(g, day), g.w - 2
  for _, y in ipairs({ a, b }) do ui:box(x, y, w, 3, color) end
  for _, side in ipairs({ -1, 1 }) do ui:box(x + side * (w / 2 - 1), (a + b) / 2, 3, a - b, color) end
end

-- opts: day (its column is lit), today, ghost { day, start, finish }, selected
-- (id of a slot), meter (minutes a day holds at an unhurried pace: a line over
-- each day fills up to it, and changes colour past it), stress (a figure a day, under the days, coloured by bands), only (dims every other piece of work), lived (segments drawn
-- instead of slots).
function M.draw(ui, g, plan, opts)
  opts = opts or {}
  local signs, due = M.signs(plan), {}
  for _, item in ipairs(plan.items) do if item.kind == "task" then due[item.due] = (due[item.due] or 0) + 1 end end
  local wide, later, outlines = g.w > 40, {}, {}
  local function write(...) later[#later + 1] = { ... } end
  for day = 1, g.days do
    local x = M.x(g, day)
    ui:box(x, g.top - g.h / 2, g.w - 3, g.h, day == opts.day and CHOSEN or (clock.is_weekend(day) and WEEKEND or PAPER))
    write(x, g.top + 28, tostring(day), { font = wide and "body" or "small", color = day == opts.today and theme.story or theme.ink })
    if wide then write(x, g.top + 11, clock.weekday_name(day), { font = "small", color = theme.muted }) end
    if due[day] then -- the deadline: a flag on top of the day, and its foot
      ui:box(x, g.top - g.h - 3, g.w - 3, 5, theme.red)
      if wide then write(x, g.top - g.h - 15, "due", { font = "small", color = theme.red }) end
    end
    if opts.meter then
      local share = budget.load(plan, day) / opts.meter
      ui:box(x, g.top + 1, g.w - 6, 4, TRACK)
      if share > 0 then ui:box(x - (g.w - 6) * (1 - math.min(1, share)) / 2, g.top + 1, (g.w - 6) * math.min(1, share), 4, share >= 1.5 and theme.red or (share > 1 and theme.ochre or theme.green)) end
    end
    if day == opts.today then ui:box(x, g.top + 1, g.w - 3, 4, theme.story) end
  end
  if opts.stress then -- the forecast, a figure under every day
    local y = g.top - g.h - M.STRESS_AT
    write(g.left - 6, y, "stress", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
    for day = 1, g.days do
      local v = opts.stress[day]
      local color = v > opts.bands[2].max and theme.red or (v > opts.bands[1].max and theme.ochre or theme.green)
      ui:card(M.x(g, day), y, g.w - 6, 19, color)
      write(M.x(g, day), y, string.format("%.1f", v), { font = "small", color = theme.on(color) })
    end
  end
  for minute = FROM, TO, 180 do
    local y = M.y(g, minute)
    ui:box(g.left + g.w * g.days / 2, y, g.w * g.days, 1, LINE)
    write(g.left - 6, y, clock.fmt(minute == TO and 0 or minute):sub(1, 5), { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
  end
  for _, s in ipairs(plan.slots) do
    if s.day <= g.days then
      local color = calendar.color(plan, s.item)
      local covered -- no letter shows through what was added on top
      for _, o in ipairs(opts.added or {}) do covered = covered or (o.day == s.day and o.start < (s.start + s.finish) / 2 and (s.start + s.finish) / 2 < o.finish) end
      if opts.dim and s.id == opts.dim then color = vmath.vector4(color.x, color.y, color.z, 0.35) end
      block(ui, g, s.day, s.start, s.finish, color, not covered and signs[s.item], later)
      if s.id == opts.selected then outlines[#outlines + 1] = { s.day, s.start, s.finish, theme.ink } end
    end
  end
  -- promised after the plan was locked: on top of it, and marked as added
  for _, o in ipairs(opts.added or {}) do
    if o.day <= g.days then
      block(ui, g, o.day, o.start, o.finish, calendar.ADDED, "+", later)
      outlines[#outlines + 1] = { o.day, o.start, o.finish, theme.amber }
    end
  end
  for _, l in ipairs(outlines) do outline(ui, g, l[1], l[2], l[3], l[4]) end
  for _, t in ipairs(later) do ui:text(t[1], t[2], t[3], t[4]) end
  if opts.ghost then outline(ui, g, opts.ghost.day, opts.ghost.start, opts.ghost.finish, theme.story) end
  if opts.over then opts.over(ui) end
end

-- A see-through block that follows the mouse without redrawing the screen.
function M.shadow(ui, g)
  local node = ui:box(g.left, g.top - 10, g.w - 4, 10, GHOST) -- the panel is drawn around everything
  gui.set_enabled(node, false)
  return {
    show = function(day, start, finish)
      local a, b = M.y(g, start), M.y(g, finish)
      gui.set_position(node, vmath.vector3(M.x(g, day), (a + b) / 2, 0))
      gui.set_size(node, vmath.vector3(g.w - 4, math.max(3, a - b), 0))
      gui.set_enabled(node, true)
    end,
    hide = function() gui.set_enabled(node, false) end,
  }
end

return M
