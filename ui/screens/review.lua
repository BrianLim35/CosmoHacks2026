-- Weekly review: what was planned and finished, rest and rough days, one
-- practical suggestion. Completing it lights a campus lamp.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local progress = require "planner.progress"

local M = {}

function M.title(args, ctx)
  local start = args.week or dates.week_start(ctx.today())
  return "Week review: " .. dates.short(start):sub(5)
end

function M.build(ui, ctx, args)
  local real, today = ctx.data.real, ctx.today()
  local start = args.week or dates.week_start(today)
  local week = tasks.week(real, start)
  local t = week.totals
  local y = layout.TOP
  local facts = {
    "Planned: " .. t.planned .. " tasks",
    "Done: " .. t.done .. "  |  Partly: " .. t.partial .. "  |  Skipped: " .. t.skipped .. "  |  Open: " .. t.todo,
    "Days with protected rest kept: " .. t.rest_days,
    "Days planned beyond your flexible time: " .. t.overloaded_days,
    "Rough days noted: " .. t.rough_days .. (t.rough_days > 0 and " (they never count against you)" or ""),
  }
  for _, line in ipairs(facts) do y = y - layout.label(ui, y, line) - 6 end
  y = y - 10
  ui:box(theme.PANEL_X, y - 40, layout.WIDTH, 84, theme.panel_alt)
  ui:text(layout.LEFT + 12, y - 8, "One suggestion", { pivot = gui.PIVOT_NW, font = "small", color = theme.muted })
  ui:text(layout.LEFT + 12, y - 30, tasks.review_suggestion(week), { pivot = gui.PIVOT_NW, width = layout.WIDTH - 24, font = "small" })
  y = y - 100
  if progress.review_done(real, start) then
    layout.label(ui, y, "Reviewed on " .. dates.short(real.reviews[start].completed) .. ". A lamp on the campus path is lit for it.",
      { font = "small", color = theme.green })
  else
    layout.label(ui, y, "Completing the review lights a lamp on the campus path.", { font = "small", color = theme.muted })
  end
  layout.row(ui, layout.BOTTOM + 60, 36, {
    { label = "Previous week", id = "r:prev", style = "secondary", font = "small", run = function() args.week = dates.add(start, -7); ctx.render() end },
    { label = "This week", id = "r:this", style = "secondary", font = "small", run = function() args.week = nil; ctx.render() end },
  })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = progress.review_done(real, start) and "Review completed" or "Complete review", id = "r:complete",
      enabled = not progress.review_done(real, start), run = function() ctx.complete_review(start, week) end },
    { label = "Plan next week", id = "r:plan", style = "secondary", run = function() ctx.open("week", { week = dates.add(start, 7) }) end },
  })
end

return M
