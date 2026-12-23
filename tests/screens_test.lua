-- The panel screens are built against a stub GUI to check that primary
-- controls stay where the player expects them.
local check = require "tests.check"
local suite = check.suite()

gui = gui or { PIVOT_NW = 1, PIVOT_W = 2, PIVOT_E = 3, move_below = function() end }
vmath = vmath or { vector4 = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end, vector3 = function() return {} end }

local sim = require "story.sim"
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
    if opts.pivot == gui.PIVOT_NW then self.texts[#self.texts + 1] = { top = y, bottom = y - h, text = v } end
    return v, h
  end
  function ui:box() self.nodes[#self.nodes + 1] = true end
  function ui:card() self.nodes[#self.nodes + 1] = true; return true end
  function ui:field() end
  function ui:spot(_, _, _, _, id, fn) self.spots = self.spots or {}; self.spots[id] = fn end
  function ui:button(x, y, w, h, label, _, opts)
    local room = math.floor((w - 12) / theme.char_width[opts.font or "body"])
    check.truthy(#label <= room, "label cut short: " .. label)
    self.buttons[opts.id] = { x = x, y = y, w = w, h = h, label = label }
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
  for _, id in ipairs({ "item", "start:+b", "dur:+b", "add:one", "plan:to_confirm" }) do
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
    if #s.plan.slots == before then press("day:" .. args.day + 1); presses = presses + 1 end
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

suite:test("a click on the timetable picks a time, and a second click books it", function()
  local calendar = require "ui.calendar"
  local layout = require "ui.layout"
  local s = story()
  local args, _, click = booking(s)
  local top, tall = layout.TOP - 34, 90
  if require("ui.tips").wanted(ctx_for(s), "plan_timetable") then tall = 64 end
  for day = 1, 14 do -- the middle of each column is that day
    local d = calendar.at(layout.LEFT + (day - 0.5) * (layout.WIDTH + 2) / 14, top - 5, 14, top, tall)
    check.equal(d, day)
  end
  local _, m = calendar.at(layout.LEFT + 5, top - tall / 2, 14, top, tall)
  check.equal(m, (420 + 1440) / 2)
  local before = #s.plan.slots
  local x = layout.LEFT + 1.5 * (layout.WIDTH + 2) / 14
  local y = top - (960 - 420) / (1440 - 420) * tall - 0.5
  click(x, y)
  check.equal(#s.plan.slots, before, "one click books nothing")
  check.equal(args.day, 2)
  local start = args.start
  check.truthy(math.abs(start - 960) <= 60, "near 16:00: " .. start)
  click(x, y)
  check.equal(#s.plan.slots, before + 1, "the second books it")
  click(x, y)
  check.equal(#s.plan.slots, before + 1, "a third click only picks again")
end)

suite:test("a full day with notes and a message stays above the bottom buttons", function()
  local s = story()
  local args = { step = "timetable", day = 2, item = 1, dur = 60, start = 540, note = "Problem set is booked. Next: Group project slides, and more." }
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
        check.truthy(t.bottom >= button.y + button.h / 2, (off and "no tip" or "tip") .. ", page " .. page .. ": " .. t.text)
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
local function tidy(ui, where)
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
      check.truthy(t.bottom >= a.y + a.h / 2 - 3 or t.top <= a.y - a.h / 2 + 3, where .. ": text covers " .. one.id .. ": " .. t.text)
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
      for _, v in ipairs({ "results", "scores", "tasks", "moments", "lessons", "since", "final", "progress" }) do
        for page = 0, v == "scores" and 2 or (v == "tasks" and 1 or 0) do show(performance, { view = v, page = page }, v .. page) end
      end
      show(performance, { view = "review", week = 1 }, "review")
      show(activities, {}, "over")
      s = assert(sim.next_semester(s, seed * 91))
    end
  end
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
      for page = 0, 1 do
        local ui = fake_ui()
        performance.build(ui, ctx_for(s), { view = "tasks", page = page })
        tidy(ui, "seed " .. seed .. " semester " .. round .. " page " .. page)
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
