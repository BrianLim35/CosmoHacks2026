-- Performance: how the semester is going (progress, weekly reviews, all
-- read-only) and, once it is over, how the ORIGINAL plan held up: scores,
-- a comparison task by task, and the lessons to carry into the next plan.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local clock = require "story.clock"
local evaluate = require "story.evaluate"
local moments = require "story.moments"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  if args.view == "review" then return "Week " .. (args.week or 1) .. " review" end
  if story and story.phase == "finished" and args.view ~= "progress" then return "Semester results" end
  return "Performance"
end

local function bar(ui, x, y, w, score)
  ui:box(x + w / 2, y, w, 10, vmath.vector4(0.85, 0.85, 0.82, 1))
  if score > 0 then
    local color = score >= 70 and theme.green or (score >= 45 and theme.amber or theme.red)
    ui:box(x + w * score / 200, y, w * score / 100, 10, color)
  end
end

local function back_row(ui, ctx, args, view)
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Back", id = "perf:back", style = "secondary", run = function() args.view = view or nil; args.week = nil; args.page = 0; ctx.render() end },
  })
end

local function history(ui, ctx, y)
  local list = ctx.data.story_history or {}
  if #list == 0 then return y end
  y = y - layout.label(ui, y, "Earlier semesters (kept):", { font = "small", color = theme.muted }) - 2
  for i = math.max(1, #list - 2), #list do
    local h = list[i]
    local text = h.unfinished and ((h.name or "Student") .. ": not finished" .. (h.day and (", left on day " .. h.day) or
      ", left while planning") .. ". No score.") or (tostring(h.overall) .. " / 100. " .. (h.lesson or ""))
    y = y - layout.label(ui, y, "Semester " .. i .. ": " .. text, { font = "small", color = h.unfinished and theme.muted or nil }) - 2
  end
  return y
end

local function progress_view(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Day " .. story.day .. " of " .. story.days .. ". Stress " .. string.format("%.1f", story.stress) ..
    "/10 (" .. sim.band(story).label .. ").", { font = "head" }) - 6
  y = y - layout.label(ui, y, "Your timetable is locked. This only shows how things are going.",
    { font = "small", color = theme.story }) - 6
  for _, t in ipairs(story.tasks) do
    local status = t.status == "done" and ("done day " .. t.finished_day .. (evaluate.met_deadline(t) and "" or ", late"))
      or (t.status == "overdue" and "overdue" or ("due day " .. t.due))
    y = y - layout.label(ui, y, t.title .. ": " .. clock.hm(t.done) .. " worked, estimated " .. clock.hm(t.estimate) ..
      ", " .. status, { font = "small", color = t.status == "overdue" and theme.red or nil }) - 3
  end
  y = y - 6
  local t = evaluate.totals(story)
  y = y - layout.label(ui, y, "So far: planned study " .. clock.hm(t.planned) .. ", kept " .. clock.hm(t.kept) ..
    ", contingency used " .. clock.hm(t.buffer_used) .. ".", { font = "small" }) - 6
  local entries = {}
  for week = 1, 2 do
    if story.reviews[week] then
      entries[#entries + 1] = { label = "Week " .. week .. " review", id = "perf:review" .. week, style = "story",
        run = function() args.view = "review"; args.week = week; ctx.render() end }
    end
  end
  if story.phase == "finished" then
    entries[#entries + 1] = { label = "Results", id = "perf:results", style = "primary", run = function() args.view = "results"; ctx.render() end }
  end
  if #entries > 0 then layout.row(ui, layout.BOTTOM + 10, 40, entries) end
  if not ctx.practice() then history(ui, ctx, y) end
end

local function review_view(ui, ctx, story, args)
  local review = story.reviews[args.week or 1]
  local y = layout.TOP
  if not review then
    layout.label(ui, y, "This review is not ready yet.", { color = theme.muted })
    return back_row(ui, ctx, args, "progress")
  end
  y = y - layout.label(ui, y, "Feedback only. The timetable stays locked; use this in your next plan.",
    { font = "small", color = theme.story }) - 8
  for _, line in ipairs(review.lines) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  y = y - 6
  for _, line in ipairs(review.insights) do y = y - layout.label(ui, y, "- " .. line, { color = theme.story }) - 4 end
  back_row(ui, ctx, args, "progress")
end

local function results_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP + 6
  y = y - layout.label(ui, y, "Your original plan: " .. r.overall .. " / 100", { font = "head", color = theme.story }) - 10
  for _, m in ipairs(r.metrics) do
    ui:text(layout.LEFT, y - 8, m.label, { pivot = gui.PIVOT_W, font = "small" })
    bar(ui, layout.LEFT + 250, y - 8, 160, m.score or 0)
    ui:text(layout.RIGHT, y - 8, m.score and tostring(m.score) or "n/a", { pivot = gui.PIVOT_E, font = "small" })
    y = y - 23
  end
  y = y - 4
  if r.disruption.unavoidable_minutes > 0 then
    y = y - layout.label(ui, y, "Unavoidable disruptions (" .. clock.hm(r.disruption.unavoidable_minutes) ..
      ") were not held against your plan.", { font = "small", color = theme.story }) - 4
  end
  for i = 1, math.min(2, #r.lessons) do
    y = y - layout.label(ui, y, (i == 1 and "Biggest lesson: " or "Also: ") .. r.lessons[i], { font = "small" }) - 3
  end
  -- what the numbers leave out
  local best = moments.highlights(story)
  if #best > 0 and y > layout.BOTTOM + 70 then
    layout.label(ui, y - 4, best[1], { font = "small", color = theme.green })
  end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Moments", id = "perf:moments", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "moments"; ctx.render() end },
    { label = "Details", id = "perf:details", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "scores"; args.page = 0; ctx.render() end },
    { label = "Tasks", id = "perf:tasks", style = "secondary", weight = 0.55, font = "small", run = function() args.view = "tasks"; ctx.render() end },
    { label = "Lessons", id = "perf:lessons", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "lessons"; ctx.render() end },
    { label = ctx.practice() and "Finish practice" or "Next semester", weight = 1.3, id = "perf:next", style = "story", font = "small", run = ctx.story_next_semester },
  }, { gap = 4 })
end

local function scores_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP
  args.page = args.page or 0
  local per = 3
  local first = args.page * per
  for i = first + 1, math.min(#r.metrics, first + per) do
    local m = r.metrics[i]
    y = y - layout.label(ui, y, m.label .. ": " .. (m.score and (m.score .. " / 100") or "not assessed"), { color = theme.story }) - 1
    y = y - layout.label(ui, y, m.summary, { font = "small" }) - 3
    for _, note in ipairs(m.notes or {}) do y = y - layout.label(ui, y, "- " .. note, { font = "small", color = theme.muted }) - 1 end
    y = y - 6
  end
  local pages = math.ceil(#r.metrics / per)
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Back", id = "perf:back", style = "secondary", weight = 0.6, run = function() args.view = "results"; ctx.render() end },
    { label = "More (" .. (args.page + 1) .. "/" .. pages .. ")", id = "perf:more", style = "story", run = function()
      args.page = (args.page + 1) % pages; ctx.render() end },
  })
end

local function tasks_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP
  y = y - layout.label(ui, y, "Your estimate against the effort each task really needed.", { font = "small", color = theme.muted }) - 6
  for _, row in ipairs(r.rows) do
    local line
    if row.status == "skipped" then
      line = row.title .. ": never started. Estimated " .. clock.hm(row.estimate) .. "; it would have needed " .. clock.hm(row.need) .. "."
    else
      line = row.title .. ": estimated " .. clock.hm(row.estimate) .. ", needed " .. clock.hm(row.need) .. " (" .. row.verdict ..
        ", off by " .. clock.hm(row.error) .. ")." .. (row.status == "unfinished" and (" Worked " .. clock.hm(row.worked) .. ", unfinished.") or "")
    end
    y = y - layout.label(ui, y, line, { font = "small" }) - 6
  end
  local e = r.estimation
  y = y - layout.label(ui, y, "Total error on attempted tasks: " .. clock.hm(e.abs_error) .. " (under " .. clock.hm(e.under) ..
    ", over " .. clock.hm(e.over) .. ").", { font = "small", color = theme.story }) - 4
  y = y - layout.label(ui, y, "Study outside the timetable: " .. clock.hm(r.pools.unplanned or 0) .. ".",
    { font = "small" }) - 4
  y = y - layout.label(ui, y, "Pools: contingency used " .. clock.hm(r.pools.buffer_used) .. " of " .. clock.hm(r.pools.buffer_planned) ..
    ", free time used for work " .. clock.hm(r.pools.free_used) .. ", given up for other things " .. clock.hm(r.pools.displaced) ..
    ", freed by finishing early " .. clock.hm(r.pools.freed) .. ".", { font = "small" })
  back_row(ui, ctx, args, "results")
end

-- The semester as the student will remember it. Not scored.
local function moments_view(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Worth remembering", { font = "head", color = theme.story }) - 4
  y = y - layout.label(ui, y, "None of this is part of the score.", { font = "small", color = theme.muted }) - 8
  local best = moments.highlights(story)
  if #best == 0 then best = { "A hard semester. The next one starts with everything this one taught you." } end
  for _, line in ipairs(best) do y = y - layout.label(ui, y, "- " .. line, {}) - 6 end
  y = y - 4
  y = y - layout.label(ui, y, moments.hope_line(story), { color = theme.story }) - 8
  local before = story.previous and story.previous.overall
  if before then
    local d = story.result.overall - before
    y = y - layout.label(ui, y, "Last semester's plan scored " .. before .. "; this one scored " .. story.result.overall ..
      (d > 0 and (", " .. d .. " better.") or (d < 0 and (", " .. -d .. " lower.") or ", the same.")), { font = "small" }) - 6
  end
  if not moments.hope(story).reached then
    y = y - layout.label(ui, y, "Next semester brings different assignments, and another chance at this hope.", { font = "small" })
  end
  back_row(ui, ctx, args, "results")
end

local function lessons_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP
  y = y - layout.label(ui, y, "Lessons from what you did", { font = "head", color = theme.story }) - 6
  for _, line in ipairs(r.lessons) do y = y - layout.label(ui, y, "- " .. line, { font = "small" }) - 5 end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Back", id = "perf:back", style = "secondary", run = function() args.view = "results"; ctx.render() end },
    r.final_week and { label = "The final week", id = "perf:final", style = "secondary", run = function() args.view = "final"; ctx.render() end } or nil,
  })
end

local function final_view(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "The final week", { font = "head", color = theme.story }) - 6
  for _, line in ipairs(story.result.final_week and story.result.final_week.lines or {}) do
    y = y - layout.label(ui, y, line, { font = "small" }) - 4
  end
  back_row(ui, ctx, args, "lessons")
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story or story.phase == "planning" then
    layout.label(ui, layout.TOP, "Nothing to review yet. Results appear once the semester has started.", { color = theme.muted })
    if #(ctx.data.story_history or {}) > 0 then history(ui, ctx, layout.TOP - 50) end
    return
  end
  args.view = args.view or (story.phase == "finished" and "results" or "progress")
  if story.phase == "locked" and args.view ~= "review" then args.view = "progress" end
  if args.view == "review" then return review_view(ui, ctx, story, args) end
  if args.view == "progress" then return progress_view(ui, ctx, story, args) end
  if args.view == "scores" then return scores_view(ui, ctx, story, args) end
  if args.view == "tasks" then return tasks_view(ui, ctx, story, args) end
  if args.view == "moments" then return moments_view(ui, ctx, story, args) end
  if args.view == "final" then return final_view(ui, ctx, story, args) end
  if args.view == "lessons" then return lessons_view(ui, ctx, story, args) end
  return results_view(ui, ctx, story, args)
end

return M
