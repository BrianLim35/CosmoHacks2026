-- Real task management, progression rules and save validation.
local check = require "tests.check"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local progress = require "planner.progress"
local categories = require "planner.categories"
local schema = require "save.schema"
local locations = require "campus.locations"

local suite = check.suite()
local TODAY = "2026-12-22" -- a Tuesday

local function fresh()
  return schema.fresh().real
end

local function add(real, fields)
  local t = assert(tasks.add(real, fields, TODAY))
  progress.on_task_added(real, TODAY)
  return t
end

local function finish(real, task, status, day)
  tasks.set_status(real, task.id, status, day or TODAY)
  return progress.on_status(real, task, day or TODAY)
end

suite:test("dates: parsing, arithmetic and weekdays", function()
  check.equal(dates.weekday("1970-01-01"), 4, "1970-01-01 was a Thursday")
  check.equal(dates.weekday(TODAY), 2, "Tuesday")
  check.equal(dates.week_start(TODAY), "2026-12-21", "week starts Monday")
  check.equal(dates.add("2026-12-31", 1), "2027-01-01", "year rollover")
  check.equal(dates.add("2028-02-28", 1), "2028-02-29", "leap day")
  check.equal(dates.diff("2026-12-22", "2027-01-18"), 27, "days to the deadline")
  check.falsy(dates.valid("2026-02-30"), "impossible date")
  check.falsy(dates.valid("22/12/2026"), "wrong format")
  check.equal(dates.label("2026-12-23", TODAY), "Tomorrow")
  check.equal(dates.label("2026-12-26", TODAY), "Sat 26 Dec")
end)

suite:test("every task category belongs to exactly one campus place", function()
  for _, c in ipairs(categories.list) do
    check.truthy(locations.for_category(c.id), c.id .. " has a place")
  end
  for _, place in ipairs(locations.list) do
    for _, id in ipairs(place.categories) do check.truthy(categories.get(id), id .. " is a known category") end
  end
end)

suite:test("custom tasks need a title, a category and a sensible duration", function()
  local real = fresh()
  local _, reason = tasks.add(real, { title = "   ", category = "assignment", minutes = 60 }, TODAY)
  check.contains(reason, "title")
  _, reason = tasks.add(real, { title = "Essay", category = "nonsense", minutes = 60 }, TODAY)
  check.contains(reason, "kind")
  _, reason = tasks.add(real, { title = "Essay", category = "assignment", minutes = 2000 }, TODAY)
  check.contains(reason, "between")
  local t = tasks.add(real, { title = "  Programming assignment  ", category = "assignment", minutes = 90,
    due = "2026-12-26", scheduled = TODAY }, TODAY)
  check.equal(t.title, "Programming assignment", "trimmed")
  check.equal(t.status, "todo")
  check.falsy(t.fixed, "assignments are flexible")
  local long = tasks.add(real, { title = string.rep("x", 90), category = "study", minutes = 30 }, TODAY)
  check.equal(#long.title, tasks.TITLE_MAX, "long titles are shortened")
end)

suite:test("classes and shifts are fixed weekly commitments by default", function()
  local real = fresh()
  local shift = add(real, { title = "Cafe shift", category = "work", minutes = 240, scheduled = TODAY })
  check.truthy(shift.fixed and shift.weekly, "fixed weekly")
  local ok, reason = tasks.remove(real, shift.id)
  check.falsy(ok, "not removed without acknowledgement")
  check.equal(reason, "fixed")
  check.truthy(tasks.remove(real, shift.id, true), "removed once acknowledged")
end)

suite:test("checking in a weekly item schedules next week's occurrence", function()
  local real = fresh()
  local class = add(real, { title = "Algorithms lecture", category = "class", minutes = 60, scheduled = TODAY })
  local _, next_task = tasks.set_status(real, class.id, "done", TODAY)
  check.truthy(next_task, "next occurrence created")
  check.equal(next_task.scheduled, "2026-12-29", "one week later")
  local _, again = tasks.set_status(real, class.id, "done", TODAY)
  check.equal(again, nil, "no duplicate when re-marked")
  tasks.set_status(real, class.id, "todo", TODAY)
  local _, redo = tasks.set_status(real, class.id, "done", TODAY)
  check.equal(redo, nil, "no duplicate after undo and redo")
  check.equal(#real.tasks, 2, "exactly one next occurrence")
end)

suite:test("today's list includes unfinished tasks from earlier days", function()
  local real = fresh()
  add(real, { title = "Old reading", category = "study", minutes = 30, scheduled = "2026-12-20" })
  add(real, { title = "Today", category = "study", minutes = 30, scheduled = TODAY })
  add(real, { title = "Later", category = "study", minutes = 30, scheduled = "2026-12-24" })
  local list = tasks.for_today(real, TODAY)
  check.equal(#list, 2, "overdue + today")
  check.equal(list[1].title, "Old reading", "earliest first")
end)

suite:test("XP comes from finishing, not from task length", function()
  local short, long = fresh(), fresh()
  local a = add(short, { title = "Quick", category = "personal", minutes = 15, scheduled = TODAY })
  local b = add(long, { title = "Marathon", category = "personal", minutes = 600, scheduled = TODAY })
  finish(short, a, "done"); finish(long, b, "done")
  check.equal(progress.total_xp(short), progress.total_xp(long), "same XP for 15 minutes and 10 hours")
end)

suite:test("a task pays out once, and partial then done pays the difference", function()
  local real = fresh()
  local t = add(real, { title = "Read chapter", category = "personal", minutes = 30, scheduled = TODAY })
  finish(real, t, "partial")
  check.equal(real.progress.xp.time, progress.XP.partial, "partial credit")
  finish(real, t, "done")
  check.equal(real.progress.xp.time, progress.XP.done, "topped up to done")
  finish(real, t, "done")
  check.equal(real.progress.xp.time, progress.XP.done, "no double pay")
end)

suite:test("only five completions a day count, so tiny tasks cannot be farmed", function()
  local real = fresh()
  local last_events
  for i = 1, 8 do
    local t = add(real, { title = "Tiny " .. i, category = "personal", minutes = 5, scheduled = TODAY })
    last_events = finish(real, t, "done")
  end
  check.equal(real.progress.xp.time, progress.DAILY_CAP * progress.XP.done, "capped")
  check.equal(last_events[1].kind, "cap", "player is told why")
end)

suite:test("skipping or a rough day never removes progress", function()
  local real = fresh()
  local t = add(real, { title = "Gym", category = "exercise", minutes = 45, scheduled = TODAY })
  finish(real, t, "done")
  local before = progress.total_xp(real)
  local u = add(real, { title = "Essay", category = "assignment", minutes = 60, scheduled = TODAY })
  finish(real, u, "skipped")
  tasks.set_rough_day(real, TODAY, "Unwell")
  progress.on_rough_day(real, TODAY)
  check.equal(progress.total_xp(real), before, "unchanged")
end)

suite:test("rest kept counts once per day and grows the campus garden", function()
  local real = fresh()
  for i = 1, 3 do
    local day = dates.add(TODAY, i - 1)
    local t = add(real, { title = "Downtime", category = "rest", minutes = 60, scheduled = day })
    finish(real, t, "done", day)
    local again = add(real, { title = "More rest", category = "rest", minutes = 60, scheduled = day })
    finish(real, again, "done", day)
  end
  check.equal(real.progress.xp.wellbeing, 3 * progress.XP.rest, "one rest bonus per day")
  check.equal(progress.campus_state(real).garden, 3, "three rest days")
  check.truthy(real.progress.achievements.rest_three, "achievement")
end)

suite:test("replanning counts only for due-today or overdue tasks, with a daily cap", function()
  local real = fresh()
  local future = add(real, { title = "Future", category = "study", minutes = 30, scheduled = "2026-12-28" })
  local previous = future.scheduled
  tasks.reschedule(real, future.id, "2026-12-29")
  progress.on_replan(real, future, previous, TODAY)
  check.equal(real.progress.xp.adaptability, 0, "shuffling the future earns nothing")
  for i = 1, 5 do
    local t = add(real, { title = "Due " .. i, category = "study", minutes = 30, scheduled = TODAY })
    tasks.reschedule(real, t.id, "2026-12-23")
    progress.on_replan(real, t, TODAY, TODAY)
  end
  check.equal(real.progress.xp.adaptability, progress.REPLAN_CAP * progress.XP.replan, "capped")
  check.truthy(real.progress.achievements.replanner, "achievement")
end)

suite:test("place levels follow distinct days of follow-through and never drop", function()
  local real = fresh()
  for i = 1, 4 do
    local day = dates.add(TODAY, i)
    local t = add(real, { title = "Study " .. i, category = "study", minutes = 30, scheduled = day })
    finish(real, t, "done", day)
  end
  check.equal(progress.place_level(real, "library"), 2, "four days reaches level 2")
  for _, t in ipairs(real.tasks) do tasks.remove(real, t.id, true) end
  check.equal(progress.place_level(real, "library"), 2, "deleting tasks does not undo progress")
end)

suite:test("academic bonus requires finishing by the due date", function()
  local real = fresh()
  local on_time = add(real, { title = "Lab", category = "assignment", minutes = 60, scheduled = TODAY, due = TODAY })
  finish(real, on_time, "done")
  check.equal(real.progress.xp.academic, progress.XP.academic, "on time")
  local late = add(real, { title = "Late lab", category = "assignment", minutes = 60, scheduled = "2026-12-20",
    due = "2026-12-21" })
  finish(real, late, "done")
  check.equal(real.progress.xp.academic, progress.XP.academic, "no bonus after the due date")
end)

suite:test("weekly review: overload detection, suggestion and one reward per week", function()
  local real = fresh()
  real.profile.weekly_hours = 14 -- 2 hours a day
  add(real, { title = "Big day", category = "study", minutes = 180, scheduled = TODAY })
  local rest = add(real, { title = "Rest", category = "rest", minutes = 60, scheduled = "2026-12-23" })
  finish(real, rest, "done", "2026-12-23")
  local week = tasks.week(real, dates.week_start(TODAY))
  check.equal(week.totals.overloaded_days, 1, "one day over capacity")
  check.contains(tasks.review_suggestion(week), "Spread tasks out")
  progress.on_review(real, dates.week_start(TODAY), week, TODAY)
  local events = progress.on_review(real, dates.week_start(TODAY), week, TODAY)
  check.equal(#events, 0, "reviewed once")
  check.equal(progress.campus_state(real).lamps_lit, 1, "a lamp is lit")
end)

suite:test("a rough day halves that day's capacity instead of counting against the player", function()
  local real = fresh()
  local before = tasks.daily_capacity_minutes(real, TODAY)
  tasks.set_rough_day(real, TODAY, "Family")
  check.equal(tasks.daily_capacity_minutes(real, TODAY), math.floor(before / 2 + 0.5), "halved")
end)

suite:test("save round trip keeps everything valid", function()
  local data = schema.fresh()
  local t = add(data.real, { title = "Essay", category = "assignment", minutes = 90, scheduled = TODAY, due = "2026-12-26" })
  finish(data.real, t, "done")
  data.real.profile.priorities = { 1, 4 }
  local clean, issues = schema.sanitize(data)
  check.equal(#issues, 0, "no issues")
  check.equal(clean.real.tasks[1].title, "Essay")
  check.equal(clean.real.next_id, 2)
  check.equal(clean.real.progress.xp.time, progress.XP.done)
end)

suite:test("corrupted entries are skipped individually and reported", function()
  local data = schema.fresh()
  add(data.real, { title = "Good", category = "study", minutes = 30 })
  data.real.tasks[#data.real.tasks + 1] = { id = 9, title = "", category = "study", minutes = 30, status = "todo",
    created = TODAY }
  data.real.tasks[#data.real.tasks + 1] = "garbage"
  data.real.days["not-a-date"] = { rough = "Unwell" }
  local clean, issues = schema.sanitize(data)
  check.equal(#clean.real.tasks, 1, "good task kept")
  check.equal(#issues, 3, "three problems reported")
  check.equal(clean.real.next_id, 2)
end)

suite:test("an empty or missing save starts fresh without issues", function()
  local clean, issues = schema.sanitize({})
  check.equal(#issues, 0)
  check.equal(#clean.real.tasks, 0)
  clean, issues = schema.sanitize(nil)
  check.equal(#issues, 0)
end)

suite:test("a save from a newer version is flagged, not silently trusted", function()
  local data = schema.fresh()
  data.version = schema.VERSION + 1
  local _, issues = schema.sanitize(data)
  check.equal(#issues, 1)
  check.contains(issues[1], "newer version")
end)

return suite:run()
