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
local tips = require "ui.tips"

local locations = require "campus.locations"
local M = { title = "Activities" }

local function decision_view(ui, ctx, story, args)
  local info = sim.decision_info(story)
  local y = layout.TOP
  y = y - layout.label(ui, y, info.title, { font = "head", color = info.unavoidable and theme.red or theme.story }) - 6
  y = y - layout.label(ui, y, info.text, { font = "small" }) - 6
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
    y = y - layout.label(ui, y, "A made-up student is about to plan a whole semester: first you choose their " ..
      "circumstances, then you plan every day, lock the timetable, and live it. It never touches your real data.",
      { color = theme.story }) - 14
    layout.row(ui, y - 22, 44, { { label = "Create a student", id = "act:new", style = "story", run = function() ctx.open("story_setup") end } })
    return
  end
  if story.phase == "planning" then
    y = y - layout.label(ui, y, story.profile.name .. "'s semester is not planned yet. When you lock the " ..
      "timetable the semester begins.", { color = theme.story }) - 14
    layout.row(ui, y - 22, 44, { { label = "Continue planning", id = "act:plan", style = "story", run = function() ctx.open_root("schedule") end } })
    return
  end
  -- finished
  y = y - layout.label(ui, y, "The semester is over. Your plan scored " .. story.result.overall .. " / 100.", { font = "head" }) - 8
  for _, line in ipairs(sim.summary(story)) do y = y - layout.label(ui, y, line, { font = "small" }) - 4 end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "See the results", id = "act:results", style = "story", run = function() ctx.open_root("performance", { view = "results" }) end },
    { label = "Plan the next semester", id = "act:next", style = "secondary", run = ctx.story_next_semester },
  })
end

local function other_options(ui, ctx, story, y)
  y = y - layout.label(ui, y, "Or do something else now (exercise and friends are at their places):",
    { font = "small", color = theme.muted }) - 2
  local count = 0
  for _, t in ipairs(sim.open_tasks(story)) do
    if count >= 3 or y < layout.BOTTOM + 90 then break end
    count = count + 1
    local due = t.status == "overdue" and "OVERDUE" or ("due day " .. t.due)
    ui:button(theme.PANEL_X, y - 14, layout.WIDTH, 28,
      ui.fit("Work on " .. t.title .. " to " .. clock.fmt(sim.work_until(story, t.key)) .. " (" ..
        (t.status == "overdue" and due or ("day " .. t.due)) .. ")",
        layout.WIDTH - 20, "small"),
      function() ctx.story_work(t.key) end, { id = "work:" .. t.key, style = "secondary", font = "small" })
    y = y - 32
  end
  return y
end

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
  layout.label(ui, y - 28, story.profile.name .. ": " .. sim.band(story).label .. ", stress " ..
    string.format("%.1f", story.stress) .. "/10", { font = "small", color = theme.muted })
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
  if act.until_minute and act.id ~= "skip" then label = label .. " until " .. clock.fmt(act.until_minute) end
  ui:button(theme.PANEL_X, M.START_Y, layout.WIDTH, 52, "Start: " .. label, start,
    { id = "act:start", style = "story", hint = view.up_next and ("Up next: " .. view.up_next) or nil })
  y = M.START_Y - 36
  -- quiet stretches of the plan in one press; it stops whenever you are needed
  if act.id ~= "sleep" then
    ui:button(theme.PANEL_X, y - 12, layout.WIDTH, 28, "Follow the plan until something needs you", function()
      ctx.story_follow(args) end, { id = "act:follow", style = "secondary", font = "small" })
    y = y - 34
  end
  local place = view.place and locations.get(view.place)
  local objective = view.objective and ("Now: " .. view.objective .. (place and (" (" .. place.name .. ")") or ""))
    or "Now: nothing scheduled"
  -- reserved time is only useful if the player knows how to use it
  local RESERVED = { ["Contingency time"] = " - spare time for work that ran long. Use a Work on button below, or skip it.",
    ["Free time"] = " - yours to rest, or to catch up with a Work on button below." }
  if RESERVED[view.objective] and #sim.open_tasks(story) > 0 then objective = objective .. RESERVED[view.objective] end
  y = y - layout.label(ui, y, objective, { color = theme.story }) - 2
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
  y = tips.show(ui, ctx, "activities", "Start does the next thing on your timetable. Follow the plan keeps going " ..
    "until a decision, a surprise or the end of the day. Menus and exploring cost no time.", y - 4)
  y = other_options(ui, ctx, story, y)
  local rest = content.REST.breather
  local row = { { label = rest.label .. " (" .. rest.minutes .. " min)", id = "rest:breather", style = "secondary",
    font = "small", run = function() ctx.story_rest("breather", nil) end } }
  -- when the main button already finishes the day there is no second one
  if act.id ~= "sleep" then
    row[#row + 1] = { label = "End the day early", id = "act:end_day", style = "secondary", font = "small",
      run = function() ctx.story_end_day_request(args) end }
  end
  layout.row(ui, layout.BOTTOM + 8, 36, row, { gap = 6 })
end

return M
