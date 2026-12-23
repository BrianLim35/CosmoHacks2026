-- Seeded strategy comparisons (tests/balance.lua) on a few seeds: every kind
-- of student finishes a semester through the public API without errors, and
-- the scores order behaviours the way the game intends. The full report is
-- tests/run_balance.py.
local check = require "tests.check"
local balance = require "tests.balance"
local sim = require "story.sim"

local suite = check.suite()

local rows = balance.sweep(1, 6)
local by = {}
for _, r in ipairs(rows) do by[r.name] = r end
local function mean(name) return assert(by[name], name).mean end

suite:test("every strategy plays a full semester through the public API", function()
  check.equal(#rows, #balance.SCENARIOS)
  for _, r in ipairs(rows) do check.equal(r.n, 6, r.name) end
end)

suite:test("planning and doing the work beats every shortcut", function()
  local good = mean("careful plan, diligent")
  for _, name in ipairs({ "quick plan, only follows it", "grinds every free minute", "generous estimates, diligent",
    "empty plan, works unscheduled", "skips the hardest task", "plans, then does nothing", "empty plan, does nothing" }) do
    check.truthy(mean(name) < good - 5, name .. " (" .. mean(name) .. ") should trail a careful plan (" .. good .. ")")
  end
end)

suite:test("doing nothing is clearly failing, and planning without doing is not a pass", function()
  check.truthy(mean("empty plan, does nothing") < 15)
  check.truthy(mean("plans, then does nothing") < 40)
end)

suite:test("excessive study is not the best outcome", function()
  check.truthy(mean("grinds every free minute") < mean("quick plan, diligent"))
  -- work is handed out through the semester, so it cannot all be ground out in
  -- the first days: the strain is real but no longer always at the maximum
  check.truthy(by["grinds every free minute"].stress > by["quick plan, diligent"].stress * 2, "grinding is stressful")
end)

suite:test("contingency helps: reserving none is worse than the quick plan's", function()
  check.truthy(mean("no contingency, diligent") < mean("quick plan, diligent"))
end)

suite:test("where contingency sits matters: the same six hours help before deadlines, not after", function()
  check.truthy(mean("6 h contingency before deadlines") > mean("6 h contingency after deadlines") + 5)
end)

suite:test("following the feedback improves the same second semester, without hoarding time", function()
  local learning = require "tests.learning"
  local arms = {}
  for _, a in ipairs(learning.ARMS) do arms[a.id] = a end
  for _, habit in ipairs({ learning.HABITS[2], learning.HABITS[3], learning.HABITS[5] }) do
    local repeats, follows = 0, 0
    for seed = 1, 6 do
      local first = sim.new(balance.PROFILES.standard, seed * 13 + 7)
      habit.plan(first)
      learning.run_plan(first, "sensible")
      local function second(arm)
        local s = sim.next_semester(first)
        arm.plan(s, first, habit)
        return learning.measure(learning.run_plan(s, "sensible"))
      end
      repeats = repeats + second(arms["repeats the habit"]).overall
      local f = second(arms["follows the advice"])
      follows = follows + f.overall
      check.truthy(f.planned <= 240, "reserve stays modest: " .. f.planned)
    end
    check.truthy(follows / 6 >= repeats / 6 + 3, habit.id .. ": " .. follows / 6 .. " against " .. repeats / 6)
  end
end)

return suite:run()
