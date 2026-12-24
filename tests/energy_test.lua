-- EXPERIMENT: energy. Work uses it, rest and sleep give it back.
local check = require "tests.check"
local suite = check.suite()
local sim = require "story.sim"
local profile = require "story.profile"
local function fresh()
  local p = profile.default(); p.job, p.load = "none", "light"
  local s = assert(sim.new(p, 5, { exact_need = true, no_events = true, all_open = true }))
  sim.plan_clear(s)
  assert(sim.confirm_plan(s))
  return s
end

suite:test("an hour of study costs energy and a break gives some back", function()
  local s = fresh()
  local before = sim.energy(s)
  assert(sim.rest(s, "breather"))
  check.truthy(sim.energy(s) > before, "a break")
  s.energy = 3000
  check.equal(sim.energy(s), 50)
end)

suite:test("low energy slows work by the same step as any other tiredness", function()
  local s = fresh()
  check.equal((sim.pace(s)), 100)
  s.energy = sim.ENERGY.low
  local pace, why = sim.pace(s)
  check.equal(pace, 100 - sim.TIRED); check.equal(why[1], "drained")
end)

suite:test("a night restores most of it, a late night less, and never past full", function()
  local s = fresh()
  s.energy = 0; s.minute = 1440
  assert(sim.end_day(s, true))
  local slept = s.energy
  check.equal(slept, sim.ENERGY.night)
  s.energy = 0; s.minute = 1440; s.late_today = true
  assert(sim.end_day(s, true))
  check.equal(s.energy, sim.ENERGY.late_night)
  s.energy = sim.ENERGY.full
  assert(sim.end_day(s, true))
  check.equal(s.energy, sim.ENERGY.full)
end)

return suite:run()
