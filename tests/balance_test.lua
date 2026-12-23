-- Seeded strategy comparisons (tests/balance.lua) on a few seeds: every kind
-- of student finishes a semester through the public API without errors, and
-- the scores order behaviours the way the game intends. The full report is
-- tests/run_balance.py.
local check = require "tests.check"
local balance = require "tests.balance"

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

return suite:run()
