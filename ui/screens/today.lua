-- Daily check-in: one tap per task (Done / Partly / Tomorrow / Skip) and an
-- optional "rough day" note that halves today's capacity without penalty.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local categories = require "planner.categories"

local M = {}
local PAGE = 4

function M.title(args, ctx) return "Today, " .. dates.short(ctx.today()) end

local STATUS_TEXT = { done = "Done", partial = "Partly done", skipped = "Skipped" }

function M.build(ui, ctx, args)
  local real, today = ctx.data.real, ctx.today()
  local y = layout.TOP
  local day = real.days[today] or {}
  ui:text(layout.LEFT, y, "Rough day? It halves today's planned capacity, with no penalty.", { pivot = gui.PIVOT_NW,
    font = "small", color = theme.muted })
  local entries = {}
  for _, reason in ipairs(tasks.ROUGH_REASONS) do
    entries[#entries + 1] = { label = reason, id = "rough:" .. reason, style = day.rough == reason and "selected" or "secondary",
      font = "small", run = function() ctx.set_rough_day(day.rough == reason and nil or reason) end }
  end
  layout.row(ui, y - 38, 30, entries)
  y = y - 64
  if day.rough then
    y = y - layout.label(ui, y, "Marked as a rough day (" .. day.rough .. "). Today's capacity is halved and " ..
      "nothing here counts against you. Move what you can.", { font = "small", color = theme.green }) - 6
  end

  local list = tasks.for_today(real, today)
  local capacity = tasks.daily_capacity_minutes(real, today)
  local planned = 0
  for _, t in ipairs(list) do if t.scheduled == today then planned = planned + t.minutes end end
  local load = "Planned today: " .. layout.minutes(planned) .. " of about " .. layout.minutes(capacity) .. " flexible time"
  if planned > capacity then load = load .. ". OVER: consider moving something." end
  y = y - layout.label(ui, y, load, { font = "small", color = planned > capacity and theme.red or theme.ink }) - 8

  if #list == 0 then
    layout.label(ui, y, "Nothing scheduled today. Add a task, or enjoy the space.", { color = theme.muted })
  end
  local page = args.page or 1
  local first = (page - 1) * PAGE + 1
  for i = first, math.min(#list, first + PAGE - 1) do
    local t = list[i]
    local place = ctx.place_for(t)
    local overdue = tasks.is_overdue(t, today)
    ui:box(theme.PANEL_X, y - 40, layout.WIDTH, 84, theme.panel_alt)
    ui:text(layout.LEFT + 10, y - 8, ui.fit(t.title, layout.WIDTH - 20, "body"), { pivot = gui.PIVOT_NW })
    local meta = categories.get(t.category).label .. " | " .. place.name .. " | " .. layout.minutes(t.minutes)
    if overdue then meta = meta .. " | from " .. dates.label(t.scheduled, today) end
    if t.due then meta = meta .. " | due " .. dates.label(t.due, today) end
    meta = ui.fit(meta, layout.WIDTH - 20, "small")
    ui:text(layout.LEFT + 10, y - 30, meta, { pivot = gui.PIVOT_NW, font = "small", color = overdue and theme.red or theme.muted })
    if t.status == "todo" then
      layout.row(ui, y - 64, 28, {
        { label = "Done", id = "done:" .. t.id, font = "small", run = function() ctx.set_status(t, "done") end },
        { label = "Partly", id = "partial:" .. t.id, font = "small", style = "secondary", run = function() ctx.set_status(t, "partial") end },
        { label = "Tomorrow", id = "move:" .. t.id, font = "small", style = "secondary", run = function() ctx.reschedule(t, dates.add(today, 1)) end },
        { label = "Skip", id = "skip:" .. t.id, font = "small", style = "secondary", run = function() ctx.set_status(t, "skipped") end },
      }, { left = layout.LEFT + 10, width = layout.WIDTH - 20 })
    else
      ui:text(layout.LEFT + 10, y - 64, STATUS_TEXT[t.status], { pivot = gui.PIVOT_W, font = "small", color = theme.green })
      ui:button(layout.RIGHT - 60, y - 64, 100, 28, "Undo", function() ctx.set_status(t, "todo") end,
        { id = "undo:" .. t.id, style = "secondary", font = "small" })
    end
    y = y - 92
  end
  local pages = math.max(1, math.ceil(#list / PAGE))
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Add a task", id = "today:add", run = function() ctx.open("task_edit", { draft = { scheduled = today } }) end },
    { label = "Week plan", id = "today:week", style = "secondary", run = function() ctx.open("week") end },
    { label = pages > 1 and ("Page " .. page .. "/" .. pages) or "Tasks", id = "today:more", style = "secondary",
      run = function()
        if pages > 1 then args.page = page % pages + 1; ctx.render() else ctx.open("tasks") end
      end },
  })
end

return M
