-- Fictional student-life fortnight: profile, events, durations, stress and
-- the separation from the player's real plan.
local check = require "tests.check"
local sim = require "story.sim"
local events = require "story.events"
local profile = require "story.profile"
local schema = require "save.schema"

local suite = check.suite()

local function new_story(overrides, seed)
  local p = profile.default()
  for k, v in pairs(overrides or {}) do p[k] = v end
  return assert(sim.new(p, seed or 42))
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

suite:test("replanning choices move deadlines", function()
  local s = new_story({ load = "standard" })
  local lab = sim.find_task(s, "lab")
  local due = lab.due
  force_event(s, "lab_moved")
  sim.choose(s, "ask")
  check.equal(lab.due, due - 1)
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
  data.story = { version = 1, broken = true }
  local clean, issues = schema.sanitize(data, sim.sanitize)
  check.equal(clean.story, nil)
  check.equal(#issues, 1)
end)

return suite:run()
