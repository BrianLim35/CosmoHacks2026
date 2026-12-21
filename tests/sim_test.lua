-- Regression coverage for the semester rehearsal rules in main/sim.lua.
-- These tests record the established behaviour (including the cumulative
-- surprise deductions the original design chose) so later work cannot change
-- it silently.
local check = require "tests.check"
local sim = require "main.sim"
local content = require "main.content"
local scenarios = require "main.scenarios"

local suite = check.suite()

local function card(id)
  for _, c in ipairs(content.cards) do if c.id == id then return c end end
  error("unknown card " .. id)
end

local function seeded(seed)
  local s = sim.new()
  s.seed, s.rng = seed, seed
  return s
end

local function started(seed)
  local s = seeded(seed or 1)
  sim.advance(s)
  return s
end

suite:test("new state starts before the first chapter with 20 flexible hours", function()
  local s = sim.new()
  check.equal(s.round, 0, "round")
  check.equal(s.cap, 20, "cap")
  check.equal(sim.hours(s), 0, "planned hours")
end)

suite:test("flexible hours are clamped to 0..40", function()
  local s = sim.new()
  sim.set_hours(s, 100)
  check.equal(s.cap, 40, "upper clamp")
  sim.set_hours(s, -100)
  check.equal(s.cap, 0, "lower clamp")
  check.equal(s.before_event_cap, 0, "baseline follows setup")
end)

suite:test("cards open only from their first chapter", function()
  local s = started()
  check.truthy(sim.available(s, card("study")), "study in chapter 1")
  check.falsy(sim.available(s, card("network")), "career conversation before chapter 2")
  check.falsy(sim.choose(s, card("internship")), "summer search before chapter 3")
end)

suite:test("choosing beyond the weekly cap is rejected with an explanation", function()
  local s = started()
  check.truthy(sim.choose(s, card("job")), "job 7h")
  check.truthy(sim.choose(s, card("elective")), "elective 6h")
  check.truthy(sim.choose(s, card("study")), "study 5h")
  check.falsy(sim.choose(s, card("volunteer")), "pantry 4h exceeds 20h")
  check.contains(s.message, "exceeds this week's flexible hours")
  check.equal(sim.hours(s), 18, "planned hours unchanged by rejection")
end)

suite:test("weekly commitments continue; one-time actions count only in their chapter", function()
  local s = seeded(3)
  sim.set_hours(s, 20)
  sim.advance(s)
  sim.choose(s, card("study"))
  sim.advance(s)
  sim.choose(s, card("network"))
  check.equal(sim.hours(s), 7, "study 5h + conversation 2h in chapter 2")
  sim.advance(s)
  check.equal(sim.hours(s), 5, "conversation drops out in chapter 3")
  check.truthy(s.chosen.network, "conversation stays in history")
end)

suite:test("prerequisite routes open and close with their foundation", function()
  local s = started()
  check.falsy(sim.available(s, card("group")), "group needs study and chapter 2")
  sim.choose(s, card("study"))
  sim.advance(s)
  check.truthy(sim.available(s, card("group")), "group opens after study")
  sim.choose(s, card("group"))
  sim.drop(s, card("study"))
  check.falsy(s.chosen.group, "dependent route released with its prerequisite")
end)

suite:test("a one-time action from an earlier chapter cannot be released or re-estimated", function()
  local s = started(5)
  sim.advance(s)
  sim.choose(s, card("network"))
  sim.advance(s)
  sim.drop(s, card("network"))
  check.truthy(s.chosen.network, "past one-time action kept")
  sim.adjust_card_hours(s, card("network"), 1)
  check.equal(sim.card_hours(s, card("network")), 2, "past estimate unchanged")
end)

suite:test("estimates are clamped between minimum hours and six above the default", function()
  local s = started()
  local job = card("job")
  for _ = 1, 20 do sim.adjust_card_hours(s, job, 1) end
  check.equal(sim.card_hours(s, job), job.hours + 6, "upper clamp")
  for _ = 1, 40 do sim.adjust_card_hours(s, job, -1) end
  check.equal(sim.card_hours(s, job), job.min_hours, "lower clamp")
end)

suite:test("editing a chosen estimate can overload the week, which is then detected", function()
  local s = started()
  sim.choose(s, card("job"))
  sim.choose(s, card("elective"))
  check.falsy(sim.overloaded(s), "13h of 20h fits")
  for _ = 1, 6 do sim.adjust_card_hours(s, card("elective"), 1) end
  for _ = 1, 6 do sim.adjust_card_hours(s, card("job"), 1) end
  check.equal(sim.hours(s), 25, "edited estimates are accepted")
  check.truthy(sim.overloaded(s), "overload detected after edits")
end)

suite:test("chapter 1 has no surprise; chapters 2 and 3 each apply one", function()
  local s = started(11)
  check.equal(s.current_event, nil, "no chapter-1 event")
  sim.advance(s)
  check.truthy(s.current_event, "chapter-2 event")
  sim.advance(s)
  check.truthy(s.current_event, "chapter-3 event")
  check.equal(#s.event_history, 2, "two surprises recorded")
  check.truthy(s.event_history[1].id ~= s.event_history[2].id, "event types are not repeated")
end)

suite:test("established design: surprise deductions carry forward cumulatively", function()
  for seed = 1, 50 do
    local s = started(seed)
    sim.advance(s)
    local after_first = s.cap
    check.equal(after_first, 20 - s.event_history[1].hours, "first deduction from the start")
    sim.advance(s)
    check.equal(s.cap, math.max(0, after_first - s.event_history[2].hours), "second deduction from the reduced amount")
  end
end)

suite:test("availability never goes below zero", function()
  local s = seeded(7)
  sim.set_hours(s, -40)
  sim.advance(s); sim.advance(s); sim.advance(s)
  check.equal(s.cap, 0, "cap floor")
end)

suite:test("the shift event is eligible only with the campus job", function()
  for seed = 1, 60 do
    local s = started(seed)
    sim.advance(s); sim.advance(s)
    for _, event in ipairs(s.event_history) do
      check.truthy(event.id ~= "shift", "seed " .. seed .. " drew shift without a job")
    end
  end
end)

suite:test("surprise hours stay within each event's documented range", function()
  local ranges = {}
  for _, e in ipairs(scenarios.events) do ranges[e.id] = e end
  for seed = 1, 60 do
    local s = started(seed)
    sim.choose(s, card("job"))
    sim.advance(s); sim.advance(s)
    for _, event in ipairs(s.event_history) do
      local range = ranges[event.id]
      check.truthy(event.hours >= range.min and event.hours <= range.max, event.id .. " hours in range")
    end
  end
end)

suite:test("the same seed reproduces the same surprises", function()
  local a, b = started(42), started(42)
  sim.advance(a); sim.advance(a); sim.advance(b); sim.advance(b)
  for i = 1, 2 do
    check.equal(a.event_history[i].id, b.event_history[i].id, "event " .. i)
    check.equal(a.event_history[i].hours, b.event_history[i].hours, "hours " .. i)
  end
end)

suite:test("stress test samples 100 weeks and repeats within a playthrough", function()
  local s = started(9)
  sim.choose(s, card("job")); sim.choose(s, card("elective"))
  local first, second = sim.stress_test(s), sim.stress_test(s)
  check.truthy(first.over >= 0 and first.over <= 100, "over count bounded")
  check.equal(first.over, second.over, "repeatable over count")
  check.equal(first.lowest, second.lowest, "repeatable lowest")
  check.equal(first.planned, 13, "planned hours reported")
end)

suite:test("effort status compares estimated effort with the selected tolerance", function()
  local s = started()
  s.energy_setting = 1
  check.equal((sim.effort_status(s)), "ROOM", "nothing chosen")
  sim.choose(s, card("job"))
  check.equal(sim.effort(s), 2, "job effort")
  check.equal((sim.effort_status(s)), "FULL", "low tolerance reached")
  sim.choose(s, card("club"))
  check.equal((sim.effort_status(s)), "HEAVY", "low tolerance exceeded")
end)

suite:test("weekly grid reports overlaps with fixed time and unplaced hours", function()
  local s = started()
  sim.choose(s, card("study")); sim.choose(s, card("club"))
  sim.toggle_fixed_slot(s, 1)
  sim.toggle_slot(s, "study", 1)
  sim.toggle_slot(s, "club", 2)
  local report = sim.schedule_report(s)
  check.equal(#report.conflicts, 1, "one conflict")
  check.equal(report.conflicts[1].slot, 1, "conflict in the fixed window")
  check.equal(report.missing_hours, 2, "study 5h - 3h placed; club fully placed")
  check.equal(sim.slot_label(1), "Mon 09-12", "slot label")
end)

suite:test("an unchosen activity cannot be placed in the grid", function()
  local s = started()
  sim.toggle_slot(s, "study", 1)
  check.equal(s.schedule.study, nil, "no schedule entry")
end)

suite:test("priority review: an intention without an action is a gap", function()
  local s = started()
  s.priorities[1], s.priorities[4] = true, true
  sim.choose(s, card("elective"))
  sim.choose(s, card("rest"))
  local review = sim.review(s)
  check.equal(review.priorities[1].name, "Academic progress", "first reviewed priority")
  check.falsy(review.priorities[1].supported, "extra elective alone does not support academic progress")
  check.truthy(review.priorities[2].supported, "protected downtime supports wellbeing")
  check.contains(review.next_action, "coursework", "next action addresses the gap")
end)

suite:test("released dependents stay closed in the review's tradeoffs", function()
  local s = started()
  s.priorities[1] = true
  local review = sim.review(s)
  local text = table.concat(review.tradeoffs, " | ")
  check.contains(text, "Study group stayed closed because Extra study blocks was not chosen")
end)

return suite:run()
