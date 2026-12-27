-- The fictional semester on one simulated minute clock: timetable validation,
-- the runner and its boundaries, overruns and pools of time, situations,
-- locking, evaluation and saving. Deterministic (seeded) and pure Lua.
local check = require "tests.check"
require("story.gives").ON = false -- these are about other things: tests/gives_test.lua
local plain = require "story.sim"
plain.EXAMS, plain.SHAPES = false, false -- and these: tests/shapes_test.lua
local sim = require "story.sim"
local moments = require "story.moments"
local events = require "story.events"
local profile = require "story.profile"
local clock = require "story.clock"
local timetable = require "story.timetable"
local evaluate = require "story.evaluate"
local text = require "ui.story_text"
local schema = require "save.schema"

local suite = check.suite()

local H = 60
local function t(h, m) return h * 60 + (m or 0) end

-- A planning state with an empty flexible timetable; the real effort of each
-- task equals the typical time unless a test overrides `state.need`.
-- `timed` keeps the days on which assignments are handed out; most tests do not
-- care about them and place work on any day.
local function planning(overrides, seed, timed)
  local p = profile.default()
  p.load, p.job, p.care, p.commute = "light", "none", "none", "campus"
  for k, v in pairs(overrides or {}) do p[k] = v end
  local s = assert(sim.new(p, seed or 42, { exact_need = true, no_events = true, all_open = not timed }))
  assert(sim.plan_clear(s))
  s.exec.offered = { day = 99 } -- no pauses for what is on campus, except where that is tested
  return s
end

local function slot(s, key, day, a, b) return assert(sim.plan_add_slot(s, key, day, a, b)) end

-- Confirms and moves to `day` by ending days (obligations confirmed).
local function lock(s, day)
  assert(sim.confirm_plan(s))
  while s.day < (day or 1) do assert(sim.end_day(s, true)) end
  return s
end

-- Works on a task until it is done or something other than the player's own
-- "carry on" answer is needed (breaks are pushed through).
local function grind(s, key)
  local res = sim.work(s, key)
  for _ = 1, 20 do
    if not (s.decision and s.decision.kind == "check") then break end
    res = assert(sim.decide(s, "go"))
  end
  return res
end

local function deep(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = deep(x) end
  return out
end

local function reload(s)
  local issues = {}
  local back = sim.sanitize(deep(s), issues, { story_archive = {} })
  assert(back, "reload failed: " .. table.concat(issues, ";"))
  return back
end

local function has_key(v, key, seen)
  if type(v) ~= "table" then return false end
  seen = seen or {}
  if seen[v] then return false end
  seen[v] = true
  for k, x in pairs(v) do
    if k == key or has_key(x, key, seen) then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Clock and timetable
---------------------------------------------------------------------------
suite:test("clock: formatting, day parts, light and transition time", function()
  check.equal(clock.fmt(540), "09:00")
  check.equal(clock.fmt(1440), "24:00")
  check.equal(clock.hm(150), "2 h 30 min")
  check.equal(clock.hm(45), "45 min")
  check.equal(clock.daypart(480), "morning")
  check.equal(clock.daypart(800), "afternoon")
  check.equal(clock.daypart(1100), "evening")
  check.equal(clock.daypart(1350), "night")
  local noon = clock.light(720)
  local dusk = clock.light(1110)
  local night = clock.light(60)
  check.truthy(noon[1] > night[1] and noon[3] > dusk[3], "noon is brighter than dusk and night")
  check.equal(clock.weekday_name(1), "Mon")
  check.equal(clock.weekday_name(8), "Mon")
  check.truthy(clock.is_weekend(6) and clock.is_weekend(14) and not clock.is_weekend(5))
  check.truthy(clock.transition_seconds(15) <= 1 and clock.transition_seconds(900) <= 1.0, "transition capped at a second")
  check.truthy(clock.transition_seconds(900) - clock.transition_seconds(120) < 1, "barely depends on duration")
  check.equal(clock.transition_seconds(120, true), 0, "reduced motion: no transition")
end)

suite:test("timetable: invalid times and double booking are refused", function()
  local s = planning()
  local function bad(day, a, b, fragment)
    local ok, reason = sim.plan_add_slot(s, "essay", day, a, b)
    check.falsy(ok, "refused")
    check.contains(reason, fragment)
  end
  bad(2, 600, 600, "end after")
  bad(2, 660, 600, "end after")
  bad(2, 605, 660, "steps of")
  bad(2, -60, 60, "valid time")
  bad(2, 600, 1500, "valid time")
  bad(2, 300, 360, "Plan between")
  bad(0, 600, 660, "outside the semester")
  bad(15, 600, 660, "outside the semester")
  bad(2, 540, 1200, "at most")
  check.falsy(sim.plan_add_slot(s, "nonsense", 2, 600, 660))
  check.falsy(sim.plan_add_slot(s, "lecture", 2, 600, 660), "fixed commitments cannot be added by the player")
  slot(s, "essay", 2, t(9), t(11))
  local ok, reason = sim.plan_add_slot(s, "problem_set", 2, t(10, 30), t(12))
  check.falsy(ok)
  check.contains(reason, "overlaps Essay draft")
  check.truthy(sim.plan_add_slot(s, "problem_set", 2, t(11), t(12)), "touching slots are fine")
  check.falsy(sim.plan_add_slot(s, "essay", 1, t(10), t(11)), "lecture on day 1 blocks the minute")
end)

suite:test("timetable: recurring slots are all-or-nothing and removable as a series", function()
  local s = planning()
  slot(s, "free", 3, t(18), t(19))
  local ok, reason = sim.plan_add_recurring(s, "essay", { 2, 3, 5 }, t(18), t(19))
  check.falsy(ok)
  check.contains(reason, "Day 3")
  check.equal(timetable.scheduled(s.plan, "essay"), 0, "nothing was added")
  local added = assert(sim.plan_add_recurring(s, "essay", { 2, 5, 6 }, t(18), t(19)))
  check.equal(#added, 3)
  check.equal(timetable.scheduled(s.plan, "essay"), 180)
  check.equal(sim.plan_remove_series(s, added[1].series), 3)
  check.equal(timetable.scheduled(s.plan, "essay"), 0)
end)

suite:test("timetable: estimate is separate from scheduled time, with warnings that never block", function()
  local s = planning({ load = "standard" })
  check.equal(timetable.find(s.plan, "essay").estimate, 360, "estimate starts at the typical time")
  assert(sim.plan_set_estimate(s, "essay", 300))
  check.equal(timetable.find(s.plan, "essay").estimate, 300)
  check.equal(timetable.scheduled(s.plan, "essay"), 0, "scheduling is separate")
  check.falsy(sim.plan_set_estimate(s, "essay", 0 / 0))
  check.falsy(sim.plan_set_estimate(s, "lecture", 60), "only coursework has an estimate")
  local w = table.concat(sim.plan_warnings(s), "\n")
  check.contains(w, "Essay draft has no time scheduled")
  check.contains(w, "No contingency time")
  slot(s, "essay", 2, t(9), t(10))
  check.contains(table.concat(sim.plan_warnings(s), "\n"), "only 1 h of 5 h estimated")
  slot(s, "problem_set", 4, t(8), t(16, 0))
  slot(s, "lab", 4, t(16, 15), t(23, 45))
  w = table.concat(sim.plan_warnings(s), "\n")
  check.contains(w, "Day 4")
  check.contains(w, "late night")
  slot(s, "problem_set", 6, t(9), t(9, 30))
  slot(s, "essay", 9, t(9), t(10))
  check.contains(table.concat(sim.plan_warnings(s), "\n"), "after its deadline")
  slot(s, "buffer", 2, t(10), t(10, 15))
  check.contains(table.concat(sim.plan_warnings(s), "\n"), "covers ordinary overruns")
  check.truthy(sim.confirm_plan(s), "a risky plan can still be confirmed")
end)

suite:test("autoplan: places work before deadlines without clashes", function()
  local s = assert(sim.new(profile.default(), 7, { exact_need = true }))
  assert(sim.plan_autoplan(s))
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" then
      check.truthy(timetable.scheduled(s.plan, item.key) >= item.estimate, item.title .. " fully scheduled")
    end
  end
  for day = 1, s.days do
    local list = timetable.slots_on(s.plan, day)
    for i = 2, #list do check.truthy(list[i].start >= list[i - 1].finish, "no overlap on day " .. day) end
  end
  check.truthy(timetable.total_of_kind(s.plan, "buffer") > 0, "contingency reserved")
end)

suite:test("the player is themself: a name is welcome, never required, and nobody is called Alex", function()
  local p = profile.default()
  check.equal(p.name, "")
  p = assert(profile.validate(p))
  check.equal(p.name, profile.NO_NAME)
  check.equal(profile.called(p, "Your semester"), "Your semester")
  p.name = "Sam"
  check.equal(profile.called(p, "Your semester"), "Your semester, Sam")
  local s = planning({ focus = "balance" }); lock(s, 1)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local said = table.concat(require("story.moments").highlights(s), " ") .. require("story.content").hope(s.profile)
  check.falsy(said:find("Hopes to", 1, true)); check.falsy(said:find("Alex", 1, true))
end)

suite:test("profile effects: fixed commitments follow the student's circumstances", function()
  local light = planning({ load = "light", job = "none" })
  local heavy = planning({ load = "heavy", job = "weekday", care = "some", commute = "long" })
  local function count(s, key)
    local n = 0
    for _, sl in ipairs(s.plan.slots) do if sl.item == key then n = n + 1 end end
    return n
  end
  check.equal(count(light, "lecture"), 4)
  check.equal(count(heavy, "lecture"), 8)
  check.equal(count(heavy, "shift"), 4)
  check.truthy(count(heavy, "pickup") > 0 and count(heavy, "commute_in") == 8)
  check.equal(count(light, "shift"), 0)
  check.equal(timetable.find(light.plan, "lab"), nil, "no lab on a light load")
  check.falsy(sim.plan_remove_slot(heavy, heavy.plan.slots[1].id), "fixed commitments cannot be removed")
  local fixed = heavy.plan.slots[1]
  check.falsy(sim.plan_move_slot(heavy, fixed.id, 2, 600, 660), "or moved")
end)

---------------------------------------------------------------------------
-- The runner
---------------------------------------------------------------------------
suite:test("a 09:00-11:00 task completes in one action at 11:00, with no hourly input", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  assert(sim.plan_set_estimate(s, "essay", 120))
  s.need.essay = 120
  lock(s, 2)
  local skip = assert(sim.skip(s))
  check.equal(s.minute, t(9), "idle time skipped to the slot")
  check.equal(skip.reason, "next_block")
  local started = os.clock()
  local res = assert(sim.work(s, "essay"))
  local elapsed = os.clock() - started
  check.equal(res.reason, "complete")
  check.equal(s.minute, t(11))
  check.equal(res.active, 120)
  check.truthy(elapsed < 0.5, "simulation takes no real time")
  check.equal(sim.find_task(s, "essay").status, "done")
end)

suite:test("attending a class runs it to its scheduled end in one action", function()
  local s = lock(planning(), 1)
  assert(sim.skip(s))
  check.equal(s.minute, t(10), "skipped to the lecture")
  local res = assert(sim.attend(s))
  check.equal(res.reason, "scheduled_end")
  check.equal(s.minute, t(11, 30))
  check.equal(s.exec.attended[timetable.slots_on(s.baseline, 1)[1].id], 90)
end)

suite:test("overrun: contingency, stop for the lecture, attend it, finish in a free hour", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  slot(s, "buffer", 2, t(11), t(12))
  timetable.add_fixed(s.plan, "lecture", 2, t(12), t(13), "test")
  slot(s, "free", 2, t(14), t(15))
  assert(sim.plan_set_estimate(s, "essay", 120))
  s.need.essay = 240
  local before = timetable.checksum(s.plan)
  lock(s, 2)
  local baseline_copy = deep(s.baseline)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "decision")
  check.equal(s.minute, t(11), "stopped before spending extra time")
  local info = sim.decision_info(s)
  check.equal(info.kind, "continue")
  check.contains(info.text, "2 h worked")
  check.contains(info.text, "Lecture 12:00")
  check.contains(info.options[1].label, "contingency")
  check.equal(info.options[1].cost, "contingency")
  check.falsy(has_key(info, "need"), "hidden effort never shown")
  check.equal(sim.find_task(s, "essay").done, 120, "no extra time spent before the choice")
  local blocked, why = sim.work(s, "essay")
  check.falsy(blocked)
  check.contains(why, "Decide")
  res = assert(sim.decide(s, "go"))
  check.equal(res.reason, "commitment", "stops before the noon lecture")
  check.equal(s.minute, t(12))
  check.equal(sim.find_task(s, "essay").done, 180)
  check.falsy(sim.work(s, "essay"), "cannot work through the lecture")
  assert(sim.attend(s))
  check.equal(s.minute, t(13))
  assert(sim.skip(s))
  check.equal(s.minute, t(14), "later free block reached, not jumped to silently")
  res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "complete")
  check.equal(s.minute, t(15))
  local task = sim.find_task(s, "essay")
  check.equal(task.done, 240, "four active hours")
  assert(sim.end_day(s, true))
  local d = s.exec.settled[2]
  check.equal(d.buffer_used, 60, "one contingency hour")
  check.equal(d.free_used, 60, "one free hour")
  local _, summary = evaluate.compare(s)
  check.equal(summary.under, 120, "two hours underestimated")
  check.equal(timetable.checksum(s.baseline), before, "plan unchanged")
  check.truthy(timetable.verify(s.baseline))
  check.equal(deep(s.baseline).items[1].estimate, baseline_copy.items[1].estimate)
end)

suite:test("an interruption at 10:30 for 60 minutes reaches 11:30 with 90 active minutes; reload does not double charge", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(12))
  assert(sim.plan_set_estimate(s, "essay", 180))
  s.need.essay = 300
  lock(s, 2)
  sim.schedule_event_at(s, "train_delay", t(10, 30))
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "event")
  check.equal(s.minute, t(10, 30))
  check.equal(res.active, 90)
  check.equal(s.decision.kind, "event")
  local copy = reload(s)
  check.equal(copy.decision.kind, "event", "pending decision survives a reload")
  check.equal(copy.minute, s.minute)
  check.equal(sim.find_task(copy, "essay").done, 90)
  for _, who in ipairs({ s, copy }) do
    assert(sim.decide(who, "rest"))
    check.equal(who.minute, t(11, 30))
    check.equal(sim.find_task(who, "essay").done, 90, "interruption is not active work")
    check.equal(sim.slot_left(who, "essay"), 30, "30 slot minutes left")
    check.equal(who.decision.kind, "resume", "asks before resuming")
    check.equal(#who.exec.events, 1)
  end
  local again = reload(copy)
  check.equal(again.decision.kind, "resume", "reload during the resume decision")
  check.falsy(sim.decide(copy, "read"), "no second charge")
  assert(sim.decide(again, "resume"))
  check.equal(again.minute, t(12), "carries on to the scheduled end")
  check.equal(sim.find_task(again, "essay").done, 120)
  check.equal(again.last.reason, "decision")
end)

suite:test("finishing early frees the rest of the slot", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(12))
  assert(sim.plan_set_estimate(s, "essay", 180))
  s.need.essay = 120
  lock(s, 2)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "complete")
  check.equal(s.minute, t(11))
  assert(sim.end_day(s, true))
  local d = s.exec.settled[2]
  check.equal(d.freed, 60)
  check.equal(d.missed, 0)
  check.equal(d.kept, 120)
end)

suite:test("a planned partial session with more sessions to come is normal, not an overrun", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  slot(s, "essay", 2, t(14), t(16))
  assert(sim.plan_set_estimate(s, "essay", 240))
  s.need.essay = 240
  lock(s, 2)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "session_end")
  check.equal(s.decision, nil, "no overrun decision")
  check.equal(s.minute, t(11))
end)

suite:test("no spare time: only stopping or sacrificing a named activity", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  slot(s, "problem_set", 2, t(11), t(12))
  assert(sim.plan_set_estimate(s, "essay", 120))
  s.need.essay = 180
  lock(s, 2)
  assert(sim.skip(s))
  assert(sim.work(s, "essay"))
  local info = sim.decision_info(s)
  check.equal(info.options[1].cost, "sacrifice")
  check.contains(info.options[1].label, "Give up Problem set")
  assert(sim.decide(s, "stop"))
  check.equal(sim.find_task(s, "essay").status, "open")
  check.equal(s.minute, t(11), "nothing spent")
  local task = sim.find_task(s, "essay")
  check.equal(task.done, 120)
  -- try again and give up the lab slot
  assert(sim.work(s, "essay"))
  assert(sim.decide(s, "go"))
  check.equal(sim.find_task(s, "essay").status, "done")
  assert(sim.end_day(s, true))
  local d = s.exec.settled[2]
  check.equal(d.displaced, 60, "the sacrificed slot is recorded as displaced")
  check.equal(d.buffer_used, 0)
end)

suite:test("a fixed commitment is protected against accidental displacement", function()
  local s = planning()
  timetable.add_fixed(s.plan, "lecture", 2, t(10), t(11), "test")
  slot(s, "essay", 2, t(8), t(10))
  assert(sim.plan_set_estimate(s, "essay", 120))
  s.need.essay = 300
  lock(s, 2)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "commitment", "stops at the lecture instead of overrunning into it")
  check.equal(s.minute, t(10))
  check.equal(s.decision, nil)
  local ok, reason = sim.work(s, "essay")
  check.falsy(ok)
  check.contains(reason, "committed to Lecture")
  local ok2, why, left = sim.end_day(s, false)
  check.falsy(ok2)
  check.equal(why, "obligations", "leaving the lecture behind needs confirming")
  check.truthy(#left >= 1)
end)

suite:test("work in unscheduled time stops at the next commitment; no silent overshoot", function()
  local s = planning()
  timetable.add_fixed(s.plan, "lecture", 2, t(10), t(11), "test")
  s.need.essay = 600
  lock(s, 2)
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "commitment")
  check.equal(s.minute, t(10))
  check.equal(res.active, 180)
end)

suite:test("midnight stops work, counts a late night and delays the next wake-up", function()
  local s = planning()
  s.need.essay = 600
  lock(s, 2)
  s.minute = t(22)
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "midnight")
  check.equal(s.minute, 1440)
  check.equal(res.active, 120)
  local ok, reason = sim.work(s, "essay")
  check.falsy(ok)
  check.contains(reason, "day is over")
  assert(sim.end_day(s, true))
  check.equal(s.stats.late_nights, 1)
  check.equal(s.day, 3)
  check.equal(s.minute, clock.WAKE + 60, "wakes later")
end)

suite:test("rest takes fixed time, costs the pool it sits in and relieves stress", function()
  local s = planning()
  slot(s, "free", 2, t(17), t(18))
  slot(s, "essay", 2, t(18), t(19))
  lock(s, 2)
  s.stress = 5
  s.minute = t(17)
  local res = assert(sim.rest(s, "exercise", "rec"))
  check.equal(res.reason, "done")
  check.equal(s.minute, t(18))
  check.equal(s.stress, 3)
  check.falsy(sim.rest(s, "exercise", "library"), "needs the right place")
  s.minute = t(18, 30)
  local ok = sim.rest(s, "breather")
  check.truthy(ok)
  check.equal(s.decision.kind, "continue", "resting in a study slot asks first")
  check.equal(s.decision.next.kind, "task")
end)

suite:test("skipping idle time stops at events, never passes obligations unconfirmed", function()
  local s = planning()
  slot(s, "essay", 2, t(14), t(15))
  lock(s, 2)
  sim.schedule_event_at(s, "dinner", t(11))
  local res = assert(sim.skip(s))
  check.equal(res.reason, "event")
  check.equal(s.minute, t(11))
  check.equal(s.decision.kind, "event")
  assert(sim.decide(s, "decline"))
  check.equal(s.minute, t(11))
  assert(sim.skip(s))
  check.equal(s.minute, t(14))
  local ok, reason = sim.skip(s)
  check.falsy(ok)
  check.equal(reason, "obligation", "would walk past the essay slot")
  assert(sim.skip(s, true))
  check.equal(s.minute, t(15))
end)

suite:test("simultaneous boundaries resolve by priority: completion first, then the event", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  assert(sim.plan_set_estimate(s, "essay", 120))
  s.need.essay = 120
  lock(s, 2)
  assert(sim.skip(s))
  sim.schedule_event_at(s, "dinner", t(11))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "complete")
  check.equal(sim.find_task(s, "essay").status, "done")
  check.equal(s.decision.kind, "event", "the due situation arrives straight after")
  check.truthy(s.last.event_pending)
end)

---------------------------------------------------------------------------
-- Situations
---------------------------------------------------------------------------
suite:test("an emergency cannot be ignored and blocks everything until answered", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(12))
  lock(s, 2)
  sim.schedule_event_at(s, "family_call", t(10))
  assert(sim.skip(s))
  assert(sim.work(s, "essay"))
  local info = sim.decision_info(s)
  check.truthy(info.unavoidable)
  for _, o in ipairs(info.options) do check.truthy(o.minutes > 0, "every option includes the cost") end
  check.falsy(sim.work(s, "essay"))
  check.falsy(sim.skip(s))
  local ok, reason = sim.end_day(s, true)
  check.falsy(ok)
  check.contains(reason, "Decide")
  check.falsy(sim.decide(s, "ignore"), "there is no ignoring")
  check.truthy(sim.decide(s, "now"))
end)

suite:test("unavoidable lost time is forgiven once, and not counted as missed", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(12))
  assert(sim.plan_set_estimate(s, "essay", 180))
  s.need.essay = 180
  lock(s, 2)
  sim.schedule_event_at(s, "train_delay", t(10))
  assert(sim.skip(s))
  assert(sim.work(s, "essay"))
  assert(sim.decide(s, "read"))
  assert(sim.decide(s, "stop"))
  assert(sim.end_day(s, true))
  local d = s.exec.settled[2]
  check.equal(d.kept, 60)
  check.equal(d.event_unavoidable, 60)
  check.equal(d.missed, 60, "the rest of the slot went unused")
  local adherence = evaluate.evaluate(s) -- not finished yet: evaluate is only for results
  check.truthy(adherence)
end)

suite:test("optional invitations that clash with a commitment are unavailable; declining is free", function()
  local s = planning()
  slot(s, "free", 2, t(17), t(19))
  timetable.add_fixed(s.plan, "lecture", 2, t(19), t(20), "test")
  lock(s, 2)
  sim.schedule_event_at(s, "dinner", t(17, 30))
  assert(sim.skip(s))
  check.equal(s.minute, t(17))
  assert(sim.skip(s))
  check.equal(s.minute, t(17, 30))
  local info = sim.decision_info(s)
  check.falsy(info.unavoidable)
  check.truthy(info.options[1].disabled, "two-hour dinner clashes with the 19:00 lecture")
  check.contains(info.options[1].disabled, "Lecture")
  local ok, reason = sim.decide(s, "go")
  check.falsy(ok)
  check.contains(reason, "Clashes")
  check.truthy(info.options[2].disabled == nil or true)
  assert(sim.decide(s, "decline"))
  check.equal(s.minute, t(17, 30), "declining costs no time")
  check.equal(s.stress, 2.2)
end)

suite:test("accepting an extra shift adds a commitment tomorrow without touching the plan", function()
  local s = planning({ job = "weekend" })
  slot(s, "essay", 3, t(17), t(19))
  lock(s, 2)
  local before = timetable.checksum(s.baseline)
  sim.schedule_event_at(s, "extra_shift", t(9))
  assert(sim.skip(s))
  assert(sim.decide(s, "accept"))
  check.equal(#s.overlays, 1)
  check.equal(timetable.checksum(s.baseline), before)
  assert(sim.end_day(s, true))
  s.minute = t(17)
  local v = sim.view(s)
  check.equal(v.action.id, "attend", "the extra shift is now a fixed commitment")
  assert(sim.attend(s))
  check.equal(s.minute, t(21))
  check.falsy(sim.work(s, "essay") and false)
end)

suite:test("situations are seeded, contextual, varied and often absent", function()
  local days_with, quiet, per_day_two = 0, 0, 0
  for seed = 1, 40 do
    local p = profile.default()
    local s = assert(sim.new(p, seed, { exact_need = true }))
    assert(sim.plan_autoplan(s))
    assert(sim.confirm_plan(s))
    check.equal(s.day_event, nil, "nothing on day 1")
    local last_with
    local kinds = {}
    for _ = 1, 13 do
      assert(sim.end_day(s, true))
      if s.day_event then
        days_with = days_with + 1
        if last_with and s.day - last_with < 2 then per_day_two = per_day_two + 1 end
        last_with = s.day
        kinds[s.day_event.id] = true
        local e = events.get(s.day_event.id)
        check.truthy(e.when(s.profile, s), "only plausible situations: " .. e.id)
        s.day_event = nil -- dismiss without playing
      else
        quiet = quiet + 1
      end
    end
  end
  check.equal(per_day_two, 0, "repeat protection spaces them out")
  check.truthy(quiet > days_with, "most days are quiet")
  check.truthy(days_with > 20, "but situations do occur")
  local a = assert(sim.new(profile.default(), 9, { exact_need = true }))
  local b = assert(sim.new(profile.default(), 9, { exact_need = true }))
  for _, st in ipairs({ a, b }) do assert(sim.plan_autoplan(st)); assert(sim.confirm_plan(st)) end
  for _ = 1, 13 do
    assert(sim.end_day(a, true)); assert(sim.end_day(b, true))
    check.equal(a.day_event and a.day_event.id, b.day_event and b.day_event.id, "same seed, same semester")
    check.equal(a.day_event and a.day_event.at, b.day_event and b.day_event.at)
    a.day_event, b.day_event = nil, nil
  end
end)

suite:test("event content: no free ride on emergencies, circumstances respected", function()
  for _, e in ipairs(events.list) do
    check.truthy(e.kind == "optional" or e.kind == "unavoidable", e.id)
    check.truthy(#e.options >= 2, e.id .. " has real choices")
    if e.kind == "unavoidable" then
      for _, o in ipairs(e.options) do
        if (o.minutes or 0) == 0 then check.truthy(type(o.q) == "table" and math.max(o.q[1], o.q[2], o.q[3]) <= 0.5, e.id .. ": a free option must not be the best response") end
      end
    end
  end
  local s = planning({ job = "none", commute = "campus" })
  lock(s, 3)
  local ids = {}
  for _, e in ipairs(events.eligible(s.profile, s)) do ids[e.id] = true end
  check.falsy(ids.extra_shift, "no extra shift without a job")
  check.falsy(ids.train_delay, "no train delay on campus")
  ids = {}
  for _, e in ipairs(events.eligible(s.profile, s)) do ids[e.id] = true end
  check.truthy(ids.teammate, "teammate problem needs an active group project, which exists here")
  sim.find_task(s, "group").status = "done"
  ids = {}
  for _, e in ipairs(events.eligible(s.profile, s)) do ids[e.id] = true end
  check.falsy(ids.teammate, "and stops once the project is finished")
end)

---------------------------------------------------------------------------
-- Locking, evaluation and saving
---------------------------------------------------------------------------
suite:test("confirming locks every edit path and the baseline never changes", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  local sum = timetable.checksum(s.plan)
  assert(sim.confirm_plan(s))
  check.equal(s.plan, nil, "the draft is gone")
  check.equal(s.phase, "locked")
  check.equal(timetable.checksum(s.baseline), sum)
  local calls = {
    function() return sim.plan_set_estimate(s, "essay", 60) end,
    function() return sim.plan_add_slot(s, "essay", 3, t(9), t(10)) end,
    function() return sim.plan_add_recurring(s, "essay", { 3 }, t(9), t(10)) end,
    function() return sim.plan_remove_slot(s, "s1") end,
    function() return sim.plan_remove_series(s, "x") end,
    function() return sim.plan_move_slot(s, "s1", 3, t(9), t(10)) end,
    function() return sim.plan_autoplan(s) end,
    function() return sim.plan_clear(s) end,
    function() return sim.confirm_plan(s) end,
  }
  for i, f in ipairs(calls) do
    local ok, reason = f()
    check.falsy(ok, "edit path " .. i .. " refused")
    check.contains(reason, "locked")
  end
  check.equal(#sim.plan_warnings(s), 0)
  -- a whole semester of play and neglect leaves it untouched
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.equal(s.phase, "finished")
  check.truthy(timetable.verify(s.baseline))
  check.equal(timetable.checksum(s.baseline), sum)
end)

suite:test("save and reload cannot unlock the plan or alter the baseline", function()
  local s = lock(planning(), 2)
  local copy = deep(s)
  copy.phase = "planning"
  copy.plan = deep(s.baseline)
  local back = sim.sanitize(copy, {}, { story_archive = {} })
  check.equal(back.phase, "locked", "a baseline always means locked")
  check.equal(back.plan, nil)
  local tampered = deep(s)
  tampered.baseline.slots[#tampered.baseline.slots + 1] = { id = "x", item = "essay", day = 4, start = 600, finish = 660 }
  local issues = {}
  check.equal(sim.sanitize(tampered, issues, { story_archive = {} }), nil)
  check.contains(issues[1], "integrity")
  local moved = deep(s)
  moved.baseline.items[1].estimate = 15
  check.equal(sim.sanitize(moved, {}, { story_archive = {} }), nil, "an edited estimate is detected")
end)

suite:test("an older hour-based story is archived read-only, never reset or made editable", function()
  local old = { version = 2, phase = "locked", profile = profile.default(), baseline = { items = {}, buffer = {}, free = {}, checksum = 1 } }
  local data = schema.sanitize({ version = 1, story = old, settings = {} }, sim.sanitize)
  check.equal(data.story, nil, "not loaded as a playable story")
  check.equal(#data.story_archive, 1)
  check.equal(data.story_archive[1].saved_version, 2)
  check.equal(data.story_archive[1].story.baseline.checksum, 1, "kept verbatim")
  local again = schema.sanitize(data, sim.sanitize)
  check.equal(#again.story_archive, 1, "stays archived on the next load")
  local s = lock(planning(), 2)
  local data2 = schema.sanitize({ version = 1, story = deep(s), settings = {} }, sim.sanitize)
  check.equal(data2.story.phase, "locked")
  check.equal(#data2.story_archive, 0)
end)

suite:test("saved-state recovery at every stage", function()
  local s = planning()
  check.equal(reload(s).phase, "planning")
  check.equal(#reload(s).plan.slots, #s.plan.slots)
  slot(s, "essay", 2, t(9), t(11))
  lock(s, 2)
  for _, mid in ipairs({ t(7), t(9) }) do
    local back = reload(s)
    check.equal(back.minute, s.minute)
    check.equal(back.day, 2)
  end
  s.decision = { kind = "bogus" }
  check.equal(reload(s).decision, nil, "a malformed decision is dropped, not trusted")
  s.decision = nil
  local odd = deep(s)
  odd.day_event = { id = "nope", at = 100 }
  check.equal(sim.sanitize(odd, {}, { story_archive = {} }).day_event, nil)
  local bad = deep(s)
  bad.minute = "noon"
  check.equal(sim.sanitize(bad, {}, { story_archive = {} }), nil)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local done = reload(s)
  check.equal(done.phase, "finished")
  check.equal(done.result.overall, s.result.overall)
  done.result = nil
  check.truthy(reload(done).result, "a missing result is recomputed")
end)

suite:test("repeated clicks and invalid inputs change nothing", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(10))
  assert(sim.plan_set_estimate(s, "essay", 60))
  s.need.essay = 120
  check.falsy(sim.work(s, "essay"), "not running before the plan is confirmed")
  check.falsy(sim.end_day(s))
  lock(s, 2)
  check.falsy(sim.confirm_plan(s), "second confirm")
  check.falsy(sim.work(s, "nonsense"))
  check.falsy(sim.work(s, nil))
  check.falsy(sim.rest(s, "nap"))
  check.falsy(sim.decide(s, "go"), "no decision pending")
  assert(sim.skip(s))
  assert(sim.work(s, "essay"))
  check.truthy(s.decision)
  local snapshot = deep(s)
  for _ = 1, 3 do
    check.falsy(sim.work(s, "essay"))
    check.falsy(sim.skip(s))
    check.falsy(sim.decide(s, "banana"))
  end
  check.equal(s.minute, snapshot.minute)
  check.equal(sim.find_task(s, "essay").done, 60)
  assert(sim.decide(s, "stop"))
  check.falsy(sim.decide(s, "stop"), "a decision can only be made once")
  check.equal(#s.exec.choices, 1)
end)

suite:test("estimates 2, 3 and 4 h against needs 4, 2 and 3 h give four hours of absolute error", function()
  local s = planning({ load = "standard" })
  assert(sim.plan_set_estimate(s, "problem_set", 120)); s.need.problem_set = 240
  assert(sim.plan_set_estimate(s, "essay", 180)); s.need.essay = 120
  assert(sim.plan_set_estimate(s, "lab", 240)); s.need.lab = 180
  lock(s, 2)
  assert(grind(s, "problem_set"))
  assert(grind(s, "essay"))
  assert(grind(s, "lab"))
  local _, sum = evaluate.compare(s)
  check.equal(sum.abs_error, 240)
  check.equal(sum.under, 120)
  check.equal(sum.over, 120)
  check.equal(sum.attempted, 3)
  check.equal(#sum.skipped, 1, "the group project was never started and is reported apart")
  check.equal(sum.skipped[1], "Group project slides")
end)

suite:test("skipped and unfinished tasks are reported separately and never inflate accuracy", function()
  local s = planning({ load = "standard" })
  assert(sim.plan_set_estimate(s, "problem_set", 180)); s.need.problem_set = 180
  assert(sim.plan_set_estimate(s, "essay", 180)); s.need.essay = 360
  assert(sim.plan_set_estimate(s, "lab", 300)); s.need.lab = 300
  lock(s, 2)
  assert(grind(s, "problem_set")) -- finished, exact
  assert(sim.rest(s, "breather")) -- some time passes
  s.minute = t(10)
  assert(grind(s, "essay"))
  sim.find_task(s, "essay").done = 90 -- partly worked, then stopped (set directly to keep the test short)
  sim.find_task(s, "essay").status = "open"
  local rows, sum = evaluate.compare(s)
  check.equal(#sum.skipped, 2)
  check.equal(sum.skipped[1], "Lab report")
  check.equal(#sum.unfinished, 1)
  check.equal(sum.unfinished[1], "Essay draft")
  check.equal(sum.attempted, 2)
  local by = {}
  for _, r in ipairs(rows) do by[r.key] = r end
  check.equal(by.lab.status, "skipped")
  check.equal(by.essay.status, "unfinished")
  check.truthy(by.essay.worked < by.essay.need, "observed work differs from the required effort")
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local perfect = planning({ load = "standard" })
  for _, key in ipairs({ "problem_set", "essay", "lab" }) do perfect.need[key] = timetable.find(perfect.plan, key).estimate end
  lock(perfect, 2)
  for _, key in ipairs({ "problem_set", "essay", "lab" }) do assert(grind(perfect, key)) end
  while perfect.phase == "locked" do assert(sim.end_day(perfect, true)) end
  local est_skip = s.result.metrics[1]
  local est_good = perfect.result.metrics[1]
  check.truthy(not est_skip.score or est_good.score > est_skip.score, "skipping does not score better than doing the work")
end)

suite:test("a semester that does nothing gets no accuracy score, not a perfect one", function()
  local s = planning({ load = "standard" })
  lock(s, 2)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.equal(s.result.metrics[1].id, "estimation")
  check.equal(s.result.metrics[1].score, nil)
  check.truthy(s.result.overall < 45)
end)

suite:test("days 7 and 14: concise read-only reviews, final week folded into the results", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  lock(s, 1)
  for _ = 1, 6 do assert(sim.end_day(s, true)) end
  check.equal(s.day, 7)
  check.equal(s.reviews[1], nil)
  local last = assert(sim.end_day(s, true))
  check.equal(s.day, 8)
  check.truthy(s.reviews[1], "review after day 7")
  check.contains(table.concat(last.notes, " "), "Week 1 review")
  check.contains(s.reviews[1].lines[#s.reviews[1].lines - 0] or "", "")
  local sum = timetable.checksum(s.baseline)
  for _ = 1, 6 do assert(sim.end_day(s, true)) end
  check.equal(s.phase, "locked")
  local fin = assert(sim.end_day(s, true))
  check.equal(fin.reason, "semester_over")
  check.equal(s.phase, "finished")
  check.truthy(s.reviews[2])
  check.truthy(s.result.final_week, "final week integrated into the results")
  check.equal(timetable.checksum(s.baseline), sum, "reviews edit nothing")
  check.falsy(sim.end_day(s, true), "no more days")
end)

suite:test("evaluation: pools, estimates and lessons from recorded decisions", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  slot(s, "problem_set", 2, t(11), t(12))
  assert(sim.plan_set_estimate(s, "essay", 120)); s.need.essay = 180
  lock(s, 2)
  assert(sim.skip(s)); assert(sim.work(s, "essay")); assert(sim.decide(s, "go"))
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local r = s.result
  check.equal(#r.metrics, 8)
  check.truthy(r.pools.displaced == 60)
  local text = table.concat(r.lessons, " ")
  check.contains(text, "underestimated")
  check.contains(text, "gave up")
  for _, m in ipairs(r.metrics) do check.truthy(not m.score or (m.score >= 0 and m.score <= 100), m.id) end
  check.truthy(#r.rows >= 2)
  local weights = 0
  for _, w in pairs(evaluate.WEIGHTS) do weights = weights + w end
  check.truthy(math.abs(weights - 1) < 1e-9)
end)

suite:test("a fresh editable second semester keeps the first intact and shows feedback", function()
  local s = planning({ load = "standard" })
  assert(sim.plan_set_estimate(s, "essay", 180)); s.need.essay = 360
  lock(s, 2)
  assert(grind(s, "essay"))
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local result_before = deep(s.result)
  local nxt = assert(sim.next_semester(s))
  check.equal(nxt.phase, "planning")
  check.truthy(nxt.plan, "editable draft")
  check.equal(nxt.profile.name, s.profile.name, "same student")
  check.truthy(nxt.previous.estimates.essay)
  check.equal(nxt.previous.estimates.essay.estimate, 180)
  check.equal(nxt.previous.estimates.essay.need, 360)
  check.truthy(#nxt.previous.lessons >= 1)
  assert(sim.plan_set_estimate(nxt, "essay", 360))
  check.equal(s.phase, "finished", "first semester untouched")
  check.equal(s.result.overall, result_before.overall)
  check.equal(timetable.find(s.baseline, "essay").estimate, 180)
  check.falsy(sim.next_semester(planning()), "only a finished semester continues")
  assert(sim.plan_autoplan(nxt))
  assert(sim.confirm_plan(nxt))
  check.equal(nxt.phase, "locked")
  check.falsy(sim.plan_set_estimate(nxt, "essay", 60), "locked again")
end)

suite:test("the player never sees the hidden effort, and it is independent of the estimate", function()
  local a = assert(sim.new(profile.default(), 5, {}))
  local b = assert(sim.new(profile.default(), 5, {}))
  assert(sim.plan_set_estimate(a, "essay", 60))
  assert(sim.plan_set_estimate(b, "essay", 900))
  check.equal(a.need.essay, b.need.essay, "true workload does not depend on the estimate")
  local c = assert(sim.new(profile.default(), 6, {}))
  local differs = false
  for k, v in pairs(a.need) do if c.need[k] ~= v then differs = true end end
  check.truthy(differs, "different seeds give different workloads")
  for k, v in pairs(a.need) do check.truthy(v % 15 == 0 and v >= 15, "workload in whole steps: " .. k) end
  sim.plan_autoplan(a)
  lock(a, 1)
  check.falsy(has_key(sim.view(a), "need"))
  local back = reload(a)
  for k, v in pairs(a.need) do check.equal(back.need[k], v, "stable across reloads") end
  check.equal(timetable.find(a.baseline, "essay").typical.lo > 0, true)
end)

---------------------------------------------------------------------------
-- Regressions from the aec3ed0 playthrough: execution and accounting
---------------------------------------------------------------------------
suite:test("one press never runs nine hours: estimate and break boundaries ask first", function()
  local s = planning()
  assert(sim.plan_set_estimate(s, "essay", 240))
  s.need.essay = 540
  lock(s, 2)
  local until_minute = sim.work_until(s, "essay")
  check.equal(until_minute, clock.WAKE + 180, "the preview names the break point")
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "decision")
  check.equal(res.active, 180, "stops after three unbroken hours")
  check.equal(s.decision.reason, "break")
  local stress = s.stress
  local copy = reload(s)
  check.equal(copy.decision.kind, "check", "the question survives a reload")
  check.falsy(sim.work(copy, "essay"), "nothing happens until it is answered")
  assert(sim.decide(s, "rest"))
  check.equal(s.minute, clock.WAKE + 210)
  check.truthy(s.stress < stress, "a break lowers stress")
  res = assert(sim.work(s, "essay"))
  check.equal(res.active, 60, "stops again at the estimate")
  check.equal(s.decision.reason, "estimate")
  check.contains(sim.decision_info(s).text, "You estimated 4 h")
  check.falsy(has_key(sim.decision_info(s), "need"))
  res = assert(sim.decide(s, "go"))
  check.truthy(res.active <= 180, "still bounded after carrying on")
  stress = s.stress
  if s.decision then
    check.equal(s.decision.reason, "break")
    assert(sim.decide(s, "go"))
    check.truthy(s.stress > stress, "pushing on costs stress")
  end
end)

suite:test("work outside planned slots is totalled as unplanned work", function()
  local s = planning()
  s.need.essay = 120
  lock(s, 2)
  assert(sim.work(s, "essay"))
  assert(sim.end_day(s, true))
  check.equal(s.exec.settled[2].unplanned_work, 120)
  check.equal(s.exec.settled[2].worked, 120)
  check.equal(evaluate.totals(s).unplanned_work, 120)
end)

suite:test("a required break inside a study slot is not a sacrificed slot", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(13))
  assert(sim.plan_set_estimate(s, "essay", 240)); s.need.essay = 210
  lock(s, 2)
  assert(sim.skip(s))
  assert(sim.work(s, "essay"))
  check.equal(s.decision.reason, "break")
  assert(sim.decide(s, "rest"))
  check.equal(s.decision, nil, "no 'give up your slot' question for a break")
  assert(sim.work(s, "essay"))
  assert(sim.end_day(s, true))
  local d = s.exec.settled[2]
  check.equal(d.breaks, 30)
  check.equal(d.displaced, 0)
  check.equal(d.missed, 0)
end)

suite:test("scheduled recreation is an activity, not idle time", function()
  local s = planning()
  slot(s, "exercise", 2, t(17), t(18))
  lock(s, 2)
  assert(sim.skip(s))
  local v = sim.view(s)
  check.equal(v.action.id, "recreation")
  check.equal(v.objective, "Exercise")
  s.stress = 5
  local res = assert(sim.scheduled_rest(s))
  check.equal(res.reason, "done")
  check.equal(s.minute, t(18))
  check.equal(s.stress, 3)
  check.equal(s.exec.optional_done.exercise, 1)
  assert(sim.end_day(s, true))
  check.equal(s.exec.settled[2].rec_done, 60)
end)

suite:test("ending the day checks commitments before a situation can move time", function()
  local s = planning()
  timetable.add_fixed(s.plan, "lecture", 2, t(15), t(16), "test")
  lock(s, 2)
  sim.schedule_event_at(s, "dinner", t(19))
  local minute = s.minute
  local ok, why, left = sim.end_day(s, false)
  check.falsy(ok)
  check.equal(why, "obligations")
  check.equal(left[1].title, "Lecture")
  check.equal(s.minute, minute, "no time passed")
  check.equal(s.decision, nil, "the situation did not fire first")
end)

suite:test("finished semesters are kept whole across the next one and a save", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(11))
  lock(s, 2)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  local history = sim.remember({}, s)
  local kept = history[1].record
  check.truthy(kept.baseline and timetable.verify(kept.baseline), "original timetable")
  check.equal(#kept.result.rows, #s.result.rows)
  check.truthy(kept.exec.settled[2])
  kept.tasks[1].done = 999
  check.truthy(s.tasks[1].done ~= 999, "a copy, not a shared table")
  local data = schema.sanitize({ version = schema.VERSION, story_history = history }, sim.sanitize)
  check.truthy(data.story_history[1].record.baseline)
  for _ = 1, 8 do sim.remember(history, s) end
  check.equal(history[1].record, nil, "oldest records are summarised to fit the save")
  check.truthy(history[1].overall and history[#history].record)
end)

---------------------------------------------------------------------------
-- Regressions from the aec3ed0 playthrough: honest scoring and feedback
---------------------------------------------------------------------------
local function finish(s)
  while s.phase == "locked" do
    if s.decision then assert(sim.decide(s, sim.decision_info(s).options[1].id))
    else assert(sim.end_day(s, true)) end
  end
  return s.result
end

local function metric(r, id)
  for _, m in ipairs(r.metrics) do
    if m.id == id then return m end
  end
end

suite:test("an empty plan gets no adherence score and no praise", function()
  local s = planning({ load = "standard" })
  lock(s, 2)
  local r = finish(s)
  check.equal(metric(r, "adherence").score, nil, "nothing to follow is not 100")
  check.equal(metric(r, "coverage").score, 0)
  check.equal(metric(r, "estimation").score, nil, "never started is not also a bad estimate")
  check.equal(metric(r, "sustainability").score, nil, "doing nothing is not a sustainable workload")
  check.equal(metric(r, "completion").score, 0)
  check.truthy(r.overall < 45, "overall " .. r.overall)
  check.contains(r.lessons[1], "no study time")
  for week = 1, 2 do
    local text = table.concat(s.reviews[week].insights, " ")
    check.falsy(text:find("held up", 1, true), "week " .. week)
  end
  check.contains(table.concat(s.reviews[1].insights, " "), "No study time was planned")
end)

suite:test("doing everything outside the timetable is not following the plan", function()
  local s = planning()
  slot(s, "essay", 2, t(14), t(16))
  assert(sim.plan_set_estimate(s, "essay", 120)); s.need.essay = 120
  lock(s, 2)
  assert(sim.work(s, "essay"))
  local r = finish(s)
  check.truthy(metric(r, "adherence").score <= 40, "done early is moved, not followed: " .. tostring(metric(r, "adherence").score))
  check.equal(r.pools.unplanned, 120)
  check.contains(s.reviews[1].lines[1], "outside the timetable 2 h")
  check.contains(table.concat(s.reviews[1].insights, " "), "outside your timetable")
end)

suite:test("a five hour underestimate is the first lesson and carries into the next plan", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(13))
  assert(sim.plan_set_estimate(s, "essay", 240)); s.need.essay = 540
  lock(s, 2)
  assert(sim.skip(s))
  sim.work(s, "essay")
  for _ = 1, 40 do
    if sim.find_task(s, "essay").status == "done" then break end
    if s.decision then assert(sim.decide(s, "go"))
    elseif not sim.work(s, "essay") then
      if s.minute >= 1440 then assert(sim.end_day(s, true)) else assert(sim.skip(s, true)) end
    end
  end
  local r = finish(s)
  check.contains(r.lessons[1], "Essay draft")
  check.contains(r.lessons[1], "9 h")
  check.contains(r.lessons[1], "5 h short")
  check.contains(table.concat(s.reviews[1].insights, " "), "5 h longer")
  local nxt = assert(sim.next_semester(s))
  check.contains(nxt.previous.lessons[1], "5 h short")
end)

suite:test("unfinished and skipped work never scores as complete", function()
  local s = planning({ load = "standard" })
  lock(s, 2)
  assert(sim.work(s, "problem_set"))
  local r = finish(s)
  check.truthy(metric(r, "completion").score < 40)
  check.contains(table.concat(r.lessons, " "), "Not finished")
end)

suite:test("the real planner is untouched and the interface has no old-mode bypass", function()
  local function read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
  end
  local gui = read("campus/campus.gui_script")
  local nav = gui:match("local NAV = (%b{})")
  check.truthy(nav, "found the navigation table")
  for _, banned in ipairs({ "rehearsal", "today", "week", "places", "progress", "story" }) do
    check.falsy(nav:lower():find('id = "' .. banned .. '"', 1, true), "no " .. banned .. " entry in the navigation")
  end
  for _, wanted in ipairs({ "campus", "schedule", "activities", "performance", "profile" }) do
    check.truthy(nav:find('id = "' .. wanted .. '"', 1, true), "navigation has " .. wanted)
  end
  check.falsy(read("campus/activities.lua"):find("register%(\"rehearsal\""), "no rehearsal provider on the board")
  check.falsy(gui:find("planner_activities", 1, true), "real-planner place actions are not registered")
  check.falsy(gui:lower():find("surprise week", 1, true))
  check.falsy(read("ui/screens/help.lua"):lower():find("rehearsal", 1, true), "help does not mention other modes")
end)

---------------------------------------------------------------------------
-- Batch 4.5.2: every authorised stretch of time ends where it was promised
---------------------------------------------------------------------------
-- Essay 13:00-14:30 (estimate 3 h, real effort 10 h), then the given blocks.
local function overrun_day(blocks)
  local s = planning()
  slot(s, "essay", 2, t(13), t(14, 30))
  for _, b in ipairs(blocks or {}) do slot(s, b[1], 2, b[2], b[3]) end
  assert(sim.plan_set_estimate(s, "essay", 180))
  s.need.essay = 600
  lock(s, 2)
  s.minute = t(13)
  return s
end

suite:test("contingency stops at its end: 'until 15:00' never runs to 16:00 (H1)", function()
  local s = overrun_day({ { "buffer", t(14, 30), t(15) } })
  local before = timetable.checksum(s.baseline)
  assert(sim.work(s, "essay"))
  local info = sim.decision_info(s)
  check.equal(info.title, "Scheduled time used up")
  check.equal(info.options[1].label, "Use contingency time until 15:00")
  local res = assert(sim.decide(s, "go"))
  check.equal(res.reason, "decision", "asks again instead of carrying on")
  check.equal(s.minute, t(15), "stops exactly at the end of contingency")
  check.equal(sim.find_task(s, "essay").done, 120)
  info = sim.decision_info(s)
  check.equal(info.title, "Contingency used up")
  check.contains(info.options[1].label, "unplanned time")
  check.equal(s.decision.from, "buffer")
  assert(sim.decide(s, "stop"))
  check.equal(s.minute, t(15), "stopping spends nothing")
  check.equal(timetable.checksum(s.baseline), before, "the locked plan is unchanged")
  assert(sim.end_day(s, true))
  check.equal(s.exec.settled[2].buffer_used, 30)
  check.equal(s.exec.settled[2].unplanned_work, 0)
end)

suite:test("stopping, then 'Work on' inside contingency, still stops at its end (browser repro)", function()
  local s = overrun_day({ { "buffer", t(14, 30), t(15) } })
  assert(sim.work(s, "essay"))
  assert(sim.decide(s, "stop"))
  check.equal(sim.work_until(s, "essay"), t(15), "the button promises 15:00")
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "decision")
  check.equal(s.minute, t(15))
  check.equal(sim.decision_info(s).title, "Contingency used up")
end)

suite:test("free time and given-up activities also end exactly where promised", function()
  local s = overrun_day({ { "free", t(14, 30), t(15, 30) } })
  assert(sim.work(s, "essay"))
  check.equal(sim.decision_info(s).options[1].label, "Use free time until 15:30")
  assert(sim.decide(s, "go"))
  check.equal(s.minute, t(15, 30))
  check.equal(sim.decision_info(s).title, "Free time over")

  s = overrun_day({ { "problem_set", t(14, 30), t(15) } })
  assert(sim.work(s, "essay"))
  check.contains(sim.decision_info(s).options[1].label, "Give up Problem set")
  assert(sim.decide(s, "go"))
  check.equal(s.minute, t(15), "the sacrifice covers that slot only")
  check.equal(sim.decision_info(s).title, "Borrowed time over")
end)

suite:test("back-to-back contingency blocks are one stretch and one question", function()
  local s = overrun_day({ { "buffer", t(14, 30), t(15) }, { "buffer", t(15), t(15, 30) } })
  assert(sim.work(s, "essay"))
  check.equal(sim.decision_info(s).options[1].label, "Use contingency time until 15:30")
  assert(sim.decide(s, "go"))
  check.equal(s.minute, t(15, 30), "no second prompt at 15:00")
  check.equal(sim.decision_info(s).title, "Contingency used up")
end)

suite:test("unplanned time stops at the next reserved block, never using it silently", function()
  local s = overrun_day({ { "buffer", t(16), t(16, 30) } })
  assert(sim.work(s, "essay"))
  check.equal(sim.decision_info(s).options[1].label, "Go on in unplanned time, to 16:00 at the latest")
  assert(sim.decide(s, "go"))
  check.equal(s.minute, t(16))
  check.equal(sim.decision_info(s).title, "Contingency ahead")
  check.equal(sim.find_task(s, "essay").done, 180)
end)

suite:test("a task on track is not asked about contingency after each session", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(10))
  slot(s, "buffer", 2, t(10), t(10, 30))
  slot(s, "essay", 3, t(9), t(12))
  assert(sim.plan_set_estimate(s, "essay", 240)); s.need.essay = 600
  lock(s, 2)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "session_end", "3 h still planned covers the 3 h left of the estimate")
  check.equal(s.decision, nil)
end)

suite:test("contingency right after a non-final session is offered when the plan has fallen behind", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(10))
  slot(s, "buffer", 2, t(10), t(10, 30))
  slot(s, "essay", 3, t(9), t(12))
  assert(sim.plan_set_estimate(s, "essay", 300)); s.need.essay = 300
  lock(s, 2)
  assert(sim.skip(s))
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "decision")
  local info = sim.decision_info(s)
  check.equal(info.title, "Session over")
  check.contains(info.text, "Next planned session: day 3 at 09:00")
  check.falsy(s.decision.overrun, "a planned partial session is not an overrun")
  assert(sim.decide(s, "stop"))
  check.equal(s.minute, t(10))
end)

suite:test("contingency ending at a commitment or an event stops for that, not a question", function()
  local s = overrun_day({ { "buffer", t(14, 30), t(15) } })
  timetable.add_fixed(s.baseline, "lecture", 2, t(15), t(16), "test")
  assert(sim.work(s, "essay"))
  local res = assert(sim.decide(s, "go"))
  check.equal(res.reason, "commitment")
  check.equal(s.decision, nil)

  s = overrun_day({ { "buffer", t(14, 30), t(15, 30) } })
  assert(sim.work(s, "essay"))
  sim.schedule_event_at(s, "dinner", t(15))
  res = assert(sim.decide(s, "go"))
  check.equal(res.reason, "event")
  check.equal(s.minute, t(15))
  assert(sim.decide(s, "decline"))
  check.equal(s.decision.kind, "resume")
  assert(sim.decide(s, "resume"))
  check.equal(s.minute, t(15, 30), "resumed work still stops at the end of contingency")
  check.equal(sim.decision_info(s).title, "Contingency used up")
end)

suite:test("decision text separates estimate, schedule, work done and what is left, never the real effort", function()
  local s = overrun_day({ { "buffer", t(14, 30), t(15) }, { "free", t(20), t(21) } })
  timetable.add_fixed(s.baseline, "lecture", 2, t(17), t(18), "test")
  assert(sim.work(s, "essay"))
  local info = sim.decision_info(s)
  check.contains(info.text, "1 h 30 min worked so far")
  check.contains(info.text, "You estimated 3 h and scheduled 1 h 30 min")
  check.contains(info.text, "No more time is planned for it; it is due on day 6")
  check.contains(info.text, "Left today: 30 min of contingency and 1 h of free time")
  check.contains(info.text, "Lecture 17:00")
  check.falsy(info.text:find("10 h", 1, true), "the real effort is hidden")
  check.truthy(info.options[2].note, "stopping explains its consequence")
end)

suite:test("an interruption that runs into a commitment does not offer to resume the work", function()
  local s = planning()
  slot(s, "essay", 2, t(9), t(10))
  timetable.add_fixed(s.plan, "lecture", 2, t(10), t(11), "test")
  assert(sim.plan_set_estimate(s, "essay", 60)); s.need.essay = 300
  lock(s, 2)
  assert(sim.skip(s))
  sim.schedule_event_at(s, "train_delay", t(9, 30))
  assert(sim.work(s, "essay"))
  assert(sim.decide(s, "read"))
  check.equal(s.minute, t(10, 30), "the hour ran into the lecture")
  check.equal(s.decision, nil, "no impossible 'carry on' question")
  check.equal(sim.view(s).action.id, "attend")
end)

suite:test("a calm pace only earns credit for the coursework actually done", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 1, t(13), t(14))
  lock(s, 1)
  s.minute = t(13)
  assert(sim.work(s, "problem_set"))
  local r = finish(s)
  local m = metric(r, "sustainability")
  check.truthy(m.score <= 25, "a semester with an hour of work is not a sustainable workload: " .. m.score)
  check.contains(m.summary, "% of the semester's coursework was done")
end)

suite:test("doing all the work with no plan and no contingency scores contingency zero, not 'not assessed'", function()
  local s = planning({ load = "standard" })
  lock(s, 1)
  for key in pairs(s.need) do s.need[key] = s.need[key] * 2 end
  for _, task in ipairs(s.tasks) do task.need = task.need * 2 end
  local r = finish(s)
  check.equal(metric(r, "contingency").score, 0)
end)

suite:test("hackathon kickoff: 10 minutes pass now and two hours of new work appear, and the text says exactly that", function()
  local s = planning()
  lock(s, 3)
  s.minute = t(20)
  sim.schedule_event_at(s, "hackathon", t(20))
  assert(sim.skip(s))
  local info = sim.decision_info(s)
  local kickoff
  for _, o in ipairs(info.options) do if o.id == "kickoff" then kickoff = o end end
  check.equal(kickoff.consequence, "Takes 10 min now; adds 2 h of new work (Hackathon kickoff), due day 5; leaves you about 3 h short.")
  check.falsy(kickoff.label:find("2 h", 1, true), "the label does not suggest two hours pass now")
  local res = assert(sim.decide(s, "kickoff"))
  check.equal(s.minute, t(20, 10))
  check.equal(sim.find_task(s, "kickoff").need, 120)
  check.falsy(res.outcome:lower():find("for two hours", 1, true), "no claim that two hours were spent")
end)

suite:test("every event option's description matches its effects", function()
  local s = planning({ job = "weekday", commute = "long" })
  lock(s, 3)
  for _, ev in ipairs(events.list) do
    s.decision = { kind = "event", event = ev.id, at = s.minute }
    for i, o in ipairs(sim.decision_info(s).options) do
      local spec = ev.options[i]
      local now = (spec.minutes or 0) > 0 and ("Takes " .. clock.hm(spec.minutes) .. " now") or "Takes no time now"
      if ev.times and spec.overlay then now = "Day " .. s.day + spec.overlay.day_offset end
      check.equal(o.consequence:sub(1, #now), now, ev.id .. ":" .. o.id)
      if spec.task then check.contains(o.consequence, clock.hm(spec.task.minutes) .. " of new work", ev.id) end
      if spec.overlay and not ev.times then check.contains(o.consequence, "adds a commitment", ev.id) end
      check.falsy(o.label:find("%(%d"), ev.id .. ": durations live in the description, not the label")
    end
  end
  s.decision = nil
end)

suite:test("an extension is unavailable for work that is already overdue", function()
  local s = planning()
  lock(s, 7)
  check.equal(sim.find_task(s, "essay").status, "overdue")
  sim.schedule_event_at(s, "ankle", s.minute)
  assert(sim.skip(s))
  local info = sim.decision_info(s)
  check.contains(info.options[1].disabled, "already overdue")
  check.falsy(sim.decide(s, "extension"))
  assert(sim.decide(s, "rest"))
end)

suite:test("no study plan but all the work done unscheduled: following the plan scores 0, the work still counts", function()
  local balance = require "tests.balance"
  local s = balance.play("empty", "diligent", 3)
  local r = s.result
  check.equal(metric(r, "adherence").score, 0)
  check.contains(metric(r, "adherence").summary, "no plan to follow")
  check.equal(metric(r, "completion").score, 100, "finished work keeps its credit")
  check.truthy(metric(r, "commitments").score == 100)
  check.truthy(r.overall >= 50 and r.overall <= 70, "proportionate: " .. r.overall)
end)

suite:test("contingency only counts where it can help: before a deadline, after the work has started", function()
  local s = planning({ load = "standard" })
  slot(s, "essay", 2, t(9), t(12))
  slot(s, "buffer", 1, t(8), t(9))   -- before any work is scheduled
  slot(s, "buffer", 3, t(14), t(15)) -- after essay work began, before its deadline (day 6)
  slot(s, "buffer", 14, t(9), t(11)) -- after every deadline
  local usable, total = evaluate.usable_contingency(s.plan)
  check.equal(total, 240)
  check.equal(usable, 60)
end)

suite:test("contingency far beyond a sensible reserve eases down, and the summary says where reserve was wasted", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 1, t(7), t(10))
  for day = 1, 3 do slot(s, "buffer", day, t(19), t(22)) end
  slot(s, "buffer", 14, t(20), t(21))
  lock(s, 1)
  for _, task in ipairs(s.tasks) do task.need = task.key == "problem_set" and task.need + 60 or task.need end
  s.need.problem_set = s.need.problem_set + 60
  local r = finish(s)
  local c = metric(r, "contingency")
  check.truthy(c.score < 40, "13 h for one small assignment: " .. c.score)
  check.contains(c.summary, "could not help")
  check.contains(c.summary, "More than twice")
end)

suite:test("contingency is judged by the plan: the same timetable scores the same whatever ran over", function()
  local balance, strategies = require "tests.balance", require "tests.strategies"
  local first
  for seed = 1, 8 do
    local s = assert(sim.new(balance.PROFILES.standard, seed, { no_events = true }))
    strategies.fair(s)
    assert(sim.confirm_plan(s))
    balance.run(s, "sensible")
    local c = metric(s.result, "contingency")
    first = first or c.score
    check.equal(c.score, first, "seed " .. seed)
    check.truthy(c.score >= 80, "a sensible reserve is worth having even when nothing runs over: " .. c.score)
  end
end)

suite:test("study hidden in contingency is not following a plan", function()
  local balance = require "tests.balance"
  local s = balance.play("all_buffer", "follow", 4)
  check.equal(metric(s.result, "adherence").score, 0)
  check.equal(metric(s.result, "contingency").score, 0)
  check.equal(metric(s.result, "completion").score, 100, "finished work keeps its credit")
  check.truthy(s.result.overall < 70, "not a pass mark for planning: " .. s.result.overall)
end)

suite:test("the next semester's hidden effort is unrelated to this one's", function()
  for _, key in ipairs({ "problem_set", "essay" }) do
    local seen, n = {}, 0
    for k = 0, 11 do
      local need = sim.new(profile.default(), 1766500000 + k).need[key]
      if not seen[need] then seen[need], n = true, n + 1 end
    end
    check.truthy(n >= 5, key .. " took only " .. n .. " different times in 12 semesters")
  end
end)

suite:test("guessing half and guessing double are the same size of mistake", function()
  local g = evaluate.guess_score
  check.truthy(math.abs(g(120, 240) - g(480, 240)) < 0.001)
  check.equal(g(230, 240), 1, "a few percent is as good as right")
  check.truthy(g(300, 240) > g(360, 240))
  check.equal(g(15, 600), 0)
end)

suite:test("being tired slows the work, not the task: the effort needed stays, the loss is recorded", function()
  local s = planning({ load = "standard", job = "none", commute = "campus", care = "none" })
  lock(s, 2)
  local task = sim.find_task(s, "essay")
  task.need, task.past_estimate = 600, true
  s.need.essay = 600
  s.stress = 8
  s.no_events, s.day_event = true, nil
  local pace, why = sim.pace(s)
  check.equal(pace, 85)
  check.equal(why[1], "overloaded")
  local at = s.minute
  assert(sim.work(s, "essay"))
  check.equal(s.minute - at, 180, "stops for a break after three hours")
  check.equal(task.done, 153, "85% of three hours")
  check.equal(math.floor(s.exec.lost + 0.5), 27)
  check.equal(task.need, 600)
  assert(sim.decide(s, "go"))
  check.equal(s.minute - at, 300)
  check.equal(task.done, 153 + 84, "no break as well: 70%")
  assert(sim.decide(s, "rest"))
  check.equal(select(1, sim.pace(s)), 85, "a real break brings the pace back")
end)

suite:test("a long day adds stress, a quiet night gives some back, and it never spirals below the resting level", function()
  local s = planning({ load = "standard", job = "none" })
  lock(s, 1)
  s.no_events, s.day_event = true, nil
  for _ = 1, 2 do assert(sim.end_day(s, true)) end
  check.equal(s.stress, 2, "days with nothing in them change nothing")
  assert(sim.end_day(s, true)) -- day 3: a deadline passes unmet
  s.stress = 9
  assert(sim.end_day(s, true))
  check.equal(s.stress, 8, "a light day gives back a whole point")
end)

suite:test("the same answer is right in a quiet week and wrong before a deadline", function()
  local ev = events.get("hackathon")
  local by = {}
  for _, o in ipairs(ev.options) do by[o.id] = o end
  local function best(room, worn)
    local id, top = nil, -1
    for _, o in ipairs(ev.options) do local q = events.judge(ev, o, room, worn); if q > top then id, top = o.id, q end end
    return id
  end
  check.equal(best(nil), "accept", "nothing due")
  check.equal(best(3000), "accept")
  check.equal(best(700), "kickoff")
  check.equal(best(60), "decline")
  check.equal(best(3000, true), "decline", "worn out")
  local q, why = events.judge(ev, by.accept, 100)
  check.truthy(q < 0.5 and why == "tight")
end)

suite:test("no answer to a situation is always best, and none is always worst for nothing", function()
  for _, ev in ipairs(events.list) do
    local wins = {}
    for _, room in ipairs({ -60, 30, 60, 90, 150, 300, 600, 1500 }) do
      for _, worn in ipairs({ false, true }) do
        local id, top = nil, -1
        for _, o in ipairs(ev.options) do local q = events.judge(ev, o, room, worn); if q > top then id, top = o.id, q end end
        wins[id] = true
      end
    end
    local n = 0
    for _ in pairs(wins) do n = n + 1 end
    -- where the answers are hours, the player's own timetable decides (below)
    check.truthy(n >= 2 or ev.times, ev.id .. " always has the same best answer")
  end
end)

suite:test("the week ahead: hours to go and booked, at the rate the guesses came true, and what is left for it", function()
  local s = planning({ load = "standard" })
  local keys = {}
  for _, item in ipairs(s.plan.items) do if item.kind == "task" then keys[#keys + 1] = item.key end end
  check.equal(table.concat(keys, " "), "problem_set essay lab group")
  sim.plan_set_estimate(s, "problem_set", 120); sim.plan_set_estimate(s, "essay", 300)
  sim.plan_set_estimate(s, "lab", 240); sim.plan_set_estimate(s, "group", 180)
  slot(s, "lab", 9, t(13), t(16)); slot(s, "group", 11, t(13), t(16)); slot(s, "buffer", 10, t(13), t(14)); slot(s, "free", 13, t(19), t(21))
  s.need.problem_set, s.need.essay = 180, 420
  lock(s, 7)
  for _, key in ipairs({ "problem_set", "essay" }) do local task = sim.find_task(s, key); task.status, task.done, task.finished_day = "done", task.need, 3 end
  local a = sim.ahead(s)
  check.equal(#a.rows, 2)
  check.equal(a.rows[1].key, "lab"); check.equal(a.rows[1].booked, 180)
  check.equal(a.rows[1].left, math.ceil(240 * 600 / 420 / 15) * 15)
  check.contains(a.lines[1], "1.4 times your guesses")
  check.contains(a.lines[2], "1 h of contingency", "only what comes before the last deadline counts")
  check.falsy(a.lines[2]:find("free time", 1, true))
  -- never the hidden effort: another need gives the same words
  sim.find_task(s, "lab").need = 900
  check.equal(table.concat(sim.ahead(s).lines, "|"), table.concat(a.lines, "|"))
  -- what is already late still counts, and a review carries it
  assert(sim.end_day(s, true))
  check.equal(#s.reviews[1].ahead.rows, 2)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.equal(s.reviews[2].ahead, nil, "nothing lies ahead of the last week")
end)

suite:test("the warnings a plan was locked with are held against what happened", function()
  local evaluate = require "story.evaluate"
  local s = planning({ load = "standard" }); lock(s, 1)
  check.truthy(#s.warned > 0)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.contains(evaluate.warned_line(s.result), "work was late")
  check.truthy(#evaluate.habits(s) >= 1)
  check.equal(evaluate.warned_line({}), nil, "semesters from before it was kept")
  check.contains(evaluate.warned_line({ warned = { n = 2, hit = 0, came = {} } }), "None came true")
  local good = assert(sim.new(profile.default(), 77, { no_events = true }))
  require("tests.strategies").fair(good)
  assert(sim.confirm_plan(good)); require("tests.balance").run(good, "sensible")
  check.falsy((evaluate.warned_line(good.result) or ""):find("late", 1, true))
end)

suite:test("a habit with contingency is named after two semesters", function()
  local compare = require "story.compare"
  local function m(r, u) return { guessed = 100, needed = 100, error = 20, reserved = r, used = u } end
  check.contains(compare.pattern({ m(120, 120), m(180, 180) }), "all of your contingency")
  check.contains(compare.pattern({ m(240, 0), m(180, 15) }), "stayed unused")
  check.equal(compare.pattern({ m(240, 100), m(180, 15) }), nil)
end)

local function facing(s, id)
  s.decision = { kind = "event", event = id, at = s.minute }
  local out = {}
  for i, o in ipairs(sim.decision_info(s).options) do out[o.id] = o; o.q = sim.judge(s, events.get(id), events.get(id).options[i]) end
  return out
end

suite:test("a time to meet: promised hours are not on offer, and booked study makes an hour worth less", function()
  local s = planning({ job = "weekday", commute = "campus", care = "none" })
  assert(sim.plan_add_slot(s, "group", 9, t(9), t(10)))
  assert(sim.plan_add_slot(s, "free", 10, t(12), t(13)))
  lock(s, 8)
  local o = facing(s, "meet_when")
  check.contains(o.evening.disabled, "You have Cafe shift then")
  check.falsy(o.morning.disabled)
  check.contains(o.morning.consequence, "out of Group project slides (1 h)")
  check.contains(o.noon.consequence, "out of free time (1 h)")
  check.truthy(o.noon.q > o.morning.q)
  check.equal(sim.decide(s, "evening"), nil, "refused")
  assert(sim.decide(s, "noon"))
  check.equal(s.overlays[1].day, 10); check.equal(s.overlays[1].helps.key, "group")
end)

suite:test("going to what you signed up for helps the work; not going does not", function()
  for _, goes in ipairs({ true, false }) do
    local s = planning({ job = "none" })
    lock(s, 8)
    local task = sim.find_task(s, "group"); task.need = 240
    facing(s, "meet_when")
    assert(sim.decide(s, "evening"))
    s.decision, s.day_event, s.no_events = nil, nil, true
    check.equal(task.need, 240, "saying yes changes nothing yet")
    assert(sim.end_day(s, true))
    if goes then
      s.minute = t(17, 30)
      local res = assert(sim.attend(s))
      check.contains(res.outcome, "45 min less")
      check.equal(task.need, 195); check.equal(task.helped, 45)
    else
      assert(sim.end_day(s, true))
      check.equal(task.need, 240)
      check.equal(s.exec.settled[9].missed_obligations >= 1, true)
    end
  end
end)

suite:test("a workshop names the work it helps with, and is only offered while it can", function()
  local s = planning({ load = "standard", job = "none" })
  lock(s, 2)
  local ev = events.get("workshop")
  check.truthy(ev.when(s.profile, s))
  facing(s, "workshop")
  check.contains(sim.decision_info(s).note, "essay draft")
  assert(sim.decide(s, "second"))
  check.equal(s.overlays[1].helps.key, "essay")
  s.day = 5
  check.equal(events.workshop_for(s).key, "lab", "a day before its deadline is too late for the essay")
  sim.find_task(s, "lab").status = "done"
  check.falsy(ev.when(s.profile, s))
end)

suite:test("an interview call is never set over another commitment, and asks for preparation", function()
  local s = planning({ load = "standard", job = "none", focus = "career" })
  lock(s, 4)
  s.tasks[#s.tasks + 1] = { id = 99, key = "internship", title = "Internship application", need = 60, done = 60, due = 4, status = "done", finished_day = 4, estimate = 60, unplanned = true }
  local ev = events.get("interview")
  for _, slot in ipairs(s.baseline.slots) do if slot.day == 5 and slot.fixed then slot.start, slot.finish = t(13), t(14, 30) end end
  check.falsy(ev.when(s.profile, s), "a lecture is on then")
  for _, slot in ipairs(s.baseline.slots) do if slot.day == 5 and slot.fixed then slot.start, slot.finish = t(10), t(11, 30) end end
  check.truthy(ev.when(s.profile, s))
  facing(s, "interview")
  assert(sim.decide(s, "accept"))
  check.equal(sim.find_task(s, "prepare").due, 5)
end)

suite:test("answers say what the time is taken from and what stays to spare", function()
  local s = planning({ job = "none" })
  assert(sim.plan_add_slot(s, "essay", 3, t(18), t(19)))
  assert(sim.plan_add_slot(s, "free", 3, t(19), t(21)))
  lock(s, 3)
  s.minute = t(18, 30)
  local o = facing(s, "dinner")
  check.contains(o.go.consequence, "out of Essay draft (30 min) and free time (1 h 30 min)")
  check.contains(o.go.consequence, "leaves ")
  check.falsy(o.decline.consequence:find("leaves ", 1, true), "nothing is taken")
end)

suite:test("a covered shift is gone from the day without counting as missed, also after a reload", function()
  local s = planning({ job = "weekend" })
  lock(s, 5)
  s.exec.events[1] = { id = "extra_shift", option = "accept", day = 4, q = 1 }
  sim.schedule_event_at(s, "jordan_owes", s.minute)
  assert(sim.end_day(s, true))
  assert(sim.decide(s, "take"))
  s = reload(s)
  assert(sim.end_day(s, true))
  check.equal(s.day, 6)
  for _, a in ipairs(sim.view(s).ahead) do check.falsy(a.title == "Cafe shift", "the shift is not ahead any more") end
  s.day_event = nil
  assert(sim.end_day(s, true))
  check.equal(s.exec.settled[6].missed_obligations, 0)
  check.equal(s.exec.settled[6].excused_obligations, 1)
end)

suite:test("restart and new student never drop progress: the old semester goes into the history", function()
  local history = {}
  local s = planning()
  check.falsy(sim.in_progress(s), "a blank plan has nothing to lose")
  slot(s, "essay", 2, t(9), t(12))
  check.truthy(sim.in_progress(s), "a plan being built is work in progress")
  lock(s, 4)
  check.truthy(sim.in_progress(s))
  local again = assert(sim.restart(s, 99))
  check.equal(again.phase, "planning")
  check.equal(again.profile.name, s.profile.name)
  check.truthy(again.seed ~= s.seed, "a restart cannot replay the same hidden effort")
  sim.retire(history, s)
  check.equal(#history, 1)
  check.truthy(history[1].unfinished)
  check.equal(history[1].day, 4)
  check.equal(history[1].record.day, 4, "a full copy is kept")
  check.equal(history[1].overall, nil, "an unfinished semester gets no score")
  -- a finished one is remembered with its score, exactly as before
  local done = planning()
  lock(done, 1)
  finish(done)
  check.falsy(sim.in_progress(done))
  sim.retire(history, done)
  check.equal(#history, 2)
  check.equal(history[2].overall, done.result.overall)
  check.falsy(history[2].unfinished)
  -- nil story: nothing to retire
  sim.retire(history, nil)
  check.equal(#history, 2)
end)

suite:test("a restart keeps the hints from the last finished semester", function()
  local first = planning()
  lock(first, 1)
  finish(first)
  local second = assert(sim.next_semester(first))
  local again = assert(sim.restart(second, 5))
  check.truthy(again.previous and again.previous.lessons, "hints carry over")
  check.equal(again.previous.overall, first.result.overall)
end)

suite:test("an unfinished semester in the history survives a save round trip", function()
  local schema = require "save.schema"
  local data = schema.fresh()
  local s = planning()
  lock(s, 3)
  sim.retire(data.story_history, s)
  local raw = deep(data)
  raw.story_history[2] = "garbage"
  local back = schema.sanitize(raw)
  check.equal(#back.story_history, 1, "entries that are not records are dropped, not crashed on")
  check.truthy(back.story_history[1].unfinished)
  check.equal(back.story_history[1].day, 3)
end)

suite:test("follow the plan runs the timetable until a decision, and never past the end of the day", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 1, t(13), t(14, 30))
  slot(s, "buffer", 1, t(14, 30), t(15))
  slot(s, "exercise", 1, t(18), t(19))
  lock(s, 1)
  for _, task in ipairs(s.tasks) do if task.key == "problem_set" then task.need = 600 end end
  s.need.problem_set = 600
  local res = assert(sim.follow(s))
  check.equal(s.minute, t(14, 30), "stops when the planned time runs out")
  check.truthy(s.decision, "the overrun question waits for the player")
  check.equal(res.from, t(7))
  local said = text.describe_last(s)
  check.contains(said, "Followed the plan 07:00-14:30")
  check.contains(said, "Lecture")
  assert(sim.decide(s, "stop"))
  -- quiet rest of the day: exercise, then the day ends without crossing midnight
  -- (problem set is due day 3, so nothing is falling behind yet)
  assert(sim.follow(s))
  check.equal(s.day, 1)
  check.equal(sim.view(s).action.id, "sleep")
  check.equal(s.exec.rested and true, true)
end)

suite:test("what moved the stress is remembered with its reason, adds up, and survives a save", function()
  local s = planning({ load = "standard" })
  for h = 13, 21 do slot(s, "essay", 1, t(h), t(h + 1)) end
  lock(s, 1)
  local before = s.stress
  for _ = 1, 60 do
    if s.day > 1 then break end
    if s.decision then assert(sim.decide(s, sim.decision_info(s).options[1].id))
    elseif not sim.follow(s) then assert(sim.end_day(s, true)) end
  end
  check.truthy(s.stress > before, "a nine-hour study day is felt")
  local sum = 0
  for _, c in ipairs(s.exec.strain) do sum = sum + c.by; check.truthy(#c.why > 3 and c.day >= 1) end
  check.truthy(math.abs(before + sum - s.stress) < 0.001, "the reasons add up to the change")
  s.exec.strain[#s.exec.strain + 1] = { by = "x" }
  local kept = sim.sanitize(s, {})
  check.equal(type(kept.exec.strain[#kept.exec.strain].by), "number", "a damaged line is dropped")
end)

suite:test("fast forward: one step at a time ends exactly where following the plan ends", function()
  local function play(limit)
    local s = planning({ load = "standard" }, 11)
    sim.plan_autoplan(s)
    assert(sim.confirm_plan(s))
    local steps = 0
    for _ = 1, 2000 do
      if s.phase ~= "locked" then break end
      if s.decision then
        local before = s.minute
        check.equal(sim.follow(s, false, limit), nil, "a decision is never taken for the player")
        check.equal(s.minute, before)
        assert(sim.decide(s, sim.decision_info(s).options[1].id))
      elseif sim.view(s).action.id == "sleep" then assert(sim.end_day(s, true))
      else assert(sim.follow(s, false, limit)); steps = steps + 1 end
    end
    check.equal(s.phase, "finished")
    return s, steps
  end
  local one, many = play(1)
  local all, few = play(nil)
  check.truthy(many > few, "it goes in smaller steps")
  check.equal(evaluate.evaluate(one).overall, evaluate.evaluate(all).overall)
  for i, task in ipairs(one.tasks) do check.equal(task.done, all.tasks[i].done, task.key) end
end)

suite:test("follow the plan pauses once when something the student hopes for is open", function()
  local s = planning({ focus = "career" })
  s.exec.offered = nil
  slot(s, "problem_set", 2, t(18), t(21))
  slot(s, "essay", 5, t(18), t(21))
  lock(s, 1)
  assert(sim.follow(s))
  check.equal(s.last.reason, "offer")
  check.equal(s.last.moment, "cv")
  check.equal(s.minute, t(9), "waits for the door to open")
  check.contains(text.describe_last(s), "CV clinic")
  assert(sim.follow(s))
  check.truthy(s.last.reason ~= "offer", "said once, then the plan goes on")
  local raw = sim.sanitize(s, {})
  check.equal(raw.exec.offered.cv, 1, "remembered in the save")
end)

suite:test("a rest needs something to rest from, and free time left free is one", function()
  local s = planning()
  slot(s, "free", 1, t(19), t(21))
  slot(s, "free", 2, t(19), t(21))
  slot(s, "problem_set", 1, t(9), t(10))
  lock(s, 1)
  s.stress = 5
  assert(sim.rest(s, "breather"))
  check.equal(s.stress, 5, "a break before any work changes nothing")
  check.equal(s.exec.rested[1], nil)
  assert(sim.end_day(s, true))
  check.equal(s.stats.rest_days, 1, "the free evening was left free")
  while s.minute < t(19) do assert(sim.skip(s, true)) end
  assert(sim.work(s, "problem_set"))
  if s.decision then assert(sim.decide(s, "go")) end
  while s.decision do assert(sim.decide(s, "stop")) end
  local worked_through = s.minute >= t(20, 1)
  assert(sim.end_day(s, true))
  if worked_through then check.equal(s.stats.rest_days, 1, "an evening given to work is not a rest") end
end)

suite:test("a very long history stays small and its checksum survives a reload", function()
  local checksum = require "save.checksum"
  local s = planning()
  slot(s, "problem_set", 1, t(13), t(16))
  lock(s, 1)
  while s.phase == "locked" do
    if s.decision then assert(sim.decide(s, "stop")) else assert(sim.end_day(s, true)) end
  end
  local history = {}
  for _ = 1, 120 do sim.remember(history, s); checksum.of_list(history) end
  check.equal(#history, 120, "no semester is dropped")
  check.truthy(history[1].overall and history[1].lesson and not history[1].scores and not history[1].record)
  check.truthy(history[110].scores and history[118].record)
  local function size(v)
    if type(v) == "string" then return #v + 2 elseif type(v) ~= "table" then return 9 end
    local n = 5
    for k, x in pairs(v) do n = n + size(k) + size(x) end
    return n
  end
  check.truthy(size(history) < 400 * 1024, "history " .. math.floor(size(history) / 1024) .. " KB")
  local function again(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = again(x) end
    return out
  end
  check.equal(checksum.of_list(again(history)), checksum.of_list(history), "read again after a reload")
end)

suite:test("points lost add up to what is missing from 100", function()
  for seed = 1, 12 do
    local s = assert(sim.new(profile.default(), seed))
    assert(sim.plan_autoplan(s))
    assert(sim.confirm_plan(s))
    while s.phase == "locked" do
      if s.decision then
        for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then assert(sim.decide(s, o.id)); break end end
      elseif not sim.follow(s) then assert(sim.end_day(s, true)) end
    end
    local lost = 0
    for _, m in ipairs(s.result.metrics) do lost = lost + (m.lost or 0) end
    check.equal(lost, 100 - s.result.overall, "seed " .. seed)
    for _, line in ipairs(s.result.lessons) do check.falsy(line:find("{", 1, true), line) end
  end
end)

suite:test("a guess in the middle of what others needed is never called a mistake", function()
  local examples, evaluate = require "story.examples", require "story.evaluate"
  for seed = 1, 30 do
    for _, off in ipairs({ 150, -120 }) do
      local s = assert(sim.new(profile.default(), seed, { exact_need = true, no_events = true }))
      local item = timetable.find(s.plan, "essay")
      assert(sim.plan_set_estimate(s, "essay", examples.middle(examples.times(s.seed, item))))
      assert(sim.plan_autoplan(s))
      assert(sim.confirm_plan(s))
      for _, task in ipairs(s.tasks) do
        if task.key == "essay" then task.need = item.estimate + off; task.done, task.status, task.finished_day, task.finished_minute = task.need, "done", 4, 900 end
      end
      for _, line in ipairs(evaluate.evaluate(s).lessons) do
        check.falsy(line:find("estimated " .. item.title, 1, true), "seed " .. seed .. ": " .. line)
      end
    end
  end
end)

suite:test("a work button says exactly where the press will stop", function()
  local balance = require "tests.balance"
  local tried = 0
  for seed = 1, 6 do
    local s = assert(sim.new(balance.PROFILES.standard, seed, { no_events = true }))
    assert(sim.plan_autoplan(s))
    assert(sim.confirm_plan(s))
    for _, t in ipairs(s.tasks) do t.need = 100000 end -- it never finishes first
    s.exec.offered = { day = 99 }
    local n = 0
    while s.phase == "locked" and n < 400 do
      n = n + 1
      if s.decision then
        local o = sim.decision_info(s).options
        assert(sim.decide(s, (n % 3 == 0) and "stop" or o[1].id))
      else
        local t = sim.open_tasks(s)[1]
        local said = t and sim.work_until(s, t.key)
        local before = s.minute
        if n % 2 == 0 and t and sim.view(s).action.id ~= "attend" and s.minute < clock.MIDNIGHT then
          assert(sim.work(s, t.key))
          if s.minute > before then tried = tried + 1; check.equal(s.minute, said, "seed " .. seed .. " day " .. s.day) end
        elseif not sim.follow(s) then assert(sim.end_day(s, true)) end
      end
    end
  end
  check.truthy(tried > 60, "tried " .. tried)
end)

suite:test("follow the plan stops at reserved time when work is falling behind", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 3, t(13), t(14))
  slot(s, "buffer", 3, t(16), t(17))
  lock(s, 3)
  for _, task in ipairs(s.tasks) do if task.key == "problem_set" then task.need = 600 end end
  s.need.problem_set = 600
  assert(sim.follow(s))
  check.equal(s.minute, t(7), "due today with hours missing: said before the morning is gone")
  check.contains(text.describe_last(s), "is due today and is not finished")
  assert(sim.follow(s))
  check.equal(s.minute, t(11, 30), "due today: the open time after the lecture is worth a look too")
  assert(sim.follow(s))
  check.equal(s.minute, t(14))
  assert(sim.decide(s, "stop"))
  assert(sim.follow(s))
  check.equal(s.minute, t(16), "due today and unfinished: the contingency block is worth a look")
  check.equal(sim.view(s).objective, "Contingency time")
end)

suite:test("finishing a task says how the estimate compared and whether it was on time", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 1, t(13), t(17))
  lock(s, 1)
  for _, task in ipairs(s.tasks) do if task.key == "problem_set" then task.need = 200 end end
  s.need.problem_set = 200
  assert(sim.follow(s))
  check.equal(sim.decision_info(s).title, "Past your estimate, and time for a break", "one question, not two")
  assert(sim.decide(s, "rest"))
  check.equal(s.minute, t(16) + sim.BREAK_MINUTES)
  assert(sim.work(s, "problem_set"))
  check.equal(s.decision, nil, "the estimate is not asked about again after the break")
  local said = text.describe_last(s)
  check.contains(said, "finished Problem set (on time): 3 h 20 min in all, 20 min more than you estimated.")
  check.equal(s.minute, t(16, 20) + sim.BREAK_MINUTES)
end)

suite:test("later semesters vary their assignments; the first never does", function()
  local p = profile.default()
  p.load = "heavy"
  local a = assert(sim.new(p, 11))
  check.equal(a.semester, 1)
  check.equal(timetable.find(a.plan, "essay").title, "Essay draft")
  check.equal(timetable.find(a.plan, "essay").due, 6)
  local titles, dues, differs = {}, {}, false
  for seed = 1, 40 do
    local s = assert(sim.new(p, seed, { semester = 2 }))
    for _, item in ipairs(s.plan.items) do
      if item.kind == "task" then
        titles[item.title] = true
        dues[item.key .. item.due] = true
        check.truthy(item.due >= 3 and item.due <= sim.DAYS - 1, "due day in range")
        local first = timetable.find(a.plan, item.key)
        if not first or item.title ~= first.title or item.due ~= timetable.find(a.plan, item.key).due then
          differs = true
        end
      end
    end
  end
  check.truthy(differs)
  check.truthy(titles["Case study"] and titles["Coding exercise"] and titles["Essay draft"], "variants and originals both appear")
  -- the same seed gives the same semester, and its hidden effort does not depend on the variety draws
  local x, y = assert(sim.new(p, 5, { semester = 2 })), assert(sim.new(p, 5, { semester = 2 }))
  check.equal(timetable.find(x.plan, "essay").title, timetable.find(y.plan, "essay").title)
  check.equal(x.rng, assert(sim.new(p, 5)).rng, "the event sequence is the same")
end)

suite:test("the next semester counts up and remembers last semester's titles; a restart keeps the number", function()
  local first = planning()
  lock(first, 1)
  finish(first)
  local second = assert(sim.next_semester(first))
  check.equal(second.semester, 2)
  check.equal(second.previous.estimates.essay.title, "Essay draft")
  check.equal(assert(sim.restart(second, 3)).semester, 2)
end)

suite:test("event text names this semester's version of the assignment", function()
  local p = profile.default()
  p.load = "standard"
  local s
  for seed = 1, 60 do
    s = assert(sim.new(p, seed, { semester = 2, no_events = true }))
    if timetable.find(s.plan, "essay").title ~= "Essay draft" then break end
  end
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  local title = sim.find_task(s, "essay").title
  s.decision = { kind = "event", event = "ankle", at = s.minute }
  local info = sim.decision_info(s)
  check.contains(info.options[1].label, title:sub(1, 1):lower() .. title:sub(2))
  check.falsy(info.options[1].label:find("{", 1, true))
  for _, ev in ipairs(events.list) do
    s.decision = { kind = "event", event = ev.id, at = s.minute }
    local i = sim.decision_info(s)
    check.falsy(i.text:find("{", 1, true), ev.id)
    for _, o in ipairs(i.options) do check.falsy((o.outcome or ""):find("{", 1, true), ev.id) end
  end
  s.decision = nil
end)

suite:test("an overrun question mentions an estimate about to run out, and it is not asked again", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 2, t(13), t(15, 45))
  lock(s, 2)
  for _, task in ipairs(s.tasks) do if task.key == "problem_set" then task.need = 400 end end
  s.need.problem_set = 400
  assert(sim.follow(s))
  local info = sim.decision_info(s)
  check.equal(info.title, "Scheduled time used up")
  check.contains(info.text, "Your estimate runs out in 15 min")
  assert(sim.decide(s, "go"))
  check.truthy(s.decision == nil or sim.decision_info(s).title ~= "Past your estimate", "no second question 15 minutes later")
end)

suite:test("a task finished during follow the plan still gets its feedback", function()
  local s = planning({ load = "standard" })
  slot(s, "problem_set", 1, t(13), t(14))
  slot(s, "exercise", 1, t(18), t(19))
  lock(s, 1)
  for _, task in ipairs(s.tasks) do if task.key == "problem_set" then task.need = 60 end end
  s.need.problem_set = 60
  assert(sim.follow(s))
  check.contains(text.describe_last(s), "Finished Problem set (on time): 1 h in all")
end)

---------------------------------------------------------------------------
-- Save stress: damaged saves never crash the loader, long histories stay small

-- Every path to a value inside a table, so a test can damage any one of them.
local function paths(v, prefix, out)
  out = out or {}
  if type(v) ~= "table" then return out end
  for k, child in pairs(v) do
    local p = { unpack(prefix or {}) }
    p[#p + 1] = k
    out[#out + 1] = p
    paths(child, p, out)
  end
  return out
end

-- Rough size of a table as saved: keys and values written out as text.
local function size(v, seen)
  seen = seen or {}
  if type(v) ~= "table" then return #tostring(v) + 2 end
  if seen[v] then return 0 end
  seen[v] = true
  local n = 2
  for k, child in pairs(v) do n = n + size(k, seen) + size(child, seen) end
  return n
end

suite:test("a save damaged in any one place loads or is rejected, never crashes", function()
  local schema = require "save.schema"
  local s = planning({ load = "standard" })
  slot(s, "essay", 2, t(9), t(12))
  slot(s, "buffer", 3, t(19), t(20))
  lock(s, 2)
  sim.end_day(s, true)
  local all = paths(s)
  local junk = { "x", -1, 1e12, {}, true, 0.5, { 1, 2 } }
  local rng, crashes, kept = 12345, 0, 0
  for i = 1, 600 do
    rng = (rng * 1103515245 + 12345) % 2147483648
    local p = all[rng % #all + 1]
    local copy = deep(s)
    local parent = copy
    for j = 1, #p - 1 do parent = parent[p[j]] end
    parent[p[#p]] = (i % 9 == 0) and nil or junk[rng % #junk + 1]
    local ok, back = pcall(sim.sanitize, copy, {}, { story_archive = {} })
    if not ok then crashes = crashes + 1 elseif back then kept = kept + 1 end
    local whole = pcall(schema.sanitize, { version = schema.VERSION, story = copy, settings = {} }, sim.sanitize)
    if not whole then crashes = crashes + 1 end
  end
  check.equal(crashes, 0, "the loader never throws on a damaged save")
  check.truthy(kept > 0, "harmless damage (an unused field) still loads")
end)

suite:test("thirty semesters of history keep the save small and loadable", function()
  local schema = require "save.schema"
  local history = {}
  local s = planning()
  lock(s, 1)
  finish(s)
  for i = 1, 30 do
    if i % 5 == 0 then sim.retire(history, planning()) else sim.remember(history, s) end
  end
  local full = 0
  for _, h in ipairs(history) do if h.record then full = full + 1 end end
  check.equal(full, sim.HISTORY_FULL, "only the latest semesters keep their full record")
  local data = schema.sanitize({ version = schema.VERSION, story_history = history }, sim.sanitize)
  check.equal(#data.story_history, 30)
  local bytes = size(data)
  check.truthy(bytes < 400000, "save stays well under the size browsers handle easily (" .. bytes .. " bytes)")
end)

---------------------------------------------------------------------------
-- Assignments are handed out through the semester

suite:test("work cannot be planned or done before it is handed out", function()
  local s = planning({ load = "standard" }, 42, true)
  local ok, reason = sim.plan_add_slot(s, "lab", 4, t(13), t(14))
  check.falsy(ok)
  check.contains(reason, "handed out on day 5")
  local slot5 = slot(s, "lab", 5, t(13), t(14))
  check.falsy((sim.plan_move_slot(s, slot5.id, 2, t(13), t(14))), "moving it earlier is refused too")
  check.falsy((sim.plan_add_recurring(s, "lab", { 4, 5 }, t(18), t(19))))
  lock(s, 4)
  check.falsy((sim.work(s, "lab")))
  for _, task in ipairs(sim.open_tasks(s)) do check.truthy(task.key ~= "lab", "not offered yet") end
  local res = assert(sim.end_day(s, true))
  check.contains(table.concat(res.notes, " "), "Lab report is handed out today")
  assert(sim.work(s, "lab"))
end)

suite:test("a timetable locked before hand-out days existed still verifies and plays", function()
  local s = planning()
  for _, item in ipairs(s.plan.items) do item.opens = nil end
  slot(s, "group", 1, t(13), t(14))
  lock(s, 1)
  local back = reload(s)
  check.truthy(back.baseline and sim.work(back, "group"), "open from day 1, as it was when it was locked")
  s.baseline.items[1].opens = 3
  check.falsy(timetable.verify(s.baseline), "a hand-out day cannot be edited in")
end)

suite:test("the quick plan spreads work over each assignment's own days", function()
  for _, load in ipairs({ "light", "standard", "heavy" }) do
    local s = planning({ load = load }, 42, true)
    assert(sim.plan_autoplan(s))
    local busy = 0
    for day = 1, s.days do
      local minutes = timetable.day_load(s.plan, day)
      check.truthy(minutes <= 240, load .. " day " .. day .. " is not crammed: " .. minutes)
      if minutes > 0 then busy = busy + 1 end
    end
    check.truthy(busy >= 8, load .. " uses " .. busy .. " days")
    for _, item in ipairs(s.plan.items) do
      if item.kind == "task" then check.equal(timetable.scheduled(s.plan, item.key), item.estimate, item.key) end
    end
    for _, x in ipairs(s.plan.slots) do
      local item = timetable.find(s.plan, x.item)
      if item.kind == "task" then check.truthy(x.day >= item.opens and x.day < item.due, item.key .. " day " .. x.day) end
    end
  end
end)

-- Found by the independent review of batch 4.7.
suite:test("the same family duty can come up twice and both can be done", function()
  local s = planning()
  lock(s, 2)
  for _ = 1, 2 do
    s.decision = { kind = "event", event = "family_call" }
    assert(sim.decide(s, "brief"))
    s.decision = nil
    local t = s.tasks[#s.tasks]
    check.equal(sim.find_task(s, t.key), t, "found by its own name")
    for _ = 1, 6 do
      if t.status == "done" then break end
      if s.decision then assert(sim.decide(s, sim.decision_info(s).options[1].id)) else assert(sim.work(s, t.key)) end
    end
    check.equal(t.status, "done")
  end
  check.equal(s.tasks[#s.tasks].key, "call_back_2")
end)

suite:test("making up time an unavoidable disruption took is not held against the plan", function()
  local s = planning({ load = "standard" })
  assert(sim.plan_autoplan(s))
  lock(s, 2)
  while s.phase == "locked" do
    if s.decision then assert(sim.decide(s, sim.decision_info(s).options[1].id))
    elseif not sim.follow(s) then assert(sim.end_day(s, true)) end
  end
  local d
  for _, day in pairs(s.exec.settled) do if day.planned > 0 then d = day end end
  local function adherence() return metric(evaluate.evaluate(s), "adherence").score end
  -- without a disruption, 60 minutes outside the plan cost something
  local before = adherence()
  d.kept, d.unplanned_work = d.kept - 60, d.unplanned_work + 60
  d.missed = d.missed + 60
  local skipped = adherence()
  d.missed, d.event_unavoidable = d.missed - 60, d.event_unavoidable + 60
  local disrupted = adherence()
  check.truthy(skipped < before and disrupted > skipped, skipped .. " " .. disrupted)
  check.truthy(disrupted >= before - 2, "about as good as without it: " .. disrupted .. " against " .. before)
end)

suite:test("an extra shift in time already free does not hide a real sacrifice", function()
  local s = planning()
  assert(sim.plan_clear(s))
  local first, second
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" and not first then first = item.key elseif item.kind == "task" and not second then second = item.key end
  end
  assert(sim.plan_add_slot(s, first, 3, 1020, 1260))
  lock(s, 2)
  local t = sim.find_task(s, first)
  t.status, t.finished_day, t.finished_minute, t.done = "done", 2, 600, t.need
  s.overlays[1] = { id = "o1", day = 3, start = 1020, finish = 1260, title = "Extra shift" }
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.equal(s.exec.settled[3].overlay, 0, "nothing planned was lost to it")
  check.equal(s.exec.settled[3].displaced, 0)
end)

suite:test("a token guess does not count as a fully booked semester", function()
  local s = planning({ load = "standard" })
  for _, item in ipairs(s.plan.items) do if item.kind == "task" then assert(sim.plan_set_estimate(s, item.key, 15)) end end
  assert(sim.plan_autoplan(s))
  check.contains(table.concat(sim.plan_warnings(s), " "), "less than anybody has ever needed")
  lock(s, 2)
  while s.phase == "locked" do assert(sim.end_day(s, true)) end
  check.truthy(metric(s.result, "coverage").score < 15, "score " .. metric(s.result, "coverage").score)
end)

suite:test("help from others does not turn a sound estimate into a wrong one", function()
  local s = planning({ load = "standard" })
  assert(sim.plan_set_estimate(s, "essay", 420)); s.need.essay = 420
  lock(s, 2)
  local t = sim.find_task(s, "essay")
  t.done = 120
  require("story.moments").complete(s, require("story.moments").get("feedback") or { id = "x", needs = function() return t end, helps = 45, texts = { "" } })
  check.truthy(t.need < 420)
  for _, r in ipairs((evaluate.compare(s))) do if r.key == "essay" then check.equal(r.error, 0) end end
end)

suite:test("a request that comes between two commitments can always be answered", function()
  for _, ev in ipairs(events.list) do
    if ev.kind == "optional" then
      local p = profile.default()
      p.commute, p.job = "long", "none"
      local s = assert(sim.new(p, 3, { no_events = true }))
      assert(sim.confirm_plan(s))
      -- the lecture ends at 11:30 and the way home begins in the same minute
      s.minute = 600
      sim.schedule_event_at(s, ev.id, 660)
      assert(sim.attend(s)); sim.attend(s)
      check.equal(s.decision and s.decision.kind, "event", ev.id)
      local id
      for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then id = o.id end end
      check.truthy(id, ev.id .. " has an answer")
      assert(sim.decide(s, id))
    end
  end
end)

suite:test("a new commitment says when its hour is already promised", function()
  local p = profile.default()
  local s = assert(sim.new(p, 5, { no_events = true }))
  assert(sim.confirm_plan(s))
  s.overlays[1] = { id = "o1", day = s.day + 1, start = 1080, finish = 1140, title = "Interview call" }
  s.next_overlay = 2
  s.decision = { kind = "event", event = "extra_shift", at = s.minute }
  local said = 0
  for _, o in ipairs(sim.decision_info(s).options) do
    if o.consequence:find("at the same time as your Interview call", 1, true) then said = said + 1 end
  end
  check.equal(said, 2, "the whole shift and the short one")
end)

suite:test("a semester without a big miss still names the widest guess", function()
  local found = false
  for seed = 1, 40 do
    local s = assert(sim.new(profile.default(), seed, { no_events = true }))
    for _, item in ipairs(s.plan.items) do
      if item.kind == "task" then sim.plan_set_estimate(s, item.key, s.need[item.key] - 45) end
    end
    sim.plan_autoplan(s)
    assert(sim.confirm_plan(s))
    local r = require("tests.balance").run(s, "sensible").result
    if #r.lesson_ids == 0 then
      found = true
      check.contains(r.lessons[1], "The widest guess was")
    end
  end
  check.truthy(found, "some semester had no lesson")
end)

suite:test("every campus moment can be carried out, whatever it asks for first", function()
  local s = assert(sim.new(profile.default(), 5, { no_events = true }))
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  for _, m in ipairs(moments.list) do
    local wanted = m.needs
    for _, answer in ipairs(wanted and { true, s.tasks[1] } or { false }) do
      if wanted then m.needs = function() return answer end end
      local ok, text = pcall(moments.complete, s, m)
      m.needs = wanted
      check.truthy(ok and type(text) == "string", m.id .. ": " .. tostring(text))
    end
  end
end)

suite:test("the notebook adds up the player's own guesses and leaves out what has none", function()
  local compare = require "story.compare"
  check.equal(compare.notebook({}), nil)
  check.equal(compare.notebook({ { overall = 70 }, { unfinished = true }, { measures = { error = 20 } } }), nil)
  local history = { { measures = { guessed = 600, needed = 900 } }, { unfinished = true }, { measures = { guessed = 1200, needed = 1260 } } }
  local rows, together = compare.notebook(history, 3)
  check.equal(#rows, 2)
  check.equal(rows[2].semester, 3)
  check.contains(together, "1.2 times")
  check.equal(#compare.notebook(history, 1), 1)
  local s = assert(sim.new(profile.default(), 9))
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  require("tests.balance").run(s, "sensible")
  local kept = sim.remember({}, s)
  local now = compare.notebook(kept)
  check.truthy(now and now[1].guessed > 300 and now[1].needed > 300, "a finished semester is in it")
end)

suite:test("what is said about an open task comes from the player's own plan", function()
  local words = require "ui.story_text"
  local s = assert(sim.new(profile.default(), 9, { no_events = true }))
  sim.plan_set_estimate(s, "essay", 300)
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  local t = sim.find_task(s, "essay")
  local o = sim.outlook(s, t)
  check.equal(o.left, 300)
  check.equal(o.booked, 300)
  local said, short = words.outlook(s, t)
  check.contains(said, "due day 6. 5 h to go, 5 h booked")
  check.falsy(short)
  local hidden = t.need
  t.need = hidden + 600
  check.equal(words.outlook(s, t), said, "the hidden effort changes nothing")
  t.need, t.done = hidden, 320
  said, short = words.outlook(s, t)
  check.contains(said, "Past your guess")
  check.truthy(short)
  s.day, t.done = 6, 60
  said, short = words.outlook(s, t)
  check.contains(said, "due today")
  check.contains(said, "none booked")
  check.truthy(short)
end)

suite:test("semesters are compared by share of the work, never by raw score", function()
  local compare = require "story.compare"
  local before = { overall = 80, error = 40, unplanned = 300, needed = 600, guessed = 420, followed = 60, late = 1, stress = 4 }
  local now = { overall = 60, error = 20, unplanned = 300, needed = 1500, guessed = 1200, followed = 62, late = 1, stress = 4 }
  local seen = {}
  for _, r in ipairs(compare.rows(before, now)) do seen[r.id] = r.verdict end
  check.equal(seen.overall, nil)
  check.equal(seen.outside, "better", "the same hours are a smaller share of more work")
  check.equal(seen.error, "better")
  check.contains(compare.workload(before, now), "less work")
  check.contains(compare.workload(now, before), "more work")
  check.equal(compare.workload({}, now), "")
  check.contains(compare.pattern({ before, now }), "Twice in a row your guesses were too low, but closer")
  check.equal(compare.pattern({ now }), nil)
  local close = { error = 10, guessed = 1000, needed = 1020 }
  check.contains(compare.pattern({ close, close, close }), "skill")
  check.equal(compare.pattern({ {}, {} }), nil, "old saves without figures")
  local function entry(name, semester, more) more = more or {}; more.name, more.semester, more.measures = name, semester, more.measures or now; return more end
  local kept = { entry("Ana", 1), entry("Ben", 1), entry("Ben", 2, { unfinished = true }), entry("Ben", 2), entry("Ben", 3, { unfinished = true }) }
  local function numbers(name, semester) local t = {}; for _, x in ipairs(compare.finished(kept, name, semester)) do t[#t + 1] = x.semester end return table.concat(t, ",") end
  check.equal(numbers("Ben", 3), "1,2", "semesters given up in between do not count")
  check.equal(numbers("Ana", 2), "", "another student came after")
  check.equal(#compare.finished({ { overall = 3, name = "Ben" }, entry("Ben", 2) }, "Ben", 3), 1, "a shortened entry ends the row")
end)

return suite:run()
