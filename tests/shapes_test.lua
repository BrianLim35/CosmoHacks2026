-- Later semesters each have a shape, and exams end in a graded sitting.
local check = require "tests.check"
local sim = require "story.sim"
local shapes = require "story.shapes"
local parts = require "story.parts"
local profile = require "story.profile"

local suite = check.suite()

local function new(load, opts)
  local p = profile.default(); p.load, p.job = load or "standard", "none"
  return assert(sim.new(p, 11, opts))
end
local function sittings(s)
  local n = 0
  for _, slot in ipairs(s.plan.slots) do if slot.item:find("^exam_hall_") then n = n + 1 end end
  return n
end

suite:test("every shape builds for every course load, with a sitting for each exam", function()
  for _, shape in ipairs(shapes.LIST) do
    for _, load in ipairs({ "light", "standard", "heavy" }) do
      local s = new(load, { semester = 2, shape = shape.id })
      local exams = 0
      for _, item in ipairs(s.plan.items) do
        if item.kind == "task" then
          check.truthy(parts.OF[item.title], item.title .. " has parts")
          if item.exam then exams = exams + 1 end
        end
      end
      check.equal(sittings(s), exams, shape.id .. " " .. load)
    end
  end
end)

suite:test("a shape is not repeated until the others have been had", function()
  local seen, had = {}, {}
  for i = 1, #shapes.LIST - 1 do
    local id = shapes.choose(function() return 1 end, seen).id
    check.falsy(had[id]); had[id], seen = true, shapes.remember(seen, id)
  end
end)

suite:test("the first semester has a midterm, graded on the revision done before it", function()
  local function sit(share)
    local s = new("standard", { no_events = true })
    local need = s.need.exam1
    sim.plan_clear(s)
    assert(sim.confirm_plan(s))
    local t = sim.find_task(s, "exam1")
    local left, guard = math.floor(need * share / 15 + 0.5) * 15, 0
    while s.phase == "locked" do
      guard = guard + 1
      assert(guard < 2000, "the semester does not end: day " .. s.day .. " minute " .. s.minute .. " " .. tostring(s.decision and s.decision.kind) .. " " .. tostring(sim.view(s).action and sim.view(s).action.id))
      if s.decision then
        local info = sim.decision_info(s)
        assert(sim.decide(s, info.options[info.kind == "event" and #info.options or info.kind == "gives" and #info.options or 1].id))
      else
        local v = sim.view(s).action
        local worked = false
        if v.id == "attend" then assert(sim.attend(s)); worked = true
        elseif s.day >= 6 and s.day < 12 and left > 0 and s.minute < 1200 and t.status ~= "done" then
          local before = t.done
          worked = sim.work(s, "exam1") ~= nil and (t.done > before or s.decision ~= nil)
          left = left - (t.done - before)
        end
        if not worked and v.id == "skip" then assert(sim.skip(s, true))
        elseif not worked then assert(sim.end_day(s, true)) end
      end
    end
    local e = s.result.exams[1]
    return e, sim.find_task(s, "exam1")
  end
  local good, done = sit(1.5)
  check.equal(good.title, "Midterm exam")
  check.equal(good.grade, "A", good.text)
  check.equal(done.status, "done")
  local none, left = sit(0)
  check.equal(none.grade, "F", none.text)
  check.equal(left.status, "dropped", "revision means nothing after the exam")
  check.truthy(left.sat)
end)

return suite:run()
