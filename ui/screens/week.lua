-- The week at a glance: planned time per day against flexible time, overload,
-- rough days and rest, plus unscheduled tasks. Shown as text, not colour alone.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"

local M = {}

-- "-", "45m", "2h", "1h30": short enough for a day column.
local function compact(minutes)
  if minutes == 0 then return "-" end
  if minutes < 60 then return minutes .. "m" end
  local h, m = math.floor(minutes / 60), minutes % 60
  return h .. "h" .. (m > 0 and string.format("%02d", m) or "")
end

function M.title(args, ctx)
  local start = args.week or dates.week_start(ctx.today())
  return "Week of " .. dates.short(start)
end

function M.build(ui, ctx, args)
  local real, today = ctx.data.real, ctx.today()
  local start = args.week or dates.week_start(today)
  local week = tasks.week(real, start)
  local col_w = layout.WIDTH / 7
  local top = layout.TOP - 4
  local bar_h = 130
  for i, day in ipairs(week.days) do
    local x = layout.LEFT + col_w * (i - 0.5)
    local is_today = day.iso == today
    ui:box(x, top - 110, col_w - 6, 230, is_today and theme.panel_alt or vmath.vector4(1, 1, 1, 0.6))
    ui:text(x, top - 12, dates.weekday_name(day.iso), { font = "small", color = is_today and theme.blue or theme.ink })
    ui:text(x, top - 32, tostring(tonumber(day.iso:sub(9, 10))), { font = "small", color = theme.muted })
    -- bar: planned minutes against this day's flexible time
    local base_y = top - 182
    ui:box(x, base_y + bar_h / 2, 14, bar_h, vmath.vector4(0.85, 0.85, 0.82, 1))
    local fill = math.min(1.3, day.capacity > 0 and day.minutes / day.capacity or (day.minutes > 0 and 1.3 or 0))
    if fill > 0 then
      ui:box(x, base_y + bar_h * math.min(fill, 1) / 2, 14, bar_h * math.min(fill, 1), day.overloaded and theme.red or theme.blue)
    end
    ui:text(x, base_y - 12, compact(day.minutes), { font = "small" })
    local status = day.overloaded and "OVER" or (day.rough and "ROUGH") or (day.rest and "REST") or ""
    ui:text(x, base_y - 30, status, { font = "small", color = day.overloaded and theme.red or theme.green })
    ui:button(x, top - 110, col_w - 6, 230, "", function() ctx.open("tasks", { date = day.iso, show_all = true }) end,
      { id = "day:" .. day.iso, style = "quiet" })
  end
  local y = top - 240
  local t = week.totals
  y = y - layout.label(ui, y, string.format("%d planned | %d done | %d partly | %d skipped | %d rest days%s",
    t.planned, t.done, t.partial, t.skipped, t.rest_days, t.rough_days > 0 and (" | " .. t.rough_days .. " rough") or ""),
    { font = "small" }) - 6
  y = y - layout.label(ui, y, "Bars show planned time against about " .. layout.minutes(tasks.daily_capacity_minutes(real, "1970-01-05")) ..
    " of flexible time a day (set in Profile). OVER = planned beyond it. Click a day to see its tasks.", { font = "small", color = theme.muted }) - 6
  layout.row(ui, layout.BOTTOM + 60, 36, {
    { label = "Previous week", id = "w:prev", style = "secondary", font = "small", run = function() args.week = dates.add(start, -7); ctx.render() end },
    { label = "This week", id = "w:this", style = "secondary", font = "small", run = function() args.week = nil; ctx.render() end },
    { label = "Next week", id = "w:next", style = "secondary", font = "small", run = function() args.week = dates.add(start, 7); ctx.render() end },
  })
  layout.row(ui, layout.BOTTOM + 10, 40, {
    { label = "Unscheduled (" .. #week.unscheduled .. ")", id = "w:unscheduled", style = "secondary",
      run = function() ctx.open("tasks", { unscheduled = true }) end },
    { label = "Weekly review", id = "w:review", run = function() ctx.open("review", { week = start }) end },
  })
end

return M
