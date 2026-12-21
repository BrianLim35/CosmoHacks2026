-- Story mode dashboard: the fictional student's day, stress, conditions,
-- coursework and choices. Always labelled as fiction.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local events = require "story.events"
local locations = require "campus.locations"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  if not story then return "Story mode" end
  return story.profile.name .. ": day " .. story.day .. " of " .. story.days
end

local function hours(n)
  return (n == math.floor(n)) and tostring(math.floor(n)) or string.format("%.1f", n)
end

local function stress_bar(ui, y, story)
  local band = sim.band(story)
  ui:text(layout.LEFT, y, "Stress " .. string.format("%.1f", story.stress) .. "/10 (" .. band.label .. ")",
    { pivot = gui.PIVOT_W, font = "small" })
  local w = layout.WIDTH - 260
  local x0 = layout.LEFT + 260
  ui:box(x0 + w / 2, y, w, 12, vmath.vector4(0.85, 0.85, 0.82, 1))
  local fill = story.stress / 10
  if fill > 0 then
    local color = band.id == "calm" and theme.green or (band.id == "stretched" and theme.amber or theme.red)
    ui:box(x0 + w * fill / 2, y, w * fill, 12, color)
  end
end

local function finished(ui, ctx, story)
  local y = layout.TOP
  y = y - layout.label(ui, y, "The fortnight is over. How it went:", { font = "head" }) - 8
  local lines, lesson = sim.summary(story)
  for _, line in ipairs(lines) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  y = y - 8
  y = y - layout.label(ui, y, lesson, { color = theme.story }) - 8
  layout.label(ui, y, "Story insight: " .. story.insight .. ". It is separate from your real progress.",
    { font = "small", color = theme.muted })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Play a new fortnight", id = "story:new", style = "story", run = function() ctx.open("story_setup") end },
  })
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then
    layout.label(ui, layout.TOP, "No story yet. Story mode is a fictional student's fortnight: plan their " ..
      "coursework, handle surprises from campus residents, and keep their stress in check. It never changes " ..
      "your real tasks.", { color = theme.story })
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Create a fictional student", id = "story:setup", style = "story", run = function() ctx.open("story_setup") end },
    })
    return
  end
  if story.finished then return finished(ui, ctx, story) end

  local y = layout.TOP
  y = y - layout.label(ui, y, "FICTION. " .. hours(story.hours_left) .. " h left today of about " ..
    hours(sim.capacity(story)) .. " h.  Story insight: " .. story.insight, { font = "small", color = theme.story }) - 14
  stress_bar(ui, y, story)
  y = y - 18
  for _, c in ipairs(sim.active_conditions(story)) do
    local text = c.label .. ": " .. hours(c.hours) .. " h a day, " ..
      (c.persistent and ("until sorted at the " .. locations.get(c.resolve.place).name) or (c.days .. " day(s) left"))
    y = y - layout.label(ui, y, text, { font = "small", color = theme.red }) - 2
  end
  local pending = sim.pending_event(story)
  if pending then
    local place = locations.get(pending.place)
    ui:button(theme.PANEL_X, y - 22, layout.WIDTH, 40, place.npc.name .. " at the " .. place.name .. " wants to talk",
      function() ctx.open_place(place.id) end, { id = "story:pending", style = "story", font = "small", hint = "Walk there or click" })
    y = y - 50
  end
  y = y - 4
  local list = sim.open_tasks(story)
  for i = 1, math.min(3, #list) do
    local t = list[i]
    local days = t.due - story.day
    local when = t.status == "overdue" and "OVERDUE" or (days == 0 and "due today" or ("due in " .. days .. "d"))
    ui:text(layout.LEFT, y - 12, ui.fit(t.title .. " " .. hours(t.done) .. "/" .. hours(t.hours) .. "h | " .. when,
      layout.WIDTH - 190, "small"), { pivot = gui.PIVOT_W, font = "small", color = t.status == "overdue" and theme.red or theme.ink })
    layout.row(ui, y - 12, 28, {
      { label = "Work 1 h", id = "w1:" .. t.id, style = "secondary", run = function() ctx.story_work(t.id, 1) end },
      { label = "Work 2 h", id = "w2:" .. t.id, style = "secondary", run = function() ctx.story_work(t.id, 2) end },
    }, { left = layout.RIGHT - 180, width = 180, font = "small", gap = 4 })
    y = y - 34
  end
  if #list > 3 then y = y - layout.label(ui, y - 2, "+" .. (#list - 3) .. " more at their campus places", { font = "small", color = theme.muted }) end
  y = y - 8
  for i = 1, math.min(3, #story.log) do
    y = y - layout.label(ui, y, ui.fit(story.log[i], layout.WIDTH, "small"), { font = "small", color = theme.muted })
  end
  local breather = sim.RECOVERY.breather
  layout.row(ui, layout.BOTTOM + 56, 36, {
    { label = "Break (1 h)", id = "story:break", style = "secondary", hint = "Stress -1",
      run = function() ctx.story_recover("breather") end },
    { label = "Stay up late", id = "story:late", style = "secondary", hint = "+2 h, tired tomorrow",
      enabled = not story.late_night, run = ctx.story_late },
  }, { font = "small" })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "End the day", id = "story:end", style = "story", run = ctx.story_end_day },
    { label = "Restart", id = "story:restart", style = "secondary", weight = 0.5, run = function() ctx.open("story_setup") end },
  })
end

return M
