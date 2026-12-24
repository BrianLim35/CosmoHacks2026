-- The experimental ways to offer a first timetable (story/quickplan.lua).
local check = require "tests.check"
local sim = require "story.sim"
local profile = require "story.profile"
local timetable = require "story.timetable"
local quickplan = require "story.quickplan"

local suite = check.suite("quickplan")
local function start(seed) return assert(sim.new(profile.default(), seed)) end
local function draft(mode, seed)
  local s = start(seed)
  assert(quickplan.draft(s.plan, s.days, sim.plan_capacity(s), mode))
  return s
end

suite:test("the released game keeps the plan it always had", function()
  check.equal(quickplan.mode(), "A")
  local a, b = draft("A", 4), start(4)
  sim.plan_autoplan(b)
  check.equal(#a.plan.slots, #b.plan.slots)
end)

suite:test("B and C book every hour of coursework and leave contingency open", function()
  for seed = 1, 10 do
    for _, mode in ipairs({ "B", "C" }) do
      local s = draft(mode, seed)
      check.equal(timetable.total_of_kind(s.plan, "buffer"), 0)
      for _, i in ipairs(s.plan.items) do if i.kind == "task" then check.equal(timetable.scheduled(s.plan, i.key), i.estimate) end end
      check.equal(quickplan.open_decisions(s.plan, s.days, sim.plan_capacity(s))[1].item, "buffer")
    end
  end
end)

suite:test("the questions of C stay until they are settled, whatever is booked by hand", function()
  local s = draft("C", 5)
  s.plan.draft = true
  local before = #sim.plan_open(s)
  check.truthy(before >= 1)
  assert(sim.plan_add_slot(s, "buffer", 2, 1200, 1230) or sim.plan_add_slot(s, "buffer", 2, 1080, 1110))
  local now = sim.plan_open(s)
  check.equal(#now, before)
  check.contains(now[1].text, "Contingency 30 min. Enough?")
  for day = 1, 13 do for start = 480, 1260, 60 do
    if timetable.total_of_kind(s.plan, "buffer") < 300 then sim.plan_add_slot(s, "buffer", day, start, start + 60) end end end
  for _, o in ipairs(sim.plan_open(s)) do check.truthy(o.item ~= "buffer" or not o.text:find("ontingency"), "settled") end
end)

suite:test("D books one piece of work and touches nothing else", function()
  local s = start(7)
  local before = #s.plan.slots
  sim.plan_place(s, "essay")
  local essay = timetable.find(s.plan, "essay")
  check.equal(timetable.scheduled(s.plan, "essay"), essay.estimate)
  local other = 0
  for _, slot in ipairs(s.plan.slots) do if slot.item ~= "essay" then other = other + 1 end end
  check.equal(other, before)
  check.equal(sim.plan_place(s, "essay"), 0, "nothing left to book")
end)

return suite:run()
