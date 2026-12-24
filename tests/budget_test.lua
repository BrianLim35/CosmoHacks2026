-- The time budget: every waking minute counted once, the tightest stretch, and
-- what is said before a plan is locked.
local check = require "tests.check"
local suite = check.suite()
local sim = require "story.sim"
local budget = require "story.budget"
local profile = require "story.profile"
local timetable = require "story.timetable"
local clock = require "story.clock"
local strategies = require "tests.strategies"

local function planning(p, seed, semester)
  local prof = profile.default()
  for k, v in pairs(p or {}) do prof[k] = v end
  return assert(sim.new(prof, seed or 7, { exact_need = true, no_events = true, semester = semester }))
end
local function ids(s) local out = {}; for _, w in ipairs((select(2, sim.plan_warnings(s)))) do out[#out + 1] = w.id; out[w.id] = w end return out end

suite:test("every waking minute belongs to exactly one part", function()
  for seed = 1, 40 do
    local s = assert(sim.new(strategies.PEOPLE[seed % 8 + 1], seed * 71, { semester = seed % 3 + 1 }))
    sim.plan_autoplan(s)
    sim.plan_add_slot(s, "exercise", 13, 360, 480) -- an hour of it before seven
    local b, sum, slots, early = budget.of(s.plan, s.days), 0, 0, 0
    for _, p in ipairs(budget.PARTS) do sum = sum + b[p.id] end
    for _, x in ipairs(s.plan.slots) do slots, early = slots + x.finish - x.start, early + math.max(0, clock.WAKE - x.start) end
    check.equal(sum, slots)
    check.equal(b.open + sum, b.awake)
    check.equal(b.awake, 14 * 17 * 60 + early)
    check.equal(b.fixed, b.class + b.travel + b.job + b.family + b.other)
    local own = 0 -- rehearsals and the show are a commitment of their own kind
    for _, x in ipairs(s.plan.slots) do if x.item == "rehearsal" or x.item == "show" then own = own + x.finish - x.start end end
    check.equal(b.other, own, "every commitment of the game has its place")
  end
end)

suite:test("circumstances show what they cost before anything is planned", function()
  local free, full = sim.sizes(profile.default()), nil
  local p = profile.default(); p.name, p.load, p.job, p.commute, p.care = "", "heavy", "weekday", "long", "some"
  full = sim.sizes(p)
  check.equal(free.budget.job, 960)
  check.equal(full.budget.travel, 8 * 150)
  check.equal(full.budget.family, 450)
  check.truthy(full.steady < free.steady and full.work > free.work)
  check.equal(free.steady, 14 * sim.LOAD_FREE - free.budget.fixed / 2)
end)

suite:test("the tightest stretch counts only work that must be done inside it", function()
  local s = planning({ job = "none" })
  for _, item in ipairs(s.plan.items) do if item.kind == "task" then sim.plan_set_estimate(s, item.key, 60) end end
  sim.plan_set_estimate(s, "lab", 1200) -- days 5 to 10
  local t = budget.tightest(s.plan, sim.LOAD_FREE)
  check.equal(t.from, 5); check.equal(t.to, 10); check.equal(t.need, 1200); check.equal(#t.tasks, 1)
  check.equal(t.have, 6 * 240 - 3 * 45 - 30, "three lectures and the team meeting")
  local text, how = budget.sentence(s.plan, sim.LOAD_FREE)
  check.equal(how, "close")
  check.contains(text, "days 5 to 10")
  sim.plan_set_estimate(s, "group", 1200)
  text, how = budget.sentence(s.plan, sim.LOAD_FREE)
  check.equal(how, "over")
  check.truthy(ids(s).tight)
end)

suite:test("warnings: misplaced contingency, days without rest, and the most costly first", function()
  local s = planning({ job = "none" })
  sim.plan_autoplan(s)
  for i = #s.plan.slots, 1, -1 do if timetable.find(s.plan, s.plan.slots[i].item).kind == "buffer" or s.plan.slots[i].item == "free" then table.remove(s.plan.slots, i) end end
  assert(sim.plan_add_slot(s, "buffer", 14, 600, 840))
  local w = ids(s)
  check.truthy(w.placement); check.truthy(w.reserve == nil or w.reserve.weight < w.placement.weight)
  check.falsy(w.rest, "the plan has light days")
  for day = 1, 6 do sim.plan_add_slot(s, "essay", day, 1080, 1200) end
  w = ids(s)
  check.truthy(w.rest); check.equal(w.rest.days[1], 1)
  for day = 1, 6 do assert(sim.plan_add_slot(s, "free", day, 1260, 1320)) end
  check.falsy(ids(s).rest, "an hour of free time kept is a rest")
  local list = select(2, sim.plan_warnings(s))
  for i = 2, #list do check.truthy(list[i - 1].weight >= list[i].weight) end
end)

suite:test("a sensible plan is not nagged", function()
  local most = 0
  for seed = 1, 60 do
    local s = assert(sim.new(strategies.PEOPLE[seed % 8 + 1], seed * 7919, { semester = seed % 3 + 1 }))
    strategies.fair(s)
    most = math.max(most, #sim.plan_warnings(s))
  end
  check.truthy(most <= 1, "warnings " .. most)
end)

return suite:run()
