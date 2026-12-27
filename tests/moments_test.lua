-- Campus moments (story/moments.lua), the hopes they count towards, the
-- situations that remember earlier choices, and quiet days in one press.
local check = require "tests.check"
require("story.gives").ON = false -- these are about other things: tests/gives_test.lua
local sim = require "story.sim"
local moments = require "story.moments"
local events = require "story.events"
local profile = require "story.profile"
local clock = require "story.clock"
local locations = require "campus.locations"
local greetings = require "campus.greetings"
local text = require "ui.story_text"

local suite = check.suite()

local function t(h, m) return h * 60 + (m or 0) end

local function deep(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = deep(x) end
  return out
end

-- A locked semester on `day` at `minute` with nothing on the timetable.
local function free_day(day, minute, overrides)
  local p = profile.default()
  p.load, p.job = "light", "none"
  for k, v in pairs(overrides or {}) do p[k] = v end
  local s = assert(sim.new(p, 9, { exact_need = true, no_events = true, all_open = true }))
  assert(sim.confirm_plan(s))
  while s.day < day do assert(sim.end_day(s, true)) end
  s.minute = minute
  return s
end

suite:test("every moment is complete, reachable and belongs to a real place", function()
  for _, m in ipairs(moments.list) do
    check.truthy(locations.get(m.place), m.id .. " place")
    check.truthy(#m.label > 0 and #m.hint > 0 and #m.texts >= 1, m.id)
    check.truthy(m.to - m.from >= m.minutes, m.id .. " fits its opening hours")
    check.truthy(m.minutes % clock.STEP == 0, m.id)
    if m.after then check.truthy(moments.get(m.after), m.id .. " follows a real moment") end
    if m.needs then check.truthy(m.missing, m.id .. " says what is missing") end
  end
  local places = {}
  for _, m in ipairs(moments.list) do places[m.place] = true end
  for _, place in ipairs(locations.list) do check.truthy(places[place.id], place.name .. " has something of its own to do") end
end)

suite:test("a moment spends its time, is limited, and has opening hours", function()
  local s = free_day(2, t(18))
  check.falsy((sim.rest(s, "society", "library")), "only at its own place")
  local res = assert(sim.rest(s, "society", "student"))
  check.equal(s.minute, t(19, 30))
  check.contains(res.outcome, "Priya")
  check.contains(text.describe_last(s), "Priya")
  local ok, why = moments.available(s, moments.get("society"))
  check.equal(ok, false)
  check.contains(why, "day 4")
  s.minute = t(8)
  check.falsy((sim.rest(s, "cv", "career")), "closed before 09:00")
  s.day = 6
  s.minute = t(10)
  ok, why = moments.available(s, moments.get("cv"))
  check.contains(why, "Weekdays")
  for _, day in ipairs({ 4, 6, 9 }) do s.day, s.minute = day, t(18); sim.rest(s, "society", "student") end
  check.equal(moments.count(s, "society"), 3)
  check.equal(moments.available(s, moments.get("society")), nil, "used up")
end)

suite:test("career steps open one after another, from the next day", function()
  local s = free_day(1, t(10))
  s.minute = t(12)
  check.falsy((sim.rest(s, "mock", "career")))
  assert(sim.rest(s, "cv", "career"))
  local _, why = moments.available(s, moments.get("mock"))
  check.equal(why, "From tomorrow")
  assert(sim.end_day(s, true))
  s.minute = t(12)
  assert(sim.rest(s, "mock", "career"))
end)

suite:test("help needs work to talk about, saves a little, and never reveals the effort", function()
  local s = free_day(1, t(12))
  check.falsy((sim.rest(s, "feedback", "library")), "nothing to show yet")
  local essay = sim.find_task(s, "essay")
  essay.done = 120
  local before = essay.need
  local res = assert(sim.rest(s, "feedback", "library"))
  check.equal(essay.need, before - 45)
  check.falsy(res.outcome:find("%d"), "no number gives the hidden effort away: " .. res.outcome)
  -- almost finished: help cannot finish the work or go below what is done
  local set = sim.find_task(s, "problem_set")
  set.done, set.need = 170, 180
  assert(sim.rest(s, "office_hour", "lecture"))
  check.equal(set.need, 180)
end)

suite:test("polishing is for work finished before its deadline, once each", function()
  local s = free_day(2, t(10))
  s.minute = t(12)
  check.falsy((sim.rest(s, "polish", "library")))
  local set = sim.find_task(s, "problem_set")
  set.status, set.finished_day, set.done = "done", 2, set.need
  assert(sim.rest(s, "polish", "library"))
  check.truthy(set.polished)
  check.falsy((sim.rest(s, "polish", "library")), "nothing left to polish")
end)

suite:test("a surprise late in a moment does not undo it; an early one does", function()
  local s = free_day(4, t(18))
  sim.schedule_event_at(s, "dinner", t(19))
  assert(sim.rest(s, "society", "student"))
  check.truthy(s.decision, "the surprise arrived")
  check.equal(moments.count(s, "society"), 1)
  check.contains(text.describe_last(s), "Then something came up")
  s = free_day(4, t(18))
  sim.schedule_event_at(s, "dinner", t(18, 15))
  assert(sim.rest(s, "society", "student"))
  check.equal(moments.count(s, "society"), 0)
end)

suite:test("moments never change the plan's score directly", function()
  -- the same quiet semester with and without career steps scores the same
  local function finish(with)
    local s = free_day(1, t(12))
    for _ = 1, 14 do
      if s.phase ~= "locked" then break end
      if with and s.day <= 3 then s.minute = t(12); sim.rest(s, s.day == 1 and "cv" or "mock", "career") end
      assert(sim.end_day(s, true))
    end
    return s
  end
  local plain, busy = finish(false), finish(true)
  check.equal(moments.thread(busy, "career"), 2)
  check.truthy(math.abs(plain.result.overall - busy.result.overall) <= 1)
end)

suite:test("each hope is reachable, and counts what the player did", function()
  local s = free_day(1, t(12), { focus = "career" })
  check.contains(moments.hope_line(s), "career steps 0/3")
  s.exec.moments = { { id = "cv", day = 1 }, { id = "mock", day = 2 } }
  s.exec.events = { { id = "speaker", option = "go", day = 3, q = 1 } }
  check.truthy(moments.hope(s).reached)
  s = free_day(1, t(12), { focus = "balance" })
  s.exec.moments = { { id = "cook", day = 1 }, { id = "society", day = 2 }, { id = "coffee", day = 3 } }
  s.exec.rested = { 1, 1, 1, 1 }
  check.falsy(moments.hope(s).reached)
  s.exec.rested[5] = 1
  check.truthy(moments.hope(s).reached)
  s = free_day(1, t(12), { focus = "grades" })
  for _, task in ipairs(s.tasks) do task.status, task.finished_day = "done", task.due end
  s.exec.moments = { { id = "feedback", day = 1 } }
  check.falsy(moments.hope(s).reached)
  s.exec.moments[2] = { id = "polish", day = 2 }
  check.truthy(moments.hope(s).reached)
end)

suite:test("situations remember earlier choices", function()
  local s = free_day(8, t(12))
  local function can(id)
    return events.get(id).when(s.profile, s)
  end
  check.truthy(can("mei"), "Mei comes when you have seen no friends all week")
  s.exec.moments = { { id = "cook", day = 2 } }
  check.falsy(can("mei"))
  check.falsy(can("chris_returns"))
  s.exec.events[1] = { id = "teammate", option = "help", day = 6, q = 0.9 }
  check.truthy(can("chris_returns"))
  check.falsy(can("interview"))
  s.tasks[#s.tasks + 1] = { key = "internship", status = "done", unplanned = true, finished_day = 7, due = 9 }
  check.truthy(can("interview"))
  sim.schedule_event_at(s, "chris_returns", s.minute)
  sim.skip(s, true)
  local info = sim.decision_info(s)
  check.equal(#info.options, 3)
  local before = moments.thread(s, "friends")
  assert(sim.decide(s, "dinner"))
  check.equal(moments.thread(s, "friends"), before + 1)
end)

suite:test("with everything handed in, the rest of term takes a few presses", function()
  local s = free_day(9, t(7))
  check.falsy(sim.all_work_done(s))
  local res = sim.follow(s, true)
  check.equal(s.day, 9, "open work: it stops at the end of the day as usual")
  for _, task in ipairs(s.tasks) do task.status, task.finished_day = "done", 8 end
  local presses, missed = 0, s.stats.missed
  while s.phase == "locked" and presses < 10 do
    presses = presses + 1
    res = sim.follow(s, true) or assert(sim.end_day(s, true))
    check.truthy(res)
  end
  check.equal(s.phase, "finished")
  check.truthy(presses <= 2, "took " .. presses)
  check.equal(s.stats.missed, missed)
  check.equal(#s.exec.settled, 14, "every day was lived and settled")
end)

suite:test("quiet days still stop at the weekly review and at a surprise", function()
  local s = free_day(5, t(7))
  for _, task in ipairs(s.tasks) do task.status, task.finished_day = "done", 4 end
  local res = assert(sim.follow(s, true))
  check.equal(s.day, 8)
  check.contains(table.concat(res.notes or {}, " "), "review")
  sim.schedule_event_at(s, "dinner", t(19))
  assert(sim.follow(s, true))
  check.truthy(s.decision, "stopped for the invitation")
  check.equal(s.day, 8)
end)

suite:test("moments survive a save, and a damaged list is cleaned", function()
  local s = free_day(2, t(18))
  assert(sim.rest(s, "cook", "home"))
  local raw = deep(s)
  raw.exec.moments[2] = "junk"
  raw.exec.moments[3] = { id = "nope", day = 1 }
  local back = assert(sim.sanitize(raw, {}, { story_archive = {} }))
  check.equal(#back.exec.moments, 1)
  raw = deep(s)
  raw.exec.moments = nil -- a semester saved before moments existed
  back = assert(sim.sanitize(raw, {}, { story_archive = {} }))
  check.equal(#back.exec.moments, 0)
  check.truthy(moments.hope_line(back))
end)

suite:test("residents react to the semester and always have something to say", function()
  local s = free_day(4, t(12))
  for _, place in ipairs(locations.list) do
    check.truthy(#greetings.line(place, nil) > 0)
    check.truthy(#greetings.line(place, s) > 0, place.id)
  end
  check.contains(greetings.line(locations.get("library"), s), "due on day 6")
  s.exec.events = { { id = "extra_shift", option = "accept", day = 3, q = 0.5 } }
  check.contains(greetings.line(locations.get("work"), s), "covering")
end)

suite:test("a finished semester always has something worth remembering when work was done", function()
  local s = free_day(1, t(12))
  for _, task in ipairs(s.tasks) do task.status, task.finished_day, task.done = "done", task.due, task.need end
  check.truthy(#moments.highlights(s) >= 2)
  check.truthy(#moments.highlights(s) <= 5)
end)

suite:test("every situation really happens in some semester", function()
  local seen = {}
  local focuses, jobs = { "grades", "career", "balance" }, { "none", "weekend", "weekday" }
  for seed = 1, 240 do
    local p = profile.default()
    p.focus, p.job, p.load = focuses[seed % 3 + 1], jobs[math.floor(seed / 3) % 3 + 1], seed % 2 == 0 and "heavy" or "standard"
    p.commute = seed % 4 == 0 and "long" or p.commute
    p.care = seed % 5 == 0 and "some" or "none"
    local s = assert(sim.new(p, seed * 131, { semester = seed % 7 == 0 and 2 or 1 }))
    sim.plan_autoplan(s)
    assert(sim.confirm_plan(s))
    for _ = 1, 400 do
      if s.phase ~= "locked" then break end
      if s.decision then
        for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then assert(sim.decide(s, o.id)); break end end
      else
        local extra
        for _, t in ipairs(sim.open_tasks(s)) do if t.unplanned then extra = t end end
        local view = sim.view(s)
        if extra and s.minute < 1260 and (view.action.id == "skip" or view.action.id == "sleep") then assert(sim.work(s, extra.key))
        elseif not sim.follow(s) then assert(sim.end_day(s, true)) end
      end
    end
    for _, e in ipairs(s.exec.events) do seen[e.id] = true end
  end
  for _, e in ipairs(events.list) do check.truthy(seen[e.id], e.id .. " never happened in 240 semesters") end
end)

suite:test("residents do not say the same thing all day, or all week", function()
  local s = free_day(4, t(12))
  for _, task in ipairs(s.tasks) do task.due = 14 end -- nothing pressing
  for _, place in ipairs(locations.list) do
    local heard, n = {}, 0
    for day = 4, 9 do
      s.day = day
      for _, at in ipairs({ t(12), t(16) }) do
        s.minute = at
        local line = greetings.line(place, s)
        if not heard[line] then heard[line], n = true, n + 1 end
      end
    end
    check.truthy(n >= 2, place.id .. " said " .. n)
  end
end)

suite:test("some evenings are on fixed weekdays, so a career takes longer than two days", function()
  local s = free_day(2, t(10))
  assert(sim.rest(s, "cv", "career"))
  local evening = moments.get("employers")
  s.day, s.minute = 3, t(17)
  local ok, why = moments.available(s, evening)
  check.falsy(ok)
  check.contains(why, "Thursdays")
  s.day = 4
  check.truthy(moments.available(s, evening))
end)

return suite:run()
