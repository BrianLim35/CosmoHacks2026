-- "What gives?": work that no longer fits its booked time makes the player
-- choose what gives way. The plan stays as locked, and cuts cost points.
local check = require "tests.check"
local sim = require "story.sim"
local gives = require "story.gives"
local profile = require "story.profile"

local suite = check.suite()
local function t(h) return h * 60 end

-- Essay (10 h of work, 6 h booked over two days) and a problem set with later
-- slots that could be handed over.
local function planned()
  local p = profile.default(); p.job, p.load = "none", "light"
  local s = assert(sim.new(p, 5, { exact_need = true, no_events = true, all_open = true }))
  sim.plan_clear(s)
  sim.plan_set_estimate(s, "essay", 600)
  sim.plan_set_estimate(s, "problem_set", 180)
  sim.plan_set_estimate(s, "group", 240)
  assert(sim.plan_add_slot(s, "essay", 1, t(14), t(17)))
  assert(sim.plan_add_slot(s, "essay", 4, t(14), t(17)))
  assert(sim.plan_add_slot(s, "group", 5, t(14), t(16)))
  assert(sim.plan_add_slot(s, "group", 6, t(14), t(16)))
  assert(sim.confirm_plan(s))
  sim.find_task(s, "problem_set").status = "done"
  sim.find_task(s, "problem_set").finished_day = 1
  return s
end

local function mornings(s, to)
  while s.day < to do
    if s.decision then assert(sim.decide(s, "keep")) end
    assert(sim.end_day(s, true))
  end
end

local function ids(info) local out = {}; for _, o in ipairs(info.options) do out[#out + 1] = o.id end return table.concat(out, " ") end

suite:test("it asks near the deadline, once, and keeping costs nothing", function()
  local s = planned()
  mornings(s, 3)
  check.equal(s.decision.kind, "gives")
  check.equal(s.decision.key, "essay")
  local info = sim.decision_info(s)
  check.equal(info.title, "What gives?")
  check.equal(ids(info), "drop lean extend keep", "a 2 h slot is too much to trim from 4 h")
  assert(sim.decide(s, "keep"))
  check.equal(s.exec.gave, nil)
  assert(sim.end_day(s, true))
  check.falsy(s.decision and s.decision.key == "essay", "asked once")
end)

suite:test("dropping a task hands its time over and leaves the plan as locked", function()
  local s = planned()
  mornings(s, 3)
  local slots = #s.baseline.slots
  assert(sim.decide(s, "drop"))
  check.equal(sim.find_task(s, "group").status, "dropped")
  check.equal(#s.baseline.slots, slots)
  local booked = {}
  for _, slot in ipairs(s.baseline.slots) do booked[slot.item] = (booked[slot.item] or 0) + 1 end
  check.equal(booked.group, 2, "what was planned is still on record")
  check.equal(sim.outlook(s, sim.find_task(s, "essay")).booked, 420, "3 h of its own and 4 h handed over")
  for _, row in ipairs(sim.todo(s).rows) do check.truthy(row.key ~= "group") end
  check.truthy(not sim.work(s, "group"))
end)

suite:test("booked time handed over is followed as the plan and counts as kept", function()
  local s = planned()
  mornings(s, 3)
  assert(sim.decide(s, "drop"))
  mornings(s, 5)
  if s.decision then assert(sim.decide(s, "keep")) end
  assert(sim.skip(s, true, t(14)))
  local v = sim.view(s)
  check.equal(v.action.id, "work"); check.equal(v.action.key, "essay")
  local before = sim.find_task(s, "essay").done
  assert(sim.work(s, "essay"))
  check.truthy(sim.find_task(s, "essay").done > before)
  assert(sim.end_day(s, true))
  check.truthy(s.exec.settled[5].kept > 0)
  check.equal(s.exec.settled[5].unplanned_work, 0)
end)

suite:test("a leaner version and an extension help, once, and count for less", function()
  local s = planned()
  mornings(s, 3)
  local essay = sim.find_task(s, "essay")
  local need = essay.need
  assert(sim.decide(s, "lean"))
  check.truthy(essay.need < need and essay.lean)
  check.equal(essay.need + essay.cut, need)
  check.equal(gives.credit(essay), gives.LEAN_CREDIT)

  s = planned()
  mornings(s, 3)
  essay = sim.find_task(s, "essay")
  local due = essay.due
  assert(sim.decide(s, "extend"))
  check.equal(essay.due, due + gives.EXTRA_DAYS)
  check.equal(gives.credit(essay), gives.EXTENDED_CREDIT)
  for _, o in ipairs(gives.info(s, "essay").options) do
    if o.id == "extend" then check.truthy(o.disabled) end
  end
  check.truthy(not gives.apply(s, "essay", "extend"))
end)

suite:test("the semester review says what was planned and what it cost", function()
  local s = planned()
  mornings(s, 3)
  assert(sim.decide(s, "drop"))
  while s.phase == "locked" do
    if s.decision then
      local info = sim.decision_info(s)
      assert(sim.decide(s, info.options[#info.options].id))
    else assert(sim.end_day(s, true)) end
  end
  local r = s.result
  check.equal(#r.gave, 1)
  check.contains(r.gave[1].text, "you had planned 4 h more on Group project slides, and dropped it")
  check.truthy(r.gave[1].points > 0)
  local found
  for _, m in ipairs(r.metrics) do
    if m.id == "completion" then
      for _, n in ipairs(m.notes) do if n:find("You dropped Group project slides", 1, true) then found = true end end
    end
  end
  check.truthy(found)
  for _, row in ipairs(r.rows) do if row.key == "group" then check.equal(row.gave, "dropped") end end
end)

suite:test("a waiting question and the choices survive a save, and damage is cleaned", function()
  local s = planned()
  mornings(s, 3)
  local back = sim.sanitize(s, {}, { story_archive = {} })
  check.equal(back.decision.kind, "gives")
  assert(sim.decide(back, "drop"))
  back.exec.swaps.nonsense = "no_such_task"
  back = sim.sanitize(back, {}, { story_archive = {} })
  check.equal(back.exec.swaps.nonsense, nil)
  check.equal(#back.exec.gave, 1)
end)

return suite:run()
