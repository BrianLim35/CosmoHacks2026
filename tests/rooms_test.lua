-- The insides of the buildings, and what is outstanding.
local check = require "tests.check"
require("story.gives").ON = false -- these are about other things: tests/gives_test.lua
local suite = check.suite()
local rooms = require "campus.rooms"
local locations = require "campus.locations"
local sim = require "story.sim"
local profile = require "story.profile"
local function t(h, m) return h * 60 + (m or 0) end

suite:test("every building has an inside, with the player somewhere in it for whatever they do", function()
  for _, place in ipairs(locations.list) do
    check.truthy(rooms.has(place.id), place.id)
    for _, night in ipairs({ false, true }) do
      local b = rooms.build(place.id, night)
      check.truthy(b.count > 2000 and b.count < 60000, place.id .. " " .. b.count)
      for i = 1, b.count * 3, 3 do
        local x, y, z = b.positions[i], b.positions[i + 1], b.positions[i + 2]
        check.truthy(x > -7 and x < 7 and y > -0.6 and y < 5 and z > -4.4 and z < 4.6, place.id .. " reaches out of its room")
      end
    end
    for _, kind in ipairs({ "in", "attend", "work", "rest" }) do
      local s = rooms.spot(place.id, kind)
      check.truthy(math.abs(s.x) < rooms.W / 2 and math.abs(s.z) < rooms.D / 2, place.id .. " " .. kind)
      check.truthy(#rooms.line(place.id, kind, 5) > 5)
      check.truthy(#rooms.line(place.id, kind, 0) < 66, "one line on the card")
    end
    for _, m in ipairs(require("story.moments").list) do
      if m.place == place.id then check.truthy(#rooms.line(m.place, "rest", 0, m.id) < 66 and rooms.line(m.place, "rest", 0, m.id) ~= rooms.line(m.place, "rest", 0), m.id .. " has a line of its own") end
    end
  end
end)

local function planned()
  local p = profile.default(); p.job, p.load = "none", "light"
  local s = assert(sim.new(p, 5, { exact_need = true, no_events = true, all_open = true }))
  sim.plan_clear(s)
  sim.plan_set_estimate(s, "essay", 720)
  assert(sim.plan_add_slot(s, "essay", 1, t(14), t(20)))
  assert(sim.plan_add_slot(s, "essay", 2, t(14), t(20)))
  s.need.essay = 720
  assert(sim.confirm_plan(s))
  return s
end
local function essay(s) for _, r in ipairs(sim.todo(s).rows) do if r.key == "essay" then return r end end end

suite:test("six hours planned and two done: four carry over, and pile up", function()
  local s = planned()
  check.equal(sim.todo(s).carried, 0)
  check.equal(essay(s).today, 360)
  sim.find_task(s, "essay").done = 120
  local res = assert(sim.end_day(s, true))
  check.equal(essay(s).carried, 240); check.equal(essay(s).today, 360)
  check.contains(table.concat(res.notes, ". "), "4 h of work carried over")
  assert(sim.end_day(s, true))
  check.equal(essay(s).carried, 600, "nothing done on the second day either")
  sim.find_task(s, "essay").done = 600
  check.equal(essay(s).carried, 120, "it goes down as the work is done")
  check.equal(s.exec.settled[2].carried, 600)
  sim.find_task(s, "essay").status = "done"
  check.equal(essay(s), nil)
end)

suite:test("work that turned up and work that is late are outstanding whole, and a finished guess is not", function()
  local s = planned()
  s.tasks[#s.tasks + 1] = { id = 99, key = "form", title = "Housing form", place = "home", need = 45, done = 0, due = 3, status = "open", estimate = 45, unplanned = true }
  local new
  for _, r in ipairs(sim.todo(s).rows) do if r.key == "form" then new = r end end
  check.equal(new.carried, 45); check.truthy(new.new)
  s.minute = t(21)
  sim.find_task(s, "essay").done = 780
  check.equal(essay(s).carried, 0)
end)

suite:test("early at the lecture hall: go in, wait, and the clock is at the end of the lecture", function()
  local p = profile.default(); p.job = "none"
  local s = assert(sim.new(p, 5, { exact_need = true, no_events = true }))
  sim.plan_clear(s)
  assert(sim.confirm_plan(s))
  local w = sim.waiting_for(s, "lecture")
  check.truthy(w and w.start > s.minute, "the first thing on day 1 is a class")
  check.equal(sim.waiting_for(s, "library"), nil)
  check.equal(sim.attend_next(s, "library"), nil)
  local res = assert(sim.attend_next(s, "lecture"))
  check.equal(res.reason, "scheduled_end"); check.equal(s.minute, w.finish); check.equal(res.waited, w.start - t(7))
end)

suite:test("study booked before the class comes first: no waiting past it", function()
  local p = profile.default(); p.job = "none"
  local s = assert(sim.new(p, 5, { exact_need = true, no_events = true, all_open = true }))
  sim.plan_clear(s)
  assert(sim.plan_add_slot(s, "essay", 1, t(8), t(9)))
  assert(sim.confirm_plan(s))
  check.equal(sim.waiting_for(s, "lecture"), nil)
end)

return suite:run()
