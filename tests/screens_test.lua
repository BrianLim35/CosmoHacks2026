-- The panel screens are built against a stub GUI to check that primary
-- controls stay where the player expects them.
local check = require "tests.check"
local suite = check.suite()

gui = gui or { PIVOT_NW = 1, PIVOT_W = 2, PIVOT_E = 3, move_below = function() end }
vmath = vmath or { vector4 = function() return {} end, vector3 = function() return {} end }

local sim = require "story.sim"
local profile = require "story.profile"
local schema = require "save.schema"
local activities = require "ui.screens.activities"
local schedule = require "ui.screens.schedule"

local function fake_ui()
  local ui = { nodes = {}, buttons = {} }
  local function lines(v, opts) return math.max(1, math.ceil(#v * 8 / (opts.width or 460))) end
  function ui:text(_, _, v, opts) self.nodes[#self.nodes + 1] = v; return v, 18 * lines(v, opts or {}) end
  function ui:box() self.nodes[#self.nodes + 1] = true end
  function ui:button(x, y, w, h, label, _, opts) self.buttons[opts.id] = { x = x, y = y, h = h, label = label } end
  ui.fit = function(v) return v end
  return ui
end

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
  return { data = data, render = function() end }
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

return suite:run()
