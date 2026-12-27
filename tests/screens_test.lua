-- The panel screens are built against a stub GUI to check that primary
-- controls stay where the player expects them.
local check = require "tests.check"
require("story.gives").ON = false -- these are about other things: tests/gives_test.lua
local suite = check.suite()

gui = gui or { PIVOT_NW = 1, PIVOT_W = 2, PIVOT_E = 3, move_below = function() end, set_enabled = function() end, set_text = function() end, set_color = function() end, set_position = function() end, set_size = function() end }
vmath = vmath or { vector4 = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end, vector3 = function() return {} end }

local sim = require "story.sim"
local clock = require "story.clock"
local profile = require "story.profile"
local schema = require "save.schema"
local activities = require "ui.screens.activities"
local schedule = require "ui.screens.schedule"
local performance = require "ui.screens.performance"
local profile_screen = require "ui.screens.profile"
local place_screen = require "ui.screens.place"
local locations = require "campus.locations"
local tutorial = require "ui.tutorial"
local theme = require "ui.theme"
require "campus.story_activities"

local tidy -- further down
local function fake_ui()
  local ui = { nodes = {}, buttons = {} }
  ui.texts = {}
  -- word wrap with the interface font's advance, as the engine does it
  local function lines(v, opts)
    if not opts.width then return 1 end
    local max, n, used = math.floor(opts.width / 8.4), 1, 0
    for word in v:gmatch("%S+") do
      if used > 0 and used + 1 + #word > max then n, used = n + 1, #word else used = used + (used > 0 and 1 or 0) + #word end
    end
    return n
  end
  function ui:text(x, y, v, opts)
    opts = opts or {}
    local h = ((opts.font == "head" and 28) or (opts.font == "small" and 17) or 21) * lines(v, opts)
    self.nodes[#self.nodes + 1] = v
    if opts.pivot == gui.PIVOT_NW then self.texts[#self.texts + 1] = { top = y, bottom = y - h, left = x, right = x + (opts.width or #v * 8.4), text = v } end
    return v, h
  end
  function ui:box() self.nodes[#self.nodes + 1] = true end
  function ui:card() self.nodes[#self.nodes + 1] = true; return true end
  function ui:field() end
  function ui:spot(_, _, _, _, id, fn, opts) self.spots = self.spots or {}; self.spots[id] = fn; self.follows = self.follows or {}; self.follows[id] = opts end
  function ui:area(_, _, _, _, id, label, keys) self.areas = self.areas or {}; self.areas[id] = { label = label, keys = keys } end
  function ui:button(x, y, w, h, label, _, opts)
    local room = math.floor((w - 12) / theme.char_width[opts.font or "body"])
    check.truthy(#label <= room, "label cut short: " .. label)
    self.buttons[opts.id] = { x = x, y = y, w = w, h = h, label = label, enabled = opts.enabled }
    self.nodes[#self.nodes + 1] = true
  end
  ui.fit = function(v) return v end
  return ui
end

suite:test("Tab reaches a panel's choices before Close", function()
  local widgets = require "ui.widgets"
  local ui = widgets.new()
  ui.items = { { id = "close" }, { id = "choice:1" }, { id = "choice:2" } }
  ui:focus_last("close")
  ui:move_focus(1)
  check.equal(ui.focus_id, "choice:1")
  ui:move_focus(-1)
  check.equal(ui.focus_id, "close")
  ui:focus_last("missing")
  check.equal(#ui.items, 3)
end)

suite:test("sounds follow what happened, and the choice to mute is saved", function()
  local cues = require "ui.cues"
  local done = { tasks = { { status = "done" }, { status = "open" } } }
  check.equal(cues.after(done, 0), "done")
  check.equal(cues.after(done, 1), nil)
  check.equal(cues.after({ tasks = {}, decision = { kind = "event" } }, 0), "surprise")
  check.equal(cues.after({ tasks = {}, phase = "finished" }, 0), "results")
  local data = schema.fresh()
  data.settings.sound_off = true
  check.equal(schema.sanitize(data).settings.sound_off, true)
  check.equal(schema.sanitize(schema.fresh()).settings.sound_off, nil)
end)

local function story()
  local p = profile.default()
  p.load, p.job, p.care, p.commute = "light", "none", "none", "campus"
  local s = assert(sim.new(p, 3, { no_events = true }))
  assert(sim.plan_clear(s))
  return s
end

local function ctx_for(s)
  local data = schema.fresh()
  data.story = s
  return { data = data, settings = { reduced_motion = false }, practice = function() return s and s.practice end, render = function() end }
end

suite:test("planning controls do not move as a day fills up", function()
  local s = story()
  local args = { step = "timetable", day = 2 }
  local function draw()
    local ui = fake_ui()
    schedule.build(ui, ctx_for(s), args)
    return ui.buttons
  end
  local before = draw()
  for i = 0, 6 do sim.plan_add_slot(s, "essay", 2, 540 + i * 60, 600 + i * 60) end
  local after = draw()
  for _, id in ipairs({ "item:essay", "day:+s", "start:+s", "dur:+s", "add:one", "plan:to_confirm" }) do
    check.equal(after[id].y, before[id].y, id)
  end
end)

-- A screen whose buttons can be pressed, booking into a real plan.
local function booking(s)
  local args, ui = { step = "timetable" }, nil
  local ctx = ctx_for(s)
  local function draw()
    ui = fake_ui()
    local plain = ui.button
    ui.runs = {}
    function ui:button(x, y, w, h, label, fn, opts) self.runs[opts.id] = fn; return plain(self, x, y, w, h, label, fn, opts) end
    schedule.build(ui, ctx, args)
  end
  ctx.render = draw
  ctx.story_plan_add = function(key, days, start, finish)
    local ok, reason
    if #days == 1 then ok, reason = sim.plan_add_slot(s, key, days[1], start, finish) else ok, reason = sim.plan_add_recurring(s, key, days, start, finish) end
    return not ok and reason or nil
  end
  ctx.story_plan_auto = function() sim.plan_autoplan(s); draw() end
  ctx.story_plan_remove = function(id) sim.plan_remove_slot(s, id) end
  ctx.story_plan_move = function(...) local ok, reason = sim.plan_move_slot(s, ...); return not ok and reason or nil end
  draw()
  return args, function(id) assert(ui.runs[id], id)() end, function(...) ui.spots.calendar(...) end, function() return ui end
end

suite:test("adding again and again books every guess, then asks about contingency", function()
  local timetable = require "story.timetable"
  local s = story()
  local args, press = booking(s)
  local presses = 0
  for _ = 1, 60 do
    local before = #s.plan.slots
    if args.note and args.note:find("contingency") then break end
    press("add:one"); presses = presses + 1
    if #s.plan.slots == before then press("day:+s"); presses = presses + 1 end
  end
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" then
      check.equal(timetable.scheduled(s.plan, item.key), item.estimate, item.title .. " booked exactly")
      for _, slot in ipairs(s.plan.slots) do
        if slot.item == item.key then check.truthy(slot.day >= (item.opens or 1) and slot.day <= item.due, "on a day it is open") end
      end
    elseif item.kind == "buffer" then check.equal(timetable.scheduled(s.plan, item.key), 0, "contingency is the player's choice") end
  end
  check.truthy(presses < 25, "presses: " .. presses)
end)

suite:test("after Quick plan the suggested block is still free to book", function()
  local s = story()
  local args, press = booking(s)
  press("plan:auto")
  local before = #s.plan.slots
  press("add:one")
  check.equal(args.problem, nil)
  check.equal(#s.plan.slots, before + 1)
end)

-- Where a time is on the booking timetable, and what is booked there.
local grid = require "ui.grid"
local timetable = require "story.timetable"
local layout = require "ui.layout"
local function spot(day, minute)
  local g
  layout.wide(false, function()
    g = grid.new(layout.LEFT + 310, layout.TOP + 10, layout.WIDTH - 310, layout.TOP + 10 - (layout.BOTTOM + 106 + grid.STRESS_ROOM), 14)
  end)
  return grid.x(g, day), grid.y(g, minute)
end

suite:test("the timetable knows the day and time under the mouse", function()
  local g = grid.new(100, 600, 900, 400, 14)
  for day = 1, 14 do
    for minute = 375, 1425, 50 do
      local d, m = grid.at(g, grid.x(g, day), grid.y(g, minute))
      check.equal(d, day)
      check.truthy(math.abs(m - minute) < 0.01)
    end
  end
  check.equal(grid.at(g, 100, 500), nil, "the hours are not a day")
end)

suite:test("a click books, a drag books for longer, and never over something else", function()
  local s = story()
  local args, _, click, look = booking(s)
  local function drop(...) look().follows.calendar.drop(...) end
  local before = #s.plan.slots
  local x, y = spot(2, 961)
  click(x, y); drop(x, y)
  local slot = s.plan.slots[#s.plan.slots]
  check.equal(#s.plan.slots, before + 1)
  check.equal(slot.day, 2); check.equal(slot.start, 960); check.equal(slot.finish, 1080, "two hours are suggested")
  -- dragging from 9:00 down to 12:30
  local x2, y2 = spot(5, 541)
  local _, y3 = spot(5, 745)
  click(x2, y2); drop(x2, y3)
  slot = s.plan.slots[#s.plan.slots]
  check.equal(slot.day, 5); check.equal(slot.start, 540); check.equal(slot.finish, 750)
  -- one that would run into the lecture on day 1 (10:00) ends where it starts
  local x4, y4 = spot(1, 541)
  click(x4, y4); drop(x4, y4)
  slot = s.plan.slots[#s.plan.slots]
  check.equal(slot.finish, 600)
  -- on the lecture itself nothing happens
  before = #s.plan.slots
  local x5, y5 = spot(1, 630)
  click(x5, y5); drop(x5, y5)
  check.equal(#s.plan.slots, before)
  check.truthy(args.problem:find("fixed"))
end)

suite:test("a booked block can be picked, moved, made longer and removed", function()
  local s = story()
  local args, press, click, look = booking(s)
  local id = sim.plan_add_slot(s, "essay", 2, 780, 900).id
  local function slot() return timetable.slot_by_id(s.plan, id) end
  local x, y = spot(2, 800)
  click(x, y); look().follows.calendar.drop(x, y)
  check.equal(args.selected, id, "a click picks it")
  check.equal(slot().day, 2, "and does not move it")
  local x2, y2 = spot(4, 860)
  click(x, y); look().follows.calendar.drop(x2, y2)
  check.equal(slot().day, 4); check.equal(slot().start, 840); check.equal(slot().finish, 960)
  press("dur:+s"); check.equal(slot().finish, 975)
  press("start:-s"); check.equal(slot().start, 825)
  press("day:+s"); check.equal(slot().day, 5)
  press("rm:" .. id); check.equal(slot(), nil)
  check.equal(args.selected, nil)
end)

suite:test("the whole timetable can be built with a few keys", function()
  local s = story()
  local args, _, _, look = booking(s)
  local n = 0
  local function key(k) n = n + 1; look().areas.grid.keys[k]() end
  for _ = 1, 80 do
    if args.note and args.note:find("contingency") then break end
    local before = #s.plan.slots
    key("enter")
    if #s.plan.slots == before then args.selected = nil; key("right") end
  end
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" then check.equal(timetable.scheduled(s.plan, item.key), item.estimate, item.title) end
  end
  check.truthy(n < 25, "keys: " .. n)
  for day = 1, 14 do check.truthy(timetable.day_load(s.plan, day) <= 360, "the suggestions spread the work: day " .. day) end
  -- pick a block up, carry it over whatever is in the way, put it down, remove it
  key("enter"); key("enter")
  local slot = s.plan.slots[#s.plan.slots]
  args.day, args.start = slot.day, slot.start
  look() ; key("up"); key("down")
  args.selected = nil
  local count = #s.plan.slots
  args.day, args.start = slot.day, slot.start
  key("remove")
  check.truthy(#s.plan.slots == count or #s.plan.slots == count - 1)
  key("previous"); key("next"); key("more"); key("less"); key("left")
end)

suite:test("your own guess comes first, part by part, and only then what others needed", function()
  local s = story()
  local args, ui = { step = "estimates" }, nil
  local ctx = ctx_for(s)
  ctx.story_plan_estimate = function(key, m) sim.plan_set_estimate(s, key, m); ctx.render() end
  ctx.story_plan_part = function(key, i, m) assert(sim.plan_set_part(s, key, i, m)); ctx.render() end
  ctx.story_plan_compare = function(key) return assert(sim.plan_compare(s, key)) end
  ctx.render = function() local focus = ui and ui.focus_id; ui = fake_ui(); ui.focus_id = focus; schedule.build(ui, ctx, args) end
  local function says(text) for _, n in ipairs(ui.nodes) do if type(n) == "string" and n:find(text, 1, true) then return true end end return false end
  ctx.render()
  local item = timetable.find(s.plan, args.sel)
  check.falsy(says("five made-up students"), "nobody else's times yet")
  check.falsy(says(clock.hm(item.estimate)), "and no figure to copy")
  check.equal(ui.buttons["plan:compare"].enabled, false)
  ui.areas["part:1"].keys.enter(); check.equal(ui.focus_id, "part:2")
  ui.areas["part:1"].keys.right(); ui.areas["part:1"].keys.more()
  check.equal(item.parts[1], 90)
  ui.areas["part:3"].keys.enter(); check.equal(ui.focus_id, "part:2", "Enter goes to the part without a time")
  check.falsy(sim.plan_compare(s, item.key), "not before every part has a time")
  ui.spots["part:2"](1000); ui.areas["part:3"].keys.right()
  check.equal(item.estimate, item.parts[1] + item.parts[2] + item.parts[3], "the parts are the guess")
  ui.areas["part:3"].keys.enter()
  check.truthy(item.compared and says("five made-up students"), "now the others")
  local before = item.estimate
  ui.areas.guess.keys.right(); check.equal(item.estimate, before + 15)
  ui.areas.guess.keys.less(); check.equal(item.estimate, before - 45)
  ui.spots.guess(900); local low = item.estimate
  ui.spots.guess(1000); check.truthy(item.estimate > low, "further right is longer")
  check.falsy(ui.buttons["step:timetable"].enabled ~= false, "booking waits until every guess was made")
  for _ = 1, 20 do
    if args.step ~= "estimates" then break end
    if ui.areas.guess then ui.areas.guess.keys.enter()
    else
      for i = 1, 4 do if ui.areas["part:" .. i] then ui.areas["part:" .. i].keys.right() end end
      ui.areas["part:1"].keys.enter(); if ui.areas["part:" .. 2] and not ui.areas.guess then local n = 2; while ui.areas["part:" .. n + 1] do n = n + 1 end; ui.areas["part:" .. n].keys.enter() end
    end
  end
  check.equal(args.step, "timetable")
end)

suite:test("both guessing views fit for every assignment, in a first and a later semester", function()
  local parts = require "story.parts"
  for seed = 1, 12 do
    local p = profile.default(); p.load = "heavy"
    local s = assert(sim.new(p, seed))
    local history = {}
    for round = 1, 2 do
      for _, item in ipairs(s.plan.items) do
        if item.kind == "task" then
          check.truthy(parts.OF[item.title], item.title .. " has parts")
          local ctx = ctx_for(s); ctx.data.story_history = history
          local function draw(where) local ui = fake_ui(); schedule.build(ui, ctx, { step = "estimates", sel = item.key }); tidy(ui, item.title .. " " .. where) end
          draw("unguessed")
          for i = 1, #parts.titles(item) do assert(sim.plan_set_part(s, item.key, i, 75)) end
          draw("guessed"); assert(sim.plan_compare(s, item.key)); draw("compared")
        end
      end
      if round == 1 then
        sim.plan_autoplan(s); assert(sim.confirm_plan(s)); require("tests.balance").run(s, "follow")
        history = { { name = p.name, semester = 1, measures = require("story.compare").measures(s) } }
        s = assert(sim.next_semester(s, seed * 31))
      end
    end
  end
end)

suite:test("both guessing views fit beside the practice guide", function()
  local s = assert(sim.new(profile.default(), 5, { practice = true }))
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" then
      local ui = fake_ui(); schedule.build(ui, ctx_for(s), { step = "estimates", sel = item.key }); tidy(ui, "practice " .. item.title)
      for i = 1, 3 do assert(sim.plan_set_part(s, item.key, i, 75)) end
      assert(sim.plan_compare(s, item.key))
      ui = fake_ui(); schedule.build(ui, ctx_for(s), { step = "estimates", sel = item.key }); tidy(ui, "practice compared " .. item.title)
    end
  end
end)

suite:test("a full day with notes and a message stays above the bottom buttons", function()
  local s = story()
  local args = { step = "timetable", day = 2, item = 1, dur = 60, start = 540, problem = "Something is already booked there." }
  for i = 0, 6 do sim.plan_add_slot(s, "essay", 2, 540 + i * 60, 600 + i * 60) end
  require("story.timetable").set_estimate(s.plan, "problem_set", 60)
  for page = 0, 2 do
    for _, off in ipairs({ true, false }) do
      local ctx = ctx_for(s)
      ctx.data.settings = { tips_off = off, tips_seen = {} }
      args.page = page
      local ui = fake_ui()
      schedule.build(ui, ctx, args)
      local button = ui.buttons["plan:to_confirm"]
      for _, t in ipairs(ui.texts) do
        check.truthy(t.right < button.x - button.w / 2 or t.bottom >= button.y + button.h / 2, (off and "no tip" or "tip") .. ", page " .. page .. ": " .. t.text)
      end
    end
  end
end)

suite:test("the Start button keeps one position through the semester", function()
  local s = story()
  sim.plan_add_slot(s, "essay", 1, 540, 660)
  assert(sim.confirm_plan(s))
  local seen
  for _ = 1, 30 do
    if s.phase ~= "locked" then break end
    local ui = fake_ui()
    activities.build(ui, ctx_for(s), {})
    if s.decision then
      assert(sim.decide(s, sim.decision_info(s).options[1].id))
    else
      seen = seen or ui.buttons["act:start"].y
      check.equal(ui.buttons["act:start"].y, seen)
      local act = sim.view(s).action
      if s.minute >= 1440 then check.equal(ui.buttons["rest:breather"], nil, "nothing but sleep at midnight") end
      if act.id == "sleep" then
        check.equal(ui.buttons["act:end_day"], nil, "no duplicate end of day button")
        assert(sim.end_day(s, true))
      elseif act.id == "skip" then assert(sim.skip(s, true))
      elseif act.id == "attend" then assert(sim.attend(s))
      elseif act.id == "work" then assert(sim.work(s, act.key))
      else assert(sim.end_day(s, true)) end
    end
  end
end)

-- Nothing on a panel may cover a control or run off its bottom.
function tidy(ui, where)
  local list = {}
  for id, b in pairs(ui.buttons) do list[#list + 1] = { id = id, b = b } end
  for i, one in ipairs(list) do
    local a = one.b
    check.truthy(a.y - a.h / 2 >= theme.PANEL_BOTTOM - 1, where .. ": " .. one.id .. " below the panel")
    for j = i + 1, #list do
      local b = list[j].b
      local apart = math.abs(a.x - b.x) >= (a.w + b.w) / 2 - 1 or math.abs(a.y - b.y) >= (a.h + b.h) / 2 - 1
      check.truthy(apart, where .. ": " .. one.id .. " overlaps " .. list[j].id)
    end
    for _, t in ipairs(ui.texts) do
      check.truthy(t.right <= a.x - a.w / 2 or t.left >= a.x + a.w / 2 or t.bottom >= a.y + a.h / 2 - 3 or t.top <= a.y - a.h / 2 + 3, where .. ": text covers " .. one.id .. ": " .. t.text)
    end
  end
  for _, t in ipairs(ui.texts) do check.truthy(t.bottom >= theme.PANEL_BOTTOM - 1, where .. ": text off the panel: " .. t.text) end
end

suite:test("no panel lets text or controls collide, all through several semesters", function()
  for seed, p in ipairs({ { load = "heavy", job = "weekday", care = "some", commute = "long", focus = "balance" },
    { load = "standard", job = "weekend", focus = "career" }, { load = "light", job = "none", focus = "grades" } }) do
    local prof = profile.default()
    for k, v in pairs(p) do prof[k] = v end
    local s = assert(sim.new(prof, seed * 77))
    for round = 1, 2 do
      local ctx = ctx_for(s)
      local function show(module, args, where)
        local ui = fake_ui()
        module.build(ui, ctx, args)
        tidy(ui, "seed " .. seed .. " semester " .. round .. " day " .. s.day .. " " .. where)
      end
      for _, t in ipairs(s.tasks[1] and s.tasks or s.plan.items) do
        if t.kind == "task" then show(schedule, { step = "estimates", sel = t.key }, "estimates " .. t.key) end
      end
      assert(sim.plan_autoplan(s))
      for _, tips in ipairs({ false, true }) do
        ctx.data.settings.tips_off = tips
        for day = 1, 14 do show(schedule, { step = "timetable", day = day }, "timetable " .. day) end
      end
      show(schedule, { step = "confirm" }, "confirm")
      assert(sim.confirm_plan(s))
      for _ = 1, 200 do
        if s.phase ~= "locked" then break end
        ctx.data.settings.tips_off = _ % 2 == 0
        show(activities, {}, "activities " .. s.minute)
        show(performance, {}, "performance")
        show(profile_screen, {}, "profile")
        if _ % 5 == 0 then
          show(schedule, {}, "locked timetable")
          for _, place in ipairs(locations.list) do show(place_screen, { id = place.id }, "place " .. place.id) end
        end
        if s.decision then
          for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then assert(sim.decide(s, o.id)); break end end
        else
          if not sim.follow(s) then assert(sim.end_day(s, true)) end
        end
      end
      check.equal(s.phase, "finished")
      for _, v in ipairs({ "results", "scores", "tasks", "moments", "lessons" }) do
        for n = 1, v == "scores" and #s.result.metrics or 1 do show(performance, { view = v, metric = v == "scores" and n or nil }, v .. n) end
      end
      show(performance, { view = "review", week = 1 }, "review")
      show(activities, {}, "over")
      s = assert(sim.next_semester(s, seed * 91))
    end
  end
end)

suite:test("last semester's main lesson is always there with the first piece of work", function()
  for seed = 1, 25 do
    local s = assert(sim.new(profile.default(), seed))
    sim.plan_autoplan(s)
    assert(sim.confirm_plan(s))
    require("tests.balance").run(s, seed % 2 == 0 and "follow" or "sensible")
    if s.result.lessons[1] then
      s = assert(sim.next_semester(s, seed + 9))
      local ui, found = fake_ui(), 0
      local ctx = setmetatable({ data = { story = s, story_history = {}, settings = {} }, practice = function() end, story = function() return s end }, { __index = function() return function() end end })
      schedule.build(ui, ctx, { step = "estimates", looked = {} })
      for _, n in ipairs(ui.nodes) do if type(n) == "string" and n:find("From last semester: ", 1, true) then found = found + 1 end end
      check.equal(found, 1, "seed " .. seed .. ": " .. s.previous.lessons[1])
    end
  end
end)

suite:test("the page about you fits, whatever the circumstances", function()
  local setup = require "ui.screens.story_setup"
  for i, p in ipairs(require("tests.strategies").PEOPLE) do
    for _, focus in ipairs({ "grades", "career", "balance" }) do
      local draft = profile.default()
      for k, v in pairs(p) do draft[k] = v end
      draft.care, draft.commute, draft.focus = "some", "long", focus
      draft.model = { value = "" }
      local ui = fake_ui()
      setup.build(ui, setmetatable({}, { __index = function() return function() end end }), { draft = draft })
      tidy(ui, "student " .. i .. " " .. focus)
    end
  end
end)

suite:test("every situation fits the panel, on a quiet day and on a full one", function()
  for _, seed in ipairs({ 3, 4, 7 }) do
    local s = assert(sim.new(require("tests.strategies").PEOPLE[seed], seed, { no_events = true, semester = seed == 7 and 2 or 1 }))
    assert(sim.plan_autoplan(s)); assert(sim.confirm_plan(s))
    for day = 2, 11 do
      assert(sim.end_day(s, true))
      s.minute = 1170
      for _, ev in ipairs(require("story.events").list) do
        if ev.when(s.profile, s) then
          s.decision = { kind = "event", event = ev.id, at = s.minute }
          local ui = fake_ui()
          activities.build(ui, ctx_for(s), {})
          tidy(ui, "day " .. day .. " " .. ev.id)
        end
      end
      s.decision = nil
    end
  end
end)

suite:test("a thing put right is praised once, however many lessons asked for it", function()
  local s = assert(sim.new(profile.default(), 7))
  sim.plan_autoplan(s)
  assert(sim.confirm_plan(s))
  require("tests.balance").run(s, "sensible")
  s.previous = { lessons = {}, lesson_ids = { "commitments", "commitments", "unfinished" } }
  local right = require("story.evaluate").evaluate(s).put_right
  check.equal(table.concat(right, "; "), "you kept your commitments; everything got finished")
end)

suite:test("the practice semester teaches every step and always ends in results", function()
  for _, style in ipairs({ "follow", "start" }) do
    local progress, shown = tutorial.new(), {}
    local view = { screen = nil, story = nil, args = nil }
    local function look()
      local step = tutorial.current(progress, view)
      if step and shown[#shown] ~= step.id then shown[#shown + 1] = step.id end
      return step
    end
    check.equal(look().id, "walk")
    view.screen = "activities"
    check.equal(look().id, "create")
    local s = assert(sim.new(profile.default(), 5, { practice = true }))
    check.equal(s.days, tutorial.DAYS)
    view.story, view.screen, view.args = s, "schedule", {}
    check.equal(look().id, "estimate")
    view.args.step = "timetable"
    check.equal(look().id, "plan")
    assert(sim.plan_autoplan(s))
    check.equal(look().id, "lock")
    assert(sim.confirm_plan(s))
    check.equal(look().id, "live")
    for _ = 1, 80 do
      if s.phase ~= "locked" then break end
      if s.decision then
        look()
        for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then assert(sim.decide(s, o.id)); break end end
        look()
        view.visited = true
      elseif not (style == "follow" and sim.follow(s)) then
        local act = sim.view(s).action
        if act.id == "work" then assert(sim.work(s, act.key)) else assert(sim.end_day(s, true)) end
      end
      look()
    end
    check.equal(s.phase, "finished")
    check.equal(look().id, "results")
    local all = table.concat(shown, " ")
    for _, id in ipairs({ "live", "decide", "finish", "results" }) do check.contains(all, id) end
    check.truthy(#s.exec.events >= 1, "a surprise is part of practice")
    check.truthy(s.result.overall >= 0 and s.result.overall <= 100)
  end
end)

local function idle(s)
  while s.phase == "locked" do
    if s.decision then
      for _, o in ipairs(sim.decision_info(s).options) do if not o.disabled then assert(sim.decide(s, o.id)); break end end
    else assert(sim.end_day(s, true)) end
  end
end

suite:test("help and the pause menu fit their panel", function()
  for _, name in ipairs({ "help", "pause" }) do
    local ui = fake_ui()
    require("ui.screens." .. name).build(ui, ctx_for(assert(sim.new(profile.default(), 5))), {})
    tidy(ui, name)
  end
end)

suite:test("the comparison fits even when a heavy semester was left undone", function()
  for seed = 1, 8 do
    local prof = profile.default()
    prof.load, prof.job, prof.care = "heavy", "weekday", "some"
    local s = assert(sim.new(prof, seed))
    if seed > 4 then assert(sim.plan_autoplan(s)) end
    assert(sim.confirm_plan(s))
    idle(s)
    for round = 1, 2 do
      for _, view in ipairs({ "tasks", "results", "lessons", "moments" }) do
        local ui = fake_ui()
        performance.build(ui, ctx_for(s), { view = view })
        tidy(ui, "seed " .. seed .. " semester " .. round .. " " .. view)
      end
      if round == 1 then
        s = assert(sim.next_semester(s, seed + 50))
        assert(sim.confirm_plan(s))
        idle(s)
      end
    end
  end
end)

suite:test("the page script for quick presses is whole and needs a browser to run", function()
  local quick = require "ui.quick_input"
  quick.start() -- outside a browser it does nothing
  local depth = { ["("] = 0, ["{"] = 0 }
  for c in quick.SETUP:gmatch("[(){}]") do
    if c == "(" or c == "{" then depth[c] = depth[c] + 1 else depth[c == ")" and "(" or "{"] = depth[c == ")" and "(" or "{"] - 1 end
  end
  check.equal(depth["("], 0)
  check.equal(depth["{"], 0)
end)

return suite:run()
