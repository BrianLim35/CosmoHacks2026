-- Planning the fictional semester, in three steps, and a read-only view of the
-- plan once it is locked.
--   estimates  how long will each piece of work take?
--   schedule   which hours on which days, plus contingency and free time
--   confirm    a clear warning: confirming locks the timetable for the semester
-- Everything here is fiction; it never reads or writes the player's real plan.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local plan_mod = require "story.plan"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  return (story and story.phase ~= "planning") and "Your locked plan" or "Plan the semester"
end

local CELL, CELL_GAP = 23, 1
local ALLOC_CYCLE = { 0, 1, 2, 3, 4 }
local FLEX_CYCLE = { 0, 0.5, 1, 2 }

local function fmt(n) return (n == math.floor(n)) and tostring(math.floor(n)) or string.format("%.1f", n) end

local function next_in(cycle, value)
  for i, v in ipairs(cycle) do
    if math.abs(v - value) < 1e-9 then return cycle[i % #cycle + 1] end
  end
  return cycle[1]
end

local function stepper_screen(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Step 1 of 3: estimate each piece of work. How long will it really take? " ..
    "Estimates are your skill to practise: you will be compared with what actually happens.",
    { font = "small", color = theme.story }) - 10
  for _, item in ipairs(story.plan.items) do
    if not item.fixed_day then
      ui:text(layout.LEFT, y - 12, item.title, { pivot = gui.PIVOT_W, font = "body", color = theme.ink })
      local hint = "due day " .. item.due .. ". Similar work: " .. fmt(item.typical.lo) .. "-" .. fmt(item.typical.hi) .. " h"
      local last = story.previous and story.previous.estimates[item.key]
      if last then hint = hint .. ". Last time: you said " .. fmt(last.estimate) .. " h, it took " .. fmt(last.need) .. " h" end
      ui:text(layout.LEFT, y - 32, ui.fit(hint, layout.WIDTH - 130, "small"), { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
      local x = layout.RIGHT - 120
      ui:button(x + 15, y - 14, 30, 30, "-", function() ctx.story_plan_estimate(item.key, -0.5) end,
        { id = "est-:" .. item.key, style = "secondary" })
      ui:text(x + 60, y - 14, fmt(item.estimate) .. " h", { font = "body" })
      ui:button(x + 105, y - 14, 30, 30, "+", function() ctx.story_plan_estimate(item.key, 0.5) end,
        { id = "est+:" .. item.key, style = "secondary" })
      y = y - 50
    end
  end
  local fixed = {}
  for _, item in ipairs(story.plan.items) do if item.fixed_day then fixed[#fixed + 1] = tostring(item.fixed_day) end end
  if #fixed > 0 then
    y = y - layout.label(ui, y, "Fixed commitments (cafe shifts, 4 h each) on days " .. table.concat(fixed, ", ") ..
      " are already in your timetable.", { font = "small", color = theme.muted })
  end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Next: schedule the hours", id = "plan:to_schedule", style = "story", run = function()
      args.step = "schedule"; ctx.render() end },
    { label = "Cancel", id = "plan:cancel", style = "secondary", weight = 0.5, run = ctx.back },
  })
end

local function grid_left() return layout.LEFT + 112 end

local function day_header(ui, y, story, capacity, plan)
  for day = 1, story.days do
    local x = grid_left() + (day - 1) * (CELL + CELL_GAP) + CELL / 2
    local over = plan_mod.day_total(plan, day) > capacity + 1e-9
    local here = story.phase ~= "planning" and day == story.day
    ui:text(x, y, tostring(day), { font = "small", color = over and theme.red or (here and theme.story or theme.muted) })
  end
end

-- One row of 14 day cells. `cycle` sets what a click does; nil = read-only.
local function cells(ui, y, id, plan_values, cycle, style, on_change, story, today_marker)
  for day = 1, story.days do
    local value = plan_values[day] or 0
    local x = grid_left() + (day - 1) * (CELL + CELL_GAP) + CELL / 2
    local active = value > 0
    local cell_style = active and style or "secondary"
    if cycle then
      ui:button(x, y, CELL, 26, "", function() on_change(day, next_in(cycle, value)) end,
        { id = id .. ":" .. day, style = cell_style, font = "small" })
    else
      ui:box(x, y, CELL, 26, active and (style == "primary" and theme.blue or (style == "selected" and theme.amber or theme.story)) or theme.panel_alt)
    end
    if value > 0 then
      ui:text(x, y, value < 1 and ".5" or fmt(value), { font = "small", color = (style == "selected" and theme.ink or theme.white) })
    end
    if today_marker and day == story.day then ui:box(x, y - 16, CELL, 3, theme.story) end
  end
end

local function schedule_screen(ui, ctx, story, args, readonly)
  local plan = readonly and story.baseline or story.plan
  local capacity = sim.plan_capacity(story)
  local y = layout.TOP
  if readonly then
    y = y - layout.label(ui, y, "LOCKED. This is the plan you confirmed. It cannot be changed this semester; " ..
      "what actually happens is recorded separately.", { font = "small", color = theme.story }) - 6
  else
    y = y - layout.label(ui, y, "Step 2 of 3: click a day to cycle its hours. About " .. fmt(capacity) ..
      " h are usable a day; days over that turn red.", { font = "small", color = theme.story }) - 6
  end
  day_header(ui, y - 6, story, capacity, plan)
  y = y - 26
  for _, item in ipairs(plan.items) do
    if not item.fixed_day then
      ui:text(layout.LEFT, y - 12, ui.fit(item.title, 108, "small"), { pivot = gui.PIVOT_W, font = "small" })
      local total = plan_mod.allocated(item)
      ui:text(layout.LEFT, y - 28, fmt(total) .. "/" .. fmt(item.estimate) .. "h due " .. item.due,
        { pivot = gui.PIVOT_W, font = "small", color = total + 1e-9 < item.estimate and theme.red or theme.muted })
      cells(ui, y - 14, "alloc:" .. item.key, item.alloc, not readonly and ALLOC_CYCLE or nil, "story",
        function(day, hours) ctx.story_plan_alloc(item.key, day, hours) end, story, readonly)
      y = y - 46
    end
  end
  ui:text(layout.LEFT, y - 14, "Contingency", { pivot = gui.PIVOT_W, font = "small" })
  cells(ui, y - 14, "buffer", plan.buffer, not readonly and FLEX_CYCLE or nil, "primary",
    function(day, hours) ctx.story_plan_buffer(day, hours) end, story, readonly)
  y = y - 34
  ui:text(layout.LEFT, y - 14, "Free time", { pivot = gui.PIVOT_W, font = "small" })
  cells(ui, y - 14, "free", plan.free, not readonly and FLEX_CYCLE or nil, "selected",
    function(day, hours) ctx.story_plan_free(day, hours) end, story, readonly)
  y = y - 40
  if readonly then
    layout.label(ui, y, "Contingency absorbs overruns; free time is yours to spend. Cafe shifts are fixed and not shown.",
      { font = "small", color = theme.muted })
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Back", id = "plan:close", style = "secondary", run = ctx.back },
    })
    return
  end
  local warnings = sim.plan_warnings(story)
  for i = 1, math.min(2, #warnings) do
    y = y - layout.label(ui, y, ui.fit(warnings[i], layout.WIDTH, "small"), { font = "small", color = theme.red }) - 2
  end
  if #warnings > 2 then layout.label(ui, y, "+" .. (#warnings - 2) .. " more notes", { font = "small", color = theme.muted }) end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Back", id = "plan:to_estimates", style = "secondary", weight = 0.5, run = function() args.step = "estimates"; ctx.render() end },
    { label = "Quick plan", id = "plan:auto", style = "secondary", hint = "Spread everything", run = ctx.story_plan_auto },
    { label = "Review and lock", id = "plan:to_confirm", style = "story", run = function() args.step = "confirm"; ctx.render() end },
  })
end

local function confirm_screen(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Step 3 of 3: lock in your semester plan", { font = "head", color = theme.story }) - 10
  y = y - layout.label(ui, y, "Once the semester starts, your timetable is LOCKED until it ends. You will not be able " ..
    "to change estimates, scheduled hours, commitments or contingency time. Weekly reviews give feedback but cannot unlock it.",
    { color = theme.red }) - 10
  y = y - layout.label(ui, y, "You can still decide how to spend each day: work longer, stop early, take a break, " ..
    "answer or decline surprises. If something overruns, the plan will not rearrange itself.", { font = "small" }) - 10
  local warnings = sim.plan_warnings(story)
  if #warnings > 0 then
    y = y - layout.label(ui, y, "Before you lock it:", { font = "small", color = theme.muted }) - 2
    for i = 1, math.min(4, #warnings) do
      y = y - layout.label(ui, y, ui.fit(warnings[i], layout.WIDTH, "small"), { font = "small", color = theme.red }) - 2
    end
  else
    y = y - layout.label(ui, y, "Your plan has no warnings.", { font = "small", color = theme.green })
  end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Keep editing", id = "plan:edit", style = "secondary", run = function() args.step = "schedule"; ctx.render() end },
    { label = "Lock it and start", id = "plan:lock", style = "story", run = ctx.story_plan_confirm },
  })
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then return ctx.back() end
  if story.phase ~= "planning" then return schedule_screen(ui, ctx, story, args, true) end
  args.step = args.step or "estimates"
  if args.step == "estimates" then return stepper_screen(ui, ctx, story, args) end
  if args.step == "schedule" then return schedule_screen(ui, ctx, story, args, false) end
  return confirm_screen(ui, ctx, story, args)
end

return M
