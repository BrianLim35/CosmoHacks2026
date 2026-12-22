-- The fictional student-life fortnight ("story mode"). Pure Lua over the
-- `story` section of the save; it never reads or writes the player's real
-- plan. Numbers are illustrative game values, not measurements.
--
-- Stress is a 0-10 game meter for the fictional student only. It rises with
-- deadline pressure, missed deadlines and late nights, and falls with rest,
-- exercise, time with people and unused hours.
local profile_mod = require "story.profile"
local events = require "story.events"

local M = {}

M.VERSION = 1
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

-- Coursework for the fortnight, by course load. due = fictional day number.
local COURSEWORK = {
  { key = "problem_set", title = "Problem set", place = "lecture", hours = 3, due = 3 },
  { key = "essay", title = "Essay draft", place = "library", hours = 6, due = 6 },
  { key = "lab", title = "Lab report", place = "library", hours = 5, due = 10, loads = { standard = true, heavy = true } },
  { key = "group", title = "Group project slides", place = "student", hours = 4, due = 12 },
  { key = "quiz", title = "Revise for quiz", place = "library", hours = 3, due = 13, loads = { heavy = true } },
}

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

local function add_task(state, t)
  local task = { id = state.next_task_id, key = t.key, title = t.title, place = t.place, hours = t.hours, done = 0,
    due = t.due, status = "open", fixed_day = t.fixed_day }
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

local function start_day(state)
  state.hours_left = M.capacity(state)
  state.recovered = {}
  state.late_night = false
  state.worked_today = 0
  -- Fixed commitments (job shifts) take their time first.
  for _, t in ipairs(state.tasks) do
    if t.fixed_day == state.day and t.status == "open" then
      local used = math.min(t.hours, state.hours_left)
      state.hours_left = state.hours_left - used
      t.done, t.status = t.hours, "done"
      log(state, t.title .. " (" .. t.hours .. " h, fixed)")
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
-- so every fortnight shows one early.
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

function M.new(profile, seed)
  local clean, reason = profile_mod.validate(profile)
  if not clean then return nil, reason end
  seed = math.floor(tonumber(seed) or 1) % 2147483646 + 1
  local state = {
    version = M.VERSION, profile = clean, seed = seed, rng = seed, day = 1, days = M.DAYS,
    stress = 2, insight = 0, tasks = {}, conditions = {}, seen = {}, log = {}, next_task_id = 1,
    pending = nil, finished = false,
    stats = { on_time = 0, late = 0, missed = 0, rest_days = 0, late_nights = 0, decisions = 0, peak_stress = 2 },
  }
  for _, t in ipairs(COURSEWORK) do
    if not t.loads or t.loads[clean.load] then add_task(state, t) end
  end
  if clean.job ~= "none" then
    local days = clean.job == "weekend" and { 6, 7, 13, 14 } or { 2, 4, 9, 11 }
    for _, d in ipairs(days) do
      add_task(state, { title = "Cafe shift", place = "work", hours = 4, due = d, fixed_day = d })
    end
  end
  start_day(state)
  return state
end

local function change_stress(state, delta)
  state.stress = clamp(state.stress + delta, 0, 10)
  state.stats.peak_stress = math.max(state.stats.peak_stress, state.stress)
end

function M.open_tasks(state, place)
  local out = {}
  for _, t in ipairs(state.tasks) do
    if t.status ~= "done" and not t.fixed_day and (not place or t.place == place) then out[#out + 1] = t end
  end
  table.sort(out, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.id < b.id end)
  return out
end

-- Spends hours on a story task. Returns true or nil, reason.
function M.work(state, task_id, hours)
  local task = M.find_task(state, task_id)
  if not task or task.status == "done" or task.fixed_day then return nil, "Nothing to work on." end
  hours = math.min(hours, task.hours - task.done)
  if hours <= 0 then return nil, "Already finished." end
  if state.hours_left + 1e-9 < hours then return nil, "Not enough time left today." end
  state.hours_left = state.hours_left - hours
  state.worked_today = state.worked_today + hours
  task.done = task.done + hours
  if task.done >= task.hours - 1e-9 then
    local on_time = state.day <= task.due
    task.status = "done"
    if on_time then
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
  local r = M.RECOVERY[kind]
  if not r then return nil, "Unknown activity." end
  if r.place and r.place ~= at_place then return nil, "Do this at the right place." end
  if (state.recovered[kind] or 0) >= r.per_day then return nil, "Already done today." end
  if state.hours_left + 1e-9 < r.hours then return nil, "Not enough time left today." end
  state.hours_left = state.hours_left - r.hours
  state.recovered[kind] = (state.recovered[kind] or 0) + 1
  change_stress(state, r.stress)
  log(state, r.label)
  return true
end

-- Staying up late buys time today at the cost of tomorrow and stress. The game
-- never rewards it with insight.
function M.work_late(state)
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

local function apply(state, effects)
  if effects.hours then state.hours_left = math.max(0, state.hours_left + effects.hours) end
  if effects.stress then change_stress(state, effects.stress) end
  if effects.insight then state.insight = state.insight + effects.insight end
  if effects.condition then
    local c = {}
    for k, v in pairs(effects.condition) do c[k] = v end
    c.starts = c.persistent and state.day or state.day + 1
    -- A persistent condition also applies today if it started today.
    if c.persistent then state.hours_left = math.max(0, state.hours_left + c.hours) end
    state.conditions[#state.conditions + 1] = c
  end
  if effects.task then
    local t = {}
    for k, v in pairs(effects.task) do t[k] = v end
    t.due = state.day + effects.task.due
    add_task(state, t)
  end
  if effects.move_due then
    local task = M.find_task(state, effects.move_due.key)
    if task and task.status ~= "done" then
      task.due = math.max(state.day, task.due + effects.move_due.days)
    end
  end
end

function M.pending_event(state)
  return state.pending and events.get(state.pending.event) or nil
end

function M.choose(state, option_id)
  local event = M.pending_event(state)
  if not event then return nil, "No event waiting." end
  for _, option in ipairs(event.options) do
    if option.id == option_id then
      apply(state, option.effects)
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

-- Ends the fictional day: deadlines, stress and conditions, then the next day.
-- Returns a short list of what happened overnight.
function M.end_day(state)
  if state.finished then return {} end
  local notes = {}
  if state.pending then
    -- An ignored event still happens: its first option is applied.
    local event = M.pending_event(state)
    if event.unavoidable then
      apply(state, event.options[1].effects)
      notes[#notes + 1] = event.title .. " happened anyway"
    else
      notes[#notes + 1] = event.title .. ": no answer given, the moment passed"
    end
    state.pending = nil
  end
  local tomorrow_pressure = 0
  for _, t in ipairs(state.tasks) do
    if t.status == "open" and not t.fixed_day then
      if t.due == state.day then
        t.status = "overdue"
        state.stats.missed = state.stats.missed + 1
        change_stress(state, 1.5)
        notes[#notes + 1] = t.title .. " missed its deadline"
      elseif t.due > state.day and t.due <= state.day + 2 then
        tomorrow_pressure = tomorrow_pressure + (t.hours - t.done)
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
  state.day = state.day + 1
  if state.day > state.days then
    state.finished = true
    state.day = state.days
    notes[#notes + 1] = "The fortnight is over"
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
  local lesson
  if s.late_nights >= 3 then
    lesson = "Late nights bought time but cost the next day. Earlier replanning usually beats staying up."
  elseif s.missed > 0 then
    lesson = "A deadline slipped. Moving work earlier, or asking for an extension early, keeps it in reach."
  elseif s.rest_days < 4 then
    lesson = "Little rest this fortnight. Rest is part of a workable plan, not a reward for finishing."
  else
    lesson = "A steady fortnight: work spread out, rest kept, and surprises replanned."
  end
  return lines, lesson
end

-- Validates a saved story; returns a usable state or nil (and notes issues).
function M.sanitize(raw, issues)
  if raw == nil then return nil end
  local ok = type(raw) == "table" and raw.version == M.VERSION and profile_mod.validate(raw.profile)
    and type(raw.day) == "number" and type(raw.stress) == "number" and type(raw.tasks) == "table"
    and type(raw.conditions) == "table" and type(raw.seen) == "table" and type(raw.stats) == "table"
    and type(raw.rng) == "number" and type(raw.hours_left) == "number"
  if not ok then
    issues[#issues + 1] = "the story could not be read"
    return nil
  end
  raw.stress = clamp(raw.stress, 0, 10)
  raw.log = type(raw.log) == "table" and raw.log or {}
  raw.recovered = type(raw.recovered) == "table" and raw.recovered or {}
  if raw.pending and not (type(raw.pending) == "table" and events.get(raw.pending.event)) then raw.pending = nil end
  return raw
end

return M
