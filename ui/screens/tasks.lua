-- Task list, optionally for one place, one day or unscheduled tasks.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local locations = require "campus.locations"

local M = {}
local PAGE = 6
local STATUS = { todo = "To do", done = "Done", partial = "Partly done", skipped = "Skipped" }

function M.title(args)
  if args.place then return "Tasks: " .. locations.get(args.place).name end
  if args.date then return "Tasks: " .. dates.short(args.date) end
  if args.unscheduled then return "Unscheduled tasks" end
  return "All tasks"
end

local function select(real, args)
  local show_all = args.show_all
  local wanted = args.place and {} or nil
  if wanted then for _, c in ipairs(locations.get(args.place).categories) do wanted[c] = true end end
  return tasks.filter(real, function(t)
    if not show_all and t.status ~= "todo" then return false end
    if wanted and not wanted[t.category] then return false end
    if args.date and t.scheduled ~= args.date then return false end
    if args.unscheduled and t.scheduled ~= nil then return false end
    return true
  end)
end

function M.build(ui, ctx, args)
  local real, today = ctx.data.real, ctx.today()
  local list = select(real, args)
  local y = layout.TOP
  layout.row(ui, y - 16, 32, {
    { label = "Open tasks", id = "filter:open", font = "small", style = args.show_all and "secondary" or "selected",
      run = function() args.show_all = false; args.page = 1; ctx.render() end },
    { label = "Include finished", id = "filter:all", font = "small", style = args.show_all and "selected" or "secondary",
      run = function() args.show_all = true; args.page = 1; ctx.render() end },
  })
  y = y - 46
  if #list == 0 then
    layout.label(ui, y, "No tasks here yet.", { color = theme.muted })
  end
  local page = args.page or 1
  local first = (page - 1) * PAGE + 1
  for i = first, math.min(#list, first + PAGE - 1) do
    local t = list[i]
    local when = t.scheduled and dates.label(t.scheduled, today) or "Not scheduled"
    local hint = when .. " | " .. layout.minutes(t.minutes) .. " | " .. STATUS[t.status]
    if t.due then hint = hint .. " | due " .. dates.label(t.due, today) end
    if tasks.is_overdue(t, today) then hint = "OVERDUE | " .. hint end
    ui:button(theme.PANEL_X, y - 26, layout.WIDTH, 54, t.title, function() ctx.open("task", { id = t.id }) end,
      { id = "task:" .. t.id, style = "secondary", hint = hint })
    y = y - 62
  end
  local pages = math.max(1, math.ceil(#list / PAGE))
  local draft = {}
  if args.place then draft.category = locations.get(args.place).categories[1] end
  if args.date then draft.scheduled = args.date end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Add a task", id = "tasks:add", run = function() ctx.open("task_edit", { draft = draft, place = args.place }) end },
    { label = "Previous", id = "tasks:prev", style = "secondary", enabled = page > 1,
      run = function() args.page = page - 1; ctx.render() end },
    { label = "Next", id = "tasks:next", style = "secondary", enabled = page < pages,
      run = function() args.page = page + 1; ctx.render() end },
  })
end

return M
