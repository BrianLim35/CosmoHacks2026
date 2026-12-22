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
  if story.phase == "planning" then return story.profile.name .. ": planning" end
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
  y = y - layout.label(ui, y, "The semester is over. Your plan scored " .. story.result.overall .. " / 100.",
    { font = "head" }) - 8
  local lines = sim.summary(story)
  for _, line in ipairs(lines) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  y = y - 8
  y = y - layout.label(ui, y, story.result.lessons[1], { color = theme.story }) - 8
  layout.label(ui, y, "Story insight: " .. story.insight .. ". It is separate from your real progress.",
    { font = "small", color = theme.muted })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "See the results", id = "story:results", style = "story", run = function() ctx.open("story_review", { final = true }) end },
    { label = "Plan the next semester", id = "story:next", style = "secondary", run = ctx.story_next_semester },
  })
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then
    layout.label(ui, layout.TOP, "No story yet. Story mode is a fictional student's semester: plan their " ..
      "whole timetable in advance, lock it, then handle surprises from campus residents and keep their stress " ..
      "in check. It never changes your real tasks.", { color = theme.story })
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Create a fictional student", id = "story:setup", style = "story", run = function() ctx.open("story_setup") end },
    })
    return
  end
  if story.phase == "planning" then
    layout.label(ui, layout.TOP, "The semester has not started. Plan all of " .. story.profile.name ..
      "'s semester first: estimates, the hours for each day, contingency and free time. When you lock the plan " ..
      "it cannot be changed until the semester ends.", { color = theme.story })
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Continue planning", id = "story:plan", style = "story", run = function() ctx.open("story_plan") end },
      { label = "Start over", id = "story:restart", style = "secondary", weight = 0.5, run = function() ctx.open("story_setup") end },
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
    local when = t.status == "overdue" and "OVERDUE" or (days == 0 and "due today" or ("due " .. days .. "d"))
    local planned_today = sim.planned_today(story, t.key)
    local plan_note = planned_today > 0 and (" plan " .. hours(planned_today) .. "h") or ""
    ui:text(layout.LEFT, y - 12, ui.fit(t.title .. " " .. hours(t.done) .. "/" .. hours(t.estimate) .. "h," .. plan_note .. " " .. when,
      layout.WIDTH - 130, "small"), { pivot = gui.PIVOT_W, font = "small", color = t.status == "overdue" and theme.red or theme.ink })
    layout.row(ui, y - 12, 28, {
      { label = "+1h", id = "w1:" .. t.id, style = "secondary", run = function() ctx.story_work(t.id, 1) end },
      { label = "+2h", id = "w2:" .. t.id, style = "secondary", run = function() ctx.story_work(t.id, 2) end },
    }, { left = layout.RIGHT - 120, width = 120, font = "small", gap = 4 })
    y = y - 34
  end
  if #list > 3 then y = y - layout.label(ui, y - 2, "+" .. (#list - 3) .. " more at their campus places", { font = "small", color = theme.muted }) end
  y = y - 8
  for i = 1, math.min(3, #story.log) do
    y = y - layout.label(ui, y, ui.fit(story.log[i], layout.WIDTH, "small"), { font = "small", color = theme.muted })
  end
  local breather = sim.RECOVERY.breather
  local review_buttons = {
    { label = "View locked plan", id = "story:plan", style = "secondary", font = "small", run = function() ctx.open("story_plan") end },
  }
  for week = 1, 2 do
    if story.reviews[week] then
      review_buttons[#review_buttons + 1] = { label = "Week " .. week .. " review", id = "story:review" .. week,
        style = "secondary", font = "small", run = function() ctx.open("story_review", { week = week }) end }
    end
  end
  layout.row(ui, layout.BOTTOM + 100, 32, review_buttons, { font = "small" })
  layout.row(ui, layout.BOTTOM + 56, 36, {
    { label = "Break (1 h)", id = "story:break", style = "secondary", hint = "Stress -1",
      run = function() ctx.story_recover("breather") end },
    { label = "Stay up late", id = "story:late", style = "secondary", hint = "+2 h, tired tomorrow",
      enabled = not story.late_night, run = ctx.story_late },
  }, { font = "small" })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "End the day", id = "story:end", style = "story", run = ctx.story_end_day },
  })
end

return M
