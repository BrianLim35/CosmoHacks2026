-- The fictional student-life fortnight ("story mode"). Pure Lua over the
-- `story` section of the save; it never reads or writes the player's real
-- plan. Numbers are illustrative game values, not measurements.
--
-- Stress is a 0-10 game meter for the fictional student only. It rises with
-- deadline pressure, missed deadlines and late nights, and falls with rest,
-- exercise, time with people and unused hours.
--
-- The semester is planned in advance and then LOCKED. Before it starts the
-- player builds a draft plan (story/plan.lua). Confirming it freezes an
-- immutable baseline; from then on only actual execution is recorded
-- (state.exec) and nothing can edit the baseline. See docs/locked-semester.md.
local profile_mod = require "story.profile"
local events = require "story.events"
local plan_mod = require "story.plan"
local evaluate = require "story.evaluate"

local M = {}

M.VERSION = 2
M.DAYS = 14
M.BASE_HOURS = { light = 8, standard = 7.5, heavy = 7 }
M.MIN_HOURS = 2
M.EVENT_CHANCE = 0.6
M.LOG_SIZE = 12
M.BANDS = {
  { max = 3.5, id = "calm", label = "Calm" },
  { max = 6.5, id = "stretched", label = "Stretched" },
  { max = 10, id = "overloaded", label = "Overloaded" },
}
M.RECOVERY = {
  breather = { label = "Take a proper break", hours = 1, stress = -1, place = nil, per_day = 2 },
  exercise = { label = "Exercise", hours = 1, stress = -2, place = "rec", per_day = 1 },
  call_home = { label = "Call someone you trust", hours = 0.5, stress = -1, place = "home", per_day = 1 },
}
M.LATE_NIGHT = { hours = 2, stress = 1, next_day = -2 }

-- Coursework for the (compressed) semester, by course load. due = fictional
-- day number. `hours` is what the work really takes on average; the student
-- never sees it. They estimate, and the real need varies around it.
local COURSEWORK = {
  { key = "problem_set", title = "Problem set", place = "lecture", hours = 3, due = 3, important = true },
  { key = "essay", title = "Essay draft", place = "library", hours = 6, due = 6, important = true },
  { key = "lab", title = "Lab report", place = "library", hours = 5, due = 10, important = true, loads = { standard = true, heavy = true } },
  { key = "group", title = "Group project slides", place = "student", hours = 4, due = 12 },
  { key = "quiz", title = "Revise for quiz", place = "library", hours = 3, due = 13, important = true, loads = { heavy = true } },
}
M.NEED_MIN_FACTOR, M.NEED_SPREAD = 0.8, 0.8 -- real need = hours x (0.8 .. 1.6)

---------------------------------------------------------------------------
-- Seeded random numbers (Park-Miller), so a fortnight can be replayed.
---------------------------------------------------------------------------
local function next_random(state)
  state.rng = (state.rng * 16807) % 2147483647
  return state.rng / 2147483647
end
M.random = next_random

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function log(state, text)
  table.insert(state.log, 1, "Day " .. state.day .. ": " .. text)
  while #state.log > M.LOG_SIZE do table.remove(state.log) end
end

local function round_half(v) return math.floor(v * 2 + 0.5) / 2 end

-- Execution tasks: what actually has to be done. `need` is the real effort,
-- hidden from the player; `estimate` is the baseline figure they chose.
local function add_task(state, t)
  local task = { id = state.next_task_id, key = t.key, title = t.title, place = t.place, need = t.need, done = 0,
    due = t.due, base_due = t.due, status = "open", fixed_day = t.fixed_day, estimate = t.estimate,
    important = t.important, unplanned = t.unplanned }
  state.next_task_id = state.next_task_id + 1
  state.tasks[#state.tasks + 1] = task
  return task
end

function M.find_task(state, key_or_id)
  for _, t in ipairs(state.tasks) do
    if t.key == key_or_id or t.id == key_or_id then return t end
  end
  return nil
end

function M.active_conditions(state)
  local out = {}
  for _, c in ipairs(state.conditions) do
    if c.persistent or (c.starts <= state.day) then out[#out + 1] = c end
  end
  return out
end

function M.band(state)
  for _, b in ipairs(M.BANDS) do
    if state.stress <= b.max then return b end
  end
  return M.BANDS[#M.BANDS]
end

-- Hours the fictional student can use today, before choices.
function M.capacity(state)
  local hours = M.BASE_HOURS[state.profile.load]
  for _, c in ipairs(M.active_conditions(state)) do hours = hours + c.hours end
  if M.band(state).id == "overloaded" then hours = hours - 1 end
  return math.max(M.MIN_HOURS, hours)
end

function M.phase(state) return state.phase end
local LOCKED = "The semester has started, so the timetable is locked. Use what you learn in the next semester's plan."

---------------------------------------------------------------------------
-- Execution record (never touches the baseline)
---------------------------------------------------------------------------
local function ledger(state)
  local d = state.exec.days[state.day]
  if not d then
    d = { worked = {}, planned = 0, kept = 0, missed = 0, buffer_used = 0, free_used = 0, displaced = 0 }
    state.exec.days[state.day] = d
  end
  return d
end

-- Hours spent beyond a task's slot today come from contingency time first,
-- then reserved free time, and otherwise displace other planned work.
local function consume_flex(state, hours, order)
  local d = ledger(state)
  local rest = hours
  for _, kind in ipairs(order) do
    local planned = (kind == "buffer" and state.baseline.buffer or state.baseline.free)[state.day] or 0
    local used = kind == "buffer" and d.buffer_used or d.free_used
    local take = math.min(rest, math.max(0, planned - used))
    if take > 0 then
      if kind == "buffer" then
        d.buffer_used = d.buffer_used + take
        state.exec.buffer_used = state.exec.buffer_used + take
      else
        d.free_used = d.free_used + take
        state.exec.free_used = state.exec.free_used + take
      end
      rest = rest - take
    end
  end
  if rest > 1e-9 then
    d.displaced = d.displaced + rest
    state.exec.displaced = state.exec.displaced + rest
  end
end

local function start_day(state)
  state.hours_left = M.capacity(state)
  state.recovered = {}
  state.late_night = false
  state.worked_today = 0
  local d = ledger(state)
  for _, item in ipairs(state.baseline.items) do
    if not item.fixed_day then
      local h = item.alloc[state.day] or 0
      d.planned = d.planned + h
      state.exec.planned_total = state.exec.planned_total + h
    end
  end
  -- Fixed commitments (job shifts) take their time first.
  for _, t in ipairs(state.tasks) do
    if t.fixed_day == state.day and t.status == "open" then
      local used = math.min(t.need, state.hours_left)
      state.hours_left = state.hours_left - used
      t.done, t.status, t.finished_day = t.need, "done", state.day
      log(state, t.title .. " (" .. t.need .. " h, fixed)")
    end
  end
end

local function choose_event(state)
  local list = events.eligible(state.profile, state)
  if #list == 0 then return nil end
  local total = 0
  for _, e in ipairs(list) do total = total + e.weight end
  local roll = next_random(state) * total
  for _, e in ipairs(list) do
    roll = roll - e.weight
    if roll <= 0 then return e end
  end
  return list[#list]
end

-- An event arrives on most days from day 2; the first is guaranteed by day 2
-- so every semester shows one early.
local function maybe_event(state)
  if state.pending or state.day < 2 or state.finished then return nil end
  local first = next(state.seen) == nil
  if not first and next_random(state) > M.EVENT_CHANCE then return nil end
  local event = choose_event(state)
  if not event then return nil end
  state.seen[event.id] = true
  state.pending = { event = event.id, place = event.place, day = state.day }
  return event
end

---------------------------------------------------------------------------
-- Planning phase
---------------------------------------------------------------------------
-- opts.exact_need: real effort equals the template hours (deterministic tests).
-- opts.previous: summary of an earlier semester, shown as hints while planning.
function M.new(profile, seed, opts)
  opts = opts or {}
  local clean, reason = profile_mod.validate(profile)
  if not clean then return nil, reason end
  seed = math.floor(tonumber(seed) or 1) % 2147483646 + 1
  local state = {
    version = M.VERSION, phase = "planning", profile = clean, seed = seed, rng = seed, day = 1, days = M.DAYS,
    stress = 2, insight = 0, tasks = {}, conditions = {}, seen = {}, log = {}, next_task_id = 1,
    pending = nil, finished = false, reviews = {}, need = {}, previous = opts.previous,
    stats = { on_time = 0, late = 0, missed = 0, rest_days = 0, late_nights = 0, decisions = 0, peak_stress = 2 },
    exec = { days = {}, planned_total = 0, kept = 0, missed = 0, freed = 0, buffer_used = 0, free_used = 0,
      displaced = 0, lost_unavoidable = 0, lost_voluntary = 0, events = {} },
    hours_left = 0, recovered = {},
  }
  local items = {}
  for _, t in ipairs(COURSEWORK) do
    if not t.loads or t.loads[clean.load] then
      local factor = opts.exact_need and 1 or (M.NEED_MIN_FACTOR + next_random(state) * M.NEED_SPREAD)
      state.need[t.key] = math.max(1, round_half(t.hours * factor))
      items[#items + 1] = { key = t.key, title = t.title, place = t.place, estimate = t.hours, due = t.due,
        important = t.important, typical = { lo = round_half(t.hours * 0.9), hi = math.ceil(t.hours * 1.5 * 2) / 2 } }
    end
  end
  if clean.job ~= "none" then
    local days = clean.job == "weekend" and { 6, 7, 13, 14 } or { 2, 4, 9, 11 }
    for _, d in ipairs(days) do
      items[#items + 1] = { key = "shift" .. d, title = "Cafe shift", place = "work", estimate = 4, due = d,
        fixed_day = d, alloc = { [d] = 4 } }
      state.need["shift" .. d] = 4
    end
  end
  state.plan = plan_mod.new_draft(items)
  return state
end

local function planning_only(state)
  if state.phase ~= "planning" then return nil, LOCKED end
  return true
end

function M.plan_capacity(state) return M.BASE_HOURS[state.profile.load] end

function M.plan_set_estimate(state, key, hours)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return plan_mod.set_estimate(state.plan, key, hours)
end
function M.plan_set_alloc(state, key, day, hours)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return plan_mod.set_alloc(state.plan, key, day, hours, state.days)
end
function M.plan_set_buffer(state, day, hours)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return plan_mod.set_buffer(state.plan, day, hours, state.days)
end
function M.plan_set_free(state, day, hours)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return plan_mod.set_free(state.plan, day, hours, state.days)
end
function M.plan_autospread(state, key)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return plan_mod.autospread(state.plan, key, M.plan_capacity(state) - 1, state.days)
end
function M.plan_warnings(state)
  if state.phase ~= "planning" then return {} end
  return plan_mod.warnings(state.plan, M.plan_capacity(state), state.days)
end

-- A sensible starting plan: every estimate spread before its deadline, one
-- contingency hour and one free hour on most days.
function M.auto_plan(state)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  local capacity = M.plan_capacity(state)
  for day = 1, state.days do
    plan_mod.set_buffer(state.plan, day, 0.5, state.days)
    plan_mod.set_free(state.plan, day, 1, state.days)
  end
  for _, item in ipairs(state.plan.items) do
    if not item.fixed_day then plan_mod.autospread(state.plan, item.key, capacity, state.days) end
  end
  return true
end

-- Locks the semester. The draft becomes the immutable baseline and execution
-- begins on day 1. This cannot be undone.
function M.confirm_plan(state)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.baseline = plan_mod.freeze(state.plan)
  state.plan = nil
  state.phase = "locked"
  for _, item in ipairs(state.baseline.items) do
    add_task(state, { key = item.key, title = item.title, place = item.place, due = item.due, need = state.need[item.key],
      estimate = item.estimate, important = item.important, fixed_day = item.fixed_day })
  end
  state.day = 1
  start_day(state)
  return true
end

local function change_stress(state, delta)
  state.stress = clamp(state.stress + delta, 0, 10)
  state.stats.peak_stress = math.max(state.stats.peak_stress, state.stress)
end

function M.open_tasks(state, place)
  local out = {}
  if state.phase == "planning" then return out end
  for _, t in ipairs(state.tasks) do
    if t.status ~= "done" and not t.fixed_day and (not place or t.place == place) then out[#out + 1] = t end
  end
  table.sort(out, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.id < b.id end)
  return out
end

-- Hours the baseline set aside for this task today, and how many remain.
function M.planned_today(state, key)
  if not state.baseline then return 0, 0 end
  local planned = plan_mod.planned_on(state.baseline, key, state.day)
  local worked = ledger(state).worked[key] or 0
  return planned, math.max(0, planned - worked)
end

-- Spends hours on a story task. Returns true or nil, reason. Work beyond the
-- planned slot is allowed; it is paid for from contingency, free time or
-- other planned work. The baseline itself never changes.
function M.work(state, task_id, hours)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  local task = M.find_task(state, task_id)
  if not task or task.status == "done" or task.fixed_day then return nil, "Nothing to work on." end
  hours = math.min(hours, task.need - task.done)
  if hours <= 0 then return nil, "Already finished." end
  if state.hours_left + 1e-9 < hours then return nil, "Not enough time left today." end
  local _, remaining_slot = M.planned_today(state, task.key)
  local extra = math.max(0, hours - remaining_slot)
  if extra > 0 then consume_flex(state, extra, { "buffer", "free" }) end
  local d = ledger(state)
  d.worked[task.key] = (d.worked[task.key] or 0) + hours
  state.hours_left = state.hours_left - hours
  state.worked_today = state.worked_today + hours
  task.done = task.done + hours
  if task.done >= task.need - 1e-9 then
    task.status, task.finished_day = "done", state.day
    if evaluate.met_deadline(task) then
      state.stats.on_time = state.stats.on_time + 1
      state.insight = state.insight + 2
      log(state, "Finished " .. task.title .. " on time")
    else
      state.stats.late = state.stats.late + 1
      log(state, "Finished " .. task.title .. " late")
    end
  end
  return true
end

function M.recover(state, kind, at_place)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  local r = M.RECOVERY[kind]
  if not r then return nil, "Unknown activity." end
  if r.place and r.place ~= at_place then return nil, "Do this at the right place." end
  if (state.recovered[kind] or 0) >= r.per_day then return nil, "Already done today." end
  if state.hours_left + 1e-9 < r.hours then return nil, "Not enough time left today." end
  consume_flex(state, r.hours, { "free" })
  state.hours_left = state.hours_left - r.hours
  state.recovered[kind] = (state.recovered[kind] or 0) + 1
  change_stress(state, r.stress)
  log(state, r.label)
  return true
end

-- Staying up late buys time today at the cost of tomorrow and stress. The game
-- never rewards it with insight.
function M.work_late(state)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  if state.late_night then return nil, "Already stayed up late tonight." end
  state.late_night = true
  state.hours_left = state.hours_left + M.LATE_NIGHT.hours
  change_stress(state, M.LATE_NIGHT.stress)
  state.stats.late_nights = state.stats.late_nights + 1
  state.conditions[#state.conditions + 1] = { id = "tired", label = "Tired after a late night",
    hours = M.LATE_NIGHT.next_day, days = 1, starts = state.day + 1 }
  log(state, "Stayed up late (+2 h tonight, less tomorrow)")
  return true
end

-- Applies an event's effects to the EXECUTION of the semester. Deadlines and
-- extra work live in the execution tasks; the baseline is never touched.
-- Returns the hours the event cost.
local function apply(state, effects, unavoidable)
  local lost = 0
  if effects.hours then
    state.hours_left = math.max(0, state.hours_left + effects.hours)
    if effects.hours < 0 then lost = lost - effects.hours end
  end
  if effects.stress then change_stress(state, effects.stress) end
  if effects.insight then state.insight = state.insight + effects.insight end
  if effects.condition then
    local c = {}
    for k, v in pairs(effects.condition) do c[k] = v end
    c.starts = c.persistent and state.day or state.day + 1
    -- A persistent condition also applies today if it started today.
    if c.persistent then state.hours_left = math.max(0, state.hours_left + c.hours) end
    state.conditions[#state.conditions + 1] = c
    if c.hours < 0 and not c.persistent then lost = lost - c.hours * (c.days or 1) end
  end
  if effects.task then
    local t = {}
    for k, v in pairs(effects.task) do t[k] = v end
    t.due = state.day + effects.task.due
    t.need, t.estimate, t.unplanned = effects.task.hours, effects.task.hours, true
    add_task(state, t)
  end
  if effects.move_due then
    local task = M.find_task(state, effects.move_due.key)
    if task and task.status ~= "done" then
      task.due = math.max(state.day, task.due + effects.move_due.days)
      if unavoidable and effects.move_due.days < 0 then task.shifted_unavoidable = true end
    end
  end
  return lost
end

function M.pending_event(state)
  return state.pending and events.get(state.pending.event) or nil
end

local function best_insight(event)
  local best = 0
  for _, o in ipairs(event.options) do best = math.max(best, o.effects.insight or 0) end
  return best
end

-- How good a response was, 0..1, from the insight each option is worth.
local function response_quality(event, option)
  local best = best_insight(event)
  if best <= 0 then return 0.7 end
  return clamp(((option.effects.insight or 0) / best) * 0.8 + 0.2, 0, 1)
end

local function record_event(state, event, option_id, quality, lost)
  local e = state.exec
  e.events[#e.events + 1] = { id = event.id, day = state.day, option = option_id, unavoidable = event.unavoidable == true,
    quality = quality, lost = lost }
  if event.unavoidable then e.lost_unavoidable = e.lost_unavoidable + lost else e.lost_voluntary = e.lost_voluntary + lost end
end

function M.choose(state, option_id)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  local event = M.pending_event(state)
  if not event then return nil, "No event waiting." end
  for _, option in ipairs(event.options) do
    if option.id == option_id then
      local lost = apply(state, option.effects, event.unavoidable)
      record_event(state, event, option.id, response_quality(event, option), lost)
      state.pending = nil
      state.stats.decisions = state.stats.decisions + 1
      log(state, event.title .. ": " .. option.label)
      return option
    end
  end
  return nil, "Unknown choice."
end

-- Resolves a persistent condition at its place.
function M.resolve(state, condition_id, at_place)
  for i, c in ipairs(state.conditions) do
    if c.id == condition_id and c.persistent then
      if c.resolve.place ~= at_place then return nil, "Sort this out at the right place." end
      if state.hours_left + 1e-9 < c.resolve.hours then return nil, "Not enough time left today." end
      state.hours_left = state.hours_left - c.resolve.hours
      table.remove(state.conditions, i)
      state.insight = state.insight + 2
      log(state, c.resolve.label .. ": resolved")
      return true
    end
  end
  return nil, "Nothing to resolve."
end

-- Compares the day's planned slots with the work actually done. A shortfall is
-- recorded as missed time (the work stays open and is NOT rescheduled); a slot
-- of a finished task is freed time.
local function settle_day(state)
  local d = ledger(state)
  for _, item in ipairs(state.baseline.items) do
    local planned = item.alloc[state.day] or 0
    if planned > 0 and not item.fixed_day then
      local worked = math.min(planned, d.worked[item.key] or 0)
      local short = planned - worked
      d.kept = d.kept + worked
      state.exec.kept = state.exec.kept + worked
      if short > 1e-9 then
        local t = M.find_task(state, item.key)
        if t and t.status == "done" then
          state.exec.freed = state.exec.freed + short
        else
          d.missed = d.missed + short
          state.exec.missed = state.exec.missed + short
        end
      end
    end
  end
end

-- Ends the fictional day: deadlines, stress and conditions, then the next day.
-- Returns a short list of what happened overnight.
function M.end_day(state)
  if state.finished or state.phase ~= "locked" then return {} end
  local notes = {}
  if state.pending then
    -- An ignored event still happens: its first option is applied.
    local event = M.pending_event(state)
    if event.unavoidable then
      local lost = apply(state, event.options[1].effects, true)
      record_event(state, event, event.options[1].id, 0.5, lost)
      notes[#notes + 1] = event.title .. " happened anyway"
    else
      record_event(state, event, "ignored", 0.4, 0)
      notes[#notes + 1] = event.title .. ": no answer given, the moment passed"
    end
    state.pending = nil
  end
  settle_day(state)
  local tomorrow_pressure = 0
  for _, t in ipairs(state.tasks) do
    if t.status == "open" and not t.fixed_day then
      if t.due == state.day then
        t.status = "overdue"
        state.stats.missed = state.stats.missed + 1
        change_stress(state, 1.5)
        notes[#notes + 1] = t.title .. " missed its deadline"
      elseif t.due > state.day and t.due <= state.day + 2 then
        tomorrow_pressure = tomorrow_pressure + (t.need - t.done)
      end
    end
  end
  if tomorrow_pressure > M.BASE_HOURS[state.profile.load] then
    change_stress(state, 1)
    notes[#notes + 1] = "Deadlines are bunching up"
  end
  local rested = next(state.recovered) ~= nil
  if rested then state.stats.rest_days = state.stats.rest_days + 1 end
  -- Spare time only relaxes when nothing is pressing.
  if state.hours_left >= 2 and tomorrow_pressure == 0 and #notes == 0 then change_stress(state, -0.5) end
  if not rested and state.worked_today >= 6 then change_stress(state, 0.5) end
  -- Temporary conditions count down; persistent ones stay until resolved.
  local kept = {}
  for _, c in ipairs(state.conditions) do
    if c.persistent then
      kept[#kept + 1] = c
    elseif c.starts > state.day then
      kept[#kept + 1] = c
    else
      c.days = c.days - 1
      if c.days > 0 then kept[#kept + 1] = c else notes[#notes + 1] = c.label .. " is over" end
    end
  end
  state.conditions = kept
  -- Weekly reviews: feedback only. They read the record and change nothing.
  if state.day % 7 == 0 then
    local week = state.day / 7
    state.reviews[week] = evaluate.review(state, week)
    notes[#notes + 1] = "Week " .. week .. " review is ready"
  end
  state.day = state.day + 1
  if state.day > state.days then
    state.finished = true
    state.phase = "finished"
    state.day = state.days
    state.result = evaluate.evaluate(state)
    notes[#notes + 1] = "The semester is over"
    return notes
  end
  start_day(state)
  local event = maybe_event(state)
  if event then notes[#notes + 1] = "Someone at the " .. event.place .. " wants to talk" end
  return notes
end

-- What the campus figure should look like for this stress level.
function M.pose(state)
  local s = state and state.stress or 0
  return { slump = clamp((s - 3) / 7, 0, 1), speed = 1 - clamp((s - 5) / 5, 0, 1) * 0.3 }
end

function M.summary(state)
  local s = state.stats
  local lines = {
    "Finished on time: " .. s.on_time .. "   Late: " .. s.late .. "   Missed: " .. s.missed,
    "Days with rest: " .. s.rest_days .. " of " .. state.days .. "   Late nights: " .. s.late_nights,
    "Decisions made: " .. s.decisions .. "   Highest stress: " .. string.format("%.1f", s.peak_stress) .. " / 10",
  }
  local lesson = state.result and state.result.lessons[1] or "A semester completed."
  return lines, lesson
end

M.evaluate = function(state)
  if state.phase ~= "finished" then return nil, "The semester is not over yet." end
  return state.result
end

-- Builds a fresh planning state for the next semester, carrying a short
-- summary of this one so its lessons show up as hints. The finished semester
-- is left as it was.
function M.next_semester(old, seed)
  if old.phase ~= "finished" or not old.result then return nil, "Finish the semester first." end
  local estimates = {}
  for _, item in ipairs(old.baseline.items) do
    if not item.fixed_day then
      local t = M.find_task(old, item.key)
      if t then estimates[item.key] = { estimate = item.estimate, need = t.need } end
    end
  end
  return M.new(old.profile, seed or (old.seed + 1), { previous = { overall = old.result.overall,
    bias = old.result.bias, lessons = old.result.lessons, estimates = estimates } })
end

---------------------------------------------------------------------------
-- Saving
---------------------------------------------------------------------------
local PHASES = { planning = true, locked = true, finished = true }

-- Validates a saved story; returns a usable state or nil (and notes issues).
-- A confirmed plan can never be unlocked by saving: a baseline always means a
-- locked (or finished) semester, and a baseline that fails its checksum makes
-- the whole story unreadable rather than silently editable.
function M.sanitize(raw, issues)
  if raw == nil then return nil end
  if type(raw) == "table" and raw.version == 1 then
    issues[#issues + 1] = "an earlier story format was reset (stories now start with a locked semester plan)"
    return nil
  end
  local ok = type(raw) == "table" and raw.version == M.VERSION and profile_mod.validate(raw.profile)
    and type(raw.day) == "number" and type(raw.stress) == "number" and type(raw.tasks) == "table"
    and type(raw.conditions) == "table" and type(raw.seen) == "table" and type(raw.stats) == "table"
    and type(raw.rng) == "number" and type(raw.hours_left) == "number" and type(raw.exec) == "table"
    and type(raw.exec.days) == "table" and type(raw.exec.events) == "table" and type(raw.need) == "table"
  if not ok then
    issues[#issues + 1] = "the story could not be read"
    return nil
  end
  if raw.baseline ~= nil then
    if not plan_mod.verify(raw.baseline) then
      issues[#issues + 1] = "the saved semester plan failed its integrity check, so the story was not loaded"
      return nil
    end
    raw.plan = nil
    if raw.phase ~= "finished" then raw.phase = "locked" end
  else
    if raw.phase ~= "planning" or type(raw.plan) ~= "table" or type(raw.plan.items) ~= "table" then
      issues[#issues + 1] = "the story had no readable plan"
      return nil
    end
  end
  if not PHASES[raw.phase] then raw.phase = raw.baseline and "locked" or "planning" end
  raw.finished = raw.phase == "finished"
  raw.stress = clamp(raw.stress, 0, 10)
  raw.log = type(raw.log) == "table" and raw.log or {}
  raw.recovered = type(raw.recovered) == "table" and raw.recovered or {}
  raw.reviews = type(raw.reviews) == "table" and raw.reviews or {}
  if raw.phase == "finished" and type(raw.result) ~= "table" then raw.result = evaluate.evaluate(raw) end
  if raw.pending and not (type(raw.pending) == "table" and events.get(raw.pending.event)) then raw.pending = nil end
  return raw
end

return M
