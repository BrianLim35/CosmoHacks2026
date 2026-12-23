-- Does the feedback help? Controlled comparisons for docs/learning.md.
--
-- A simulated student plays semester 1 with a habit (a planning mistake), then
-- the SAME second semester (same seed, so the same assignments, hidden effort
-- and daily event rolls) several times, changing only what they do with the
-- feedback. The difference between the arms is therefore the effect of the
-- feedback, not of an easier or harder semester. Nothing here is a claim about
-- people: simulated students apply advice perfectly.
local sim = require "story.sim"
local balance = require "tests.balance"
local evaluate = require "story.evaluate"
local timetable = require "story.timetable"

local M = {}

local function each_task(s, fn)
  for _, item in ipairs(s.plan.items) do if item.kind == "task" then fn(item) end end
end
local function scale(s, factor)
  each_task(s, function(item) sim.plan_set_estimate(s, item.key, item.estimate * factor) end)
end
local function strip(s)
  for i = #s.plan.slots, 1, -1 do
    if timetable.find(s.plan, s.plan.slots[i].item).kind == "buffer" then table.remove(s.plan.slots, i) end
  end
end
-- tops contingency up to `minutes`, after study on days before a deadline
local function reserve(s, minutes)
  local have = timetable.total_of_kind(s.plan, "buffer")
  for _, start in ipairs({ 990, 1020, 840, 1110 }) do
    for _, day in ipairs({ 5, 9, 11, 2, 4, 8, 10, 12, 3 }) do
      if have >= minutes then return end
      local len = math.min(60, minutes - have)
      if sim.plan_add_slot(s, "buffer", day, start, start + len) then have = have + len end
    end
  end
end

-- What a student does without any feedback.
M.HABITS = {
  { id = "keeps the first figures", plan = function(s) sim.plan_autoplan(s) end },
  { id = "guesses 30% low", plan = function(s) scale(s, 0.7); sim.plan_autoplan(s) end },
  { id = "guesses 50% high", plan = function(s) scale(s, 1.5); sim.plan_autoplan(s) end },
  { id = "never reserves contingency", plan = function(s) sim.plan_autoplan(s); strip(s) end },
  { id = "low and no contingency", plan = function(s) scale(s, 0.7); sim.plan_autoplan(s); strip(s) end },
}

local function wanted_reserve(old)
  for _, m in ipairs(old.result.metrics) do
    if m.id == "contingency" then
      local over = 0
      for _, r in ipairs(old.result.rows) do over = over + math.max(0, r.need - r.estimate) end
      return math.ceil(over / 15) * 15
    end
  end
end

-- What a student does with the feedback of the semester before. "copies last
-- figures" is the advice given before batch 4.7: use the last result as the next
-- estimate, and reserve the whole overrun as contingency on top.
M.ARMS = {
  { id = "repeats the habit", plan = function(s, old, habit) habit.plan(s) end },
  { id = "copies last figures", plan = function(s, old, habit)
    each_task(s, function(i) local p = s.previous.estimates[i.key]; if p then sim.plan_set_estimate(s, i.key, p.need) end end)
    sim.plan_autoplan(s); reserve(s, wanted_reserve(old))
  end },
  { id = "copies figures only", plan = function(s)
    each_task(s, function(i) local p = s.previous.estimates[i.key]; if p then sim.plan_set_estimate(s, i.key, p.need) end end)
    sim.plan_autoplan(s)
  end },
  { id = "range only", plan = function(s)
    each_task(s, function(i) sim.plan_set_estimate(s, i.key, evaluate.middle(i)) end)
    sim.plan_autoplan(s)
  end },
  -- what the game now says: the middle of the range, and the reserve it names
  { id = "follows the advice", plan = function(s)
    each_task(s, function(i) sim.plan_set_estimate(s, i.key, evaluate.middle(i)) end)
    sim.plan_autoplan(s); reserve(s, evaluate.fair_reserve(s.plan.items))
  end },
  { id = "knows the answers", plan = function(s) each_task(s, function(i) sim.plan_set_estimate(s, i.key, s.need[i.key]) end); sim.plan_autoplan(s) end },
}

function M.run_plan(s, behaviour)
  assert(sim.confirm_plan(s))
  return balance.run(s, behaviour)
end

function M.measure(s)
  local f = balance.facts(s)
  local e = s.result.estimation
  local need = 0
  for _, r in ipairs(s.result.rows) do need = need + r.need end
  local t = evaluate.totals(s)
  return { overall = f.overall, error = 100 * e.abs_error / math.max(1, need), missed = f.missed, late = f.tasks - f.on_time,
    adherence = f.score("adherence") or 0, est = f.score("estimation") or 0, cont = f.score("contingency") or 0,
    stress = f.peak_stress, unplanned = f.unplanned, used = f.buffer_used, planned = f.buffer_planned, displaced = t.displaced, free = t.free_used,
    under = e.under }
end
return M
