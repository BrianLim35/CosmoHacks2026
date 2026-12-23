-- Performance: how the semester is going (progress, weekly reviews, all
-- read-only) and, once it is over, how the ORIGINAL plan held up: scores,
-- a comparison task by task, and the lessons to carry into the next plan.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local clock = require "story.clock"
local evaluate = require "story.evaluate"
local compare = require "story.compare"
local calendar = require "ui.calendar"
local moments = require "story.moments"
local charts = require "ui.charts"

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
    local color = score >= 70 and theme.green or (score >= 45 and theme.ochre or theme.red)
    ui:box(x + w * score / 200, y, w * score / 100, 10, color)
  end
end

local function back_row(ui, ctx, args, view, y)
  layout.footer(ui, y, 40, {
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
      ", left while planning") .. ". No score.") or (tostring(h.overall) .. " / 100" .. (type(h.measures) == "table" and h.measures.error and (", estimates off by " .. h.measures.error .. "%") or "") .. ". " .. (h.lesson or ""))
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
    y = y - layout.label(ui, y, t.title .. ": " .. clock.hm(t.done) .. " of " .. clock.hm(t.estimate) ..
      ", " .. status, { font = "small", color = t.status == "overdue" and theme.red or nil }) - 2
    y = charts.progress(ui, y, t.done, t.estimate, t.status == "done" and theme.green or calendar.color(story.baseline, t.key)) - 3
  end
  y = y - 2
  local t = evaluate.totals(story)
  y = y - layout.label(ui, y, "So far: planned study " .. clock.hm(t.planned) .. ", kept " .. clock.hm(t.kept) ..
    ", contingency used " .. clock.hm(t.buffer_used) .. ".", { font = "small" }) - 8
  if y > layout.BOTTOM + 150 then y = charts.days(ui, y, 56, story) - 4 end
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
  if not ctx.practice() and y > layout.BOTTOM + 110 then y = history(ui, ctx, y) end
  if #entries > 0 then layout.footer(ui, y, 40, entries) end
end

local function review_view(ui, ctx, story, args)
  local review = story.reviews[args.week or 1]
  local y = layout.TOP
  if not review then
    y = y - layout.label(ui, y, "This review is not ready yet.", { color = theme.muted })
    return back_row(ui, ctx, args, "progress", y)
  end
  y = y - layout.label(ui, y, "Feedback only. The timetable stays locked; use this in your next plan.",
    { font = "small", color = theme.story }) - 8
  for _, line in ipairs(review.lines) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  y = y - 6
  for _, line in ipairs(review.insights) do
    -- a busy week has more to say than fits: the most important comes first
    if y < layout.BOTTOM + 78 then break end
    y = y - layout.label(ui, y, "- " .. line, { font = "small", color = theme.story }) - 4
  end
  if y > layout.BOTTOM + 140 then y = charts.days(ui, y - 4, 60, story) end
  back_row(ui, ctx, args, "progress", y)
end

-- The score in words.
function M.verdict(score)
  return score >= 90 and "It held up." or (score >= 75 and "Mostly sound." or (score >= 55 and "Some of it held." or "It did not fit the work."))
end

local function results_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP + 8
  local before = story.previous and story.previous.overall
  local change = before and r.overall - before
  ui:text(layout.LEFT, y - 16, tostring(r.overall), { pivot = gui.PIVOT_W, font = "title", color = theme.story })
  local beside = layout.LEFT + #tostring(r.overall) * theme.char_width.title + 14
  ui:text(beside, y - 7, "of 100 for your original plan", { pivot = gui.PIVOT_W, font = "small" })
  ui:text(beside, y - 26, M.verdict(r.overall) .. (change and (change > 0 and " " .. change .. " more than last time." or
    (change < 0 and " " .. -change .. " less than last time." or " The same as last time.")) or ""),
    { pivot = gui.PIVOT_W, font = "small", color = change and change > 0 and theme.green or theme.muted })
  y = y - 50
  local worst
  for _, m in ipairs(r.metrics) do if m.cost and m.cost >= 1 and (not worst or m.cost > worst.cost) then worst = m end end
  if worst then
    ui:text(layout.RIGHT, y + 4, "points lost", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
    y = y - 6
  end
  for _, m in ipairs(r.metrics) do
    ui:text(layout.LEFT, y - 8, m.label, { pivot = gui.PIVOT_W, font = "small" })
    bar(ui, layout.LEFT + 210, y - 8, 140, m.score or 0)
    ui:text(layout.LEFT + 390, y - 8, m.score and tostring(m.score) or "n/a", { pivot = gui.PIVOT_E, font = "small" })
    local lost = m.lost or (m.cost and math.floor(m.cost + 0.5)) or 0
    if lost > 0 then
      ui:text(layout.RIGHT, y - 8, "-" .. lost, { pivot = gui.PIVOT_E, font = "small", color = m == worst and theme.red or theme.muted })
    end
    y = y - 23
  end
  y = y - 4
  if r.disruption.unavoidable_minutes > 0 then
    y = y - layout.label(ui, y, "Unavoidable disruptions (" .. clock.hm(r.disruption.unavoidable_minutes) ..
      ") were not held against your plan.", { font = "small", color = theme.story }) - 4
  end
  for i = 1, math.min(2, #r.lessons) do
    y = y - layout.label(ui, y, ((r.praise or r.lesson_ids[i] == "luck") and "" or (i == 1 and r.lesson_ids[1] ~= "ahead" and "Work on first: " or "Also: ")) .. r.lessons[i], { font = "small" }) - 3
  end
  if r.put_right and y > layout.BOTTOM + 75 then
    y = y - layout.label(ui, y, "Better than last time: " .. table.concat(r.put_right, "; ") .. ".", { font = "small", color = theme.green }) - 3
  end
  local since, how = compare.headline(story.previous and story.previous.measures, compare.measures(story))
  if since and y > layout.BOTTOM + 75 then
    y = y - layout.label(ui, y, since, { font = "small", color = how == "better" and theme.green or theme.story }) - 3
  end
  -- what the numbers leave out
  local best = moments.highlights(story)
  if #best > 0 and y > layout.BOTTOM + 70 then
    y = y - 4 - layout.label(ui, y - 4, best[1], { font = "small", color = theme.green })
  end
  layout.footer(ui, y, 40, {
    { label = "Moments", id = "perf:moments", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "moments"; ctx.render() end },
    { label = "Details", id = "perf:details", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "scores"; args.page = 0; ctx.render() end },
    { label = "Compare", id = "perf:tasks", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "tasks"; args.page = 0; ctx.render() end },
    { label = "Lessons", id = "perf:lessons", style = "secondary", weight = 0.72, font = "small", run = function() args.view = "lessons"; ctx.render() end },
    { label = ctx.practice() and "End practice" or "Next semester", weight = 1.3, id = "perf:next", style = "story", font = "small", run = ctx.story_next_semester },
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
    -- the estimates have a picture of their own under Compare
    local later = math.min(#r.metrics, first + per) - i
    for n, note in ipairs(m.id ~= "estimation" and m.notes or {}) do
      if n > 3 or y < layout.BOTTOM + 90 + later * 100 then break end
      y = y - layout.label(ui, y, "- " .. note, { font = "small", color = theme.muted }) - 1
    end
    if m.id == "sustainability" and y > layout.BOTTOM + 150 then y = charts.days(ui, y - 2, 50, story) end
    y = y - 6
  end
  local pages = math.ceil(#r.metrics / per)
  layout.footer(ui, y, 40, {
    { label = "Back", id = "perf:back", style = "secondary", weight = 0.6, run = function() args.view = "results"; ctx.render() end },
    { label = "More (" .. (args.page + 1) .. "/" .. pages .. ")", id = "perf:more", style = "story", run = function()
      args.page = (args.page + 1) % pages; ctx.render() end },
  })
end

-- The plan and what happened, laid over each other: two timetables, then one
-- bar for each task with the player's guess marked on it.
local function tasks_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP + 6
  local function pages(at)
    layout.footer(ui, at, 40, {
      { label = "Back", id = "perf:back", style = "secondary", weight = 0.6, run = function() args.view = "results"; args.page = 0; ctx.render() end },
      { label = args.page == 1 and "The two timetables" or "Guess against reality", id = "perf:flip", style = "story",
        run = function() args.page = args.page == 1 and 0 or 1; ctx.render() end },
    })
  end
  if args.page ~= 1 then
    y = y - layout.label(ui, y, "What you planned", { color = theme.story }) - 3
    y = calendar.draw(ui, story.baseline, story.days, y, 140, { numbers = true }) - 4
    y = y - layout.label(ui, y, "What happened", { color = theme.story }) - 5
    y = calendar.lived(ui, story, y, 140)
    y = calendar.legend(ui, y, true) - 2
    y = y - layout.label(ui, y, "A column is a day, from 07:00 down to midnight; the lines are noon and 18:00. Contingency used " ..
      clock.hm(r.pools.buffer_used) .. " of " .. clock.hm(r.pools.buffer_planned) .. ".", { font = "small", color = theme.muted })
    return pages(y)
  end
  y = y - layout.label(ui, y, "Bar: the time it needed. Dark mark: your guess.", { font = "small", color = theme.muted }) - 6
  local most = 60
  for _, row in ipairs(r.rows) do most = math.max(most, row.need, row.estimate) end
  local function at(m) return layout.WIDTH * m / most end
  for _, row in ipairs(r.rows) do
    local color = calendar.color(story.baseline, row.key)
    y = y - layout.label(ui, y, row.title .. ": " .. clock.hm(row.estimate) .. " guessed, " .. clock.hm(row.need) .. " needed" .. ((row.helped or 0) > 0 and (" (help saved " .. clock.hm(row.helped) .. ")") or "") ..
      (row.status == "skipped" and ", not started" or (row.status == "unfinished" and ", unfinished" or "")), { font = "small" }) - 1
    ui:card(layout.LEFT + at(row.need) / 2, y - 10, math.max(2, at(row.need)), 16, color)
    ui:box(layout.LEFT + math.max(2, at(row.estimate) - 2), y - 10, 4, 24, theme.ink)
    y = y - 30
  end
  if y > layout.BOTTOM + 75 then y = y - layout.label(ui, y, "Study outside the plan: " .. clock.hm(r.pools.unplanned or 0) .. ".", { font = "small" }) end
  pages(y)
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
  back_row(ui, ctx, args, "results", y)
end

local function lessons_view(ui, ctx, story, args)
  local r = story.result
  local y = layout.TOP
  y = y - layout.label(ui, y, "Lessons from what you did", { font = "head", color = theme.story }) - 6
  for _, line in ipairs(r.lessons) do y = y - layout.label(ui, y, "- " .. line, { font = "small" }) - 5 end
  local earlier = story.previous and story.previous.measures
  layout.footer(ui, y, 40, {
    { label = "Back", id = "perf:back", style = "secondary", weight = 0.6, run = function() args.view = "results"; ctx.render() end },
    earlier and { label = "Since last time", id = "perf:since", style = "story", font = "small", run = function() args.view = "since"; ctx.render() end } or { gap = true, weight = 0.01 },
    r.final_week and { label = "The final week", id = "perf:final", style = "secondary", run = function() args.view = "final"; ctx.render() end } or nil,
  })
end

-- This semester against the one before, measured the same way.
local function since_view(ui, ctx, story, args)
  local y = layout.TOP
  local before, now = story.previous and story.previous.measures, compare.measures(story)
  y = y - layout.label(ui, y, "Since last semester", { font = "head", color = theme.story }) - 6
  if not before then
    y = y - layout.label(ui, y, "There is no earlier semester to compare with.", { font = "small" })
    return back_row(ui, ctx, args, "lessons", y)
  end
  ui:text(layout.LEFT + 285, y - 8, "before", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
  ui:text(layout.LEFT + 370, y - 8, "now", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
  y = y - 26
  local shade = { better = theme.green, worse = theme.red, similar = theme.muted }
  for _, row in ipairs(compare.rows(before, now)) do
    ui:text(layout.LEFT, y - 8, row.label, { pivot = gui.PIVOT_W, font = "small" })
    ui:text(layout.LEFT + 285, y - 8, row.before, { pivot = gui.PIVOT_E, font = "small" })
    ui:text(layout.LEFT + 370, y - 8, row.now, { pivot = gui.PIVOT_E, font = "small" })
    ui:text(layout.RIGHT, y - 8, row.verdict, { pivot = gui.PIVOT_E, font = "small", color = shade[row.verdict] })
    y = y - 26
  end
  y = y - 6
  local first = story.previous.lessons and story.previous.lessons[1]
  if first then
    y = y - layout.label(ui, y, "What you took into this semester:", { font = "small", color = theme.story }) - 2
    y = y - layout.label(ui, y, first, { font = "small" }) - 8
  end
  y = y - layout.label(ui, y, "The assignments were different, so small changes may be luck. Look for the same direction over several semesters.",
    { font = "small", color = theme.muted })
  back_row(ui, ctx, args, "lessons", y)
end

local function final_view(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "The final week", { font = "head", color = theme.story }) - 6
  for _, line in ipairs(story.result.final_week and story.result.final_week.lines or {}) do
    y = y - layout.label(ui, y, line, { font = "small" }) - 4
  end
  back_row(ui, ctx, args, "lessons", y)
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
  if args.view == "since" then return since_view(ui, ctx, story, args) end
  if args.view == "final" then return final_view(ui, ctx, story, args) end
  if args.view == "lessons" then return lessons_view(ui, ctx, story, args) end
  return results_view(ui, ctx, story, args)
end

return M
