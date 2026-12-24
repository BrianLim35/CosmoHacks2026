-- The prototype aspirations (story/aspirations.lua): they compete for hours,
-- follow only from visible choices, and never enter the planning score.
local check = require "tests.check"
local sim = require "story.sim"
local timetable = require "story.timetable"
local profile = require "story.profile"
local aspirations = require "story.aspirations"
local moments = require "story.moments"
local balance = require "tests.balance"
local strategies = require "tests.strategies"

local suite = check.suite("aspirations")
local IDS = { "grades", "career", "build", "balance" }

local function start(id, seed, changes)
  local p = profile.default()
  p.focus = id
  for k, v in pairs(changes or {}) do p[k] = v end
  return assert(sim.new(p, seed))
end

local function play(id, seed, hope, minutes, behaviour, changes, seek)
  local s = start(id, seed, changes)
  strategies.fair(s)
  if minutes then strategies.book_hope(s, minutes) end
  assert(sim.confirm_plan(s))
  return balance.run(s, behaviour or "sensible", hope, seek)
end

suite:test("dates are known while planning, fit the fortnight and avoid commitments", function()
  for _, id in ipairs(IDS) do
    for seed = 1, 60 do
      for _, job in ipairs({ "none", "weekend", "weekday" }) do
        local s = start(id, seed, { job = job, care = seed % 2 == 0 and "some" or "none", commute = seed % 3 == 0 and "long" or "campus" })
        local h = s.hope
        check.truthy(h.open >= 2 and h.open < h.mid and h.mid < h.final and h.final <= s.days, id .. " " .. seed)
        for _, slot in ipairs(s.plan.slots) do
          if slot.fixed and slot.day == h.final and id ~= "career" then
            check.truthy(slot.start >= h.at + h.len or slot.finish <= h.at, id .. " final evening is free, seed " .. seed)
          end
        end
        check.truthy(#aspirations.preview(s).lines > 0)
      end
    end
  end
end)

suite:test("every aspiration can end in more than one way, and booking hours helps", function()
  for _, id in ipairs(IDS) do
    local got = {}
    for seed = 1, 24 do
      for _, way in ipairs({ { "big", 360 }, { "big" }, { "small", 180 }, { "small" } }) do
        local s = play(id, seed, way[1], way[2], "sensible", nil, "half")
        check.equal(s.phase, "finished")
        local out = s.hope.out or "none"
        got[out] = (got[out] or 0) + 1
        local r = aspirations.reflect(s)
        check.truthy(r and #r.lines == 2, id .. " has a reflection")
      end
    end
    for seed = 1, 6 do
      local out = play(id, seed, "big", nil, "follow", nil, "never").hope.out
      check.equal(out, "try", id .. " with no time given to it")
      got[out] = (got[out] or 0) + 1
    end
    check.truthy((got.top or 0) > 0 and ((got.good or 0) + (got.try or 0)) > 0, id .. " ends in different ways")
    -- somebody who only follows the timetable gets further with hours on it
    local rank, better = { top = 2, good = 1, try = 0 }, 0
    for seed = 1, 10 do
      better = better + rank[play(id, seed, "big", 420, "follow", nil, "never").hope.out]
    end
    check.truthy(better >= 8, id .. " with hours booked: " .. better)
  end
end)

suite:test("saying no costs nothing and is not asked again", function()
  for _, id in ipairs(IDS) do
    for seed = 1, 10 do
      local s = play(id, seed, nil, nil)
      check.equal(s.hope.scope, "no")
      local asked = 0
      for _, e in ipairs(s.exec.events) do if e.hope then asked = asked + 1 end end
      check.equal(asked, 1)
      check.equal(aspirations.status(s), nil)
      check.contains(moments.hope_line(s), "set aside")
    end
  end
end)

suite:test("its decisions and its evening are not part of the planning score", function()
  local s = play("build", 5, "big", 360)
  local evaluate = require "story.evaluate"
  local before = evaluate.evaluate(s).overall
  for _, e in ipairs(s.exec.events) do if e.hope then e.q = 0 end end
  s.hope.out = "try"
  check.equal(evaluate.evaluate(s).overall, before)
  for _, o in ipairs(s.overlays) do if o.hope then s.exec.attended[o.id] = 0 end end
  check.equal(evaluate.evaluate(s).overall, before)
end)

suite:test("it never asks twice at once and adds no more than two questions", function()
  for _, id in ipairs(IDS) do
    for seed = 1, 20 do
      local s = play(id, seed, "big", 240, "yes")
      local n, days = 0, {}
      for _, e in ipairs(s.exec.events) do
        if e.hope then n = n + 1 end
        check.truthy(not days[e.day], "one situation a day, " .. id .. " " .. seed)
        days[e.day] = true
      end
      check.truthy(n <= 2)
    end
  end
end)

suite:test("a save in the middle of it opens unchanged, and a broken one drops only the hope", function()
  local function copy(v) if type(v) ~= "table" then return v end local o = {}; for k, x in pairs(v) do o[k] = copy(x) end return o end
  for _, id in ipairs(IDS) do
    local s = start(id, 7)
    strategies.fair(s); strategies.book_hope(s, 240)
    assert(sim.confirm_plan(s))
    local met
    for _ = 1, 400 do
      if s.decision and s.decision.kind == "event" and s.decision.event:sub(1, 5) == "hope_" then met = true; break end
      if s.decision then assert(sim.decide(s, "go") or sim.decide(s, "resume") or sim.decide(s, sim.decision_info(s).options[1].id))
      elseif sim.view(s).action.id == "sleep" then assert(sim.end_day(s, true)) else assert(sim.follow(s) or sim.skip(s, true)) end
    end
    check.truthy(met, id)
    local issues = {}
    local again = assert(sim.sanitize(copy(s), issues))
    check.equal(#issues, 0)
    check.equal(again.hope.id, id)
    check.equal(sim.decision_info(again).title, sim.decision_info(s).title)
    local broken = copy(s)
    broken.hope = { id = "nonsense" }
    again = assert(sim.sanitize(broken, issues))
    check.equal(again.hope, nil)
    check.equal(again.decision, nil, "a question without its hope is dropped, the semester is not")
    assert(sim.view(again))
  end
end)

suite:test("another hope can be chosen for the next semester", function()
  local s = play("career", 3, "big", 240)
  local n = assert(sim.next_semester(s, 99, "build"))
  check.equal(n.profile.focus, "build")
  check.equal(n.hope.id, "build")
  check.truthy(n.previous.hoped)
  check.equal(s.profile.focus, "career", "the finished semester stays as it was")
end)

suite:test("the targets shown and the ending follow one rule", function()
  for _, id in ipairs(IDS) do
    for seed = 1, 16 do
      for _, way in ipairs({ { "big", 420 }, { "big" }, { "small", 180 } }) do
        local s = play(id, seed, way[1], way[2], "sensible", nil, "half")
        local h, all = s.hope, true
        for _, p in ipairs(aspirations.spec(s).parts(s, h.scope)) do if p.have < p.want then all = false end end
        if h.scope and h.scope ~= "no" and h.placed ~= false and not h.marks.missed and not h.marks.withdrew and (id ~= "career" or h.placed) then
          if all then check.equal(h.out, (id == "career" and h.scope == "small") and "good" or "top", id .. " with every target met")
          else check.truthy(h.out ~= "top", id .. " with a target missed") end
        end
      end
    end
  end
end)

suite:test("a deadline that was missed is not called an application, and nothing is built twice", function()
  local s = play("career", 3, "big", nil, "follow", nil, "never")
  check.equal(aspirations.status(s).result, "Missed the internship deadline")
  for seed = 1, 8 do
    local b = play("build", seed, "small", 420, "sensible", nil, "half")
    if b.hope.scope ~= "no" then check.truthy(aspirations.worth(b, "hope_build") < b.hope.need + 60, "stops when it is built") end
  end
end)

suite:test("a damaged event or decision in a save does not stop it opening", function()
  for _, key in ipairs({ "day_event", "decision" }) do
    local s = play("build", 2, "big", nil, "sensible", nil, "half")
    s[key] = "broken"
    local back = sim.sanitize(s)
    check.truthy(back and back[key] == nil, key .. " is dropped")
  end
end)

suite:test("hours that could not be used for it cannot be booked for it", function()
  for _, id in ipairs(IDS) do
    for seed = 1, 6 do
      local p = profile.default()
      p.focus = id
      local s = assert(sim.new(p, seed))
      local item = timetable.find(s.plan, "hope")
      local day = item.opens
      check.truthy(not timetable.add_slot(s.plan, "hope", day, 360, 420, s.days), id .. " at six in the morning")
      check.truthy(not timetable.add_slot(s.plan, "hope", day, 1320, 1380, s.days), id .. " after ten at night")
      if item.closes < s.days then check.truthy(not timetable.add_slot(s.plan, "hope", item.closes + 1, 1140, 1200, s.days), id .. " when it is over") end
      local start = timetable.next_free(s.plan, day, item.from, 60)
      check.truthy(timetable.add_slot(s.plan, "hope", day, start, start + 60, s.days), id .. " on its first day")
    end
  end
end)

return suite:run()
