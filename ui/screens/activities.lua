-- Activities: the one place to start or continue the semester. It shows the
-- day, the clock, what you are doing and what is next, one Start button that
-- runs the activity to its next boundary, any decision that is waiting, and
-- a few other things to do. Nothing here costs time until a button is pressed.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local clock = require "story.clock"
local content = require "story.content"
local text = require "ui.story_text"
local moments = require "story.moments"
local steps = require "story.steps"
local tips = require "ui.tips"
local calendar = require "ui.calendar"
local charts = require "ui.charts"

local locations = require "campus.locations"
local M = { title = "Activities" }

local function decision_view(ui, ctx, story, args)
  local info = sim.decision_info(story)
  local y = layout.TOP
  y = y - layout.label(ui, y, info.title, { font = "head", color = info.unavoidable and theme.red or theme.story }) - 6
  -- what somebody says stands on its own card, as it does at their door
  if info.kind == "event" then
    local node, h = ui:text(layout.LEFT + 12, y - 8, info.text, { pivot = gui.PIVOT_NW, width = layout.WIDTH - 24, font = "small" })
    gui.move_below(ui:card(theme.PANEL_X, y - 8 - h / 2, layout.WIDTH, h + 18, theme.panel_alt), node)
    y = y - h - 24
  else y = y - layout.label(ui, y, info.text, { font = "small" }) - 6 end
  if info.room then y = y - layout.label(ui, y, info.room, { font = "small", color = theme.story }) - 6 end
  if info.note then y = y - layout.label(ui, y, info.note, { font = "small", color = theme.muted }) - 6 end
  local COSTS = { contingency = "Uses your contingency time.", ["free time"] = "Uses your reserved free time.",
    sacrifice = "You give up that planned activity.", ["unplanned time"] = "Uses time you had not planned." }
  for _, o in ipairs(info.options) do
    ui:button(theme.PANEL_X, y - 18, layout.WIDTH, 36, o.label, function() ctx.story_decide(o.id) end,
      { id = "decide:" .. o.id, style = o.disabled and "secondary" or "story", enabled = not o.disabled, font = "small" })
    y = y - 39
    -- the whole trade-off is shown, wrapped, never cut off: what the choice
    -- does (time now, new work, deadlines), never a narrative of the result
    local note = o.disabled or o.consequence or o.note or (o.cost and COSTS[o.cost])
    if note then y = y - layout.label(ui, y, note, { font = "small", color = theme.muted }) end
    y = y - 7
  end
  if info.kind == "continue" then
    layout.label(ui, y, "No time is spent until you choose. Your timetable does not change either way.",
      { font = "small", color = theme.muted })
  end
end

local function setup_prompt(ui, ctx, story)
  local y = layout.TOP
  if not story then
    y = y - layout.label(ui, y, "This is your semester. Say a little about yourself, plan every day of it, lock the timetable, " ..
      "and live it. The classes, people and surprises are invented; the planning is yours.",
      { color = theme.story }) - 14
    layout.row(ui, y - 22, 44, { { label = "Start my semester", id = "act:new", style = "story", run = function() ctx.open("story_setup") end } })
    if not ctx.practice() then
      layout.row(ui, y - 78, 44, { { label = "Practise first: 3 days", id = "act:practice", style = "secondary", run = ctx.practice_start } })
    end
    return
  end
  if story.phase == "planning" then
    y = y - layout.label(ui, y, "Your semester is not planned yet. When you lock the " ..
      "timetable the semester begins.", { color = theme.story }) - 14
    layout.row(ui, y - 22, 44, { { label = "Continue planning", id = "act:plan", style = "story", run = function() ctx.open_root("schedule") end } })
    return
  end
  -- finished
  y = y - layout.label(ui, y, "The semester is over. Your plan scored " .. story.result.overall .. " / 100.", { font = "head" }) - 8
  for _, line in ipairs(sim.summary(story)) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  layout.footer(ui, y - 4, 40, {
    { label = "See the results", id = "act:results", style = "story", run = function() ctx.open_root("performance", { view = "results" }) end },
    { label = ctx.practice() and "Finish practice" or "Next semester", id = "act:next", style = "secondary",
      run = ctx.story_next_semester },
  })
end

-- Things around the campus that can be done right now and fit before the next
-- commitment, a different few each day. Each opens its place first, where the
-- resident, the time it takes and everything else on offer can be seen.
local function campus_options(ui, ctx, story, view, y, room)
  local free = clock.MIDNIGHT
  for _, a in ipairs(view.ahead or {}) do if a.start > story.minute then free = math.min(free, a.start) end end
  local open = {}
  for _, m in ipairs(moments.list) do
    if moments.available(story, m) and story.minute + m.minutes <= free then open[#open + 1] = m end
  end
  if #open == 0 or room < 1 then return y end
  y = y - layout.label(ui, y, "On campus now:", { font = "small", color = theme.muted }) - 2
  -- what the plan was just paused for comes first and stands out
  local offer = story.last and story.last.reason == "offer" and story.last.moment
  local order = {}
  for i = 1, #open do
    local m = open[(story.day + i - 2) % #open + 1]
    table.insert(order, m.id == offer and 1 or #order + 1, m)
  end
  for i = 1, math.min(room, #order) do
    local m = order[i]
    ui:button(theme.PANEL_X, y - 14, layout.WIDTH, 28, m.label .. " (" .. clock.hm(m.minutes) .. ") >", function() ctx.open_place(m.place) end,
      { id = "moment:" .. m.id, style = m.id == offer and "selected" or "secondary", font = "small" })
    y = y - 32
  end
  return y
end

local function other_options(ui, ctx, story, view, y)
  local tasks = sim.open_tasks(story)
  if y < layout.BOTTOM + 86 or view.action.id == "attend" then return y end -- a full panel, or somewhere else to be
  if story.last and story.last.reason == "offer" then y = campus_options(ui, ctx, story, view, y, 1); tasks = { tasks[1] } end
  if #tasks > 0 and y >= layout.BOTTOM + 94 then y = y - layout.label(ui, y, "Or work on something else now:", { font = "small", color = theme.muted }) - 2 end
  local count = 0
  for _, t in ipairs(tasks) do
    if count >= 3 or y < layout.BOTTOM + 74 then break end
    count = count + 1
    local step = t.steps and t.steps[steps.current(t)].title:lower()
    local title = t.title .. (step and not t.important and (" (" .. step .. ")") or "") .. " until " .. clock.fmt(sim.work_until(story, t.key)) .. (t.important and " (counts double)" or "")
    local about, short = text.outlook(story, t)
    ui:button(theme.PANEL_X, y - 21, layout.WIDTH, 42, title,
      function() ctx.story_work(t.key) end, { id = "work:" .. t.key, style = "secondary", font = "small", hint = about,
        hint_color = short and theme.red or theme.muted, name = title .. ". " .. about })
    y = y - 46
  end
  for _, t in ipairs(story.tasks) do
    local wait = steps.waiting(story, t)
    wait = wait or steps.regret(t)
    if wait and y > layout.BOTTOM + 74 then y = y - layout.label(ui, y, t.title .. ": " .. wait .. ".", { font = "small", color = theme.muted }) - 2 end
  end
  -- not offered while the timetable has something for the student to do
  local busy = (story.last and story.last.reason == "offer") or view.action.id == "attend" or view.action.id == "work" or view.action.id == "recreation"
  if busy then return y end
  return campus_options(ui, ctx, story, view, y - 2, math.min(3, math.floor((y - layout.BOTTOM - 58) / 32)))
end

local TIRED = { stretch = "Half an hour's break puts that right.", long_day = "Enough study for one day: tomorrow is fresher.",
  overloaded = "A light day, an early night or good company brings stress down." }

-- The one primary button sits here on every day and in every state.
M.START_Y = layout.TOP - 76

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story or story.phase ~= "locked" then return setup_prompt(ui, ctx, story) end
  if story.decision then return decision_view(ui, ctx, story, args) end
  local view = sim.view(story)
  local y = layout.TOP
  layout.label(ui, y, "Day " .. story.day .. " of " .. story.days .. ", " .. view.weekday .. "  " .. view.clock,
    { font = "head" })
  charts.stress(ui, layout.RIGHT, y - 14, story.stress)
  layout.label(ui, y - 28, "You: " .. sim.band(story).label:lower() .. ", stress " ..
    string.format("%.1f", story.stress) .. "/10", { font = "small", color = theme.muted })
  local early = sim.all_work_done(story)
  local act = view.action
  local confirm = args.confirm
  if confirm then
    layout.row(ui, M.START_Y, 52, {
      { label = confirm.yes, id = "act:confirm", style = "danger", run = function() args.confirm = nil; confirm.run() end },
      { label = "Not yet", id = "act:cancel", style = "secondary", weight = 0.6, run = function() args.confirm = nil; ctx.render() end },
    })
    layout.label(ui, M.START_Y - 36, confirm.text, { color = theme.red })
    return
  end
  local function start()
    if act.id == "sleep" then return ctx.story_end_day_request(args) end
    ctx.story_start_action(args)
  end
  local label = act.label
  if act.id == "work" and #label > 24 then label = label:gsub("^Work on ", "") end -- the whole title matters more
  if act.until_minute and act.id ~= "skip" then label = label .. " until " .. clock.fmt(act.until_minute) end
  ui:button(theme.PANEL_X, M.START_Y, layout.WIDTH, 52, "Start: " .. label, start,
    { id = "act:start", style = "story", hint = view.up_next and ("Up next: " .. view.up_next) or nil })
  y = M.START_Y - 36
  -- quiet stretches of the plan in one press; it stops whenever you are needed
  if act.id ~= "sleep" then
    ui:button(theme.PANEL_X, y - 15, layout.WIDTH, 34, "Follow the plan until something needs you", function()
      ctx.story_follow(args, early) end, { id = "act:follow", style = "primary", font = "small" })
    y = y - 40
  elseif early and story.day < story.days then
    -- everything is handed in: the rest of term in as few presses as wanted
    ui:button(theme.PANEL_X, y - 12, layout.WIDTH, 28, "Carry on until something happens", function()
      ctx.story_follow(args, true) end, { id = "act:follow", style = "secondary", font = "small" })
    y = y - 34
  end
  y = calendar.strip(ui, story.baseline, story.day, story.minute, story.overlays, y - 2) - 2
  local place = view.place and locations.get(view.place)
  local objective = view.objective and ("Now: " .. view.objective .. (place and (" (" .. place.name .. ")") or ""))
    or "Now: nothing scheduled"
  -- reserved time is only useful if the player knows how to use it
  local RESERVED = { ["Contingency time"] = " - spare time for work that ran long. Choose work below, or skip it.",
    ["Free time"] = " - yours to rest, or to catch up on work below." }
  if RESERVED[view.objective] and #sim.open_tasks(story) > 0 then objective = objective .. RESERVED[view.objective] end
  y = y - layout.label(ui, y, objective, { color = theme.story }) - 2
  local pace, why = sim.pace(story)
  if pace < 100 and act.id ~= "sleep" then
    y = y - layout.label(ui, y, "Tired: work goes " .. (100 - pace) .. "% slower. " .. (#why > 1 and why[1] == "stretch" and "Half an hour's break helps with part of that." or TIRED[why[1]]), { font = "small", color = theme.red }) - 2
  end
  local todo = sim.todo(story)
  if todo.carried > 0 then
    y = y - layout.label(ui, y, "Carried over: " .. clock.hm(todo.carried) .. (todo.today > 0 and (", on top of " .. clock.hm(todo.today) .. " booked today.") or ". It piles up until you do it."),
      { font = "small", color = theme.red }) - 2
  end
  if view.next_commitment then
    local n = view.next_commitment
    local inside = n.start <= story.minute
    y = y - layout.label(ui, y, "Next commitment: " .. n.title .. " " .. clock.fmt(n.start) .. "-" .. clock.fmt(n.finish) ..
      (inside and " (now)" or (", " .. text.until_text(n.start - story.minute))), { font = "small" }) - 2
  else
    y = y - layout.label(ui, y, "Nothing else is committed today.", { font = "small", color = theme.muted }) - 2
  end
  local last = text.describe_last(story)
  if last then y = y - layout.label(ui, y, last, { font = "small", color = theme.green }) - 6 end
  y = y - layout.label(ui, y, moments.hope_line(story), { font = "small", color = theme.story }) - 4
  y = tips.show(ui, ctx, "activities", "Start does the next thing on your timetable. Follow the plan keeps going " ..
    "until a decision, a surprise or the end of the day. Menus and exploring cost no time.", y - 4)
  if story.minute >= clock.MIDNIGHT then return end -- only sleep is left
  y = other_options(ui, ctx, story, view, y)
  local rest = content.REST.breather
  local row = act.id == "attend" and {} or { { label = rest.label .. " (" .. rest.minutes .. " min)", id = "rest:breather", style = "secondary",
    font = "small", run = function() ctx.story_rest("breather", nil) end } }
  -- when the main button already finishes the day there is no second one
  if act.id ~= "sleep" then
    row[#row + 1] = { label = "End the day early", id = "act:end_day", style = "secondary", font = "small",
      run = function() ctx.story_end_day_request(args) end }
  end
  layout.footer(ui, y - 2, 36, row, { gap = 6, drop = -2 })
end

return M
