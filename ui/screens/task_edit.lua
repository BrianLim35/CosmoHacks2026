-- Create or edit a real task. The title is typed (custom entry); templates
-- only pre-fill it. args.draft holds the form between redraws; args.id is set
-- when editing an existing task; args.place lists that place's kinds first.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local categories = require "planner.categories"
local locations = require "campus.locations"
local content = require "main.content"

local M = { keeps_input = true }
local STEP = 15
local CHIP_H = 30
local PRIORITY_SHORT = { "Academic", "Belonging", "Career", "Wellbeing" }

function M.title(args) return args.id and "Edit task" or "New task" end

local function init_draft(args)
  local d = args.draft or {}
  args.draft = d
  if not d.model then d.model = { value = d.title or "" } end
  d.category = d.category or (args.place and locations.get(args.place).categories[1]) or "assignment"
  d.minutes = d.minutes or 60
  return d
end

local function shift_date(iso, delta, today)
  return dates.add(iso or today, delta)
end

local function chip_rows(ui, y, items, per_row)
  local rows = math.ceil(#items / per_row)
  for r = 1, rows do
    local row = {}
    for i = (r - 1) * per_row + 1, math.min(#items, r * per_row) do row[#row + 1] = items[i] end
    while #row < per_row do row[#row + 1] = { label = "", id = "pad" .. r .. #row, enabled = false, style = "quiet", run = function() end } end
    layout.row(ui, y - (r - 1) * (CHIP_H + 6), CHIP_H, row, { font = "small", gap = 6 })
  end
  return rows * (CHIP_H + 6)
end

local function save(ctx, args, d)
  local fields = { title = d.model.value, category = d.category, minutes = d.minutes, scheduled = d.scheduled,
    due = d.due, priority = d.priority, fixed = d.fixed, weekly = d.weekly,
    clear_due = d.due == nil, clear_scheduled = d.scheduled == nil }
  local ok, reason
  if args.id then ok, reason = ctx.update_task(args.id, fields) else ok, reason = ctx.add_task(fields) end
  if not ok then d.error = reason; ctx.render() end
end

function M.build(ui, ctx, args)
  local today = ctx.today()
  local d = init_draft(args)
  local category = categories.get(d.category)
  if d.fixed == nil then d.fixed = category.fixed == true end
  if d.weekly == nil then d.weekly = category.weekly == true end
  local y = layout.TOP

  ui:text(layout.LEFT, y, "What is it?", { pivot = gui.PIVOT_NW, font = "small", color = theme.muted })
  ui:field(theme.PANEL_X, y - 36, layout.WIDTH, 36, d.model, { id = "title", placeholder = "Click and type, e.g. Programming assignment",
    max = tasks.TITLE_MAX, on_submit = function() save(ctx, args, d) end })
  y = y - 64
  local template_entries = {}
  for i, tpl in ipairs(categories.templates[d.category] or {}) do
    template_entries[#template_entries + 1] = { label = "Use: " .. tpl[1], id = "tpl:" .. i, style = "secondary",
      run = function() d.model.value = tpl[1]; d.minutes = tpl[2]; ctx.render() end }
  end
  if #template_entries > 0 then
    layout.row(ui, y - 14, 28, template_entries, { font = "small" })
    y = y - 40
  end

  -- Kinds: this place's first, then the rest.
  local order, seen = {}, {}
  if args.place then
    for _, id in ipairs(locations.get(args.place).categories) do order[#order + 1] = id; seen[id] = true end
  end
  for _, c in ipairs(categories.list) do if not seen[c.id] then order[#order + 1] = c.id end end
  local chips = {}
  for _, id in ipairs(order) do
    chips[#chips + 1] = { label = categories.get(id).short, id = "cat:" .. id, style = d.category == id and "selected" or "secondary",
      run = function()
        d.category = id
        d.fixed, d.weekly = nil, nil -- reset to the new kind's defaults
        ctx.render()
      end }
  end
  y = y - chip_rows(ui, y - 14, chips, 4) - 4

  local function line(label, entries)
    ui:text(layout.LEFT, y - 14, label, { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
    layout.row(ui, y - 14, CHIP_H, entries, { font = "small", gap = 4, left = layout.LEFT + 76, width = layout.WIDTH - 76 })
    y = y - CHIP_H - 10
  end
  line("Time", {
    { label = "-" .. STEP .. " min", id = "min:-", style = "secondary", run = function() d.minutes = math.max(tasks.MIN_MINUTES, d.minutes - STEP); ctx.render() end },
    { label = layout.minutes(d.minutes), id = "min:value", style = "quiet", enabled = false, run = function() end },
    { label = "+" .. STEP .. " min", id = "min:+", style = "secondary", run = function() d.minutes = math.min(tasks.MAX_MINUTES, d.minutes + STEP); ctx.render() end },
  })
  line("Do on", {
    { label = "None", id = "sch:none", weight = 1.1, style = d.scheduled == nil and "selected" or "secondary", run = function() d.scheduled = nil; ctx.render() end },
    { label = "<", id = "sch:-", weight = 0.6, style = "secondary", run = function() d.scheduled = shift_date(d.scheduled, -1, today); ctx.render() end },
    { label = d.scheduled and dates.label(d.scheduled, today) or "-", id = "sch:value", weight = 1.9, style = "quiet", enabled = false, run = function() end },
    { label = ">", id = "sch:+", weight = 0.6, style = "secondary", run = function() d.scheduled = shift_date(d.scheduled, d.scheduled and 1 or 0, today); ctx.render() end },
  })
  line("Due", {
    { label = "None", id = "due:none", weight = 1.1, style = d.due == nil and "selected" or "secondary", run = function() d.due = nil; ctx.render() end },
    { label = "<", id = "due:-", weight = 0.6, style = "secondary", run = function() d.due = shift_date(d.due, -1, today); ctx.render() end },
    { label = d.due and dates.label(d.due, today) or "-", id = "due:value", weight = 1.9, style = "quiet", enabled = false, run = function() end },
    { label = ">", id = "due:+", weight = 0.6, style = "secondary", run = function() d.due = shift_date(d.due, d.due and 1 or 0, today); ctx.render() end },
  })
  -- Which term priority (the rehearsal's four) this supports; click again to clear.
  local priority_entries = {}
  for i, name in ipairs(content.priorities) do
    priority_entries[#priority_entries + 1] = { label = PRIORITY_SHORT[i] or name, id = "pri:" .. i,
      style = d.priority == i and "selected" or "secondary",
      run = function() d.priority = d.priority ~= i and i or nil; ctx.render() end }
  end
  line("Supports", priority_entries)
  line("Options", {
    { label = d.weekly and "Weekly: yes" or "Weekly: no", weight = 1, id = "opt:weekly", style = d.weekly and "selected" or "secondary",
      run = function() d.weekly = not d.weekly; ctx.render() end },
    { label = d.fixed and "Fixed (class, shift): yes" or "Fixed (class, shift): no", weight = 2, id = "opt:fixed", style = d.fixed and "selected" or "secondary",
      run = function() d.fixed = not d.fixed; ctx.render() end },
  })
  if d.error then layout.label(ui, y - 2, d.error, { font = "small", color = theme.red }) end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = args.id and "Save changes" or "Add task", id = "edit:save", run = function() save(ctx, args, d) end },
    { label = "Cancel", id = "edit:cancel", style = "secondary", run = ctx.back },
  })
end

return M
