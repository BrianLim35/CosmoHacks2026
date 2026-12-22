-- The player's real tasks and commitments. Pure Lua over the "real" section of
-- the save file (see save/schema.lua); nothing here touches story (fictional)
-- state, and story events never call it.
local dates = require "planner.dates"
local categories = require "planner.categories"

local M = {}

M.TITLE_MAX = 60
M.MIN_MINUTES, M.MAX_MINUTES = 5, 600
M.STATUSES = { todo = true, done = true, partial = true, skipped = true }
M.ROUGH_REASONS = { "Unwell", "Family", "Transport", "Other" }

function M.new_state()
  return {
    tasks = {}, next_id = 1, days = {}, reviews = {},
    profile = { weekly_hours = 20, priorities = {} },
    progress = nil, -- filled by planner/progress.lua
  }
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- Validates task fields; returns a clean copy or nil and a readable reason.
function M.validate(fields)
  local title = type(fields.title) == "string" and trim(fields.title) or ""
  if title == "" then return nil, "Give the task a short title." end
  if #title > M.TITLE_MAX then title = title:sub(1, M.TITLE_MAX) end
  local category = categories.get(fields.category)
  if not category then return nil, "Choose what kind of task this is." end
  local minutes = tonumber(fields.minutes)
  if not minutes or minutes < M.MIN_MINUTES or minutes > M.MAX_MINUTES then
    return nil, "Estimated time must be between 5 minutes and 10 hours."
  end
  for _, key in ipairs({ "scheduled", "due" }) do
    if fields[key] ~= nil and not dates.valid(fields[key]) then return nil, "That date is not valid." end
  end
  local priority = fields.priority
  if priority ~= nil and (type(priority) ~= "number" or priority < 1 or priority > 4) then priority = nil end
  return {
    title = title, category = category.id, minutes = math.floor(minutes + 0.5),
    scheduled = fields.scheduled, due = fields.due, priority = priority,
    fixed = fields.fixed == nil and category.fixed == true or fields.fixed == true,
    weekly = fields.weekly == nil and category.weekly == true or fields.weekly == true,
  }
end

function M.add(real, fields, today)
  local clean, reason = M.validate(fields)
  if not clean then return nil, reason end
  clean.id = real.next_id
  real.next_id = real.next_id + 1
  clean.status = "todo"
  clean.created = today or dates.today()
  clean.moved = 0
  real.tasks[#real.tasks + 1] = clean
  return clean
end

function M.get(real, id)
  for i, task in ipairs(real.tasks) do
    if task.id == id then return task, i end
  end
  return nil
end

function M.update(real, id, fields)
  local task = M.get(real, id)
  if not task then return nil, "That task no longer exists." end
  local merged = {}
  for _, key in ipairs({ "title", "category", "minutes", "scheduled", "due", "priority", "fixed", "weekly" }) do
    if fields[key] ~= nil then merged[key] = fields[key] else merged[key] = task[key] end
  end
  if fields.clear_due then merged.due = nil end
  if fields.clear_scheduled then merged.scheduled = nil end
  local clean, reason = M.validate(merged)
  if not clean then return nil, reason end
  for k, v in pairs(clean) do task[k] = v end
  if fields.clear_due then task.due = nil end
  if fields.clear_scheduled then task.scheduled = nil end
  return task
end

-- Removing a fixed commitment (class, contracted shift) needs explicit
-- acknowledgement that it is not cancelled in real life.
function M.remove(real, id, acknowledged)
  local task, index = M.get(real, id)
  if not task then return false, "That task no longer exists." end
  if task.fixed and not acknowledged then
    return false, "fixed"
  end
  table.remove(real.tasks, index)
  return true
end

-- Records a check-in result. Weekly items schedule their next occurrence.
-- Returns the task and the next occurrence (if one was created).
function M.set_status(real, id, status, today)
  local task = M.get(real, id)
  if not task then return nil end
  if not M.STATUSES[status] then error("tasks.set_status: unknown status " .. tostring(status)) end
  local previous = task.status
  task.status = status
  task.checked_on = status ~= "todo" and (today or dates.today()) or nil
  local next_task
  if task.weekly and not task.repeated and previous == "todo" and status ~= "todo" and task.scheduled then
    task.repeated = true -- once only, even if the check-in is undone and redone
    next_task = M.add(real, {
      title = task.title, category = task.category, minutes = task.minutes,
      scheduled = dates.add(task.scheduled, 7), due = task.due and dates.add(task.due, 7) or nil,
      priority = task.priority, fixed = task.fixed, weekly = true,
    }, today)
  end
  return task, next_task
end

function M.reschedule(real, id, iso)
  local task = M.get(real, id)
  if not task then return nil end
  if iso ~= nil and not dates.valid(iso) then return nil end
  if task.scheduled ~= iso then
    task.scheduled = iso
    task.moved = (task.moved or 0) + 1
  end
  if task.status ~= "todo" then task.status, task.checked_on = "todo", nil end
  return task
end

local function sorted(list)
  table.sort(list, function(a, b)
    local da, db = a.scheduled or a.due or "9999", b.scheduled or b.due or "9999"
    if da ~= db then return da < db end
    return a.id < b.id
  end)
  return list
end

function M.filter(real, predicate)
  local out = {}
  for _, task in ipairs(real.tasks) do
    if predicate(task) then out[#out + 1] = task end
  end
  return sorted(out)
end

-- Today's list: scheduled today, plus unfinished tasks from earlier days.
function M.for_today(real, today)
  return M.filter(real, function(t)
    return t.scheduled == today or (t.status == "todo" and t.scheduled ~= nil and t.scheduled < today)
  end)
end

function M.for_date(real, iso)
  return M.filter(real, function(t) return t.scheduled == iso end)
end

function M.for_categories(real, category_ids)
  local wanted = {}
  for _, id in ipairs(category_ids) do wanted[id] = true end
  return M.filter(real, function(t) return wanted[t.category] end)
end

function M.open_count(real, category_ids, today, horizon_days)
  local n = 0
  for _, task in ipairs(M.for_categories(real, category_ids)) do
    if task.status == "todo" then
      local when = task.scheduled or task.due
      if when and dates.diff(today, when) <= (horizon_days or 0) then n = n + 1 end
    end
  end
  return n
end

function M.is_overdue(task, today)
  return task.status == "todo" and ((task.due and task.due < today) or (task.scheduled and task.scheduled < today))
end

function M.set_rough_day(real, today, reason)
  real.days[today] = real.days[today] or {}
  real.days[today].rough = reason
end

function M.daily_capacity_minutes(real, iso)
  local base = (real.profile.weekly_hours or 20) * 60 / 7
  local day = real.days[iso]
  if day and day.rough then base = base / 2 end
  return math.floor(base + 0.5)
end

-- Planned load per day of the week starting `week_start` (a Monday).
function M.week(real, week_start)
  local days, totals = {}, { planned = 0, done = 0, partial = 0, skipped = 0, todo = 0, rest_days = 0, rough_days = 0,
    overloaded_days = 0 }
  for i = 0, 6 do
    local iso = dates.add(week_start, i)
    local minutes, rest = 0, false
    local list = M.for_date(real, iso)
    for _, task in ipairs(list) do
      minutes = minutes + task.minutes
      totals[task.status] = totals[task.status] + 1
      totals.planned = totals.planned + 1
      if categories.get(task.category).rest and task.status == "done" then rest = true end
    end
    local capacity = M.daily_capacity_minutes(real, iso)
    local rough = real.days[iso] and real.days[iso].rough
    local overloaded = minutes > capacity
    if rest then totals.rest_days = totals.rest_days + 1 end
    if rough then totals.rough_days = totals.rough_days + 1 end
    if overloaded then totals.overloaded_days = totals.overloaded_days + 1 end
    days[#days + 1] = { iso = iso, minutes = minutes, capacity = capacity, tasks = list, rough = rough,
      overloaded = overloaded, rest = rest }
  end
  local unscheduled = M.filter(real, function(t) return t.scheduled == nil and t.status == "todo" end)
  return { days = days, totals = totals, unscheduled = unscheduled }
end

-- One practical suggestion for the weekly review, from the week's facts.
function M.review_suggestion(week)
  local t = week.totals
  if t.planned == 0 then return "Plan two or three small tasks for next week; start with what is due first." end
  if t.overloaded_days > 0 then
    return "Some days were planned beyond your flexible time. Spread tasks out, or plan fewer, next week."
  end
  if t.skipped + t.todo > t.done + t.partial then
    return "More was planned than finished. Next week, plan less and leave a buffer for surprises."
  end
  if t.rest_days == 0 then return "No protected rest was kept. Book one rest block next week like any other task." end
  if t.partial > t.done then return "Many tasks were only partly done. Try longer estimates or smaller tasks." end
  return "This pace looks sustainable. Keep the same amount of work and your rest blocks."
end

return M
