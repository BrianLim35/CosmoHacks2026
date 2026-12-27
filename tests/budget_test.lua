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
    if s.shape ~= "play" then check.equal(b.other, 0, "every commitment of the game has its place") end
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
  check.equal(t.have, 6 * 240 - 3 * 45)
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

suite:test("the stress forecast is what happens when everything goes to plan", function()
  for seed = 1, 24 do
    local s = planning(strategies.PEOPLE[seed % 8 + 1], seed * 7919)
    assert(sim.plan_autoplan(s))
    local forecast = sim.forecast(s)
    assert(sim.confirm_plan(s))
    require("tests.balance").run(s, "follow")
    for day = 1, s.days do
      check.truthy(math.abs(s.exec.settled[day].stress - forecast[day]) <= 0.051, "seed " .. seed .. " day " .. day)
    end
  end
end)

suite:test("cramming is forecast and warned of, and rest brings it down", function()
  local s = planning({ load = "light", job = "none" })
  for day = 2, 5 do
    for _, h in ipairs({ 13, 15, 17, 19 }) do assert(sim.plan_add_slot(s, "essay", day, h * 60, h * 60 + 120)) end
  end
  local peak, at = budget.peak(sim.forecast(s))
  check.truthy(peak > 6.5 and at == 5, "peak " .. peak .. " on day " .. at)
  check.truthy(ids(s).stress and ids(s).stress.text:find("by day 5", 1, true))
  assert(sim.plan_add_slot(s, "exercise", 3, 540, 600))
  check.truthy(budget.peak(sim.forecast(s)) < peak, "exercise lowers it")
end)

suite:test("guesses by part survive a save, damaged ones are dropped, and a locked plan stays as it is", function()
  local s = planning()
  for i = 1, 4 do assert(sim.plan_set_part(s, "essay", i, 60 * i)) end
  assert(sim.plan_compare(s, "essay"))
  local essay = timetable.find(assert(sim.sanitize(s, {})).plan, "essay")
  check.equal(essay.estimate, 600); check.equal(#essay.parts, 4); check.equal(essay.compared, true)
  check.falsy(sim.plan_set_part(s, "lecture", 1, 60)); check.falsy(sim.plan_set_part(s, "essay", 9, 60))
  essay.parts[2] = "x"
  check.equal(timetable.find(assert(sim.sanitize(s, {})).plan, "essay").parts, nil)
  sim.plan_autoplan(s); assert(sim.confirm_plan(s))
  check.falsy(sim.plan_set_part(s, "essay", 1, 60), "locked")
end)

return suite:run()
