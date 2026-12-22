-- Fictional student-life fortnight: profile, events, durations, stress and
-- the separation from the player's real plan.
local check = require "tests.check"
local sim = require "story.sim"
local events = require "story.events"
local profile = require "story.profile"
local schema = require "save.schema"
local plan = require "story.plan"
local evaluate = require "story.evaluate"

local function plan_item(state, key) return plan.find(state.baseline, key) end

local suite = check.suite()

-- A planned and confirmed (locked) semester whose real effort equals the
-- template hours, so tests can reason about exact hours.
local function new_story(overrides, seed)
  local p = profile.default()
  for k, v in pairs(overrides or {}) do p[k] = v end
  local s = assert(sim.new(p, seed or 42, { exact_need = true }))
  assert(sim.auto_plan(s))
  assert(sim.confirm_plan(s))
  return s
end

local function force_event(state, id)
  state.seen[id] = true
  state.pending = { event = id, place = events.get(id).place, day = state.day }
end

suite:test("profile: a first name and one option per field are required", function()
  local _, reason = profile.validate({ name = "  ", load = "standard", job = "none", commute = "campus", care = "none", focus = "balance" })
  check.contains(reason, "first name")
  _, reason = profile.validate({ name = "Ana", load = "extreme", job = "none", commute = "campus", care = "none", focus = "balance" })
  check.contains(reason, "Course load")
  local clean = profile.validate({ name = "Ana-Maria the Great of Somewhere", load = "light", job = "none",
    commute = "long", care = "some", focus = "career", extra = "ignored" })
  check.equal(#clean.name, profile.NAME_MAX, "name shortened")
  check.equal(clean.extra, nil, "unknown fields dropped")
end)

suite:test("coursework and shifts follow the profile", function()
  local light = new_story({ load = "light", job = "none" })
  local heavy = new_story({ load = "heavy", job = "weekday" })
  check.truthy(#heavy.tasks > #light.tasks, "heavier load, more work")
  check.equal(sim.find_task(light, "lab"), nil, "no lab on a light load")
  local shifts = 0
  for _, t in ipairs(heavy.tasks) do if t.fixed_day then shifts = shifts + 1 end end
  check.equal(shifts, 4, "weekday job adds four shifts")
end)

suite:test("events depend on the fictional profile", function()
  local no_job = new_story({ job = "none", care = "none", commute = "campus" })
  local ids = {}
  for _, e in ipairs(events.eligible(no_job.profile, no_job)) do ids[e.id] = true end
  check.falsy(ids.extra_shift, "no extra shift without a job")
  check.falsy(ids.sibling_pickup, "no pickups without family duties")
  check.falsy(ids.train_delay, "no train delay when living on campus")
  local busy = new_story({ job = "weekend", care = "some", commute = "long" })
  ids = {}
  for _, e in ipairs(events.eligible(busy.profile, busy)) do ids[e.id] = true end
  check.truthy(ids.extra_shift and ids.sibling_pickup and ids.train_delay, "profile-specific events eligible")
end)

suite:test("every event has two or more choices; unavoidable ones have no way out", function()
  for _, e in ipairs(events.list) do
    check.truthy(#e.options >= 2, e.id .. " offers a real choice")
    if e.unavoidable then
      for _, o in ipairs(e.options) do
        check.falsy(o.id == "decline", e.id .. " cannot be declined")
      end
    end
  end
end)

suite:test("the clinic visit is never optional", function()
  local ankle = events.get("ankle")
  check.truthy(ankle.unavoidable)
  for _, o in ipairs(ankle.options) do
    check.equal(o.effects.hours, -3, o.id .. " still includes the clinic visit")
    check.falsy((o.effects.stress or 0) > 0, o.id .. " does not punish getting care")
  end
end)

suite:test("an event arrives by day 2, from a resident at a place", function()
  local s = new_story()
  sim.end_day(s)
  check.equal(s.day, 2)
  check.truthy(s.pending, "first event guaranteed")
  check.truthy(events.get(s.pending.event).place, "delivered at a place")
end)

suite:test("temporary conditions end by themselves; persistent ones need resolving", function()
  local s = new_story({ job = "weekend" })
  local before = sim.capacity(s)
  force_event(s, "extra_shift")
  sim.choose(s, "accept")
  check.equal(sim.capacity(s), before, "starts tomorrow, not today")
  sim.end_day(s); s.pending = nil
  check.equal(sim.capacity(s), sim.BASE_HOURS[s.profile.load] - 4, "applies tomorrow")
  sim.end_day(s); s.pending = nil
  check.equal(#sim.active_conditions(s), 0, "temporary shift is over")

  local p = new_story({ commute = "campus" })
  force_event(p, "noisy_flat")
  sim.choose(p, "ignore")
  for _ = 1, 4 do sim.end_day(p); p.pending = nil end
  check.equal(#sim.active_conditions(p), 1, "persistent until resolved")
  local ok = sim.resolve(p, "noise", "library")
  check.falsy(ok, "must be resolved at the Dorm")
  check.truthy(sim.resolve(p, "noise", "home"), "resolved")
  check.equal(#sim.active_conditions(p), 0)
end)

suite:test("working spends hours and finishing on time earns insight, not hours", function()
  local s = new_story()
  local task = sim.find_task(s, "problem_set")
  local left = s.hours_left
  check.truthy(sim.work(s, task.id, 2))
  check.equal(s.hours_left, left - 2)
  check.truthy(sim.work(s, task.id, 2))
  check.equal(task.status, "done", "3 hours finishes a 3 hour task")
  check.equal(s.insight, 2, "on-time finish")
  local _, reason = sim.work(s, sim.find_task(s, "essay").id, 99)
  check.contains(reason, "Not enough time")
end)

suite:test("a missed deadline raises stress and is recorded", function()
  local s = new_story()
  for _ = 1, 2 do sim.end_day(s); s.pending = nil end
  local before = s.stress
  sim.end_day(s); s.pending = nil
  local task = sim.find_task(s, "problem_set")
  check.truthy(s.stress >= before + 1.5, "missing it adds stress")
  check.equal(task.status, "overdue")
  check.equal(s.stats.missed, 1)
end)

suite:test("late nights buy time today and cost tomorrow, without insight", function()
  local s = new_story()
  local left, insight, cap = s.hours_left, s.insight, sim.capacity(s)
  check.truthy(sim.work_late(s))
  check.equal(s.hours_left, left + 2)
  check.falsy(sim.work_late(s), "once a night")
  check.equal(s.insight, insight, "never rewarded")
  sim.end_day(s); s.pending = nil
  check.equal(sim.capacity(s), cap - 2, "tired the next day")
end)

suite:test("recovery lowers stress, at the right place, a limited number of times", function()
  local s = new_story()
  s.stress = 6
  check.falsy(sim.recover(s, "exercise", "library"), "exercise at the Recreation Centre")
  check.truthy(sim.recover(s, "exercise", "rec"))
  check.equal(s.stress, 4)
  check.falsy(sim.recover(s, "exercise", "rec"), "once a day")
  check.truthy(sim.recover(s, "breather"))
  check.equal(s.stress, 3)
end)

suite:test("stress stays within 0-10, bands are named, and the figure reacts", function()
  local s = new_story()
  s.stress = 0
  sim.recover(s, "breather")
  check.equal(s.stress, 0, "floor")
  s.stress = 9.5
  force_event(s, "lab_moved")
  sim.choose(s, "late")
  check.equal(s.stress, 10, "ceiling")
  check.equal(sim.band(s).label, "Overloaded")
  check.equal(sim.capacity(s), sim.BASE_HOURS[s.profile.load] - 1, "overload costs focus")
  local pose = sim.pose(s)
  check.truthy(pose.slump > 0.9 and pose.speed < 0.75, "slumped and slower")
  s.stress = 2
  check.equal(sim.pose(s).slump, 0, "upright when calm")
end)

suite:test("negotiated choices move the effective deadline, not the baseline", function()
  local s = new_story({ load = "standard" })
  local lab = sim.find_task(s, "lab")
  local due = lab.due
  force_event(s, "lab_moved")
  sim.choose(s, "ask")
  check.equal(lab.due, due - 1)
  check.equal(lab.base_due, due, "the baseline due date is untouched")
  check.equal(plan_item(s, "lab").due, due, "the confirmed plan keeps its date")
end)

suite:test("an ignored unavoidable event still happens overnight", function()
  local s = new_story()
  force_event(s, "ankle")
  local notes = sim.end_day(s)
  check.contains(table.concat(notes, " "), "happened anyway")
end)

suite:test("the same seed and choices replay the same fortnight", function()
  local function play(seed)
    local s = new_story({ job = "weekend", care = "some", commute = "long" }, seed)
    local seen = {}
    for _ = 1, sim.DAYS do
      sim.end_day(s)
      if s.pending then
        seen[#seen + 1] = s.pending.event
        sim.choose(s, events.get(s.pending.event).options[1].id)
      end
    end
    return table.concat(seen, ","), s
  end
  local a = play(7)
  local b = play(7)
  check.equal(a, b, "deterministic")
  local _, finished = play(7)
  check.truthy(finished.finished, "fortnight ends after 14 days")
  local lines, lesson = sim.summary(finished)
  check.equal(#lines, 3)
  check.truthy(#lesson > 0)
end)

suite:test("story state never touches the real plan", function()
  local data = schema.fresh()
  data.real.tasks[1] = { id = 1, title = "Real essay", category = "assignment", minutes = 60, status = "todo",
    created = "2026-12-22", moved = 0 }
  data.real.next_id = 2
  data.story = new_story()
  force_event(data.story, "ankle")
  sim.choose(data.story, "extension")
  for _ = 1, 5 do sim.end_day(data.story) end
  check.equal(#data.real.tasks, 1)
  check.equal(data.real.tasks[1].title, "Real essay")
  check.equal(data.real.tasks[1].status, "todo")
  local clean, issues = schema.sanitize(data, sim.sanitize)
  check.equal(#issues, 0)
  check.equal(clean.story.profile.name, "Alex", "story saved separately")
end)

suite:test("an unreadable story is reported, and the real plan still loads", function()
  local data = schema.fresh()
  data.story = { version = 2, broken = true }
  local clean, issues = schema.sanitize(data, sim.sanitize)
  check.equal(clean.story, nil)
  check.equal(#issues, 1)
end)

---------------------------------------------------------------------------
-- Locked semester plan
---------------------------------------------------------------------------
local function planning_story(overrides, seed, opts)
  local p = profile.default()
  for k, v in pairs(overrides or {}) do p[k] = v end
  return assert(sim.new(p, seed or 42, opts or { exact_need = true }))
end

local function play_days(s, n)
  for _ = 1, n do sim.end_day(s); s.pending = nil end
end

suite:test("a new story starts in planning: no semester is running and the plan can be edited", function()
  local s = planning_story()
  check.equal(sim.phase(s), "planning")
  check.equal(#sim.open_tasks(s), 0, "no work to do yet")
  check.truthy(sim.plan_set_estimate(s, "essay", 8))
  check.equal(plan.find(s.plan, "essay").estimate, 8)
  check.truthy(sim.plan_set_alloc(s, "essay", 2, 3))
  check.truthy(sim.plan_set_buffer(s, 2, 1))
  check.truthy(sim.plan_set_free(s, 2, 1))
  check.falsy(sim.work(s, "essay", 1), "cannot work before the semester starts")
  local warnings = sim.plan_warnings(s)
  check.truthy(#warnings > 0, "an unfinished plan is warned about")
end)

suite:test("fixed commitments cannot be re-estimated or moved", function()
  local s = planning_story({ job = "weekend" })
  local ok, reason = sim.plan_set_estimate(s, "shift6", 1)
  check.falsy(ok); check.contains(reason, "fixed")
  ok = sim.plan_set_alloc(s, "shift6", 1, 2)
  check.falsy(ok)
end)

suite:test("confirming freezes an immutable baseline and locks every edit", function()
  local s = planning_story()
  sim.auto_plan(s)
  local before = plan.checksum(s.plan)
  check.truthy(sim.confirm_plan(s))
  check.equal(sim.phase(s), "locked")
  check.equal(s.plan, nil, "the draft is gone")
  check.equal(s.baseline.checksum, before, "the baseline is the confirmed draft")
  local calls = {
    function() return sim.plan_set_estimate(s, "essay", 1) end,
    function() return sim.plan_set_alloc(s, "essay", 1, 1) end,
    function() return sim.plan_set_buffer(s, 1, 3) end,
    function() return sim.plan_set_free(s, 1, 3) end,
    function() return sim.plan_autospread(s, "essay") end,
    function() return sim.auto_plan(s) end,
    function() return sim.confirm_plan(s) end,
  }
  for i, call in ipairs(calls) do
    local ok, reason = call()
    check.falsy(ok, "edit " .. i .. " is refused")
    check.contains(reason, "locked")
  end
  check.truthy(plan.verify(s.baseline), "baseline unchanged")
end)

suite:test("the whole semester runs without ever touching the baseline", function()
  local s = new_story({ job = "weekend", care = "some", commute = "long" }, 11)
  local before = plan.checksum(s.baseline)
  for day = 1, sim.DAYS do
    for _, t in ipairs(sim.open_tasks(s)) do sim.work(s, t.id, 1) end
    sim.end_day(s)
    if s.pending then sim.choose(s, events.get(s.pending.event).options[1].id) end
  end
  check.equal(sim.phase(s), "finished")
  check.equal(plan.checksum(s.baseline), before, "checksum unchanged")
  check.truthy(plan.verify(s.baseline))
end)

suite:test("tampering with a baseline is detected", function()
  local s = new_story()
  check.truthy(plan.verify(s.baseline))
  plan.find(s.baseline, "essay").estimate = 99
  check.falsy(plan.verify(s.baseline), "estimate edit detected")
  local t = new_story()
  plan.find(t.baseline, "essay").alloc[1] = 6
  check.falsy(plan.verify(t.baseline), "schedule edit detected")
  local u = new_story()
  u.baseline.buffer[3] = 9
  check.falsy(plan.verify(u.baseline), "buffer edit detected")
end)

suite:test("save and reload cannot unlock the schedule", function()
  local data = schema.fresh()
  data.story = new_story()
  local clean, issues = schema.sanitize(data, sim.sanitize)
  check.equal(#issues, 0)
  check.equal(sim.phase(clean.story), "locked")

  -- a save that claims to be planning but carries a baseline stays locked
  local forged = new_story()
  forged.phase = "planning"
  forged.plan = plan.copy(forged.baseline)
  local again = schema.sanitize({ version = schema.VERSION, real = schema.fresh().real, story = forged, settings = {} }, sim.sanitize)
  check.equal(sim.phase(again.story), "locked", "forced back to locked")
  check.equal(again.story.plan, nil, "forged draft discarded")
  check.falsy(sim.plan_set_estimate(again.story, "essay", 1), "still cannot edit")

  -- an edited baseline makes the story unreadable instead of editable
  local edited = new_story()
  plan.find(edited.baseline, "essay").estimate = 1
  local result, problems = schema.sanitize({ version = schema.VERSION, real = schema.fresh().real, story = edited, settings = {} }, sim.sanitize)
  check.equal(result.story, nil)
  check.contains(table.concat(problems, " "), "integrity")

  -- a plan still being drafted reloads as a draft
  local draft = planning_story()
  local back = schema.sanitize({ version = schema.VERSION, real = schema.fresh().real, story = draft, settings = {} }, sim.sanitize)
  check.equal(sim.phase(back.story), "planning")
end)

suite:test("an old-format story is reset with a clear note, never half-loaded", function()
  local issues = {}
  check.equal(sim.sanitize({ version = 1, profile = profile.default() }, issues), nil)
  check.contains(issues[1], "earlier story format")
end)

suite:test("finishing early frees the remaining planned time and counts as neither a miss nor a reschedule", function()
  local s = new_story()
  local alloc = plan.copy(plan_item(s, "essay").alloc)
  local essay = sim.find_task(s, "essay")
  -- the essay really needs 6 h; plan had it over several days. Finish it all on day 1.
  local planned1 = sim.planned_today(s, "essay")
  -- everything turned out easy and is finished on day 1
  for _, t in ipairs(s.tasks) do if not t.fixed_day then t.need = 1 end end
  s.hours_left = 20
  for _, t in ipairs(s.tasks) do if not t.fixed_day then check.truthy(sim.work(s, t.id, 1)) end end
  check.equal(essay.status, "done")
  play_days(s, 5)
  check.truthy(s.exec.freed > 0, "later slots are freed time")
  check.equal(s.exec.missed, 0, "not a miss")
  for day, h in pairs(alloc) do check.equal(plan_item(s, "essay").alloc[day], h, "plan day " .. day .. " unchanged") end
  check.truthy(planned1 >= 0)
end)

suite:test("an overrun is paid for from contingency, then free time, then displaced work; nothing is rearranged", function()
  local s = new_story()
  local snapshot = plan.checksum(s.baseline)
  local day = s.day
  local planned, remaining = sim.planned_today(s, "essay")
  check.truthy(planned > 0, "the essay has time today")
  -- work beyond its slot, as if it overran
  local extra = 2.5
  s.hours_left = 20
  check.truthy(sim.work(s, "essay", remaining + extra))
  local d = s.exec.days[day]
  check.equal(d.buffer_used, s.baseline.buffer[day] or 0, "contingency used first")
  check.truthy(d.free_used > 0 or d.displaced > 0, "then free time or other work")
  check.equal(plan.checksum(s.baseline), snapshot, "the timetable did not move")
  check.equal(s.exec.buffer_used + s.exec.free_used + s.exec.displaced, extra, "every extra hour is accounted for")
end)

suite:test("a missed planned slot is recorded, stays missed, and the work is not rescheduled", function()
  local s = new_story({ job = "none" })
  local planned = sim.planned_today(s, "problem_set")
  check.truthy(planned > 0)
  sim.end_day(s); s.pending = nil
  local day1 = 0
  for _, item in ipairs(s.baseline.items) do if not item.fixed_day then day1 = day1 + (item.alloc[1] or 0) end end
  check.equal(s.exec.missed, day1, "the day's unworked slots are missed")
  check.equal(sim.find_task(s, "problem_set").done, 0, "the work waits")
  check.equal(plan.planned_on(s.baseline, "problem_set", 2), plan_item(s, "problem_set").alloc[2] or 0)
  check.truthy(s.exec.days[1].missed > 0)
end)

suite:test("catching up later is allowed and costs time from that day", function()
  local s = new_story({ job = "none" })
  sim.end_day(s); s.pending = nil
  local essay = sim.find_task(s, "essay")
  local _, remaining = sim.planned_today(s, "essay")
  s.hours_left = 20
  check.truthy(sim.work(s, "essay", remaining + 2), "extra catch-up work")
  check.truthy(essay.done == remaining + 2)
  check.truthy(s.exec.buffer_used + s.exec.free_used + s.exec.displaced > 0)
end)

suite:test("unplanned events add extra work to execution, not to the plan", function()
  local s = new_story()
  local items = #s.baseline.items
  local sum = plan.checksum(s.baseline)
  force_event(s, "hackathon")
  sim.choose(s, "accept")
  local extra = sim.find_task(s, "hackathon")
  check.truthy(extra and extra.unplanned, "recorded as unplanned work")
  check.equal(#s.baseline.items, items, "baseline has no new item")
  check.equal(plan.checksum(s.baseline), sum)
end)

suite:test("an unavoidable disruption's hours are not counted against adherence; the response is scored apart", function()
  local function run(with_ankle)
    local s = new_story({ job = "none" })
    for _ = 1, 14 do
      -- skip the day's planned slots entirely (everything gets missed)
      if with_ankle and s.day == 1 then s.pending = { event = "ankle", place = "rec", day = 1 } sim.choose(s, "rest") end
      sim.end_day(s); s.pending = nil
    end
    return s
  end
  local plain, hit = run(false), run(true)
  local a = evaluate.evaluate(plain)
  local b = evaluate.evaluate(hit)
  check.equal(hit.exec.lost_unavoidable, 3, "clinic hours recorded as unavoidable")
  check.equal(plain.exec.lost_unavoidable, 0)
  local function metric(r, id) for _, m in ipairs(r.metrics) do if m.id == id then return m end end end
  check.truthy(metric(b, "adherence").score >= metric(a, "adherence").score, "the disruption is not held against the plan")
  check.truthy(metric(b, "unexpected").score > 0, "the response to the event is scored")
  check.contains(metric(b, "adherence").summary, "unavoidable")
end)

suite:test("a deadline moved earlier by an unavoidable event is met if work lands by the original date", function()
  local s = new_story({ load = "standard", job = "none" })
  local lab = sim.find_task(s, "lab")
  force_event(s, "lab_moved")
  sim.choose(s, "late")
  check.truthy(lab.shifted_unavoidable)
  check.equal(lab.due, lab.base_due - 2)
  lab.status, lab.finished_day = "done", lab.base_due
  check.truthy(evaluate.met_deadline(lab), "met against the original date")
  lab.finished_day = lab.base_due + 1
  check.falsy(evaluate.met_deadline(lab), "still late if past even the original date")
end)

suite:test("weekly reviews give feedback and never unlock anything", function()
  local s = new_story()
  local sum = plan.checksum(s.baseline)
  play_days(s, 7)
  check.truthy(s.reviews[1], "week 1 review exists")
  check.contains(table.concat(s.reviews[1].lines, " "), "locked")
  check.equal(sim.phase(s), "locked")
  check.falsy(sim.plan_set_estimate(s, "essay", 1), "still locked after the review")
  check.equal(plan.checksum(s.baseline), sum)
end)

suite:test("the final evaluation judges the original plan on all the required measures", function()
  local s = new_story({ job = "weekend" }, 5, nil)
  for _ = 1, sim.DAYS do
    for _, t in ipairs(sim.open_tasks(s)) do
      local _, remaining = sim.planned_today(s, t.key)
      if remaining > 0 then sim.work(s, t.id, remaining) end
    end
    sim.end_day(s)
    if s.pending then sim.choose(s, events.get(s.pending.event).options[1].id) end
  end
  check.equal(sim.phase(s), "finished")
  local result = sim.evaluate(s)
  local ids = {}
  for _, m in ipairs(result.metrics) do ids[m.id] = m; check.truthy(m.score >= 0 and m.score <= 100, m.id .. " in range") end
  for _, id in ipairs({ "estimation", "adherence", "important", "deadlines", "contingency", "sustainability", "unexpected" }) do
    check.truthy(ids[id], "metric " .. id)
  end
  check.truthy(result.overall >= 0 and result.overall <= 100)
  check.truthy(#result.lessons >= 1)
  check.equal(ids.adherence.score, 100, "a student who followed the plan has full adherence")
  check.falsy(sim.evaluate(new_story()), "no evaluation before the semester ends")
end)

suite:test("estimation accuracy separates under- and over-estimates", function()
  local function run(estimate)
    local s = assert(sim.new(profile.default(), 3, { exact_need = true }))
    sim.auto_plan(s)
    sim.plan_set_estimate(s, "essay", estimate)
    sim.confirm_plan(s)
    for _ = 1, sim.DAYS do
      for _, t in ipairs(sim.open_tasks(s)) do sim.work(s, t.id, 2) end
      sim.end_day(s); s.pending = nil
    end
    return evaluate.evaluate(s)
  end
  local exact, low, high = run(6), run(2), run(14)
  check.truthy(exact.bias > low.bias and high.bias > exact.bias, "bias: under < exact < over")
  check.truthy(low.bias < 0 and high.bias > 0)
  local function est(r) for _, m in ipairs(r.metrics) do if m.id == "estimation" then return m.score end end end
  check.truthy(est(exact) > est(low) and est(exact) > est(high), "exact estimates score best")
end)

suite:test("the next semester starts a fresh plan with the lessons, leaving the old record intact", function()
  local s = new_story({ job = "none" }, 9)
  for _ = 1, sim.DAYS do sim.end_day(s); s.pending = nil end
  check.equal(sim.phase(s), "finished")
  local snapshot = plan.checksum(s.baseline)
  local nxt = assert(sim.next_semester(s))
  check.equal(sim.phase(nxt), "planning")
  check.truthy(nxt.previous and nxt.previous.estimates.essay, "last semester's estimate and real need are available as a hint")
  check.truthy(sim.plan_set_estimate(nxt, "essay", 7), "the new plan is editable")
  check.equal(plan.checksum(s.baseline), snapshot, "the finished semester is untouched")
  check.equal(sim.phase(s), "finished")
  check.falsy(sim.next_semester(new_story()), "only a finished semester leads to the next one")
end)

suite:test("real effort varies around the template and stays hidden from the plan", function()
  local s = assert(sim.new(profile.default(), 21))
  for key, need in pairs(s.need) do
    if key:sub(1, 5) ~= "shift" then
      check.truthy(need >= 1 and need <= 12, key .. " need in a sensible range")
    end
  end
  local differs = false
  for _, item in ipairs(s.plan.items) do
    if not item.fixed_day and s.need[item.key] ~= item.estimate then differs = true end
  end
  check.truthy(differs, "some estimates miss the real effort")
end)

return suite:run()
