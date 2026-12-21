-- One task: details, check-in, rescheduling, editing and removal. Removing a
-- fixed commitment asks the player to acknowledge it is not cancelled for real.
local theme = require "ui.theme"
local layout = require "ui.layout"
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local categories = require "planner.categories"
local content = require "main.content"

local M = {}
local STATUS = { todo = "To do", done = "Done", partial = "Partly done", skipped = "Skipped" }

function M.title(args, ctx)
  return tasks.get(ctx.data.real, args.id) and "Task" or "Task removed"
end

function M.build(ui, ctx, args)
  local real, today = ctx.data.real, ctx.today()
  local t = tasks.get(real, args.id)
  if not t then
    layout.label(ui, layout.TOP, "This task no longer exists.", { color = theme.muted })
    return
  end
  local y = layout.TOP
  y = y - layout.label(ui, y, t.title, { font = "head" }) - 8
  local category = categories.get(t.category)
  local lines = {
    category.label .. " at " .. ctx.place_for(t).name .. " | " .. layout.minutes(t.minutes),
    "Do on: " .. (t.scheduled and dates.label(t.scheduled, today) or "not scheduled") ..
      (t.due and ("   Due: " .. dates.label(t.due, today)) or ""),
    "Status: " .. STATUS[t.status] .. (t.fixed and " | Fixed commitment" or "") .. (t.weekly and " | Repeats weekly" or ""),
  }
  if t.priority then lines[#lines + 1] = "Supports: " .. content.priorities[t.priority] end
  for _, line in ipairs(lines) do
    y = y - layout.label(ui, y, line, { font = "small", color = theme.muted }) - 4
  end
  y = y - 16

  if args.confirm_remove then
    y = y - layout.label(ui, y, "This is a fixed commitment. Removing it here does not cancel the class or shift in " ..
      "real life; check with the course or employer first.", { font = "small", color = theme.red }) - 10
    layout.row(ui, y - 20, 40, {
      { label = "Remove anyway", id = "remove:confirm", style = "danger", run = function() ctx.remove_task(t, true) end },
      { label = "Keep it", id = "remove:cancel", style = "secondary", run = function() args.confirm_remove = false; ctx.render() end },
    })
    return
  end

  if t.status == "todo" then
    layout.row(ui, y - 20, 40, {
      { label = "Done", id = "t:done", run = function() ctx.set_status(t, "done") end },
      { label = "Partly", id = "t:partial", style = "secondary", run = function() ctx.set_status(t, "partial") end },
      { label = "Skip", id = "t:skip", style = "secondary", run = function() ctx.set_status(t, "skipped") end },
    })
  else
    layout.row(ui, y - 20, 40, {
      { label = "Mark as not done", id = "t:undo", style = "secondary", run = function() ctx.set_status(t, "todo") end },
    })
  end
  y = y - 60
  ui:text(layout.LEFT, y, "Move to", { pivot = gui.PIVOT_NW, font = "small", color = theme.muted })
  local base = t.scheduled or today
  layout.row(ui, y - 36, 34, {
    { label = "Today", id = "m:today", font = "small", style = "secondary", run = function() ctx.reschedule(t, today) end },
    { label = "Tomorrow", id = "m:tomorrow", font = "small", style = "secondary", run = function() ctx.reschedule(t, dates.add(today, 1)) end },
    { label = "+1 day", id = "m:plus", font = "small", style = "secondary", run = function() ctx.reschedule(t, dates.add(base, 1)) end },
    { label = "Unschedule", id = "m:none", font = "small", style = "secondary", run = function() ctx.reschedule(t, nil) end },
  })
  y = y - 80
  layout.row(ui, y, 40, {
    { label = "Edit", id = "t:edit", style = "secondary", run = function()
      ctx.open("task_edit", { id = t.id, draft = { title = t.title, category = t.category, minutes = t.minutes,
        scheduled = t.scheduled, due = t.due, priority = t.priority, fixed = t.fixed, weekly = t.weekly } })
    end },
    { label = "Remove", id = "t:remove", style = "danger", run = function()
      if t.fixed then args.confirm_remove = true; ctx.render() else ctx.remove_task(t, false) end
    end },
  })
end

return M
