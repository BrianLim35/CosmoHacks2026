-- Big assignments in steps (story/steps.lua, prototype).
local check = require "tests.check"
local sim = require "story.sim"
local steps = require "story.steps"
local timetable = require "story.timetable"
local profile = require "story.profile"
local balance = require "tests.balance"
local words = require "ui.story_text"

local suite = check.suite("steps")
sim.SHAPES = false -- every semester here has the group project

local function fresh(seed, opts)
  opts = opts or {}
  opts.no_events = opts.no_events ~= false
  local s = assert(sim.new(profile.default(), seed or 5, opts))
  return s
end
local function locked(seed, opts)
  local s = fresh(seed, opts)
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  return s
end

suite:test("a guess for the whole and guesses for the steps always agree", function()
  local s = fresh()
  local item = timetable.find(s.plan, "essay")
  local function sum() local n = 0; for _, x in ipairs(item.steps) do n = n + x.estimate; check.equal(x.estimate % 15, 0) end return n end
  for _, m in ipairs({ 15, 45, 60, 300, 615, 1200, 5000 }) do
    assert(sim.plan_set_estimate(s, "essay", m))
    check.equal(sum(), item.estimate)
  end
  assert(sim.plan_set_estimate(s, "essay", 360))
  assert(sim.plan_set_step(s, "essay", 1, 240))
  check.equal(item.steps[1].estimate, 240)
  check.equal(sum(), item.estimate)
  check.falsy(sim.plan_set_step(s, "problem_set", 1, 60), "small work has no steps")
end)

suite:test("the real steps add up to the real effort and do not change it", function()
  for seed = 1, 30 do
    local s = fresh(seed)
    sim.STEPS = false
    local plain = fresh(seed)
    sim.STEPS = true
    for key, need in pairs(plain.need) do check.equal(s.need[key], need) end
    for key, list in pairs(s.step_need) do
      local n = 0
      for _, v in ipairs(list) do n = n + v; check.truthy(v >= 15) end
      check.equal(n, s.need[key])
    end
  end
end)

suite:test("revising waits for the morning after the draft, and the day goes on without it", function()
  local s = locked(5)
  local t = sim.find_task(s, "essay")
  t.done, t.past_estimate = steps.finish_of(t, 2) - 30, true
  steps.reach(s, t)
  s.minute = 480
  local res = assert(sim.work(s, "essay"))
  check.equal(res.reason, "step")
  check.equal(s.minute, 510)
  check.contains(words.describe_last(s), "Essay draft, step 2 (Write) done after")
  check.contains(words.describe_last(s), "tomorrow morning")
  local again, why = sim.work(s, "essay")
  check.falsy(again)
  check.contains(why, "tomorrow morning")
  for _, o in ipairs(sim.open_tasks(s)) do check.truthy(o.key ~= "essay") end
  for _, a in ipairs(sim.ahead_today(s)) do check.truthy(a.title ~= t.title) end
  s.day = s.day + 1
  check.equal(steps.waiting(s, t), nil)
  assert(sim.work(s, "essay"))
end)

suite:test("a team meeting is known before the lock and fits between hand-out and due day", function()
  for seed = 1, 60 do
    for semester = 1, 3 do
      local people = require("tests.strategies").PEOPLE
      local s = assert(sim.new(people[seed % #people + 1], seed, { semester = semester }))
      local m, item = steps.meeting(s.plan), timetable.find(s.plan, "group")
      check.truthy(m, "seed " .. seed)
      check.truthy(m.day >= item.opens + 2 and m.day <= item.due - 2, "day " .. m.day)
    end
  end
end)

suite:test("coming to the meeting unprepared costs what was said, and is no guessing mistake", function()
  for _, ready in ipairs({ true, false }) do
    local s = locked(7)
    local t, m = sim.find_task(s, "group"), steps.meeting(s.baseline)
    local need = t.need
    s.day, s.minute = m.day, m.start
    t.done = ready and steps.finish_of(t, 1) or 30
    steps.reach(s, t)
    check.equal(steps.waiting(s, t) ~= nil, ready, "only the second step waits")
    local res = assert(sim.attend(s))
    check.contains(res.outcome, ready and "ready, so the pieces fit" or "not ready")
    check.equal(t.need, need + (ready and 0 or 45))
    check.equal(t.need - (t.unprepared or 0), need)
    check.equal(t.helped, nil)
    check.equal(steps.waiting(s, t), nil)
  end
end)

suite:test("a missed meeting counts as soon as it is over, and a late minute is not attendance", function()
  local s = locked(7)
  local t, m = sim.find_task(s, "group"), steps.meeting(s.baseline)
  t.done = steps.finish_of(t, 1); steps.reach(s, t)
  s.day, s.minute = m.day, m.finish - 15
  check.contains(assert(sim.attend(s)).outcome, "met without you")
  check.equal(t.met, "absent")
  s = locked(7)
  t = sim.find_task(s, "group")
  t.done = steps.finish_of(t, 1); steps.reach(s, t)
  s.day, s.minute = m.day, m.finish
  check.equal(steps.waiting(s, t), nil, "nothing to wait for any more")
  t.need = t.need + 600 -- so that it is still open afterwards
  assert(sim.work(s, "group"))
  check.equal(t.unprepared, 45)
  check.contains(steps.regret(t), "met without you")
end)

suite:test("broken steps in a save are left out", function()
  local s = fresh(5)
  s.step_need = { essay = { 60 }, group = "x" }
  s = assert(sim.sanitize(s, {}, { story_archive = {} }))
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  balance.run(s, "follow")
  s = locked(5)
  sim.find_task(s, "essay").steps[1].day = "x"
  s = assert(sim.sanitize(s, {}, { story_archive = {} }))
  balance.run(s, "follow")
end)

suite:test("booked hours that fall into a wait are named, in the week and in the lessons", function()
  local s = fresh(5, { exact_need = true })
  sim.plan_autoplan(s)
  for i = #s.plan.slots, 1, -1 do if s.plan.slots[i].item == "essay" then table.remove(s.plan.slots, i) end end
  for _, x in ipairs(s.plan.slots) do if x.day == 2 and not x.fixed then x.day = 14 end end
  assert(sim.plan_add_slot(s, "essay", 2, 420, 1140) or sim.plan_add_slot(s, "essay", 2, 780, 1140))
  assert(sim.confirm_plan(s))
  local t = sim.find_task(s, "essay")
  t.done = steps.finish_of(t, 2)
  s.day, s.minute = 2, 1020
  steps.reach(s, t)
  local waste, wait = steps.waste(s, t)
  check.equal(waste, 120)
  check.equal(wait, "comments")
  check.equal(steps.waste(s, t, 3, 14), 0)
  balance.run(s, "follow")
  local all = table.concat(s.result.lessons, " ")
  check.contains(all, "2 h you had booked fell into the wait for the comments on your draft")
end)

suite:test("the plan is checked against the waiting, by the player's own guesses", function()
  local s = fresh()
  sim.plan_autoplan(s)
  local function says(part) for _, w in ipairs(sim.plan_warnings(s)) do if w:find(part, 1, true) then return true end end end
  check.falsy(says("have to wait for the comments"), "quick plan leaves the night between")
  check.falsy(says("before the team meets"))
  timetable.clear_flexible(s.plan)
  assert(sim.plan_add_slot(s, "essay", 4, 780, 1140))
  check.truthy(says("have to wait for the comments"))
  check.truthy(says("nothing booked before the team meets"))
end)

suite:test("semesters with steps can be played to the end every way, saved and loaded", function()
  for _, how in ipairs({ "follow", "diligent", "eager", "skipper", "yes" }) do
    for seed = 1, 6 do
      local s = assert(sim.new(profile.default(), seed, { semester = seed % 3 + 1 }))
      sim.plan_autoplan(s)
      assert(sim.confirm_plan(s))
      balance.run(s, how)
      check.equal(s.phase, "finished")
      check.truthy(sim.sanitize(s, {}, { story_archive = {} }), "loads")
      for _, t in ipairs(s.tasks) do
        if t.steps and t.status == "done" then for _, x in ipairs(t.steps) do check.truthy(x.day, how .. " " .. x.title) end end
      end
    end
  end
end)

return suite:run()
