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
local aspirations = require "story.aspirations"
local profile = require "story.profile"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  if story and story.phase == "finished" then return "Semester results" end
  if args.view == "review" then return "Week " .. (args.week or 1) .. " review" end
  return "Performance"
end

-- A finished semester gets the wide panel; during one the campus stays in view.
function M.wide(args, ctx)
  local story = ctx.data.story
  return story ~= nil and story.phase == "finished"
end

local function bar(ui, x, y, w, score, h)
  h = h or 10
  ui:box(x + w / 2, y, w, h, vmath.vector4(0.85, 0.85, 0.82, 1))
  if score > 0 then
    local color = score >= 70 and theme.green or (score >= 45 and theme.ochre or theme.red)
    ui:box(x + w * score / 200, y, w * score / 100, h, color)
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
    local text = h.unfinished and ("not finished" .. (h.day and (", left on day " .. h.day) or
      ", left while planning") .. ". No score.") or (tostring(h.overall) .. " / 100" .. (type(h.measures) == "table" and h.measures.error and (", estimates off by " .. h.measures.error .. "%") or "") .. ". " .. (h.lesson or ""))
    y = y - layout.label(ui, y, (h.name and h.name .. ", semester " or "Semester ") .. (compare.semester_of(h) or i) .. ": " .. text, { font = "small", color = h.unfinished and theme.muted or nil }) - 2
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
      ", " .. status .. (t.important and t.status ~= "done" and ", double" or ""), { font = "small", color = t.status == "overdue" and theme.red or nil }) - 2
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
  y = y - layout.label(ui, y, "Feedback only. The timetable stays locked; how you spend each day does not.",
    { font = "small", color = theme.story }) - 6
  local ahead = type(review.ahead) == "table" and type(review.ahead.rows) == "table" and review.ahead or nil
  for _, line in ipairs(review.lines) do y = y - layout.label(ui, y, line, { font = "small" }) - 3 end
  y = y - 4
  -- the week to come is worth more than a long list of the one that is over
  local below = ahead and (54 + 22 * #ahead.rows + 38 * #ahead.lines) or 0
  for i, line in ipairs(review.insights) do
    if ahead and i > 3 or y < layout.BOTTOM + 78 + below and i > 1 then break end
    y = y - layout.label(ui, y, "- " .. line, { font = "small", color = theme.story }) - 3
  end
  if ahead then
    y = y - 6
    ui:text(layout.LEFT, y - 10, "Ahead, by due day", { pivot = gui.PIVOT_W, color = theme.story })
    ui:text(layout.RIGHT - 104, y - 10, "to go", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
    ui:text(layout.RIGHT, y - 10, "booked", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
    y = y - 24
    for _, row in ipairs(ahead.rows) do
      if y < layout.BOTTOM + 70 then break end
      local color = row.booked < row.left and theme.red or theme.ink
      ui:text(layout.LEFT, y - 9, (row.late and "Late" or row.due) .. " " .. row.title, { pivot = gui.PIVOT_W, font = "small", color = row.late and theme.red or nil })
      ui:text(layout.RIGHT - 104, y - 9, clock.hm(row.left), { pivot = gui.PIVOT_E, font = "small", color = color })
      ui:text(layout.RIGHT, y - 9, row.booked > 0 and clock.hm(row.booked) or "none", { pivot = gui.PIVOT_E, font = "small", color = color })
      y = y - 20
    end
    y = y - 4
    for _, line in ipairs(ahead.lines) do
      if y < layout.BOTTOM + 70 then break end
      y = y - layout.label(ui, y, line, { font = "small" }) - 3
    end
  end
  if y > layout.BOTTOM + 140 then y = charts.days(ui, y - 4, 60, story) end
  back_row(ui, ctx, args, "progress", y)
end

-- The score in words.
function M.verdict(score)
  return score >= 90 and "It held up." or (score >= 75 and "Mostly sound." or (score >= 55 and "Some of it held." or "It did not fit the work."))
end

local TABS = {
  { view = "results", id = "perf:results", label = "Overview" },
  { view = "tasks", id = "perf:tasks", label = "Plan vs reality" },
  { view = "scores", id = "perf:details", label = "Scores" },
  { view = "lessons", id = "perf:lessons", label = "Lessons" },
  { view = "moments", id = "perf:moments", label = "Moments" },
}

local function tabs(ui, ctx, args)
  local entries = {}
  for i, tab in ipairs(TABS) do
    entries[i] = { label = tab.label, id = tab.id, style = args.view == tab.view and "selected" or "secondary",
      run = function() args.view = tab.view; ctx.render() end }
  end
  layout.tabs(ui, entries, 300, 800)
end

-- The way on, in the same place on every page.
local function onward(ui, ctx, args)
  layout.row(ui, layout.BOTTOM - 6, 38, { { label = ctx.practice() and "End practice" or "Plan the next semester", id = "perf:next", style = "story",
    run = function() ctx.story_next_semester(args.hope) end } }, { left = layout.RIGHT - 340, width = 340 })
end

-- How far down a page may go, and whether this much text still fits.
local function fits(y, text, font)
  local rows = math.ceil(#text * theme.char_width[font] / layout.WIDTH + 0.3)
  return y - rows * theme.line_height[font] >= layout.BOTTOM + 18
end
local function say(ui, y, text, font, color, gap)
  if not fits(y, text, font) then return y, false end
  return y - layout.label(ui, y, text, { font = font, color = color }) - (gap or 6), true
end

local function lost_by(m) return m.lost or (m.cost and math.floor(m.cost + 0.5)) or 0 end
local function hardest(r)
  local worst
  for _, m in ipairs(r.metrics) do if m.cost and m.cost >= 1 and (not worst or m.cost > worst.cost) then worst = m end end
  return worst
end

-- Overview, on the left: the score, what to work on, what went well.
-- How far unfinished work piled up, and when.
local function carried_line(story)
  local most, on = 0, nil
  for day = 1, story.days do
    local d = story.exec.settled[day]
    if d and (d.carried or 0) > most then most, on = d.carried, day end
  end
  if on then return "Unfinished work piled up to " .. clock.hm(most) .. " after day " .. on .. ".", most end
end

local function finding(ui, ctx, story)
  local r, y = story.result, layout.TOP
  local before = story.previous and story.previous.overall
  ui:text(layout.LEFT, y - 18, tostring(r.overall), { pivot = gui.PIVOT_W, font = "title", color = theme.story })
  local beside = layout.LEFT + #tostring(r.overall) * theme.char_width.title + 14
  ui:text(beside, y - 7, "of 100 for your plan", { pivot = gui.PIVOT_W })
  ui:text(beside, y - 29, M.verdict(r.overall), { pivot = gui.PIVOT_W, color = theme.muted })
  y = y - 52
  if before then
    y = y - layout.label(ui, y, before .. " last time" .. compare.workload(story.previous.measures, compare.measures(story)) .. ".", { font = "small", color = theme.muted }) - 4
  end
  local heading = (r.praise or r.lesson_ids[1] == "luck" or r.lesson_ids[1] == "ahead") and "For next time" or "Work on first"
  if r.lessons[1] then
    y = y - 8
    y = y - layout.label(ui, y, heading, { font = "head", color = theme.story }) - 4
    y = y - layout.label(ui, y, r.lessons[1], {}) - 10
  end
  local best, finished
  for _, m in ipairs(r.metrics) do if m.id == "completion" then finished = (m.score or 0) >= 60 end end
  -- keeping to a timetable that left the work undone is nothing to be praised for
  for _, m in ipairs(r.metrics) do if m.score and m.score >= 60 and (finished or m.id ~= "adherence") and (not best or m.score > best.score) then best = m end end
  if best then y = say(ui, y, "Strongest: " .. best.label:sub(1, 1):lower() .. best.label:sub(2) .. " (" .. best.score .. ").", "body", theme.green, 8) end
  local over, most = carried_line(story)
  if over and most >= 120 then y = say(ui, y, over, "small", theme.red) end
  if r.put_right then y = say(ui, y, "Better than last time: " .. table.concat(r.put_right, "; ") .. ".", "small", theme.green) end
  local since, how = compare.headline(story.previous and story.previous.measures, compare.measures(story))
  if since and not r.put_right then y = say(ui, y, since, "small", how == "better" and theme.green or theme.story) end
  -- what the numbers leave out
  local kept = moments.highlights(story)
  if kept[1] and not since then say(ui, y, "Worth remembering: " .. kept[1], "small", theme.muted) end
end

local function score_bars(ui, ctx, story)
  local r, y = story.result, layout.TOP
  local worst = hardest(r)
  ui:text(layout.LEFT, y - 8, "How the plan held up", { pivot = gui.PIVOT_W, font = "head" })
  if worst then ui:text(layout.RIGHT, y - 8, "points lost", { pivot = gui.PIVOT_E, font = "small", color = theme.muted }) end
  y = y - 32
  local step = math.min(42, (y - layout.BOTTOM - 44) / #r.metrics)
  local from, width = layout.LEFT + 270, layout.WIDTH - 270 - 140
  for _, m in ipairs(r.metrics) do
    ui:text(layout.LEFT, y - step / 2, m.label, { pivot = gui.PIVOT_W })
    bar(ui, from, y - step / 2, width, m.score or 0, math.min(16, step - 10))
    ui:text(from + width + 52, y - step / 2, m.score and tostring(m.score) or "n/a", { pivot = gui.PIVOT_E })
    local lost = lost_by(m)
    if lost > 0 then
      ui:text(layout.RIGHT, y - step / 2, "-" .. lost, { pivot = gui.PIVOT_E, color = m == worst and theme.red or theme.muted })
    end
    y = y - step
  end
  if r.disruption.unavoidable_minutes > 0 then
    say(ui, y - 6, "Unavoidable disruptions (" .. clock.hm(r.disruption.unavoidable_minutes) .. ") were not held against your plan.", "small", theme.story)
  end
end

local function results_view(ui, ctx, story, args)
  layout.column(layout.LEFT, 420, finding, ui, ctx, story)
  layout.column(layout.LEFT + 460, layout.WIDTH - 460, score_bars, ui, ctx, story)
end

-- Every score as a row to choose, and what is behind the chosen one.
local function score_list(ui, ctx, story, args)
  local r, y = story.result, layout.TOP
  local step = math.min(50, (y - layout.BOTTOM - 20) / #r.metrics)
  for i, m in ipairs(r.metrics) do
    ui:button(layout.X, y - step / 2, layout.WIDTH, step - 6, "", function() args.metric = i; ctx.render() end,
      { id = "metric:" .. m.id, style = i == args.metric and "selected" or "secondary", name = m.label .. ", " .. (m.score or "not assessed") })
    ui:text(layout.LEFT + 14, y - step / 2 + 1, m.label, { pivot = gui.PIVOT_W })
    ui:text(layout.RIGHT - 14, y - step / 2 + 1, m.score and tostring(m.score) or "n/a", { pivot = gui.PIVOT_E })
    y = y - step
  end
end

local function score_detail(ui, ctx, story, args)
  local m, y = story.result.metrics[args.metric], layout.TOP
  y = y - layout.label(ui, y, m.label .. ": " .. (m.score and (m.score .. " / 100") or "not assessed"), { font = "head", color = theme.story }) - 4
  if m.score then bar(ui, layout.LEFT, y - 8, layout.WIDTH, m.score, 14); y = y - 26 end
  local lost = lost_by(m)
  y = y - layout.label(ui, y, m.summary .. (lost > 0 and (" This cost " .. lost .. " of the 100 points.") or ""), {}) - 8
  for _, note in ipairs(m.notes or {}) do
    local shown
    y, shown = say(ui, y, "- " .. note, "small", theme.muted, 3)
    if not shown then break end
  end
  if m.id == "sustainability" and y > layout.BOTTOM + 140 then
    y = y - 10
    y = y - layout.label(ui, y, "Hours of work and stress, day by day", { font = "small", color = theme.story }) - 4
    charts.days(ui, y, math.min(130, y - layout.BOTTOM - 70), story)
  end
end

local function scores_view(ui, ctx, story, args)
  if not args.metric then
    local worst = hardest(story.result)
    for i, m in ipairs(story.result.metrics) do if m == worst then args.metric = i end end
    args.metric = args.metric or 1
  end
  layout.column(layout.LEFT, 420, score_list, ui, ctx, story, args)
  layout.column(layout.LEFT + 460, layout.WIDTH - 460, score_detail, ui, ctx, story, args)
end

-- The plan and what happened, one timetable above the other, and one bar for
-- each task with the player's guess marked on it.
local function two_timetables(ui, ctx, story)
  local r, y = story.result, layout.TOP
  local tall = math.min(158, (y - layout.BOTTOM - 146) / 2)
  y = y - layout.label(ui, y, "What you planned", { color = theme.story }) - 3
  y = calendar.draw(ui, story.baseline, story.days, y, tall, { numbers = true }) - 4
  y = y - layout.label(ui, y, "What happened", { color = theme.story }) - 5
  y = calendar.lived(ui, story, y, tall)
  y = calendar.legend(ui, y, true) - 2
  y = say(ui, y, "A column is a day, from 07:00 down to midnight. Contingency used " ..
    clock.hm(r.pools.buffer_used) .. " of " .. clock.hm(r.pools.buffer_planned) .. ".", "small", theme.muted)
  local line = carried_line(story)
  if line then say(ui, y, line, "small", theme.muted) end
end

local function guess_bars(ui, ctx, story)
  local r, y = story.result, layout.TOP
  y = y - layout.label(ui, y, "Your guesses against reality", { color = theme.story }) - 2
  y = y - layout.label(ui, y, "Bar: the time it needed. Dark mark: your guess.", { font = "small", color = theme.muted }) - 8
  local most = 60
  for _, row in ipairs(r.rows) do most = math.max(most, row.need, row.estimate) end
  local function at(m) return layout.WIDTH * m / most end
  local step = math.min(74, (y - layout.BOTTOM - 44) / #r.rows)
  for _, row in ipairs(r.rows) do
    local color = calendar.color(story.baseline, row.key)
    ui:text(layout.LEFT, y - 8, row.title, { pivot = gui.PIVOT_W, font = "small" })
    ui:text(layout.RIGHT, y - 8, clock.hm(row.estimate) .. " guessed, " .. clock.hm(row.need) .. " needed" ..
      (row.status == "skipped" and ", not started" or (row.status == "unfinished" and ", unfinished" or "")), { pivot = gui.PIVOT_E, font = "small" })
    local h = math.min(26, step - 28)
    ui:card(layout.LEFT + at(row.need) / 2, y - 20 - h / 2, math.max(2, at(row.need)), h, color)
    ui:box(layout.LEFT + math.max(2, at(row.estimate) - 2), y - 20 - h / 2, 4, h + 8, theme.ink)
    -- which step went over, inside the bar
    local from = 0
    for i, s in ipairs(row.steps or {}) do
      if i > 1 then ui:box(layout.LEFT + at(from), y - 20 - h / 2, 2, h, theme.panel) end
      local over = s.took and s.took - s.estimate or 0
      local words = s.title .. (not s.took and ": not done" or (math.abs(over) >= 15 and ((over > 0 and " +" or " -") .. clock.hm(math.abs(over))) or " as guessed"))
      if #words * theme.char_width.small >= at(s.took or s.need) - 6 then words = s.title end
      local wide = at(s.took or s.need)
      if h >= 16 and #words * theme.char_width.small < wide - 6 then ui:text(layout.LEFT + at(from) + wide / 2, y - 20 - h / 2, words, { font = "small", color = theme.on(color) }) end
      from = from + (s.took or s.need)
    end
    y = y - step
  end
  local helped = 0
  for _, row in ipairs(r.rows) do helped = helped + (row.helped or 0) end
  say(ui, y, "Study outside the plan: " .. clock.hm(r.pools.unplanned or 0) .. "." .. (helped > 0 and (" Help saved " .. clock.hm(helped) .. ".") or ""), "small")
end

local function tasks_view(ui, ctx, story, args)
  layout.column(layout.LEFT, 640, two_timetables, ui, ctx, story)
  layout.column(layout.LEFT + 680, layout.WIDTH - 680, guess_bars, ui, ctx, story)
end

-- The semester as the student will remember it. Not scored.
local function memories(ui, ctx, story)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Worth remembering", { font = "head", color = theme.story }) - 4
  y = y - layout.label(ui, y, "None of this is part of the score.", { font = "small", color = theme.muted }) - 8
  local best = moments.highlights(story)
  if #best == 0 then best = { "A hard semester. The next one starts with everything this one taught you." } end
  for _, line in ipairs(best) do y = say(ui, y, "- " .. line, "body") end
  local r = aspirations.reflect(story)
  if not r then
    y = say(ui, y - 4, moments.hope_line(story), "body", theme.story)
    if not moments.hope(story).reached then
      say(ui, y, "Next semester brings different assignments, and another chance at this hope.", "small")
    end
    return
  end
  y = y - 8
  y = y - layout.label(ui, y, "What you hoped for: " .. aspirations.spec(story).name, { font = "head", color = theme.story }) - 4
  y = say(ui, y, r.title .. ".", "body", r.out == "top" and theme.green or nil)
  for _, line in ipairs(r.lines) do y = say(ui, y, line, "body") end
end

local function look_back(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Day by day", { font = "head", color = theme.story }) - 4
  y = charts.days(ui, y, 90, story) - 12
  if not ctx.practice() and story.hope then
    y = y - layout.label(ui, y, "Next semester, hope for:", { color = theme.story }) - 6
    local entries = {}
    for _, f in ipairs(profile.fields) do
      if f.id == "focus" then
        for _, o in ipairs(f.options) do
          entries[#entries + 1] = { label = aspirations.list[o.id].short, id = "hope:" .. o.id, run = function() args.hope = o.id; ctx.render() end,
            style = (args.hope or story.profile.focus) == o.id and "selected" or "secondary" }
        end
      end
    end
    layout.row(ui, y - 16, 32, { entries[1], entries[2] }, { font = "small", gap = 6 })
    layout.row(ui, y - 54, 32, { entries[3], entries[4] }, { font = "small", gap = 6 })
    y = y - 84
  end
  if not ctx.practice() and y > layout.BOTTOM + 90 then history(ui, ctx, y) end
end

local function moments_view(ui, ctx, story, args)
  layout.column(layout.LEFT, 640, memories, ui, ctx, story)
  layout.column(layout.LEFT + 680, layout.WIDTH - 680, look_back, ui, ctx, story, args)
end

local function lesson_list(ui, ctx, story)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Lessons from what you did", { font = "head", color = theme.story }) - 8
  for _, line in ipairs(story.result.lessons) do
    local shown
    y, shown = say(ui, y, "- " .. line, "body", nil, 8)
    if not shown then break end
  end
  local came = evaluate.warned_line(story.result)
  if came then y = say(ui, y - 2, came, "small", theme.muted, 8) end
  local habits = evaluate.habits(story)
  if not ctx.practice() and fits(y - 34, habits[1], "body") then
    y = y - 8
    y = y - layout.label(ui, y, "To try in your own week", { font = "head", color = theme.story }) - 6
    for _, line in ipairs(habits) do y = say(ui, y, "- " .. line, "body") end
  end
end

-- This semester against the one before, measured the same way; with nothing to
-- compare, how its last week went.
local function since(ui, ctx, story)
  local y = layout.TOP
  local before, now = story.previous and story.previous.measures, compare.measures(story)
  if not before then
    if not story.result.final_week then return end
    y = y - layout.label(ui, y, "The final week", { font = "head", color = theme.story }) - 8
    for _, line in ipairs(story.result.final_week.lines or {}) do y = say(ui, y, line, "small") end
    return
  end
  y = y - layout.label(ui, y, "Your planning so far", { font = "head", color = theme.story }) - 6
  -- up to three semesters side by side, this one last
  local all = compare.finished(ctx.data.story_history, story.profile.name, story.semester or 1)
  if #all == 0 then all[1] = { semester = (story.semester or 2) - 1, measures = before } end
  while #all > 2 do table.remove(all, 1) end
  all[#all + 1] = { measures = now }
  local columns = {}
  for i, a in ipairs(all) do
    columns[i] = layout.RIGHT - 90 - (#all - i) * 74
    ui:text(columns[i], y - 8, a.semester and ("Sem. " .. a.semester) or "Now", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
  end
  y = y - 26
  local shade = { better = theme.green, worse = theme.red, similar = theme.muted }
  for _, row in ipairs(compare.rows(before, now)) do
    ui:text(layout.LEFT, y - 8, row.label, { pivot = gui.PIVOT_W, font = "small" })
    for i, a in ipairs(all) do ui:text(columns[i], y - 8, compare.show(row.id, a.measures) or "-", { pivot = gui.PIVOT_E, font = "small" }) end
    ui:text(layout.RIGHT, y - 8, row.verdict, { pivot = gui.PIVOT_E, font = "small", color = shade[row.verdict] })
    y = y - 26
  end
  y = y - 6
  local list = {}
  for i, a in ipairs(all) do list[i] = a.measures end
  local pattern = compare.pattern(list)
  if pattern then y = say(ui, y, pattern, "body", theme.story, 8) end
  say(ui, y, "Shares, not hours: the work was different each time.", "small", theme.muted)
end

local function lessons_view(ui, ctx, story, args)
  layout.column(layout.LEFT, 640, lesson_list, ui, ctx, story)
  layout.column(layout.LEFT + 680, layout.WIDTH - 680, since, ui, ctx, story)
end

local VIEWS = { results = results_view, scores = scores_view, tasks = tasks_view, moments = moments_view, lessons = lessons_view }

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story or story.phase == "planning" then
    layout.label(ui, layout.TOP, "Nothing to review yet. Results appear once the semester has started.", { color = theme.muted })
    if #(ctx.data.story_history or {}) > 0 then history(ui, ctx, layout.TOP - 50) end
    return
  end
  if story.phase == "locked" then
    if args.view ~= "review" then args.view = "progress" end
    return (args.view == "review" and review_view or progress_view)(ui, ctx, story, args)
  end
  if not VIEWS[args.view] then args.view = "results" end
  tabs(ui, ctx, args)
  layout.wide(ctx.practice(), function()
    VIEWS[args.view](ui, ctx, story, args)
    onward(ui, ctx, args)
  end)
end

return M
