-- Semesters with a shape (story/shapes.lua, prototype).
local check = require "tests.check"
local sim = require "story.sim"
local shapes = require "story.shapes"
local timetable = require "story.timetable"
local strategies = require "tests.strategies"
local balance = require "tests.balance"

local suite = check.suite("shapes")

suite:test("the first semester has no shape, later ones never the same twice running", function()
  local seen = {}
  for seed = 1, 60 do
    check.equal(sim.new(strategies.PEOPLE[1], seed).shape, nil)
    local had, last, shapes_so_far = {}, nil, nil
    for semester = 2, 9 do
      local s = sim.new(strategies.PEOPLE[1], seed + semester, { semester = semester, previous = { shapes = shapes_so_far, lessons = {} } })
      check.truthy(s.shape ~= last, "twice running")
      if semester <= 5 then check.falsy(had[s.shape], "all four before any comes again"); check.truthy(s.shape ~= "mixed") end
      had[s.shape], last, shapes_so_far, seen[s.shape] = true, s.shape, s.shapes, true
    end
  end
  for _, s in ipairs(shapes.LIST) do check.truthy(seen[s.id], s.id) end
end)

suite:test("shapes ask for a comparable amount of work", function()
  for _, p in ipairs(strategies.PEOPLE) do
    local least, most = 1e9, 0
    for _, shape in ipairs(shapes.LIST) do
      local s = sim.new(p, 3, { semester = 2, shape = shape.id })
      local hours = 0
      for _, i in ipairs(s.plan.items) do if i.kind == "task" then hours = hours + (i.typical.lo + i.typical.hi) / 120 end end
      -- time in class or on stage tires half as much as study, as it does in the game
      for _, f in ipairs(s.plan.slots) do if f.fixed then hours = hours + (f.finish - f.start) / 120 end end
      least, most = math.min(least, hours), math.max(most, hours)
    end
    check.truthy(most / least < 1.3, string.format("%s: %.1f to %.1f h", p.load .. " " .. p.job, least, most))
  end
end)

suite:test("every commitment of a shape finds its place in every kind of life", function()
  for n, p in ipairs(strategies.PEOPLE) do
    for _, shape in ipairs(shapes.LIST) do
      for seed = 1, 12 do
        local s = sim.new(p, seed, { semester = 2, shape = shape.id })
        for _, f in ipairs(shape.fixed or {}) do
          if not f.loads or f.loads[p.load] then
            local got = 0
            for _, slot in ipairs(s.plan.slots) do if slot.item == f.key then got = got + 1 end end
            check.equal(got, #f.days, shape.id .. " " .. f.key .. " person " .. n .. " seed " .. seed)
          end
        end
        sim.plan_autoplan(s)
        for _, i in ipairs(s.plan.items) do
          if i.kind == "task" then check.truthy(timetable.scheduled(s.plan, i.key) >= i.estimate, shape.id .. ": no room for " .. i.key .. ", person " .. n) end
        end
      end
    end
  end
end)

suite:test("stories never name work that the semester does not have", function()
  local events = require "story.events"
  for _, shape in ipairs(shapes.LIST) do
    local s = sim.new(strategies.PEOPLE[2], 4, { semester = 2, shape = shape.id })
    sim.plan_autoplan(s)
    assert(sim.confirm_plan(s))
    for _, o in ipairs(events.get("ankle").options) do
      if o.move_due then check.truthy(sim.find_task(s, o.move_due.key), shape.id); check.falsy(sim.fill(s, o.label):find("the essay$") and not sim.find_task(s, "essay")) end
    end
  end
end)

suite:test("every shape can be played to the end and loaded again", function()
  for _, shape in ipairs(shapes.LIST) do
    for seed = 1, 8 do
      local s = sim.new(strategies.PEOPLE[seed], seed, { semester = 2, shape = shape.id })
      sim.plan_autoplan(s)
      assert(sim.confirm_plan(s))
      balance.run(s, seed % 2 == 0 and "follow" or "sensible")
      check.equal(s.phase, "finished")
      check.equal(assert(sim.sanitize(s, {}, { story_archive = {} })).shape, shape.id)
    end
  end
end)

return suite:run()
