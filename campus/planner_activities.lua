-- Real-plan actions offered at campus places: each place holds the task kinds
-- listed in campus/locations.lua; the Atlas Board holds the day and week views.
local activities = require "campus.activities"
local locations = require "campus.locations"
local tasks = require "planner.tasks"

activities.register("planner", function(place_id, ctx)
  if place_id == "board" then
    return {
      { label = "Today's check-in", hint = "Done / Partly / Tomorrow / Skip", run = function() ctx.open("today") end },
      { label = "Week plan", hint = "Planned time against your flexible time", style = "secondary", run = function() ctx.open("week") end },
      { label = "Weekly review", hint = "Lights a lamp on the campus path", style = "secondary", run = function() ctx.open("review") end },
    }
  end
  local place = locations.get(place_id)
  if not place then return nil end
  local open = 0
  for _, t in ipairs(tasks.for_categories(ctx.data.real, place.categories)) do
    if t.status == "todo" then open = open + 1 end
  end
  return {
    { label = "Your tasks here (" .. open .. " open)", hint = "Your real plan", run = function() ctx.open("tasks", { place = place_id }) end },
    { label = "Add a task here", hint = "Custom title, time and dates", style = "secondary",
      run = function() ctx.open("task_edit", { place = place_id }) end },
  }
end)

return true
