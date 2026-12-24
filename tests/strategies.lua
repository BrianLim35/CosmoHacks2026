-- The large strategy comparison (tests/run_strategies.py). Each kind of student
-- plays the same seeds with the same mixture of circumstances, so any two
-- strategies met identical hidden effort and the same daily event rolls until
-- their own choices diverged. One row of facts per semester; the statistics
-- and alternative weightings are computed afterwards. Pure Lua, no engine.
local sim = require "story.sim"
local profile = require "story.profile"
local timetable = require "story.timetable"
local evaluate = require "story.evaluate"
local events = require "story.events"
local balance = require "tests.balance"
local aspirations = require "story.aspirations"

local M = {}

local function person(load, job, commute, care, focus)
  local p = profile.default()
  p.load, p.job, p.commute, p.care, p.focus = load, job, commute, care, focus
  return p
end

-- Seed n is always played by circumstance n mod 8, whatever the strategy.
M.PEOPLE = {
  person("standard", "weekend", "campus", "none", "balance"), person("standard", "none", "campus", "none", "grades"),
  person("standard", "weekday", "campus", "none", "career"), person("standard", "none", "long", "some", "balance"),
  person("heavy", "none", "campus", "none", "build"), person("heavy", "weekend", "long", "none", "career"),
  person("light", "weekday", "campus", "some", "balance"), person("light", "none", "campus", "none", "career"),
}

local function tasks(s, fn) for _, i in ipairs(s.plan.items) do if i.kind == "task" then fn(i) end end end
local function guess(factor)
  return function(s) tasks(s, function(i) sim.plan_set_estimate(s, i.key, evaluate.middle(i) * factor) end); sim.plan_autoplan(s) end
end
local function strip(s)
  for i = #s.plan.slots, 1, -1 do
    if timetable.find(s.plan, s.plan.slots[i].item).kind == "buffer" then table.remove(s.plan.slots, i) end
  end
end
-- fills contingency up to `minutes` on `days`, after the day's study
local function reserve(s, minutes, days)
  local have = timetable.total_of_kind(s.plan, "buffer")
  for _, start in ipairs({ 990, 1020, 840, 1110, 1200, 720 }) do
    for _, day in ipairs(days or { 5, 9, 11, 2, 4, 8, 10, 12, 3 }) do
      if have >= minutes then return end
      local len = math.min(60, minutes - have)
      if sim.plan_add_slot(s, "buffer", day, start, start + len) then have = have + len end
    end
  end
end
local function with(plan, more) return function(s) plan(s); more(s) end end
local function hours(n, days) return function(s) strip(s); reserve(s, n * 60, days) end end
local function every(s, key, step, start, finish) for day = 1, s.days, step do sim.plan_add_slot(s, key, day, start, finish) end end

local fair = with(guess(1), function(s) reserve(s, evaluate.fair_reserve(s.plan.items)) end)
local balanced = with(fair, function(s) every(s, "exercise", 2, 1080, 1140); every(s, "social", 4, 1260, 1350) end)
M.fair = fair
-- Books evenings for the student's hope, from the day it opens until it closes,
-- in place of the free time Quick plan puts there.
function M.book_hope(s, minutes)
  local h, left = s.hope, minutes
  local list = {}
  for day = h.open, (h.close or h.final - 1) do list[#list + 1] = day end
  for _, start in ipairs({ 1170, 1110, 540, 780 }) do
    for _, day in ipairs(list) do
      if left <= 0 then return end
      if start == 1170 then
        local slot = timetable.slot_at(s.plan, day, start)
        if slot and timetable.find(s.plan, slot.item).kind == "free" then sim.plan_remove_slot(s, slot.id) end
      end
      local len = math.min(90, left)
      if sim.plan_add_slot(s, "hope", day, start, start + len) then left = left - len end
    end
  end
end
local function hoping(plan, minutes) return function(s) plan(s); if s.hope then M.book_hope(s, minutes) end end end

M.LIST = {
  { id = "accurate estimates", plan = fair },
  { id = "knows the real effort", plan = function(s) tasks(s, function(i) sim.plan_set_estimate(s, i.key, s.need[i.key]) end); sim.plan_autoplan(s) end },
  { id = "keeps the first hunch", plan = balance.PLANS.quick },
  { id = "mild underestimates", plan = guess(0.85) },
  { id = "severe underestimates", plan = guess(0.6) },
  { id = "mild overestimates", plan = guess(1.2) },
  { id = "severe overestimates", plan = guess(1.6) },
  { id = "no contingency", plan = with(guess(1), strip) },
  { id = "moderate contingency 3h", plan = with(guess(1), hours(3)) },
  { id = "large contingency 6h", plan = with(guess(1), hours(6)) },
  { id = "excessive contingency 14h", plan = with(guess(1), hours(14)) },
  { id = "3h contingency too late", plan = with(guess(1), hours(3, { 14 })) },
  { id = "only contingency", plan = balance.PLANS.all_buffer, behaviour = "follow" },
  { id = "no plan, works anyway", plan = balance.PLANS.empty, behaviour = "diligent" },
  { id = "studies continuously", plan = fair, behaviour = "grinder" },
  { id = "recreation twice a day", plan = with(fair, function(s) every(s, "exercise", 1, 1080, 1140); every(s, "social", 1, 1260, 1350) end) },
  { id = "balanced week", plan = balanced },
  { id = "finishes early", plan = fair, behaviour = "eager" },
  { id = "follows, good plan", plan = fair, behaviour = "follow" },
  { id = "follows, first hunch", plan = balance.PLANS.quick, behaviour = "follow" },
  { id = "follows, underestimates", plan = guess(0.6), behaviour = "follow" },
  { id = "many emergencies", plan = fair, emergencies = true },
  { id = "third semester, good plan", plan = fair, semester = 3 },
  { id = "third semester, hunch", plan = balance.PLANS.quick, semester = 3 },
  { id = "steps: ignores the signs", plan = balance.PLANS.quick, behaviour = "sensible4" },
  { id = "steps: reads the signs", plan = balance.PLANS.quick, behaviour = "reader" },
  { id = "steps: low, ignores", plan = guess(0.6), behaviour = "sensible4" },
  { id = "steps: low, reads", plan = guess(0.6), behaviour = "reader" },
  { id = "steps: leaves it late", plan = with(guess(1), function(s)
    for i = #s.plan.slots, 1, -1 do local k = s.plan.slots[i].item; if k == "essay" or k == "group" then table.remove(s.plan.slots, i) end end
    for _, k in ipairs({ "essay", "group" }) do
      local due = timetable.find(s.plan, k).due
      for _, day in ipairs({ due - 1, due }) do for h = 7, 20 do
        if timetable.scheduled(s.plan, k) < timetable.find(s.plan, k).estimate then sim.plan_add_slot(s, k, day, h * 60, h * 60 + 60) end end end
    end
  end) },
  -- the prototype aspirations: how much is taken on, how much is booked ahead,
  -- and whether free hours are used for it always, every other day, or never
  { id = "hope: every free hour", plan = hoping(fair, 360), hope = "big" },
  { id = "hope: big, booked 7h", plan = hoping(fair, 420), hope = "big", seek = "half" },
  { id = "hope: big, booked 3h", plan = hoping(fair, 180), hope = "big", seek = "half" },
  { id = "hope: big, not booked", plan = fair, hope = "big", seek = "half" },
  { id = "hope: small, booked 3h", plan = hoping(fair, 180), hope = "small", seek = "half" },
  { id = "hope: small, not booked", plan = fair, hope = "small", seek = "half" },
  { id = "hope: follow only, booked 7h", plan = hoping(fair, 420), behaviour = "follow", hope = "big", seek = "never" },
  { id = "hope: follow only, booked 3h", plan = hoping(fair, 180), behaviour = "follow", hope = "small", seek = "never" },
  { id = "hope: follow only, no hours", plan = fair, behaviour = "follow", hope = "big", seek = "never" },
  { id = "hope: hunch, follow, 7h", plan = hoping(balance.PLANS.quick, 420), behaviour = "follow", hope = "big", seek = "never" },
  { id = "says yes to everything", plan = fair, behaviour = "yes" },
  { id = "rests whenever free", plan = fair, behaviour = "rester" },
  { id = "skips the hardest work", plan = fair, behaviour = "dodger" },
  { id = "plans, then nothing", plan = fair, behaviour = "skipper" },
  { id = "nothing at all", plan = balance.PLANS.empty, behaviour = "skipper" },
  { id = "exploit: 15 min guesses", plan = balance.PLANS.token, behaviour = "follow" },
  { id = "exploit: maximum guesses", plan = balance.PLANS.maximum },
  { id = "exploit: fills the week", plan = with(guess(1.2), function(s) for h = 8, 21 do every(s, "buffer", 1, h * 60, h * 60 + 60) end end), behaviour = "follow" },
}

-- Every shape of semester with the same few ways to plan it.
local function late(days) return function(s)
  sim.plan_autoplan(s)
  tasks(s, function(i) sim.plan_set_estimate(s, i.key, evaluate.middle(i)) end)
  timetable.clear_flexible(s.plan)
  tasks(s, function(i)
    for day = math.max(i.opens or 1, i.due - days), i.due do for h = 7, 21 do
      if timetable.scheduled(s.plan, i.key) + 60 <= i.estimate + 45 then sim.plan_add_slot(s, i.key, day, h * 60, h * 60 + 60) end
    end end
  end)
end end
for _, shape in ipairs({ "mixed", "exams", "project", "days", "play" }) do
  for _, way in ipairs({ { "good plan", fair }, { "good, follows", fair, "follow" }, { "first hunch", balance.PLANS.quick }, { "hunch, follows", balance.PLANS.quick, "follow" },
    { "starts late", late(2) }, { "late, follows", late(2), "follow" }, { "reads the signs", balance.PLANS.quick, "reader" } }) do
    M.LIST[#M.LIST + 1] = { id = "shape " .. shape .. ": " .. way[1], plan = way[2], behaviour = way[3], semester = 2, shape = shape }
  end
end

M.METRICS = { "estimation", "coverage", "adherence", "completion", "commitments", "contingency", "sustainability", "unexpected" }
M.FIELDS = { "overall", "ontime", "missed", "missedc", "stress", "late", "rest", "unplanned", "planned", "used", "worked", "lost", "events",
  "choices", "idle", "hours", "top", "good", "hopeh" }

-- Choices the student faced: situations and boundaries, not "carry on?" after one.
local function choices(s)
  local n = 0
  for _, c in ipairs(s.exec.choices) do if c.kind ~= "resume" then n = n + 1 end end
  return n
end

-- Days on which nothing was worked, attended, rested, met or decided.
local function idle_days(s)
  local busy, n = {}, 0
  for _, g in ipairs(s.exec.segments) do if g.type ~= "idle" then busy[g.day] = true end end
  for _, c in ipairs(s.exec.choices) do busy[c.day] = true end
  for day = 1, s.days do if not busy[day] then n = n + 1 end end
  return n
end

function M.play(entry, seed)
  -- far-apart seeds: older versions gave neighbouring ones nearly the same start
  local s = assert(sim.new(M.PEOPLE[seed % #M.PEOPLE + 1], seed * 48271 * 1009 % 2147483629, { semester = entry.semester, shape = entry.shape }))
  entry.plan(s)
  assert(sim.confirm_plan(s))
  local eligible, chance = events.eligible, sim.EVENT_CHANCE
  if entry.emergencies then
    sim.EVENT_CHANCE = 1
    events.eligible = function(p, state)
      local out = {}
      for _, e in ipairs(eligible(p, state)) do if e.kind == "unavoidable" then out[#out + 1] = e end end
      return out
    end
  end
  balance.run(s, entry.behaviour or "sensible", entry.hope, entry.seek)
  events.eligible, sim.EVENT_CHANCE = eligible, chance
  return s
end

function M.row(entry, seed)
  local s = M.play(entry, seed)
  local f = balance.facts(s)
  local out = { f.overall, f.on_time / math.max(1, f.tasks), f.missed, f.missed_commitments, f.peak_stress, f.late_nights, s.stats.rest_days,
    f.unplanned, f.buffer_planned, f.buffer_used, f.worked, s.exec.lost or 0, f.events, choices(s), idle_days(s), f.worked / 60,
    s.hope and s.hope.out == "top" and 1 or 0, s.hope and s.hope.out == "good" and 1 or 0, s.hope and aspirations.hours(s).total / 60 or 0 }
  for i, v in ipairs(out) do out[i] = string.format("%.3f", v) end
  for _, id in ipairs(M.METRICS) do out[#out + 1] = tostring(f.score(id) or "") end
  return table.concat(out, ",")
end

return M
