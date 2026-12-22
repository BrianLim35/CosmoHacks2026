-- Real-world progression. Rewards follow-through, rest, replanning and
-- reviews; never hours worked. Rules (documented in docs/progression.md):
--   * XP per task never depends on its duration, and a task pays out once.
--   * At most DAILY_CAP completions count towards XP per day.
--   * Rest kept counts once per day; skipping or a rough day never costs XP.
--   * Replanning an overdue or due-today task earns a little (capped per day).
--   * Earned XP, place levels and achievements never decrease.
local dates = require "planner.dates"
local categories = require "planner.categories"
local locations = require "campus.locations"

local M = {}

M.DAILY_CAP = 5
M.REPLAN_CAP = 3
M.XP = { done = 10, done_late = 6, partial = 4, academic = 5, career = 5, rest = 8, replan = 3, review = 20 }
M.LEVEL_DAYS = { 1, 4, 10 }      -- distinct follow-through days for place levels 1..3
M.CHARACTER_STEP = 100           -- XP per character level

M.SKILLS = {
  { id = "time", label = "Time management" },
  { id = "academic", label = "Academic planning" },
  { id = "career", label = "Career preparation" },
  { id = "wellbeing", label = "Personal wellbeing" },
  { id = "adaptability", label = "Adaptability" },
  { id = "sustainable", label = "Sustainable productivity" },
}

M.ACHIEVEMENTS = {
  { id = "first_plan", title = "First plan", text = "Added a first real task." },
  { id = "first_done", title = "Follow-through", text = "Finished a first task." },
  { id = "rest_three", title = "Rest is part of the plan", text = "Kept protected rest on three days." },
  { id = "replanner", title = "Replanner", text = "Moved an overdue or due-today task instead of dropping it." },
  { id = "kind_week", title = "Kind to yourself", text = "Marked a rough day and adjusted the plan." },
  { id = "first_review", title = "Looking back", text = "Completed a weekly review." },
  { id = "balanced_week", title = "Balanced week", text = "Reviewed a week with rest and no overloaded day." },
}

function M.new_state()
  local xp = {}
  for _, skill in ipairs(M.SKILLS) do xp[skill.id] = 0 end
  return { xp = xp, counted = {}, replans = {}, place_days = {}, rest_days = {}, achievements = {}, paid = {}, bonus = {} }
end

local function ensure(real)
  real.progress = real.progress or M.new_state()
  return real.progress
end

local function unlock(p, id, today, events)
  if not p.achievements[id] then
    p.achievements[id] = today
    for _, a in ipairs(M.ACHIEVEMENTS) do
      if a.id == id then events[#events + 1] = { kind = "achievement", text = a.title } end
    end
  end
end

local function give(p, skill, amount, events)
  if amount <= 0 then return end
  p.xp[skill] = (p.xp[skill] or 0) + amount
  events[#events + 1] = { kind = "xp", skill = skill, amount = amount }
end

local function count_keys(t)
  local n = 0
  for _ in pairs(t or {}) do n = n + 1 end
  return n
end

function M.on_task_added(real, today)
  local p, events = ensure(real), {}
  unlock(p, "first_plan", today, events)
  return events
end

-- Called after a task's status changes. Pays the difference between what the
-- task has already earned and what its new status is worth.
function M.on_status(real, task, today)
  local p, events = ensure(real), {}
  if task.status ~= "done" and task.status ~= "partial" then return events end
  local category = categories.get(task.category)
  local place = locations.for_category(task.category)
  if place then
    p.place_days[place.id] = p.place_days[place.id] or {}
    p.place_days[place.id][today] = true
  end
  if category.rest and task.status == "done" and not p.rest_days[today] then
    p.rest_days[today] = true
    give(p, "wellbeing", M.XP.rest, events)
    if count_keys(p.rest_days) >= 3 then unlock(p, "rest_three", today, events) end
  end
  local key = tostring(task.id)
  local already = p.paid[key] or 0
  local late = task.scheduled and task.scheduled < today
  local worth = task.status == "partial" and M.XP.partial or (late and M.XP.done_late or M.XP.done)
  if worth > already then
    local counted = p.counted[today] or 0
    if already == 0 and counted >= M.DAILY_CAP then
      events[#events + 1] = { kind = "cap" }
    else
      if already == 0 then p.counted[today] = counted + 1 end
      give(p, "time", worth - already, events)
      p.paid[key] = worth
      if task.status == "done" and not p.bonus[key] then
        p.bonus[key] = true
        if category.academic and (not task.due or today <= task.due) then give(p, "academic", M.XP.academic, events) end
        if category.career then give(p, "career", M.XP.career, events) end
      end
    end
  end
  if task.status == "done" then unlock(p, "first_done", today, events) end
  return events
end

-- Called when a task is moved to another day. Only replanning something that
-- was due today or overdue counts, so shuffling future tasks earns nothing.
function M.on_replan(real, task, previous_date, today)
  local p, events = ensure(real), {}
  local was_pressing = previous_date and previous_date <= today
  if not was_pressing then return events end
  local n = p.replans[today] or 0
  if n < M.REPLAN_CAP then
    p.replans[today] = n + 1
    give(p, "adaptability", M.XP.replan, events)
  end
  unlock(p, "replanner", today, events)
  if real.days[today] and real.days[today].rough then unlock(p, "kind_week", today, events) end
  return events
end

function M.on_rough_day(real, today)
  local p, events = ensure(real), {}
  if (p.replans[today] or 0) > 0 then unlock(p, "kind_week", today, events) end
  return events
end

function M.review_done(real, week_start)
  return real.reviews[week_start] ~= nil
end

function M.on_review(real, week_start, week, today)
  local p, events = ensure(real), {}
  if real.reviews[week_start] then return events end
  real.reviews[week_start] = { completed = today }
  give(p, "sustainable", M.XP.review, events)
  unlock(p, "first_review", today, events)
  if week.totals.rest_days > 0 and week.totals.overloaded_days == 0 and week.totals.planned > 0 then
    unlock(p, "balanced_week", today, events)
  end
  return events
end

function M.total_xp(real)
  local p, total = ensure(real), 0
  for _, v in pairs(p.xp) do total = total + v end
  return total
end

function M.character_level(real)
  local total = M.total_xp(real)
  return math.floor(total / M.CHARACTER_STEP) + 1, total % M.CHARACTER_STEP, M.CHARACTER_STEP
end

function M.place_days(real, place_id)
  return count_keys(ensure(real).place_days[place_id])
end

function M.place_level(real, place_id)
  local days, level = M.place_days(real, place_id), 0
  for i, needed in ipairs(M.LEVEL_DAYS) do
    if days >= needed then level = i end
  end
  return level
end

-- What the 3D campus should show for this progress (campus/campus_mesh.lua).
function M.campus_state(real)
  local levels = {}
  for _, place in ipairs(locations.list) do levels[place.id] = M.place_level(real, place.id) end
  return { levels = levels, lamps_lit = count_keys(real.reviews), garden = count_keys(ensure(real).rest_days) }
end

-- Readable list of what was earned, for a short toast.
function M.describe(events)
  local parts = {}
  for _, e in ipairs(events) do
    if e.kind == "xp" then
      for _, s in ipairs(M.SKILLS) do
        if s.id == e.skill then parts[#parts + 1] = "+" .. e.amount .. " " .. s.label end
      end
    elseif e.kind == "achievement" then
      parts[#parts + 1] = "Achievement: " .. e.text
    elseif e.kind == "cap" then
      parts[#parts + 1] = "Saved. Today's progress cap is reached; finished tasks still count for your places."
    end
  end
  return table.concat(parts, "  ")
end

return M
