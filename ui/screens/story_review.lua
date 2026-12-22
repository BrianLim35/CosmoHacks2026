-- Weekly review (feedback only) and the final evaluation of the semester plan.
-- Neither can change the plan.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"

local M = {}

function M.title(args, ctx)
  if args.final then return "Semester results" end
  return "Week " .. (args.week or 1) .. " review"
end

local function bar(ui, x, y, w, score)
  ui:box(x + w / 2, y, w, 10, vmath.vector4(0.85, 0.85, 0.82, 1))
  if score > 0 then
    local color = score >= 70 and theme.green or (score >= 45 and theme.amber or theme.red)
    ui:box(x + w * score / 200, y, w * score / 100, 10, color)
  end
end

local function final(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP
  if args.detail then
    y = y - layout.label(ui, y, "What each score means", { font = "head", color = theme.story }) - 4
    for _, m in ipairs(r.metrics) do
      y = y - layout.label(ui, y, m.label .. ": " .. m.score, { font = "small", color = theme.story }) - 1
      y = y - layout.label(ui, y, m.summary, { font = "small" }) - 5
    end
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Back to results", id = "review:summary", style = "secondary", run = function() args.detail = false; ctx.render() end },
    })
    return
  end
  y = y - layout.label(ui, y, "How your ORIGINAL plan held up: " .. r.overall .. " / 100", { font = "head", color = theme.story }) - 10
  for _, m in ipairs(r.metrics) do
    ui:text(layout.LEFT, y - 8, m.label, { pivot = gui.PIVOT_W, font = "small" })
    bar(ui, layout.LEFT + 250, y - 8, 160, m.score)
    ui:text(layout.RIGHT, y - 8, tostring(m.score), { pivot = gui.PIVOT_E, font = "small" })
    y = y - 28
  end
  y = y - 6
  if r.disruption.unavoidable_hours > 0 then
    y = y - layout.label(ui, y, "Unavoidable disruptions (" .. r.disruption.unavoidable_hours .. " h) were not held against your plan.",
      { font = "small", color = theme.story }) - 4
  end
  for i = 1, math.min(2, #r.lessons) do
    y = y - layout.label(ui, y, "Next time: " .. r.lessons[i], { font = "small" }) - 4
  end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Next semester", id = "review:next", style = "story", run = ctx.story_next_semester },
    { label = "Details", id = "review:details", style = "secondary", weight = 0.5, run = function() args.detail = true; ctx.render() end },
    { label = "My plan", id = "review:plan", style = "secondary", weight = 0.5, run = function() ctx.open("story_plan") end },
  })
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then return ctx.back() end
  if args.final then
    if story.result then return final(ui, ctx, story, args) end
    return ctx.back()
  end
  local review = story.reviews[args.week or 1]
  local y = layout.TOP
  if not review then
    layout.label(ui, y, "This review is not ready yet.", { color = theme.muted })
    return
  end
  y = y - layout.label(ui, y, "FEEDBACK ONLY. The timetable stays locked; use this in your next plan.",
    { font = "small", color = theme.story }) - 10
  for _, line in ipairs(review.lines) do
    y = y - layout.label(ui, y, line, { font = "small" }) - 4
  end
  y = y - 6
  for _, line in ipairs(review.insights) do
    y = y - layout.label(ui, y, "- " .. line, { color = theme.story }) - 4
  end
  layout.row(ui, layout.BOTTOM + 10, 40, { { label = "Back", id = "review:back", style = "secondary", run = ctx.back } })
end

return M
