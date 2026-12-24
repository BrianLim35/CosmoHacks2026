-- The fictional student's semester ("story mode"), run on ONE simulated clock:
-- integer minutes since midnight plus the day number (story/clock.lua). Pure
-- Lua over the `story` section of the save; it never reads or writes the
-- player's real plan, never touches rendering and never waits in real time.
--
-- Flow: planning (editable timetable) -> confirm -> locked -> finished.
-- Confirming freezes the timetable into an immutable baseline (story/
-- timetable.lua). From then on only what actually happens is recorded
-- (state.exec) and nothing can edit the baseline. See docs/minute-clock-semester.md.
--
-- Time only passes through the runner below: every activity (work, attending a
-- commitment, resting, skipping idle time, an event's cost) advances the clock
-- to the earliest relevant boundary and records the minutes as segments. The
-- pools of time (planned slot, contingency, free time, other activities) are
-- derived from those segments, so nothing is charged twice.
local profile_mod = require "story.profile"
local events = require "story.events"
local content = require "story.content"
local moments = require "story.moments"
local steps = require "story.steps"
local shapes = require "story.shapes"
local aspirations = require "story.aspirations"
local timetable = require "story.timetable"
local evaluate = require "story.evaluate"
local compare = require "story.compare"
local clock = require "story.clock"
local budget = require "story.budget"

local M = {}

M.VERSION = 3
M.SHAPES = true -- later semesters have a shape (story/shapes.lua); off, they only vary
M.STEPS = true -- big assignments in steps (story/steps.lua); off, a semester is exactly what it was before
M.DAYS = 14
M.CAPACITY = { light = 300, standard = 360, heavy = 420 } -- realistic study minutes a day (a planning hint)
M.EVENT_CHANCE = 0.45
M.MAX_EVENTS = 5
M.LOG_SIZE = 12
M.BANDS = {
  { max = 3.5, id = "calm", label = "Calm" },
  { max = 6.5, id = "stretched", label = "Stretched" },
  { max = 10, id = "overloaded", label = "Overloaded" },
}
M.LATE_NIGHT = { stress = 1, wake_delay = 60 }
-- What a day does to stress (provisional). The load is study plus half the
-- time spent at commitments: up to LOAD_FREE costs nothing, each hour beyond
-- it LOAD_HOUR. A night that is not late gives some of it back, down to REST_TO;
-- a light day gives more. From the fourth day in a row without a light day or a
-- real rest, each further one adds NO_REST.
M.LOAD_FREE, M.LOAD_HOUR, M.LOAD_MAX = 240, 0.6, 2.5
M.LIGHT_DAY, M.NIGHT, M.LIGHT_NIGHT, M.REST_TO = 120, 0.5, 1, 2
M.NO_REST_AFTER, M.NO_REST = 3, 0.5
M.FREE_REST = 60 -- minutes of reserved free time left free that count as a rest
-- Work goes this many percent slower for each reason to be tired (M.pace).
M.TIRED = 15
M.WORN = 5 -- stress from which rest is worth more than another good cause
-- Continuous focused work before a break is offered, how much longer a player
-- who pushes on goes before being asked again, and its price (provisional).
M.MAX_STRETCH = 180
M.PUSH_EXTRA = 120
M.PUSH_STRESS = 1
M.BREAK_MINUTES = 30
M.LONG_DAY = 360 -- more study than this in one day costs a point of stress
M.ESTIMATE_NEAR = 30 -- an estimate this close to running out is mentioned in an overrun question, not asked again
M.HISTORY_FULL = 6 -- finished semesters kept in full; older ones are summarised
M.HISTORY_DETAIL = 20 -- and the ones before these keep one line each
M.LOCKED = "The semester has started, so the timetable is locked. Use what you learn in the next semester's plan."

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function snap(v) return math.floor(v / clock.STEP + 0.5) * clock.STEP end

---------------------------------------------------------------------------
-- Seeded random numbers (Park-Miller), so a semester can be replayed.
---------------------------------------------------------------------------
-- Neighbouring seeds (one semester and the next) must give unrelated sequences.
-- Used as they are, the first draw hardly moves: until batch 4.8 the problem
-- set needed the same hidden effort every semester.
local function spread_seed(seed)
  local h, text = 5381, "semester:" .. seed
  for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
  for _ = 1, 3 do h = (h * 16807 + 11) % 2147483647 end
  return h % 2147483646 + 1
end

local function next_random(state)
  state.rng = (state.rng * 16807) % 2147483647
  return state.rng / 2147483647
end
M.random = next_random

local function log(state, text)
  table.insert(state.log, 1, "Day " .. state.day .. " " .. clock.fmt(state.minute) .. ": " .. text)
  while #state.log > M.LOG_SIZE do table.remove(state.log) end
end

local function situation(state, id) return aspirations.situation(state, id) or events.get(id) end
M.situation = situation

local function change_stress(state, delta)
  state.stress = clamp(state.stress + delta, 0, 10)
  state.stats.peak_stress = math.max(state.stats.peak_stress, state.stress)
end

function M.band(state)
  for _, b in ipairs(M.BANDS) do
    if state.stress <= b.max then return b end
  end
  return M.BANDS[#M.BANDS]
end

function M.phase(state) return state.phase end

function M.find_task(state, key_or_id)
  for _, t in ipairs(state.tasks) do
    if t.key == key_or_id or t.id == key_or_id then return t end
  end
  -- stories speak of "the essay"; a semester without one names its stand-in
  local shape = key_or_id == "essay" and shapes.get(state.shape)
  return shape and shape.essay and M.find_task(state, shape.essay) or nil
end

local function add_task(state, t)
  -- the same situation can arise twice; its work then needs a name of its own,
  -- or every lookup would find the first, finished one
  local key, n = t.key, 1
  while M.find_task(state, key) do n = n + 1; key = t.key .. "_" .. n end
  local task = { id = state.next_task_id, key = key, title = t.title, place = t.place, need = t.need, done = 0,
    opens = t.opens, due = t.due, base_due = t.due, status = "open", estimate = t.estimate, important = t.important,
    unplanned = t.unplanned, steps = t.steps }
  state.next_task_id = state.next_task_id + 1
  state.tasks[#state.tasks + 1] = task
  return task
end

---------------------------------------------------------------------------
-- Planning
---------------------------------------------------------------------------
-- opts.exact_need: real effort equals the typical time (deterministic tests).
-- opts.previous: summary of an earlier semester, shown as hints while planning.
-- opts.no_events: a semester without situations (tests).
-- opts.practice: the short guided semester (content.PRACTICE). Never saved.
-- opts.all_open: every assignment is available from day 1 (tests).
function M.new(profile, seed, opts)
  opts = opts or {}
  local clean, reason = profile_mod.validate(profile)
  if not clean then return nil, reason end
  seed = math.floor(tonumber(seed) or 1) % 2147483646 + 1
  local state = {
    version = M.VERSION, phase = "planning", profile = clean, seed = seed, rng = spread_seed(seed), day = 1, minute = clock.WAKE,
    days = M.DAYS, stress = 2, tasks = {}, seen = {}, log = {}, next_task_id = 1, finished = false,
    reviews = {}, need = {}, previous = opts.previous, no_events = opts.no_events or nil, event_count = 0,
    overlays = {}, next_overlay = 1, wake_delay = 0, decision = nil, day_event = nil,
    stats = { on_time = 0, late = 0, missed = 0, rest_days = 0, late_nights = 0, decisions = 0, peak_stress = 2 },
    exec = { segments = {}, attended = {}, events = {}, choices = {}, settled = {}, rested = {}, optional_done = {}, pushed = {}, moments = {} },
  }
  state.semester = math.max(1, math.floor(tonumber(opts.semester) or 1))
  -- variety draws use their own sequence, so the hidden effort and events of
  -- a seed do not depend on whether the semester varies
  local vary
  if state.semester > 1 then
    -- a string hash of the seed, so neighbouring seeds give unrelated semesters
    local h, text = 5381, "variety:" .. seed .. ":" .. state.semester
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
    vary = { rng = h + 1 }
    next_random(vary)
  end
  local practice = opts.practice and content.PRACTICE
  if practice then state.practice, state.days = true, practice.days end
  local items = {}
  local function pick(n) return math.floor(next_random(vary) * n) + 1 end
  local work, extra = practice and practice.coursework or content.COURSEWORK, nil
  -- drawn from its own sequence, like the steps
  local shape
  if vary and M.SHAPES then
    local own = { rng = spread_seed(seed + 131) }
    shape = opts.shape and shapes.get(opts.shape) or shapes.choose(function(n) return math.floor(next_random(own) * n) + 1 end, opts.previous and opts.previous.shapes)
    state.shape, state.shapes = shape.id, shapes.remember(opts.previous and opts.previous.shapes, shape.id)
    if not shape.coursework then shape = nil end
  end
  if shape then work = shape.coursework
  elseif vary then
    extra = content.EXTRAS[pick(#content.EXTRAS)]
    local list = {}
    for i, t in ipairs(work) do list[i] = t end
    list[#list + 1] = extra
    work = list
  end
  for _, base in ipairs(work) do
    local t = base
    if vary and not shape and base ~= extra then
      t = {}
      for k, v in pairs(base) do t[k] = v end
      local options = content.VARIANTS[base.key] or {}
      local pick = math.floor(next_random(vary) * (#options + 1))
      if pick > 0 then
        local o = options[pick]
        t.title, t.typical, t.clue = o.title, o.typical, o.clue
      end
      t.due = math.max(3, math.min(M.DAYS - 1, base.due + math.floor(next_random(vary) * 3) - 1))
    end
    if not t.loads or t.loads[clean.load] then
      local factor = opts.exact_need and 1 or (t.spread[1] + next_random(base == extra and extra and vary or state) * (t.spread[2] - t.spread[1]))
      state.need[t.key] = practice and t.need or math.max(clock.STEP, snap(t.typical * factor))
      items[#items + 1] = { key = t.key, title = t.title, kind = "task", place = t.place, estimate = t.typical, due = t.due,
        opens = not opts.all_open and t.opens or 1,
        important = t.important, clue = t.clue,
        typical = { lo = snap(t.typical * t.spread[1]), hi = snap(t.typical * t.spread[2]) } }
    end
  end
  for _, o in ipairs(content.OPTIONAL) do
    items[#items + 1] = { key = o.key, title = o.title, kind = "optional", place = o.place, estimate = o.minutes }
  end
  local fixed, news = content.fixed_for(clean, vary and pick)
  if extra then table.insert(news, 1, "a " .. extra.title:lower() .. ", due day " .. extra.due) end
  state.news = #news > 0 and news or nil
  for _, f in ipairs(fixed) do items[#items + 1] = { key = f.key, title = f.title, kind = "fixed", place = f.place } end
  if M.STEPS and not practice then
    -- steps draw from their own sequence: the hidden effort of a seed stays what it was
    local own = { rng = spread_seed(seed + 77) }
    for _, item in ipairs(items) do
      if item.kind == "task" and steps.DEF[item.key] then
        item.steps = steps.for_item(item.key, item.estimate)
        state.step_need = state.step_need or {}
        state.step_need[item.key] = steps.needs(item.key, state.need[item.key], function() return opts.exact_need and 0.5 or next_random(own) end)
        if item.key == "group" then items[#items + 1] = { key = "meeting", title = "Team meeting", kind = "fixed", place = "student" } end
      end
    end
  end
  for _, f in ipairs(shape and shape.fixed or {}) do
    if not f.loads or f.loads[clean.load] then items[#items + 1] = { key = f.key, title = f.title, kind = "fixed", place = f.place } end
  end
  state.plan = timetable.new_draft(items)
  state.next_overlay = 1
  for _, f in ipairs(fixed) do
    for _, day in ipairs(practice and f.key == "lecture" and practice.lectures or f.days) do
      if day <= state.days then timetable.add_fixed(state.plan, f.key, day, f.start, f.finish, f.key) end
    end
  end
  for _, f in ipairs(shape and shape.fixed or {}) do
    for _, day in ipairs(timetable.find(state.plan, f.key) and f.days or {}) do
      for _, start in ipairs(f.starts) do
        if timetable.check(state.plan, day, start, start + f.minutes, state.days) then
          timetable.add_fixed(state.plan, f.key, day, start, start + f.minutes, f.key)
          break
        end
      end
    end
  end
  if timetable.find(state.plan, "meeting") then
    -- between the days the project is handed out and due, when nothing else is on
    local item = timetable.find(state.plan, "group")
    for _, day in ipairs({ item.opens + 3, item.opens + 2 }) do
      for _, start in ipairs({ 840, 960, 780, 1020, 720, 540, 1110 }) do
        if day <= item.due - 2 and not steps.meeting(state.plan) and timetable.check(state.plan, day, start, start + steps.MEETING, state.days) then
          timetable.add_fixed(state.plan, "meeting", day, start, start + steps.MEETING, "meeting")
        end
      end
    end
  end
  if not practice and not opts.no_events and not opts.no_hope then
    -- its own draws, so hidden effort and surprises stay those of the seed
    local h, text = 5381, "hope:" .. seed .. ":" .. clean.focus
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
    local draw = { rng = h + 1 }
    next_random(draw)
    state.hope = aspirations.new(state, function(n) return math.floor(next_random(draw) * n) + 1 end)
    local item, at = aspirations.item(state), 1
    for i, other in ipairs(state.plan.items) do if other.kind == "optional" then at = i end end
    if item then table.insert(state.plan.items, at + 1, item) end
  end
  return state
end

-- What a student's circumstances leave, before anything is planned: the budget of
-- the empty timetable, the study its days hold at an unhurried pace and what
-- such coursework usually takes (the middle of the published range).
function M.sizes(profile)
  local p = {}
  for k, v in pairs(profile) do p[k] = v end
  p.name = "x"
  local s = M.new(p, 1)
  if not s then return nil end
  local work = 0
  for _, item in ipairs(s.plan.items) do if item.kind == "task" then work = work + evaluate.middle(item) end end
  return { budget = budget.of(s.plan, s.days), steady = budget.steady(s.plan, 1, s.days, M.LOAD_FREE), work = work }
end

local function planning_only(state)
  if state.phase ~= "planning" then return nil, M.LOCKED end
  return true
end

function M.plan_capacity(state) return M.CAPACITY[state.profile.load] end

function M.plan_set_estimate(state, key, minutes)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return timetable.set_estimate(state.plan, key, minutes)
end
function M.plan_set_step(state, key, i, minutes)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  return timetable.set_step(state.plan, key, i, minutes)
end
function M.plan_add_slot(state, key, day, start, finish)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = nil -- shaped by hand from here on
  return timetable.add_slot(state.plan, key, day, start, finish, state.days)
end
function M.plan_add_recurring(state, key, day_list, start, finish)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = nil
  return timetable.add_recurring(state.plan, key, day_list, start, finish, state.days)
end
function M.plan_remove_slot(state, id)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = nil
  return timetable.remove_slot(state.plan, id)
end
function M.plan_remove_series(state, series)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = nil
  return timetable.remove_series(state.plan, series)
end
function M.plan_move_slot(state, id, day, start, finish)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = nil
  return timetable.move_slot(state.plan, id, day, start, finish, state.days)
end
function M.plan_autoplan(state)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  state.plan.quick = true -- nothing of the player's own to lose yet
  return timetable.autoplan(state.plan, state.days, M.plan_capacity(state))
end
function M.plan_clear(state)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  timetable.clear_flexible(state.plan)
  return true
end
-- What is worth a second look before locking, the most costly first: texts, and
-- the same with what each is about (story/budget.lua).
function M.plan_warnings(state)
  if state.phase ~= "planning" then return {}, {} end
  local list = budget.warnings(state.plan, state.days, { capacity = M.plan_capacity(state), steady = M.LOAD_FREE, light = M.LIGHT_DAY,
    run = M.NO_REST_AFTER, rest = M.FREE_REST, reserve = evaluate.reserve(state.plan) })
  local texts = {}
  for i, w in ipairs(list) do texts[i] = w.text end
  return texts, list
end

---------------------------------------------------------------------------
-- The clock: blocks of the day, segments, and the runner
---------------------------------------------------------------------------
-- The block covering `minute` today: overlays (execution-only commitments such
-- as an accepted extra shift) win over the baseline. nil means unscheduled time.
local function block_at(state, minute)
  for _, o in ipairs(state.overlays) do
    if o.day == state.day and o.start <= minute and minute < o.finish then
      return { kind = "fixed", id = o.id, key = "overlay", title = o.title, start = o.start, finish = o.finish, overlay = true, story = o.story, helps = o.helps, hope = o.hope }
    end
  end
  local s = timetable.slot_at(state.baseline, state.day, minute)
  if not s or (state.exec.released or {})[s.id] then return nil end -- somebody else has taken it
  local item = timetable.find(state.baseline, s.item)
  return { kind = s.fixed and "fixed" or item.kind, id = s.id, key = s.item, title = item.title, start = s.start,
    finish = s.finish, place = item.place }
end

-- What time booked for the student's hope goes to, `at` a minute of today.
local function hope_step(state, b, at)
  local now = state.minute
  state.minute = math.max(at or now, b.start)
  local step = aspirations.step(state, b.finish - state.minute, moments.available)
  state.minute = now
  return step
end

local function effective_kind(state, b)
  if not b then return "gap" end
  if b.key == aspirations.KEY and not hope_step(state, b) then return "free" end -- nothing to do for it now
  if b.kind == "task" then
    local t = M.find_task(state, b.key)
    if not t or t.status == "done" or steps.waiting(state, t) then return "open" end
  end
  return b.kind
end

-- The next minute today at which any slot or overlay starts or ends.
local function next_edge(state, minute)
  local edge = clock.MIDNIGHT
  for _, s in ipairs(state.baseline.slots) do
    if s.day == state.day then
      if s.start > minute and s.start < edge then edge = s.start end
      if s.finish > minute and s.finish < edge then edge = s.finish end
    end
  end
  for _, o in ipairs(state.overlays) do
    if o.day == state.day then
      if o.start > minute and o.start < edge then edge = o.start end
      if o.finish > minute and o.finish < edge then edge = o.finish end
    end
  end
  return edge
end

local function record(state, seg)
  seg.day = state.day
  local list = state.exec.segments
  local last = list[#list]
  -- merge with the previous segment when it simply continues it
  if last and last.day == seg.day and last.finish == seg.start and last.type == seg.type and last.key == seg.key
    and last.pool == seg.pool and last.slot == seg.slot and last.unavoidable == seg.unavoidable then
    last.finish = seg.finish
  else
    list[#list + 1] = seg
  end
end

-- Time passes without activity credit (an event's cost, or idle time).
local function pass_time(state, minutes, seg_type, key, unavoidable)
  local target = math.min(clock.MIDNIGHT, state.minute + minutes)
  while state.minute < target do
    local t = state.minute
    local e = math.min(target, next_edge(state, t))
    local b = block_at(state, t)
    record(state, { start = t, finish = e, type = seg_type, key = key, pool = "time", slot = b and b.id or nil,
      unavoidable = unavoidable or nil })
    state.minute = e
  end
end

local function complete_task(state, task)
  task.status, task.finished_day, task.finished_minute = "done", state.day, state.minute
  if evaluate.met_deadline(task) then
    state.stats.on_time = state.stats.on_time + 1
    log(state, "Finished " .. task.title .. " on time")
  else
    state.stats.late = state.stats.late + 1
    log(state, "Finished " .. task.title .. " late")
  end
end

-- Baseline sessions of this task still to come (at or after `minute` today, or later days).
local function future_sessions(state, key, minute)
  for _, s in ipairs(state.baseline.slots) do
    if s.item == key and (s.day > state.day or (s.day == state.day and s.start >= minute)) then return true end
  end
  return false
end

-- Planned minutes for `key` from `minute` today onwards.
local function planned_after(state, key, minute)
  local total = 0
  for _, s in ipairs(state.baseline.slots) do
    if s.item == key and (s.day > state.day or (s.day == state.day and s.start >= minute)) then
      total = total + s.finish - s.start
    end
  end
  return total
end

-- Unscheduled time has no slot id; it is named by the minute it starts so a
-- player's "keep going in unplanned time" covers exactly that stretch.
local function gap_id(minute) return "gap:" .. minute end

local function describe_block(b, kind, minute)
  if not b then return { kind = "gap", title = "unscheduled time", start = minute, id = gap_id(minute) } end
  return { kind = kind, title = b.title, start = b.start, finish = b.finish, id = b.id, key = b.key }
end

-- Contingency or free blocks that follow each other without a gap are one
-- stretch of reserved time: one answer covers all of them.
local function chain_end(state, b, kind)
  local finish = b.finish
  for _ = 1, 50 do
    local nb = finish < clock.MIDNIGHT and block_at(state, finish)
    if not (nb and nb.start == finish and effective_kind(state, nb) == kind) then break end
    finish = nb.finish
  end
  return finish
end

-- from: the kind of time the activity was using when it reached this boundary
-- ("own", "buffer", "free", "displaced", "open"); session: a planned session
-- ended and more are planned, so this is an offer rather than an overrun.
local function make_decision(state, act, b, kind, at, from, session)
  local nxt = describe_block(b, kind, at)
  if not nxt.finish then nxt.finish = next_edge(state, at) end
  if b and (kind == "buffer" or kind == "free") then nxt.finish = chain_end(state, b, kind) end
  state.decision = { kind = "continue", at = at, type = act.type, key = act.key, rest_until = act.until_minute,
    next = nxt, overrun = act.overrun or false, from = from, session = session or nil }
end

-- Focused work ending right now without a real pause. Gaps and non-work
-- stretches shorter than half an hour do not count as a break.
local function stretch(state)
  local segs, total, at = state.exec.segments, 0, state.minute
  for i = #segs, 1, -1 do
    local g = segs[i]
    if g.day ~= state.day or at - g.finish >= M.BREAK_MINUTES then break end
    if g.type == "work" then total = total + (g.finish - g.start); at = g.start end
  end
  return total
end
M.stretch = stretch

local function stretch_limit(state)
  local p = state.push
  if p and p.day == state.day and stretch(state) >= p.from then return p.limit end
  return M.MAX_STRETCH
end

local function original_estimate(state, key)
  local item = state.baseline and timetable.find(state.baseline, key)
  return item and item.estimate or nil
end

-- A reason to ask before spending more time on this task, or nil.
local function check_reason(state, task)
  local estimate = original_estimate(state, task.key) or task.estimate
  if task.done >= estimate and not task.past_estimate then
    -- both at the same moment: one question, not two in a row
    return stretch(state) >= stretch_limit(state) and "estimate_break" or "estimate"
  end
  if stretch(state) >= stretch_limit(state) then return "break" end
  return nil
end

-- Study on the clock today, in minutes.
local function worked_today(state)
  local n, segs = 0, state.exec.segments
  for i = #segs, 1, -1 do
    if segs[i].day ~= state.day then break end
    if segs[i].type == "work" then n = n + segs[i].finish - segs[i].start end
  end
  return n
end

-- How fast work goes right now, in percent, and why it is slower than usual.
-- Three plain reasons, each with a plain cure. The effort a task needs never
-- changes: being tired only means an hour at the desk moves it on by less, so
-- a sound estimate stays sound and the time lost is recorded on its own.
function M.pace(state)
  local why = {}
  if stretch(state) >= M.MAX_STRETCH then why[#why + 1] = "stretch" end
  if worked_today(state) >= M.LONG_DAY then why[#why + 1] = "long_day" end
  if state.stress > M.BANDS[2].max then why[#why + 1] = "overloaded" end
  return 100 - M.TIRED * math.min(2, #why), why
end

-- Clock minutes until `effort` more of the work is done at `pace` percent.
local function clock_for(task, effort, pace)
  return math.ceil((effort * 100 - (task.part or 0)) / pace)
end

local function make_check(state, task, reason)
  state.decision = { kind = "check", reason = reason, key = task.key, at = state.minute }
end

local function fire_event(state, act)
  local ev = state.day_event
  state.day_event = nil
  state.decision = { kind = "event", event = ev.id, at = state.minute,
    resume = act and act.type == "work" and act.key or nil }
  local seen = state.seen[ev.id] or { count = 0, last = 0 }
  seen.count, seen.last = seen.count + 1, state.day
  state.seen[ev.id] = seen
  if not events.get(ev.id).hope then state.event_count = state.event_count + 1 end
  log(state, "Interrupted: " .. events.get(ev.id).title)
end

local function event_due(state)
  local ev = state.day_event
  return ev ~= nil and ev.at <= state.minute
end

-- act: { type = "work"|"rest"|"fixed", key, grants, until_minute, finish }
-- Advances to the earliest relevant boundary and returns a result table. The
-- stop reasons, in priority order when several coincide: complete, event,
-- commitment, scheduled end, decision, midnight.
local function run(state, act)
  local res = { from = state.minute, day = state.day, key = act.key, type = act.type, active = 0 }
  act.grants = act.grants or {}
  local task = act.type == "work" and M.find_task(state, act.key) or nil
  local started = true
  local due = task and check_reason(state, task)
  if due then
    -- taking over another planned activity is already a question of its own
    local now = effective_kind(state, block_at(state, state.minute))
    local mine = block_at(state, state.minute)
    if (now == "task" and mine.key ~= act.key) or now == "optional" then due = nil end
  end
  if due then
    make_check(state, task, due)
    res.reason, res.to = "decision", state.minute
    return res
  end
  local last_pool
  for _ = 1, 400 do
    local t = state.minute
    if t >= clock.MIDNIGHT then res.reason = "midnight"; break end
    local b = block_at(state, t)
    local kind = effective_kind(state, b)
    local pool, slot = "open", b and b.id or nil
    if act.type == "fixed" then
      pool = "fixed"
    else
      if kind == "fixed" then res.reason = "commitment"; res.block = describe_block(b, kind, t); break end
      local needs_grant, grant = false, b and b.id
      if act.is_break then pool = "break"
      elseif kind == "task" and act.type == "work" and b.key == act.key then pool = "own"
      elseif kind == "optional" and act.type == "rest" and (b.key == act.key or (b.key == aspirations.KEY and aspirations.counts(state, act.key))) then pool = "own"
      elseif kind == "buffer" or kind == "free" then pool, needs_grant = kind, true
      elseif kind == "task" or kind == "optional" then pool, needs_grant = "displaced", true
      elseif act.type == "work" and not started and last_pool ~= "open" then
        -- work only flows on into unplanned time when the player says so:
        -- every authorised stretch ends exactly where it was promised to
        needs_grant, grant = true, gap_id(t)
      end
      if needs_grant and not act.grants[grant] then
        if started and (kind == "buffer" or kind == "free") then
          act.grants[grant] = true -- explicitly starting inside reserved time is the choice
        else
          make_decision(state, act, b, kind, t, last_pool)
          res.reason = "decision"
          break
        end
      end
    end
    last_pool = pool
    started = false
    local e = next_edge(state, t)
    if act.type == "fixed" then e = math.min(e, act.finish) end
    local pace = 100
    if task then
      pace = M.pace(state)
      e = math.min(e, t + clock_for(task, task.need - task.done, pace))
      if task.steps then e = math.min(e, t + clock_for(task, steps.finish_of(task, steps.current(task)) - task.done, pace)) end
      local estimate = original_estimate(state, task.key) or task.estimate
      if not task.past_estimate and task.done < estimate then e = math.min(e, t + clock_for(task, estimate - task.done, pace)) end
      local today = worked_today(state)
      if today < M.LONG_DAY then e = math.min(e, t + M.LONG_DAY - today) end -- the pace changes there
      local left = stretch_limit(state) - stretch(state)
      if left > 0 then e = math.min(e, t + left) end
    end
    if act.type == "rest" then e = math.min(e, act.until_minute) end
    local ev = state.day_event
    if ev and act.type ~= "fixed" and ev.at > t then e = math.min(e, ev.at) end
    local seg_type = act.type == "work" and "work" or (act.type == "fixed" and "fixed" or "rest")
    record(state, { start = t, finish = e, type = seg_type, key = act.key, pool = pool, slot = slot })
    state.minute = e
    if task then
      local gain = (task.part or 0) + (e - t) * pace
      task.done = task.done + math.floor(gain / 100)
      task.part = gain % 100 > 0 and gain % 100 or nil
      if pace < 100 then state.exec.lost = (state.exec.lost or 0) + (e - t) * (100 - pace) / 100 end
      res.active = res.active + (e - t)
      if pace < 100 then res.tired = (res.tired or 0) + (e - t) * (100 - pace) / 100 end
    end
    if e > clock.WIND_DOWN and act.type ~= "fixed" then state.late_today = true end
    -- boundaries at e
    local step = task and steps.reach(state, task)
    if step then res.steps = res.steps or {}; res.steps[#res.steps + 1] = step end
    if step and task.done < task.need and steps.waiting(state, task) then res.reason = "step"; break end
    if task and task.done >= task.need then complete_task(state, task); res.reason = "complete"; break end
    if act.type == "fixed" then
      if e >= act.finish then res.reason = "scheduled_end"; break end
    elseif act.type == "rest" and e >= act.until_minute then
      res.reason = "done"
      break
    elseif event_due(state) then
      fire_event(state, act)
      res.reason = "event"
      break
    end
    if e >= clock.MIDNIGHT then res.reason = "midnight"; break end
    local nb = block_at(state, e)
    local nkind = effective_kind(state, nb)
    if act.type ~= "fixed" and nkind == "fixed" then res.reason = "commitment"; res.block = describe_block(nb, nkind, e); break end
    local own_ended = pool == "own" and not (nb and nb.key == act.key and nkind == "task")
    if own_ended and act.type == "work" then
      -- a planned partial session simply ends, unless contingency follows it
      -- straight away and the sessions still planned no longer cover the
      -- estimate: then using it is offered, since that is what it is for. A
      -- task on track is not asked about every evening.
      local later = future_sessions(state, act.key, e)
      local behind = task and planned_after(state, act.key, e) <
        (original_estimate(state, act.key) or task.estimate) - task.done
      if later and (nkind ~= "buffer" or not behind) then res.reason = "session_end"; break end
      act.overrun = not later
      make_decision(state, act, nb, nkind, e, pool, later)
      res.reason = "decision"
      break
    end
    -- reserved time that runs straight on into more of the same is one stretch
    if (pool == "buffer" or pool == "free") and nb and nb.start == e and nkind == pool then act.grants[nb.id] = true end
    local why = task and check_reason(state, task)
    -- when the estimate runs out exactly where reserved or unplanned time
    -- begins, one question covers both: the next block's question follows
    if (why == "estimate" or why == "estimate_break") and act.type == "work" then
      local id = nb and nb.id or gap_id(e)
      local asks = nkind == "buffer" or nkind == "free" or nkind == "optional" or (nkind == "gap" and pool ~= "open")
        or (nkind == "task" and nb.key ~= act.key)
      if asks and not act.grants[id] then why = nil end
    end
    if why then
      make_check(state, task, why)
      res.reason = "decision"
      break
    end
  end
  res.to = state.minute
  return res
end

local function finish_run(state, res)
  state.last = { reason = res.reason, from = res.from, to = res.to, day = res.day, key = res.key, type = res.type,
    active = res.active, tired = res.tired, block = res.block, outcome = res.outcome, steps = res.steps }
  -- A situation that fell due at the same moment (or during a fixed activity)
  -- arrives now. The stop reason keeps its priority; the decision is pending.
  if not state.decision and res.reason ~= "midnight" and event_due(state) then
    fire_event(state, nil)
    state.last.event_pending = true
  end
  return res
end

local function guard(state)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  if state.decision then return nil, "Decide first." end
  if state.minute >= clock.MIDNIGHT then return nil, "The day is over. Go to sleep." end
  return true
end

-- A due situation arrives before anything else happens.
local function pre_event(state)
  if event_due(state) then
    fire_event(state, nil)
    return finish_run(state, { reason = "event", from = state.minute, to = state.minute, day = state.day, active = 0 })
  end
  return nil
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
-- Has this assignment been handed out yet?
function M.handed_out(state, task) return state.day >= (task.opens or 1) end

-- Unfinished work the student can do now, most urgent first.
function M.open_tasks(state)
  local out = {}
  if state.phase == "planning" then return out end
  for _, t in ipairs(state.tasks) do
    if t.status ~= "done" and M.handed_out(state, t) and not steps.waiting(state, t) then out[#out + 1] = t end
  end
  table.sort(out, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.id < b.id end)
  return out
end

-- Work on a task now, until the earliest boundary.
function M.work(state, key)
  local ok, reason = guard(state); if not ok then return nil, reason end
  local task = M.find_task(state, key)
  if not task or task.status == "done" then return nil, "Nothing to work on." end
  if not M.handed_out(state, task) then return nil, task.title .. " is handed out on day " .. task.opens .. "." end
  local wait = steps.waiting(state, task)
  if wait then return nil, task.title .. ": " .. wait .. "." end
  steps.settle(state, task)
  local early = pre_event(state); if early then return early end
  local b = block_at(state, state.minute)
  if b and effective_kind(state, b) == "fixed" then
    return nil, "You are committed to " .. b.title .. " until " .. clock.fmt(b.finish) .. "."
  end
  return finish_run(state, run(state, { type = "work", key = task.key }))
end

-- Takes minutes off (or adds them to) work that is not finished. What help saves
-- is remembered, so it does not count against the guess.
local function lighten(state, t, minutes)
  if t.status == "done" then return end
  local need = math.max(math.min(t.need, t.done + clock.STEP), t.need - minutes)
  if need < t.need then t.helped = (t.helped or 0) + t.need - need end
  t.need = need
end

-- Attend the commitment you are in (class, shift): runs to its scheduled end.
function M.attend(state)
  local ok, reason = guard(state); if not ok then return nil, reason end
  local early = pre_event(state); if early then return early end
  local b = block_at(state, state.minute)
  if not b or effective_kind(state, b) ~= "fixed" then return nil, "No commitment right now." end
  local start = state.minute
  local res = run(state, { type = "fixed", key = b.key, finish = b.finish })
  state.exec.attended[b.id] = (state.exec.attended[b.id] or 0) + (state.minute - start)
  if b.hope and state.hope and not state.hope.out and state.exec.attended[b.id] >= (b.finish - b.start) / 2 then
    change_stress(state, state.hope.id == "balance" and -2 or -1)
    res.outcome = aspirations.finish(state)
  elseif b.story and res.reason == "scheduled_end" then res.outcome = b.story end
  if b.key == "meeting" and res.reason == "scheduled_end" then res.outcome = steps.meet(state, M.find_task(state, "group"), state.exec.attended[b.id] >= (b.finish - b.start) / 2) end
  if b.helps and res.reason == "scheduled_end" then
    local t, before = M.find_task(state, b.helps.key), nil
    if t then
      before = t.need
      lighten(state, t, b.helps.minutes)
      if before > t.need then res.outcome = (res.outcome or "") .. " " .. t.title .. " will take about " .. clock.hm(before - t.need) .. " less." end
    end
  end
  return finish_run(state, res)
end

-- Rest or an optional activity of fixed length (content.REST / content.OPTIONAL).
local function rest_spec(kind)
  if content.REST[kind] then return content.REST[kind] end
  for _, o in ipairs(content.OPTIONAL) do
    if o.key == kind then return { label = o.title, minutes = o.minutes, stress = o.stress, place = o.place, optional = true, rest = true } end
  end
  return moments.get(kind)
end
M.rest_spec = rest_spec

-- Applies a completed rest, activity or campus moment. Returns the moment's
-- outcome text, if it is one.
local function rested(state, kind, spec, minutes, booked)
  change_stress(state, spec.stress)
  -- a campus moment is a rest only when it says so (an office hour is not)
  local moment = moments.get(kind)
  if spec.rest or not moment then state.exec.rested[state.day] = (state.exec.rested[state.day] or 0) + 1 end
  if moment then
    log(state, spec.label)
    return moments.complete(state, moment, minutes, booked)
  end
  if spec.optional then state.exec.optional_done[kind] = (state.exec.optional_done[kind] or 0) + 1 end
  log(state, spec.label)
end

local function attended_today(state)
  for _, g in ipairs(state.exec.segments) do if g.day == state.day and g.type == "fixed" then return true end end
  return false
end

function M.rest(state, kind, at_place)
  local ok, reason = guard(state); if not ok then return nil, reason end
  local spec = rest_spec(kind)
  if not spec then return nil, "Unknown activity." end
  if spec.place and spec.place ~= at_place then return nil, "Do this at the right place." end
  local moment = moments.get(kind)
  if moment then
    local open, why = moments.available(state, moment)
    if not open then return nil, why or "You have done this as often as you can." end
  end
  local early = pre_event(state); if early then return early end
  local b = block_at(state, state.minute)
  if b and effective_kind(state, b) == "fixed" then
    return nil, "You are committed to " .. b.title .. " until " .. clock.fmt(b.finish) .. "."
  end
  if state.minute + spec.minutes > clock.MIDNIGHT then return nil, "Not enough of the day left." end
  local from = state.minute
  local res = run(state, { type = "rest", key = kind, until_minute = state.minute + spec.minutes })
  -- a surprise in the second half of a campus moment does not undo it
  if res.reason == "done" or (moment and res.reason == "event" and (state.minute - from) * 2 >= spec.minutes) then
    if kind == "breather" and not moment and worked_today(state) == 0 and not attended_today(state) then
      res.outcome = state.stress > 4 and "A quiet half hour. A break helps after work; stress like this needs a light day or good company."
        or "A quiet half hour. There was nothing to recover from yet."
    else res.outcome = rested(state, kind, spec, moment and moment.flex and state.minute - from or nil) end
  end
  return finish_run(state, res)
end

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- The latest minute one press of "Work on" can reach. It is played out on a
-- copy in which the work never ends and nothing happens, so what the button
-- says is where it stops, and it gives away neither the hidden effort nor a
-- surprise.
function M.work_until(state, key)
  local task = M.find_task(state, key)
  if not task or state.phase ~= "locked" then return nil end
  local trial = {}
  for k, v in pairs(state) do trial[k] = v end
  trial.tasks, trial.exec, trial.log = copy(state.tasks), copy(state.exec), {}
  trial.day_event, trial.decision = nil, nil
  local mine = M.find_task(trial, key)
  mine.need, mine.steps = 1e6, nil
  local grants = {}
  for _ = 1, 3 do
    local res = run(trial, { type = "work", key = key, grants = grants })
    local d = trial.decision
    if trial.minute > state.minute or not d then break end
    -- it would ask before starting: the label is about what follows a yes
    trial.decision = nil
    if d.kind == "check" then
      if d.reason ~= "break" then mine.past_estimate = true end
      if d.reason ~= "estimate" then trial.push = { day = trial.day, from = stretch(trial), limit = stretch(trial) + M.PUSH_EXTRA } end
    elseif d.next and d.next.id then grants[d.next.id] = true
    else break end
  end
  return trial.minute > state.minute and trial.minute or next_edge(state, state.minute)
end

-- Recreation that is on the timetable right now runs to the end of its block.
function M.scheduled_rest(state)
  local ok, reason = guard(state); if not ok then return nil, reason end
  local early = pre_event(state); if early then return early end
  local b = block_at(state, state.minute)
  if not b or effective_kind(state, b) ~= "optional" then return nil, "Nothing like that is planned right now." end
  if b.key == aspirations.KEY then
    local step, from = hope_step(state, b), state.minute
    local finish = step.flex and math.min(b.finish, from + aspirations.left(state, step)) or from + step.minutes
    local res = run(state, { type = "rest", key = step.id, until_minute = finish })
    if res.reason == "done" or (state.minute - from) * 2 >= finish - from then res.outcome = rested(state, step.id, step, step.flex and state.minute - from or nil, true) end
    return finish_run(state, res)
  end
  local res = run(state, { type = "rest", key = b.key, until_minute = b.finish })
  if res.reason == "done" then rested(state, b.key, rest_spec(b.key)) end
  return finish_run(state, res)
end

-- Skip idle time to the next scheduled block (or an event, or midnight).
-- Passing an unfinished obligation needs confirmed = true.
function M.skip(state, confirmed, limit) -- limit: do not go past this minute
  local ok, reason = guard(state); if not ok then return nil, reason end
  local early = pre_event(state); if early then return early end
  local b = block_at(state, state.minute)
  local kind = effective_kind(state, b)
  if (kind == "fixed" or kind == "task") and not confirmed then
    return nil, "obligation", { title = b.title, finish = b.finish }
  end
  local target = math.min(limit or clock.MIDNIGHT, next_edge(state, state.minute))
  local ev = state.day_event
  local why = "next_block"
  if ev and ev.at > state.minute and ev.at <= target then target, why = ev.at, "event" end
  local from = state.minute
  pass_time(state, target - state.minute, "idle", nil)
  state.last = { reason = why, from = from, to = state.minute, day = state.day, type = "idle", active = 0 }
  if event_due(state) then
    fire_event(state, nil)
    state.last.reason = "event"
  end
  return state.last
end

---------------------------------------------------------------------------
-- Decisions (they wait for the player and survive a reload)
---------------------------------------------------------------------------
-- Until when nothing is booked but free time.
local IDLE = { gap = true, free = true, open = true }
function M.free_until(state)
  local t = state.minute
  while t < clock.MIDNIGHT and IDLE[effective_kind(state, block_at(state, t))] do t = next_edge(state, t) end
  return t
end

-- Something on campus that counts towards the student's hope and fits before
-- the next commitment, now or once it opens: the spec and the minute. Each is
-- pointed out once for every time it can be done, on every third day at most.
M.OFFER_FROM, M.OFFER_GAP = 540, 3
local THREAD = { grades = "study", career = "career", balance = "friends" }
function M.opening(state)
  if state.practice or moments.hope(state).reached then return nil end
  local offered = state.exec.offered or {}
  if offered.day and state.day - offered.day < M.OFFER_GAP then return nil end
  local free, now, best, at = M.free_until(state), state.minute, nil, nil
  for _, m in ipairs(moments.list) do
    local from = math.max(now, m.from, M.OFFER_FROM)
    local wanted = m.thread == THREAD[state.profile.focus]
    if state.hope then wanted = aspirations.status(state) and aspirations.counts(state, m.id) and not m.max or m.hope ~= nil end
    if wanted and (offered[m.id] or 0) <= moments.count(state, m.id)
      and from + m.minutes <= free and (not at or from < at) then
      state.minute = from
      if moments.available(state, m) then best, at = m, from end
      state.minute = now
    end
  end
  return best, at
end

local function choice_log(state, kind, option)
  state.exec.choices[#state.exec.choices + 1] = { day = state.day, minute = state.minute, kind = kind, option = option }
  state.stats.decisions = state.stats.decisions + 1
end

-- The first fixed commitment inside [from, from + minutes), if any.
local function commitment_clash(state, from, minutes)
  local t = from
  local limit = math.min(clock.MIDNIGHT, from + minutes)
  while t < limit do
    local b = block_at(state, t)
    if b and effective_kind(state, b) == "fixed" then return b end
    t = next_edge(state, t)
  end
  return nil
end

-- Minutes of contingency (or free time) still ahead today, from `at` on.
local function reserved_left(state, kind, at)
  local left = 0
  for _, s in ipairs(timetable.slots_on(state.baseline, state.day)) do
    local item = timetable.find(state.baseline, s.item)
    if item.kind == kind and s.finish > at then left = left + s.finish - math.max(s.start, at) end
  end
  return left
end

-- The next planned session of a task after `at` today, or nil.
local function next_session(state, key, at)
  local best
  for _, s in ipairs(state.baseline.slots) do
    if s.item == key and (s.day > state.day or (s.day == state.day and s.start >= at)) then
      if not best or s.day < best.day or (s.day == best.day and s.start < best.start) then best = s end
    end
  end
  return best
end

-- Plain facts about a task that is not finished: what you estimated, what you
-- scheduled, what you have worked, and what is still planned. Never the
-- hidden effort.
local function task_facts(state, task, at)
  local estimate = original_estimate(state, task.key) or task.estimate
  local scheduled = timetable.scheduled(state.baseline, task.key)
  local line = task.title .. ": " .. clock.hm(task.done) .. " worked so far. " .. (task.unplanned and "It was said to take about " or "You estimated ") .. clock.hm(estimate) ..
    (scheduled > 0 and (" and scheduled " .. clock.hm(scheduled) .. ".") or " and scheduled no time for it.")
  local s = next_session(state, task.key, at)
  local later
  if s then
    later = "Next planned session: " .. (s.day == state.day and "today" or ("day " .. s.day)) .. " at " .. clock.fmt(s.start) .. "."
  else
    later = "No more time is planned for it" .. (task.status == "overdue" and "; it is already overdue." or
      ("; it is due on day " .. task.due .. "."))
  end
  return line, later, s
end

-- The work an event's effects land on: what was interrupted, or else the most
-- urgent coursework in hand.
local function current_task(state, key)
  local t = key and M.find_task(state, key)
  if t then return t end
  for _, o in ipairs(M.open_tasks(state)) do if not o.unplanned and o.done > 0 then return o end end
  return nil
end

local function delta_task(state, delta, resume)
  if delta.key == "current" then return current_task(state, resume) end
  return M.find_task(state, delta.key)
end

-- The work something accepted now will help with later.
local function help_key(state, helps)
  if helps.key ~= "workshop" then return helps.key end
  local t = events.workshop_for(state)
  return t and t.key
end

-- What is already promised (or simply not there) at that hour of a later day, or nil.
local function promised(state, o)
  local day = state.day + o.day_offset
  if day > state.days then return "The semester is over by then" end
  for _, s in ipairs(state.baseline.slots) do
    if s.fixed and s.day == day and s.start < o.finish and s.finish > o.start and not (state.exec.released or {})[s.id] then
      return "You have " .. timetable.find(state.baseline, s.item).title .. " then, " .. clock.fmt(s.start) .. "-" .. clock.fmt(s.finish)
    end
  end
  for _, other in ipairs(state.overlays) do
    if other.day == day and other.start < o.finish and other.finish > o.start then return "You promised that hour to " .. other.title end
  end
end

-- What the timetable holds in the next `minutes` (or from `start` on another `day`): "free time (1 h) and Essay draft (30 min)", or nil.
local function taken_from(state, minutes, day, start)
  local names, sum = {}, {}
  start = start or state.minute
  for _, s in ipairs(timetable.slots_on(state.baseline, day or state.day)) do
    local len = math.min(s.finish, start + minutes) - math.max(s.start, start)
    local item = timetable.find(state.baseline, s.item)
    local t = item.kind == "task" and M.find_task(state, item.key)
    if len > 0 and not s.fixed and not (t and t.status == "done") then
      local name = item.kind == "task" and item.title or item.title:sub(1, 1):lower() .. item.title:sub(2)
      if not sum[name] then names[#names + 1] = name end
      sum[name] = (sum[name] or 0) + len
    end
  end
  for i, name in ipairs(names) do names[i] = name .. " (" .. clock.hm(sum[name]) .. ")" end
  return #names > 0 and table.concat(names, #names == 2 and " and " or ", ") or nil
end

-- Event text names assignments by key ("{essay}"), filled in with this
-- semester's title in lower case, since titles vary between semesters.
local function fill(state, text)
  if not text then return nil end
  return (text:gsub("{([%w_]+)}", function(key)
    local t = M.find_task(state, key)
    local title = t and t.title or key
    return title:sub(1, 1):lower() .. title:sub(2)
  end))
end
M.fill = fill

-- Time to spare: the hours of an unhurried pace (what a day can hold before it
-- adds to stress) left until a deadline, less the work the estimates still say
-- is to be done by then. Returns the tightest such figure and its task, or nil
-- when nothing is due. Uses only what the player can see.
function M.room(state)
  local free = {}
  local function day_free(day)
    if free[day] then return free[day] end
    local held = 0
    for _, s in ipairs(state.baseline.slots) do
      if s.fixed and s.day == day and not (state.exec.released or {})[s.id] then held = held + (s.finish - s.start) / 2 end
    end
    for _, o in ipairs(state.overlays) do if o.day == day then held = held + (o.finish - o.start) / 2 end end
    local n = M.LOAD_FREE - held
    if day == state.day then n = math.min(n - worked_today(state), clock.WIND_DOWN - state.minute) end
    free[day] = math.max(0, n)
    return free[day]
  end
  local cum, least, which, upto, count = 0, nil, nil, 0, 0
  for _, t in ipairs(M.open_tasks(state)) do
    local left = (original_estimate(state, t.key) or t.estimate) - t.done
    cum = cum + (left > 0 and left or 60) -- past the estimate: some more, nobody knows how much
    local have = 0
    for day = state.day, math.max(state.day, t.due) do have = have + day_free(day) end
    count = count + 1
    if not least or have - cum < least then least, which, upto = have - cum, t, count end
  end
  return least and math.floor(least / 15) * 15 or nil, which, upto
end

-- How well an option would answer the pending situation, 0..1, and why. Not
-- for display: the player sees the facts it is based on, not the verdict.
function M.judge(state, ev, option)
  local q, why = events.judge(ev, option, (M.room(state)), state.stress > M.WORN)
  -- what the student hopes for is worth some trouble
  if option.step and option.step == state.profile.focus then q = math.min(1, q + 0.35) end
  -- the same thing at another hour: what matters is what that hour was for
  if ev.times and option.overlay then
    local cost = 0
    for _, s in ipairs(timetable.slots_on(state.baseline, state.day + option.overlay.day_offset)) do
      local len = math.min(s.finish, option.overlay.finish) - math.max(s.start, option.overlay.start)
      local item = timetable.find(state.baseline, s.item)
      local t = item.kind == "task" and M.find_task(state, item.key)
      if len > 0 and not (t and t.status == "done") then cost = math.max(cost, ({ task = 0.35, optional = 0.2, buffer = 0.15 })[item.kind] or 0.05) end
    end
    q = math.max(0, q - cost)
  end
  return q, why
end

local function room_line(state)
  local room, t, upto = M.room(state)
  -- the figure counts everything due by then, so it is only one task's when it is alone
  local what = t and (upto > 1 and ("work due by day " .. t.due) or (fill(state, "{" .. t.key .. "}") .. " (due day " .. t.due .. ")"))
  if t and t.status == "overdue" then return "The " .. fill(state, "{" .. t.key .. "}") .. " is already overdue, so any time you find belongs there first." end
  if not room then return "Nothing is due at the moment, so your time is your own." end
  if room >= 60 then
    return "At an unhurried pace you have about " .. clock.hm(math.floor(room / 60) * 60) .. " to spare, counting the " .. what .. "."
  end
  if room >= -30 then return "There is next to no time to spare, counting the " .. what .. "." end
  return "You are already about " .. clock.hm(math.ceil(-room / 60) * 60) .. " short of an unhurried pace for the " .. what .. "."
end

-- What choosing an event option does, built from its effects so the words
-- can never disagree with what happens: time spent now, new commitments,
-- new or changed work, moved deadlines and stress.
local function consequences(state, o, ev)
  if ev.times and o.overlay then -- the same thing at different hours: only the hour is worth telling
    local day = state.day + o.overlay.day_offset
    local text = "Day " .. day .. " " .. clock.weekday_name(day) .. ", " .. clock.fmt(o.overlay.start) .. "-" .. clock.fmt(o.overlay.finish)
    local over = taken_from(state, o.overlay.finish - o.overlay.start, day, o.overlay.start)
    return text .. (over and (", out of " .. over .. ".") or ". Nothing is booked then.")
  end
  local parts = {}
  parts[#parts + 1] = (o.minutes or 0) > 0 and ("takes " .. clock.hm(o.minutes) .. " now") or "takes no time now"
  -- time always comes from somewhere: what the plan had for these minutes
  local from = (o.minutes or 0) >= 15 and taken_from(state, o.minutes)
  if from then parts[1] = parts[1] .. ", out of " .. from end
  if o.overlay then
    local day = state.day + o.overlay.day_offset
    parts[#parts + 1] = "adds a commitment " .. (o.overlay.day_offset == 1 and "tomorrow" or ("on day " .. day)) .. ", " ..
      clock.fmt(o.overlay.start) .. "-" .. clock.fmt(o.overlay.finish)
    for _, s in ipairs(timetable.slots_on(state.baseline, day)) do
      if s.start < o.overlay.finish and s.finish > o.overlay.start and not (state.exec.released or {})[s.id] then
        parts[#parts] = parts[#parts] .. ", over your " .. timetable.find(state.baseline, s.item).title
        break
      end
    end
    for _, other in ipairs(state.overlays) do -- something else promised for that hour
      if other.day == day and other.start < o.overlay.finish and other.finish > o.overlay.start then
        parts[#parts] = parts[#parts] .. ", at the same time as your " .. other.title
        break
      end
    end
  end
  if o.task then
    parts[#parts + 1] = "adds " .. clock.hm(o.task.minutes) .. " of new work (" .. o.task.title .. "), due day " ..
      math.min(state.days, state.day + o.task.due_in)
  end
  if o.progress then
    local t = current_task(state, state.decision and state.decision.resume)
    if t then parts[#parts + 1] = "gets up to " .. clock.hm(o.progress) .. " of the " .. fill(state, "{" .. t.key .. "}") .. " done" end
  end
  if o.release then
    local slot = events.next_fixed(state, o.release)
    if slot then parts[#parts + 1] = "frees day " .. slot.day .. ", " .. clock.fmt(slot.start) .. "-" .. clock.fmt(slot.finish) end
  end
  if o.need_delta then
    local t = delta_task(state, o.need_delta, state.decision and state.decision.resume)
    if t and t.status ~= "done" then parts[#parts + 1] = t.title .. " will take about " ..
      clock.hm(math.abs(o.need_delta.minutes)) .. (o.need_delta.minutes > 0 and " longer" or " less") end
  end
  if o.move_due then
    local t = M.find_task(state, o.move_due.key)
    if t and t.status ~= "done" then
      parts[#parts + 1] = t.title .. " deadline moves to day " .. math.max(state.day, t.due + o.move_due.days)
    end
  end
  if o.stress and o.stress > 0 then parts[#parts + 1] = "raises stress"
  elseif o.stress and o.stress < 0 then parts[#parts + 1] = o.stress <= -1.5 and "lowers stress a lot" or "lowers stress" end
  -- what stays to spare afterwards, by the same count as the line above the answers
  local cost, room = events.cost(o), M.room(state)
  if room and cost >= 30 then
    local left = room - cost
    parts[#parts + 1] = left >= 60 and ("leaves about " .. clock.hm(math.floor(left / 60) * 60) .. " to spare") or
      (left >= 0 and "leaves next to nothing to spare" or ("leaves you about " .. clock.hm(math.ceil(-left / 60) * 60) .. " short"))
  end
  if o.note then parts[#parts + 1] = o.note:find("^Jordan") and o.note or o.note:sub(1, 1):lower() .. o.note:sub(2) end
  local text = table.concat(parts, "; ")
  return text:sub(1, 1):upper() .. text:sub(2) .. "."
end

-- Describes the pending decision for the interface: text, progress and the
-- available options with their costs. It never reveals the hidden effort.
function M.decision_info(state)
  local d = state.decision
  if not d then return nil end
  if d.kind == "event" then
    local ev = situation(state, d.event)
    local options = {}
    for _, o in ipairs(ev.options) do
      local entry = { id = o.id, label = fill(state, o.label), minutes = o.minutes or 0, outcome = fill(state, o.outcome),
        consequence = consequences(state, o, ev) }
      if ev.kind == "optional" and (o.minutes or 0) > 0 then
        local clash = commitment_clash(state, state.minute, o.minutes)
        if clash then entry.disabled = "Clashes with " .. clash.title .. " at " .. clock.fmt(clash.start) end
        if state.minute + o.minutes > clock.MIDNIGHT then entry.disabled = "Not enough of the day left" end
      end
      if o.overlay then entry.disabled = entry.disabled or promised(state, o.overlay) end
      -- an extension is no help for work that is finished or already overdue
      if o.move_due and o.move_due.days > 0 then
        local t = M.find_task(state, o.move_due.key)
        if not t or t.status == "done" then entry.disabled = "No use: that work is already finished"
        elseif t.status == "overdue" then entry.disabled = "No use: " .. t.title .. " is already overdue" end
      end
      options[#options + 1] = entry
    end
    -- there is always an answer: a word on the way to the next commitment is
    -- possible even when a real conversation is not
    local open, short, helps
    for _, o in ipairs(ev.options) do helps = helps or (ev.times and o.overlay and o.overlay.helps) or nil end
    local aided = helps and M.find_task(state, help_key(state, helps))
    for _, entry in ipairs(options) do
      open = open or not entry.disabled
      if not short or entry.minutes <= short.minutes then short = entry end
    end
    if not open then short.disabled = nil end
    return { kind = "event", title = ev.title, text = fill(state, ev.text), unavoidable = ev.kind == "unavoidable", options = options, room = room_line(state), hope = ev.hope,
      note = aided and ("Going takes " .. clock.hm(60) .. " and saves about " .. clock.hm(helps.minutes) .. " of the " .. fill(state, "{" .. aided.key .. "}") .. ". You can say no.") or ev.kind == "unavoidable" and "This is a disruption, not an invitation. Decide how to respond." or
        (ev.hope and "This is about what you hope for. It is not part of the score." or "A request, not a duty. You can say no.") }
  end
  if d.kind == "resume" then
    local task = M.find_task(state, d.key)
    return { kind = "resume", title = "Pick up again?", text = "The interruption is over. You have worked " ..
      clock.hm(task.done) .. " on " .. task.title .. " (you estimated " .. clock.hm(task.estimate) .. ").",
      options = { { id = "resume", label = "Carry on until " .. clock.fmt(M.work_until(state, d.key)),
        note = "On " .. task.title .. (block_at(state, state.minute) and "." or ", in time you had not planned.") },
        { id = "stop", label = "Not now" } } }
  end
  local STOP_NOTE = "No more time is spent. You can pick it up again from Activities whenever you have time."
  if d.kind == "check" then
    local task = M.find_task(state, d.key)
    local facts, later = task_facts(state, task, d.at)
    if d.reason == "estimate" then
      return { kind = "check", reason = "estimate", title = "Past your estimate",
        text = "You have now worked as long as " .. (task.unplanned and "expected on " or "you estimated for ") .. task.title .. ", and it is not finished. " .. facts ..
          " " .. later,
        options = { { id = "go", label = "Keep working on it", note = "You decide again at the next boundary." },
          { id = "stop", label = "Stop here", note = STOP_NOTE } } }
    end
    if d.reason == "estimate_break" then
      return { kind = "check", reason = "estimate_break", title = "Past your estimate, and time for a break",
        text = "You have worked as long as " .. (task.unplanned and "expected on " or "you estimated for ") .. task.title .. ", and " .. clock.hm(stretch(state)) ..
          " without a real pause. " .. facts .. " " .. later,
        options = {
          { id = "rest", label = "Take a " .. M.BREAK_MINUTES .. "-minute break", note = "Lowers stress. Afterwards, pick the work up again from Activities if you choose." },
          { id = "go", label = "Keep working without a break", note = "Raises stress, and counts against a sustainable workload." },
          { id = "stop", label = "Stop here", note = STOP_NOTE },
        } }
    end
    return { kind = "check", reason = "break", title = "Time for a break?",
      text = "You have worked " .. clock.hm(stretch(state)) .. " without a real pause. " .. facts,
      options = {
        { id = "rest", label = "Take a " .. M.BREAK_MINUTES .. "-minute break", note = "Lowers stress. Then carry on if you like." },
        { id = "go", label = "Push on without a break", note = "Raises stress, and counts against a sustainable workload." },
        { id = "stop", label = "Stop here", note = STOP_NOTE },
      } }
  end
  local task = d.key and d.type == "work" and M.find_task(state, d.key) or nil
  local n = d.next
  local go_label, go_cost
  -- a rest ends when it is over, not where the block does
  if d.rest_until and d.rest_until < n.finish then n = { kind = n.kind, id = n.id, title = n.title, start = n.start, finish = d.rest_until } end
  if n.kind == "buffer" then
    go_label, go_cost = "Use contingency time until " .. clock.fmt(n.finish), "contingency"
  elseif n.kind == "free" then
    go_label, go_cost = "Use free time until " .. clock.fmt(n.finish), "free time"
  elseif n.kind == "task" or n.kind == "optional" then
    go_label, go_cost = "Give up " .. n.title .. " (" .. clock.fmt(n.start) .. "-" .. clock.fmt(n.finish) .. ")", "sacrifice"
  else
    go_label, go_cost = "Go on in unplanned time, to " .. clock.fmt(n.finish) .. (d.type == "work" and " at the latest" or ""), "unplanned time"
  end
  local title, intro
  local borrowed = d.from == "buffer" or d.from == "free" or d.from == "displaced"
  if d.session then
    title, intro = "Session over", "This planned session is over and contingency follows it."
  elseif borrowed then
    title = d.from == "buffer" and "Contingency used up" or (d.from == "free" and "Free time over" or "Borrowed time over")
    intro = "The time you chose to use ends here."
  elseif d.overrun and d.from ~= "open" then
    title, intro = "Scheduled time used up", "The time you scheduled for this is over, and it is not finished."
  else
    title = n.kind == "gap" and "Keep going?" or (n.kind == "buffer" and "Contingency ahead" or (n.kind == "free" and "Free time ahead" or n.title .. " is next"))
    local spec = d.type == "rest" and d.key and rest_spec(d.key)
    if spec and n.kind ~= "gap" then
      intro = spec.label .. " runs into " .. n.title .. ", booked " .. clock.fmt(n.start) .. "-" .. clock.fmt(n.finish) .. "."
    end
  end
  local lines = { intro }
  if task then
    local facts, later = task_facts(state, task, d.at)
    lines[#lines + 1] = facts
    lines[#lines + 1] = later
    local left = (original_estimate(state, task.key) or task.estimate) - task.done
    if left > 0 and left <= M.ESTIMATE_NEAR then
      lines[#lines + 1] = "Your estimate runs out in " .. clock.hm(left) .. "; going on covers that too."
    end
  end
  if task then
    local pause = stretch_limit(state) - stretch(state)
    if pause > 0 and pause < n.finish - d.at then lines[#lines + 1] = "A break falls due in " .. clock.hm(pause) .. "." end
  end
  local spare = {}
  local buffer, free = reserved_left(state, "buffer", d.at), reserved_left(state, "free", d.at)
  if buffer > 0 then spare[#spare + 1] = clock.hm(buffer) .. " of contingency" end
  if free > 0 then spare[#spare + 1] = clock.hm(free) .. " of free time" end
  if #spare > 0 then lines[#lines + 1] = "Left today: " .. table.concat(spare, " and ") .. "." end
  local ahead = {}
  for _, a in ipairs(M.ahead_today(state)) do
    if a.kind == "fixed" and a.start >= d.at then ahead[#ahead + 1] = a.title .. " " .. clock.fmt(a.start) end
  end
  if #ahead > 0 then lines[#lines + 1] = "Commitments still ahead today: " .. table.concat(ahead, ", ") .. "." end
  return { kind = "continue", title = title, text = table.concat(lines, " "), cost = go_cost,
    options = { { id = "go", label = go_label, cost = go_cost, minutes = n.finish - d.at },
      { id = "stop", label = "Stop here", note = task and STOP_NOTE or nil } } }
end

local function apply_effects(state, option, resume)
  if option.stress then change_stress(state, option.stress) end
  if option.need_delta then
    local t = delta_task(state, option.need_delta, resume)
    if t then lighten(state, t, -option.need_delta.minutes) end
  end
  if option.progress then
    local t = current_task(state, resume)
    if t then t.done = math.max(t.done, math.min(t.need - clock.STEP, steps.limit(t), t.done + option.progress)); steps.reach(state, t) end
  end
  if option.release then
    local slot = events.next_fixed(state, option.release)
    if slot then
      state.exec.released = state.exec.released or {}
      state.exec.released[slot.id] = slot.day
    end
  end
  if option.task then
    add_task(state, { key = option.task.key, title = option.task.title, place = option.task.place,
      need = option.task.minutes, estimate = option.task.minutes, due = state.day + option.task.due_in, unplanned = true })
  end
  if option.move_due then
    local t = M.find_task(state, option.move_due.key)
    if t and t.status ~= "done" then
      t.due = math.max(state.day, t.due + option.move_due.days)
      if option.move_due.days < 0 then t.shifted_unavoidable = true end
    end
  end
  if option.overlay then
    local day = state.day + option.overlay.day_offset
    if day <= state.days then
      state.overlays[#state.overlays + 1] = { id = "o" .. state.next_overlay, day = day, start = option.overlay.start,
        finish = option.overlay.finish, title = option.overlay.title, story = option.overlay.story, hope = option.overlay.hope,
        helps = option.overlay.helps and { key = help_key(state, option.overlay.helps), minutes = option.overlay.helps.minutes } or nil }
      state.next_overlay = state.next_overlay + 1
    end
  end
end

function M.decide(state, option_id)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  local d = state.decision
  if not d then return nil, "Nothing to decide." end
  if option_id == "stop" and d.key then -- just answered: following on does not ask again today
    state.exec.told = state.exec.told or {}
    state.exec.told[d.key] = state.day
  end
  if d.kind == "event" then
    local ev = situation(state, d.event)
    local option
    for _, o in ipairs(ev.options) do if o.id == option_id then option = o end end
    if not option then return nil, "Unknown choice." end
    for _, o in ipairs(M.decision_info(state).options) do
      if o.id == option_id and o.disabled then return nil, o.disabled end
    end
    local unavoidable = ev.kind == "unavoidable"
    local q, why = M.judge(state, ev, option)
    state.decision = nil
    local at = state.minute
    pass_time(state, option.minutes or 0, "event", ev.id, unavoidable)
    if ev.hope then
      local more = aspirations.choose(state, option)
      if more then apply_effects(state, more, d.resume) end
    end
    apply_effects(state, option, d.resume)
    state.exec.events[#state.exec.events + 1] = { id = ev.id, day = state.day, at = at, option = option.id, q = q, why = not ev.hope and why or nil, hope = ev.hope,
      unavoidable = unavoidable, minutes = state.minute - at }
    choice_log(state, "event", ev.id .. ":" .. option.id)
    log(state, ev.title .. ": " .. option.label)
    -- offer to pick the work up again only if it can be: not at midnight
    -- and not when the interruption ran into a commitment
    local task = d.resume and M.find_task(state, d.resume)
    local now = state.minute < clock.MIDNIGHT and block_at(state, state.minute)
    if task and task.status ~= "done" and state.minute < clock.MIDNIGHT
      and not (now and effective_kind(state, now) == "fixed") then
      state.decision = { kind = "resume", key = task.key, at = state.minute }
    end
    state.last = { reason = "event_done", from = at, to = state.minute, day = state.day, type = "event", active = 0,
      outcome = fill(state, option.outcome) }
    return state.last
  end
  if d.kind == "resume" then
    if option_id ~= "resume" and option_id ~= "stop" then return nil, "Unknown choice." end
    state.decision = nil
    choice_log(state, "resume", option_id)
    if option_id == "resume" then
      local res = M.work(state, d.key)
      if res then return res end
      -- nothing can be resumed right now (an older save): just stop
    end
    state.last = { reason = "stopped", from = state.minute, to = state.minute, day = state.day, type = "work", key = d.key, active = 0 }
    return state.last
  end
  if d.kind == "check" then
    local task = M.find_task(state, d.key)
    local can_rest = d.reason == "break" or d.reason == "estimate_break"
    if option_id ~= "go" and option_id ~= "stop" and not (option_id == "rest" and can_rest) then
      return nil, "Unknown choice."
    end
    state.decision = nil
    choice_log(state, d.reason, option_id)
    if option_id == "stop" then
      state.last = { reason = "stopped", from = state.minute, to = state.minute, day = state.day, key = d.key, type = "work", active = 0 }
      return state.last
    end
    -- having seen that the estimate is used up, the player is not asked again
    if d.reason == "estimate_break" and option_id ~= "stop" then task.past_estimate = true end
    if option_id == "rest" then
      local from = state.minute
      -- a break offered after a long stretch never counts as giving up a slot
      local res = run(state, { type = "rest", key = "breather", is_break = true,
        until_minute = math.min(clock.MIDNIGHT, state.minute + M.BREAK_MINUTES) })
      if res.reason == "done" then rested(state, "breather", rest_spec("breather")) end
      res.from = from
      return finish_run(state, res)
    end
    if d.reason == "estimate" then
      task.past_estimate = true
    elseif d.reason ~= "estimate_break" or option_id == "go" then
      local now = stretch(state)
      state.push = { day = state.day, from = now, limit = now + M.PUSH_EXTRA }
      change_stress(state, M.PUSH_STRESS)
      state.exec.pushed[state.day] = (state.exec.pushed[state.day] or 0) + 1
    end
    return M.work(state, d.key)
  end
  -- continue
  if option_id ~= "go" and option_id ~= "stop" then return nil, "Unknown choice." end
  state.decision = nil
  choice_log(state, "continue", option_id)
  if option_id == "stop" then
    state.last = { reason = "stopped", from = state.minute, to = state.minute, day = state.day, key = d.key, type = d.type, active = 0 }
    return state.last
  end
  -- choosing to go on past the plan also answers "past your estimate",
  -- including an estimate the question said was about to run out
  local task = d.type == "work" and M.find_task(state, d.key)
  if task and task.done + M.ESTIMATE_NEAR >= (original_estimate(state, d.key) or task.estimate) then task.past_estimate = true end
  local grants = {}
  if d.next.id then grants[d.next.id] = true end
  local res = run(state, { type = d.type, key = d.key, grants = grants, overrun = d.overrun, until_minute = d.rest_until })
  if d.type == "rest" and res.reason == "done" then res.outcome = rested(state, d.key, rest_spec(d.key)) end
  return finish_run(state, res)
end

---------------------------------------------------------------------------
-- What the player sees now (never the hidden effort)
---------------------------------------------------------------------------
-- Obligations still ahead today: fixed commitments not yet attended and
-- unfinished planned study slots.
-- The next commitment today at this place, when there is nothing before it that
-- needs doing: somebody at the door early can go in and wait for it.
function M.waiting_for(state, place)
  if state.phase ~= "locked" or state.decision or state.minute >= clock.MIDNIGHT then return nil end
  local first = M.ahead_today(state)[1]
  if not first or first.kind ~= "fixed" or first.start <= state.minute then return nil end
  local b = block_at(state, first.start)
  if b and b.place == place then return { title = first.title, start = first.start, finish = first.finish } end
end

-- Waits for it and attends it. Something may come up on the way there.
function M.attend_next(state, place)
  local w = M.waiting_for(state, place)
  if not w then return nil, "Nothing to wait for here." end
  local from = state.minute
  for _ = 1, 40 do
    if state.minute >= w.start or state.decision then break end
    local res, reason = M.skip(state, false)
    if not res then return nil, reason end
    if state.decision then return res end
  end
  local res, reason = M.attend(state)
  if res and res.reason ~= "event" then res.waited = w.start - from end
  return res, reason
end

function M.ahead_today(state)
  local out = {}
  if state.phase ~= "locked" then return out end
  local function add(title, start, finish, kind, id)
    if finish > state.minute then out[#out + 1] = { title = title, start = start, finish = finish, kind = kind, id = id } end
  end
  for _, s in ipairs(timetable.slots_on(state.baseline, state.day)) do
    local item = timetable.find(state.baseline, s.item)
    if s.fixed then
      if not (state.exec.released or {})[s.id] and (state.exec.attended[s.id] or 0) < (s.finish - s.start) / 2 then add(item.title, s.start, s.finish, "fixed", s.id) end
    elseif item.kind == "task" then
      local t = M.find_task(state, s.item)
      if t and t.status ~= "done" and not steps.waiting(state, t) then add(item.title, s.start, s.finish, "task", s.id) end
    end
  end
  for _, o in ipairs(state.overlays) do
    if o.day == state.day and (state.exec.attended[o.id] or 0) < (o.finish - o.start) / 2 then
      add(o.title, o.start, o.finish, "fixed", o.id)
    end
  end
  table.sort(out, function(a, b) return a.start < b.start end)
  return out
end

-- The single suggested action, its end point and the next commitment.
function M.view(state)
  local v = { day = state.day, minute = state.minute, clock = clock.fmt(state.minute), daypart = clock.daypart(state.minute),
    weekday = clock.weekday_name(state.day) }
  if state.phase ~= "locked" then return v end
  v.ahead = M.ahead_today(state)
  for _, a in ipairs(v.ahead) do
    if a.finish > state.minute then v.next_commitment = a; break end
  end
  if state.decision then v.action = { id = "decide", label = "Decide" }; return v end
  if state.minute >= clock.MIDNIGHT then v.action = { id = "sleep", label = "Finish the day" }; return v end
  local b = block_at(state, state.minute)
  local kind = effective_kind(state, b)
  if kind == "fixed" then
    v.action = { id = "attend", label = b.title, until_minute = b.finish }
    v.objective, v.place = b.title, b.place
  elseif kind == "task" then
    local until_minute = math.min(b.finish, M.work_until(state, b.key) or b.finish)
    v.action = { id = "work", label = "Work on " .. b.title, key = b.key, until_minute = until_minute }
    v.objective, v.place = b.title, b.place
  elseif kind == "optional" then
    v.action = { id = "recreation", label = b.title, key = b.key, until_minute = b.finish }
    v.objective, v.place = b.title, b.place
    if b.key == aspirations.KEY then
      local step = hope_step(state, b)
      v.action.label, v.place = step.label, step.place
      v.action.until_minute = step.flex and math.min(b.finish, state.minute + aspirations.left(state, step)) or state.minute + step.minutes
    end
  else
    local nxt = next_edge(state, state.minute)
    local nb = block_at(state, nxt)
    -- with nothing left on the timetable, one press finishes the day
    if nxt >= clock.MIDNIGHT then v.action = { id = "sleep", label = "Finish the day" }
    else v.action = { id = "skip", label = "Skip to " .. clock.fmt(nxt), until_minute = nxt } end
    v.objective = kind == "free" and "Free time" or (kind == "buffer" and "Contingency time" or "Nothing scheduled")
    local held = b and b.kind == "task" and M.find_task(state, b.key)
    local wait = held and steps.waiting(state, held)
    if wait then v.objective = "Waiting (" .. held.title .. "): " .. wait end
    if nb and nxt < clock.MIDNIGHT then v.up_next = nb.title .. (effective_kind(state, nb) == "open" and (M.find_task(state, nb.key).status == "done" and " (finished: free time)" or " (has to wait)") or "") end
  end
  v.expected_finish = v.action.until_minute
  return v
end

-- What the player can know about an open task: how much is left by their own
-- guess, how much time is still booked for it before it is due, and the days.
-- Nothing here comes from the hidden effort.
-- What is outstanding now. Study that was booked and not done does not go away:
-- it is carried over to the next day, and piles up until it is worked off.
-- { rows = { { key, title, place, due, late, carried, today, left } }, carried, today }
function M.todo(state)
  local out = { rows = {}, carried = 0, today = 0 }
  for _, t in ipairs(M.open_tasks(state)) do
    local past, today = 0, 0
    for _, s in ipairs(state.baseline.slots) do
      if s.item == t.key then
        if s.day < state.day or (s.day == state.day and s.finish <= state.minute) then past = past + s.finish - s.start
        elseif s.day == state.day then today = today + s.finish - math.max(s.start, state.minute) end
      end
    end
    local left = math.max(t.estimate - t.done, 0)
    -- work that turned up was never booked: all of it is still to be found time for
    local carried = (t.unplanned or t.status == "overdue") and left or math.max(0, math.min(past, t.estimate) - t.done)
    if t.done >= t.estimate then carried = 0 end -- past the guess: nobody knows how much is left
    out.rows[#out.rows + 1] = { key = t.key, title = t.title, place = t.place, due = t.due, late = t.status == "overdue", new = t.unplanned,
      carried = carried, today = math.min(today, math.max(0, left - carried)), left = left }
    out.carried, out.today = out.carried + carried, out.today + math.min(today, math.max(0, left - carried))
  end
  return out
end

-- The rest of the semester as it looks at the end of a week: what is still to
-- do and what is booked for it, at the rate the player's guesses have come true
-- so far, and what is left to answer it with. Uses only what the player knows.
-- { rows = { { key, title, due, left, booked } }, lines = {}, short }
function M.ahead(state)
  local out = { rows = {}, lines = {}, short = 0 }
  local guessed, took = 0, 0
  for _, t in ipairs(state.tasks) do
    if t.status == "done" and not t.unplanned then
      guessed, took = guessed + (original_estimate(state, t.key) or t.estimate), took + t.need + (t.helped or 0)
    end
  end
  local rate, last, example = guessed > 0 and took / guessed or 1, state.day, nil
  for _, t in ipairs(state.tasks) do
    if t.status ~= "done" then
      local o = M.outlook(state, t)
      local estimate = original_estimate(state, t.key) or t.estimate
      local expect = math.max(o.left, not t.unplanned and rate >= 1.15 and math.ceil((estimate * rate - t.done) / 15) * 15 or 0, o.past and 60 or 0)
      if rate >= 1.15 and not t.unplanned and expect >= o.left + 30 and not example then example = t.title .. " needs about " .. clock.hm(expect) .. " more, not " .. clock.hm(o.left) end
      out.rows[#out.rows + 1] = { key = t.key, title = t.title, due = t.due, left = expect, booked = o.booked, late = t.status == "overdue" or nil }
      out.short = out.short + math.max(0, expect - o.booked)
      last = math.max(last, t.due)
    end
  end
  table.sort(out.rows, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.key < b.key end)
  local function line(text) out.lines[#out.lines + 1] = text end
  if #out.rows == 0 then line("Everything handed out so far is done."); return out end
  if example then line("Work took " .. string.format("%.1f", rate) .. " times your guesses so far. At that rate " .. example .. ".") end
  local buffer, free = 0, 0
  for _, s in ipairs(state.baseline.slots) do
    if s.day > state.day and s.day <= last then
      local kind = timetable.find(state.baseline, s.item).kind
      if kind == "buffer" then buffer = buffer + s.finish - s.start elseif kind == "free" then free = free + s.finish - s.start end
    end
  end
  if out.short >= 30 then
    line(clock.hm(out.short) .. " of it is not booked. " .. (buffer + free > 0 and ("Before the deadlines you still have " ..
      (buffer > 0 and (clock.hm(buffer) .. " of contingency") or "") .. (buffer > 0 and free > 0 and " and " or "") .. (free > 0 and (clock.hm(free) .. " of free time") or "") .. ".")
      or "It has to come out of hours you have not planned."))
  else
    line("All of it is booked" .. (buffer > 0 and (", with " .. clock.hm(buffer) .. " of contingency to spare.") or ", but no contingency is left before the deadlines."))
  end
  local room, which = M.room(state)
  if room and room < 180 and which then
    line(room >= 60 and ("Tightest: " .. which.title .. ". About " .. clock.hm(math.floor(room / 60) * 60) .. " to spare at an unhurried pace.") or
      ("Tightest: " .. which.title .. ". It does not fit at an unhurried pace. Start there."))
  end
  return out
end

function M.outlook(state, t)
  local booked = 0
  for _, s in ipairs(state.baseline.slots) do
    if s.item == t.key and (s.day > state.day or (s.day == state.day and s.finish > state.minute)) and s.day <= t.due then
      booked = booked + s.finish - (s.day == state.day and math.max(s.start, state.minute) or s.start)
    end
  end
  return { left = math.max(0, t.estimate - t.done), booked = booked, days = t.due - state.day, past = t.done >= t.estimate }
end

-- An open task that is overdue, or due by tomorrow without enough sessions
-- still booked to reach its estimate; or nil. Only what the player can see
-- counts: the plan, the estimate and the hours done.
function M.falling_behind(state, any_day)
  for _, t in ipairs(M.open_tasks(state)) do
    if t.status == "overdue" then return t end
    if t.due - state.day <= 1 or (any_day and t.done > 0) then
      local o = M.outlook(state, t)
      if o.past or o.booked + 30 <= o.left then return t end
    end
  end
  return nil
end

-- Is every assignment finished, with none still to be handed out?
function M.all_work_done(state)
  for _, t in ipairs(state.tasks) do if t.status ~= "done" then return false end end
  return #state.tasks > 0
end

-- Follows the locked timetable, one action after another, until something
-- needs the player: a decision or surprise, the end of the day, a commitment
-- that would be skipped, or reserved or open time while work is falling
-- behind (that time may be worth using). Each step is the same action the
-- Start button would take, so nothing happens that the player could not do
-- one press at a time. Returns the last step's result with `from` moved to
-- where following began and `follow` listing what was done.
--
-- With `nights`, and only while no coursework is left, it also carries on
-- through the nights: the quiet end of a semester finished early takes one
-- press instead of two a day. It still stops for every surprise and review.
function M.follow(state, nights)
  local ok, reason = guard(state); if not ok then return nil, reason end
  local from, first_day, did, finished, res, where, news = state.minute, state.day, {}, {}, nil, nil, {}
  nights = nights and M.all_work_done(state)
  for i = 1, nights and 400 or 64 do
    if state.decision or state.phase ~= "locked" then break end
    local v = M.view(state)
    local act = v.action
    if act and act.id == "sleep" and nights then
      res = M.end_day(state, false)
      if not res then break end
      if state.phase ~= "locked" or state.decision or (state.day - 1) % 7 == 0 then break end
      act = nil
    elseif not act or act.id == "sleep" or act.id == "decide" then break end
    if act then
    -- time that could still save something is not skipped without a word: once
    -- a day for each task it stops and says so, and the next press goes on
    if act.id == "skip" then
      local b = block_at(state, state.minute)
      local t = M.falling_behind(state, effective_kind(state, b) == "buffer")
      local told = state.exec.told or {}
      if t and t.status ~= "overdue" and told[t.key] ~= state.day then
        state.exec.told = told
        told[t.key] = state.day
        if state.practice then break end
        res = { reason = "behind", key = t.key, from = from, to = state.minute, day = state.day, active = 0 }
        state.last = res
        break
      end
      if t and i > 1 then break end
    end
    local err
    local chance, at = nil, nil
    if act.id == "skip" and not nights then chance, at = M.opening(state) end
    if chance then
      -- free hours are worth a pause when they hold something the student hopes for
      if at > state.minute then res = M.skip(state, false, at) end
      if state.decision or state.minute ~= at then break end
      state.exec.offered = state.exec.offered or {}
      state.exec.offered.day = state.day
      state.exec.offered[chance.id] = moments.count(state, chance.id) + 1
      res = { reason = "offer", moment = chance.id, from = from, to = at, day = state.day, active = 0 }
      state.last = res
      break
    end
    if act.id == "attend" then res, err = M.attend(state)
    elseif act.id == "work" then res, err = M.work(state, act.key)
    elseif act.id == "recreation" then res, err = M.scheduled_rest(state)
    else res, err = M.skip(state, false) end
    if not res then
      if i == 1 then return nil, err end
      break
    end
    if act.id ~= "skip" then did[#did + 1] = v.objective or act.label; where = v.place or where end
    for _, s in ipairs(res.steps or {}) do news[#news + 1] = { key = res.key, step = s } end
    if res.reason == "complete" and res.key then finished[#finished + 1] = res.key end
    if state.day ~= v.day then break end
    end
  end
  if not res then return nil, "Nothing on the timetable to follow right now." end
  state.last.follow = { from = from, from_day = first_day, steps = did, finished = finished, place = where, news = news }
  local out = {}
  for k, x in pairs(res) do out[k] = x end
  out.from = from
  return out
end

---------------------------------------------------------------------------
-- Days
---------------------------------------------------------------------------
local function pick_target(state, ev)
  local best
  for _, s in ipairs(timetable.slots_on(state.baseline, state.day)) do
    local item = timetable.find(state.baseline, s.item)
    if not s.fixed and s.finish - s.start >= 45 and s.start >= state.minute and not best then
      local t = item.kind == "task" and M.find_task(state, s.item)
      local open = t and t.status ~= "done"
      if ev.target == "any_task" and open then best = s
      elseif ev.target:sub(1, 5) == "task:" and open and s.item == ev.target:sub(6) then best = s
      elseif ev.target == "free" and item.kind == "free" then best = s
      elseif ev.target == "any" and (item.kind == "task" or item.kind == "free" or item.kind == "buffer") then best = s end
    end
  end
  if not best and ev.target == "free" then
    local t = 1140 -- an evening with nothing booked
    if not timetable.slot_at(state.baseline, state.day, t) and not timetable.slot_at(state.baseline, state.day, t + 60) then
      best = { start = t, finish = t + 60 }
    end
  end
  return best
end

-- Decides, once per day and from the seeded stream, whether anything happens
-- today. Many days are quiet. Nothing happens on day 1.
local function schedule_event(state)
  state.day_event = nil
  if state.practice then
    local e = content.PRACTICE.event
    if state.day == e.day then state.day_event = { id = e.id, at = e.minute } end
    return
  end
  local beat = aspirations.due(state)
  if beat then
    -- it takes the place of the day's surprise, so the days get no fuller
    state.day_event = { id = beat, at = math.max(aspirations.ask_at(state), state.minute + 1) }
    state.last_event_day = state.day
    return
  end
  -- the evening somebody worked towards is the event of that day
  for _, o in ipairs(state.overlays) do if o.hope and o.day == state.day then return end end
  if state.no_events or state.day < 2 or state.event_count >= M.MAX_EVENTS then return end
  if state.last_event_day and state.day - state.last_event_day < 2 then return end
  if next_random(state) > M.EVENT_CHANCE then return end
  local choices, total = {}, 0
  for _, e in ipairs(events.eligible(state.profile, state)) do
    local slot = pick_target(state, e)
    if slot then
      -- last semester's stories come round again less often
      local weight = e.weight * (state.previous and state.previous.events and state.previous.events[e.id] and 0.3 or 1)
      choices[#choices + 1] = { e = e, slot = slot, weight = weight }
      total = total + weight
    end
  end
  if #choices == 0 then return end
  local roll = next_random(state) * total
  local pick = choices[#choices]
  for _, c in ipairs(choices) do
    roll = roll - c.weight
    if roll <= 0 then pick = c; break end
  end
  local span = pick.slot.finish - pick.slot.start
  local at = pick.slot.start + math.floor(span * (0.3 + 0.4 * next_random(state)) / 5) * 5
  state.day_event = { id = pick.e.id, at = math.max(at, state.minute + 1) }
  state.last_event_day = state.day
end

local function begin_day(state)
  state.minute = clock.WAKE + (state.wake_delay or 0)
  state.wake_delay = 0
  state.late_today = false
  schedule_event(state)
end

-- Compares each day's baseline slots with what happened, from the segments.
-- Never edits the baseline. Records minutes as kept, freed (finished early),
-- displaced (the player gave the slot up), lost to events, or missed.
local function settle_day(state)
  local day, segs = state.day, state.exec.segments
  local function sum(slot_id, filter)
    local n = 0
    for _, g in ipairs(segs) do
      if g.day == day and g.slot == slot_id and filter(g) then n = n + (g.finish - g.start) end
    end
    return n
  end
  local s = { day = day, planned = 0, kept = 0, missed = 0, freed = 0, event_unavoidable = 0, event_voluntary = 0,
    displaced = 0, buffer_used = 0, free_used = 0, obligations = 0, attended = 0, missed_obligations = 0,
    excused_obligations = 0, worked = 0, unplanned_work = 0, rec_planned = 0, rec_done = 0, breaks = 0 }
  for _, g in ipairs(segs) do
    if g.day == day and g.type == "work" then
      s.worked = s.worked + (g.finish - g.start)
      -- work that only turned up later could not have been in the plan
      local t = M.find_task(state, g.key)
      if g.pool == "open" and t and t.unplanned then s.extra_work = (s.extra_work or 0) + (g.finish - g.start)
      elseif g.pool == "open" then s.unplanned_work = s.unplanned_work + (g.finish - g.start) end
    end
  end
  for _, slot in ipairs(timetable.slots_on(state.baseline, day)) do
    local item = timetable.find(state.baseline, slot.item)
    local len = slot.finish - slot.start
    if slot.fixed then
      s.obligations = s.obligations + 1
      if (state.exec.attended[slot.id] or 0) >= len / 2 then
        s.attended = s.attended + 1
      elseif (state.exec.released or {})[slot.id] or sum(slot.id, function(g) return g.type == "event" and g.unavoidable end) > 0 then
        s.excused_obligations = s.excused_obligations + 1
      else
        s.missed_obligations = s.missed_obligations + 1
      end
    elseif item.kind == "task" then
      local own = sum(slot.id, function(g) return g.type == "work" and g.pool == "own" end)
      local ev_u = sum(slot.id, function(g) return g.type == "event" and g.unavoidable end)
      local ev_v = sum(slot.id, function(g) return g.type == "event" and not g.unavoidable end)
      local other = sum(slot.id, function(g) return (g.type == "work" or g.type == "rest") and g.pool == "displaced" end)
      local task = M.find_task(state, slot.item)
      local freed = 0
      if task and task.status == "done" then
        if task.finished_day < day then freed = len
        elseif task.finished_day == day then freed = math.max(0, slot.finish - math.max(slot.start, task.finished_minute)) end
      end
      local clash = 0
      for _, o in ipairs(state.overlays) do
        if o.day == day then clash = clash + math.max(0, math.min(slot.finish, o.finish) - math.max(slot.start, o.start)) end
      end
      other = other + clash
      freed = math.min(freed, len - own)
      local lost = len - own - freed
      ev_u = math.min(ev_u, lost)
      ev_v = math.min(ev_v, lost - ev_u)
      other = math.min(other, lost - ev_u - ev_v)
      s.overlay = (s.overlay or 0) + math.min(clash, other)
      local pause = math.min(sum(slot.id, function(g) return g.pool == "break" end), lost - ev_u - ev_v - other)
      s.breaks = s.breaks + pause
      local missed = lost - ev_u - ev_v - other - pause
      s.planned, s.kept, s.freed, s.missed = s.planned + len, s.kept + own, s.freed + freed, s.missed + missed
      s.event_unavoidable, s.event_voluntary, s.displaced = s.event_unavoidable + ev_u, s.event_voluntary + ev_v, s.displaced + other
    elseif item.kind == "optional" then
      s.rec_planned = s.rec_planned + len
      s.rec_done = s.rec_done + sum(slot.id, function(g) return g.type == "rest" and (g.key == slot.item or (slot.item == aspirations.KEY and aspirations.counts(state, g.key))) end)
    elseif item.kind == "buffer" then
      s.buffer_used = s.buffer_used + sum(slot.id, function(g) return g.pool == "buffer" and g.type == "work" end)
    elseif item.kind == "free" then
      s.free_used = s.free_used + sum(slot.id, function(g) return g.pool == "free" and g.type == "work" end)
      -- an application is no rest, even in free time
      s.free_kept = (s.free_kept or 0) + sum(slot.id, function(g) return g.type == "idle" or g.type == "rest" and not (moments.get(g.key) or {}).flex end)
    end
  end
  for _, o in ipairs(state.overlays) do
    if o.day == day and not o.hope then
      s.obligations = s.obligations + 1
      if (state.exec.attended[o.id] or 0) >= (o.finish - o.start) / 2 then s.attended = s.attended + 1
      else s.missed_obligations = s.missed_obligations + 1 end
    end
  end
  -- an application or a build is work: an hour of it tires like an hour of study
  s.hope = 0
  for _, g in ipairs(segs) do if g.day == day and g.type == "rest" and (moments.get(g.key) or {}).flex then s.hope = s.hope + g.finish - g.start end end
  s.load = s.worked + s.hope -- a lecture or shift tires half as much as study; `held` is their full length
  s.held = 0
  for _, slot in ipairs(timetable.slots_on(state.baseline, day)) do
    if slot.fixed then s.load, s.held = s.load + (state.exec.attended[slot.id] or 0) / 2, s.held + (state.exec.attended[slot.id] or 0) end
  end
  for _, o in ipairs(state.overlays) do
    if o.day == day then s.load, s.held = s.load + (state.exec.attended[o.id] or 0) / 2, s.held + (state.exec.attended[o.id] or 0) end
  end
  state.exec.settled[day] = s
  return s
end

-- Obligations the player would leave behind by ending the day now.
function M.unfinished_today(state) return M.ahead_today(state) end

-- Ends the fictional day: settles it, applies deadlines and stress, runs the
-- weekly review on days 7 and 14, and starts the next day. Leaving obligations
-- behind needs confirmed = true.
function M.end_day(state, confirmed)
  if state.phase ~= "locked" then return nil, "The semester is not running." end
  if state.decision then return nil, "Decide first." end
  -- what would be left behind is checked before any situation can move time on
  if not confirmed then
    local left = M.unfinished_today(state)
    if #left > 0 then return nil, "obligations", left end
  end
  local early = pre_event(state)
  if early then return early end
  local ev = state.day_event
  if ev and ev.at < clock.MIDNIGHT then
    -- a situation later today still happens before the day is over
    pass_time(state, ev.at - state.minute, "idle", nil)
    fire_event(state, nil)
    state.last = { reason = "event", from = state.minute, to = state.minute, day = state.day, type = "idle", active = 0 }
    return state.last
  end
  local notes, evening = {}, state.stress
  state.day_event = nil
  if state.minute < clock.MIDNIGHT then pass_time(state, clock.MIDNIGHT - state.minute, "idle", nil) end
  settle_day(state)
  local met = steps.meeting(state.baseline)
  local missed = met and met.day == state.day and steps.meet(state, M.find_task(state, "group"), false)
  if missed then notes[#notes + 1] = missed:gsub("%.$", "") end
  for _, t in ipairs(state.tasks) do
    if t.status == "open" and t.due == state.day then
      t.status = "overdue"
      state.stats.missed = state.stats.missed + 1
      change_stress(state, 1.5)
      notes[#notes + 1] = t.title .. " missed its deadline"
    end
  end
  if state.late_today then
    state.stats.late_nights = state.stats.late_nights + 1
    change_stress(state, M.LATE_NIGHT.stress)
    state.wake_delay = M.LATE_NIGHT.wake_delay
    notes[#notes + 1] = "A late night: you wake later and more tired"
  end
  if state.exec.settled[state.day].worked > M.LONG_DAY then notes[#notes + 1] = "A very long study day" end
  -- reserved free time that was really left free is a rest too
  local rested_today = (state.exec.rested[state.day] or 0) > 0 or (state.exec.settled[state.day].free_kept or 0) >= M.FREE_REST
  if rested_today then state.stats.rest_days = state.stats.rest_days + 1 end
  local load = state.exec.settled[state.day].load
  if load > M.LOAD_FREE then change_stress(state, math.min(M.LOAD_MAX, (load - M.LOAD_FREE) / 60 * M.LOAD_HOUR)) end
  state.no_rest = (rested_today or load <= M.LIGHT_DAY) and 0 or (state.no_rest or 0) + 1
  state.stats.no_rest = math.max(state.stats.no_rest or 0, state.no_rest)
  if state.no_rest > M.NO_REST_AFTER then
    change_stress(state, M.NO_REST)
    notes[#notes + 1] = state.no_rest .. " busy days in a row without a rest"
  end
  if not state.late_today and state.stress > M.REST_TO then
    change_stress(state, -math.min(state.stress - M.REST_TO, load <= M.LIGHT_DAY and M.LIGHT_NIGHT or M.NIGHT))
  end
  if state.stress - evening >= 0.5 then notes[#notes + 1] = "Yesterday's hours left stress at " .. string.format("%.1f", state.stress) end
  state.exec.settled[state.day].stress = math.floor(state.stress * 10 + 0.5) / 10
  if state.day % 7 == 0 then
    local week = state.day / 7
    state.reviews[week] = evaluate.review(state, week)
    if state.day < state.days then state.reviews[week].ahead = M.ahead(state) end
    notes[#notes + 1] = "Week " .. week .. " review is ready"
  end
  state.day = state.day + 1
  local was = state.minute
  state.minute = 0
  local over = state.day <= state.days and M.todo(state).carried or 0
  state.minute = was
  state.exec.settled[state.day - 1].carried = over
  if over >= 15 then notes[#notes + 1] = clock.hm(over) .. " of work carried over to today" end
  if state.day > state.days then
    state.finished = true
    state.phase = "finished"
    if aspirations.status(state) and not state.hope.out then state.hope.out, state.hope.marks.missed = "try", state.day end
    state.day = state.days
    state.minute = clock.MIDNIGHT
    state.result = evaluate.evaluate(state)
    notes[#notes + 1] = "The semester is over"
    state.last = { reason = "semester_over", day = state.day, notes = notes }
    return state.last
  end
  begin_day(state)
  for _, t in ipairs(state.tasks) do
    if t.opens == state.day and t.opens > 1 then notes[#notes + 1] = t.title .. " is handed out today (due day " .. t.due .. ")" end
  end
  state.last = { reason = "new_day", day = state.day, notes = notes, from = clock.MIDNIGHT, to = state.minute }
  return state.last
end

---------------------------------------------------------------------------
-- Confirming the plan
---------------------------------------------------------------------------
-- Locks the semester. The draft becomes the immutable baseline and execution
-- begins on day 1. This cannot be undone.
function M.confirm_plan(state)
  local ok, reason = planning_only(state); if not ok then return nil, reason end
  -- what the player was told before locking: at the end it says what came true
  state.warned = {}
  for _, w in ipairs((select(2, M.plan_warnings(state)))) do state.warned[#state.warned + 1] = w.id end
  state.baseline = timetable.freeze(state.plan)
  state.plan = nil
  state.phase = "locked"
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      add_task(state, { key = item.key, title = item.title, place = item.place, opens = item.opens, due = item.due, need = state.need[item.key],
        estimate = item.estimate, important = item.important, steps = steps.for_task(item, (state.step_need or {})[item.key]) })
    end
  end
  state.day = 1
  begin_day(state)
  return true
end

-- Test hook: schedules a situation at a given minute today.
function M.schedule_event_at(state, event_id, minute)
  state.day_event = { id = event_id, at = minute }
  state.last_event_day = state.day
end

-- The campus place where an item of the timetable happens.
function M.place_of(state, key)
  local plan = state.baseline or state.plan
  local item = plan and timetable.find(plan, key)
  if item and item.place then return item.place end
  local task = M.find_task(state, key)
  return task and task.place or nil
end

-- Names of what happens at a place this semester.
function M.at_place(state, place)
  local out, seen = {}, {}
  local plan = state.baseline or state.plan
  for _, item in ipairs(plan and plan.items or {}) do
    if item.place == place and not seen[item.title] then seen[item.title] = true; out[#out + 1] = item.title end
  end
  return out
end

-- Minutes of a task's slots still ahead today (for display).
function M.slot_left(state, key)
  local left = 0
  for _, s in ipairs(state.baseline.slots) do
    if s.item == key and s.day == state.day and s.finish > state.minute then
      left = left + s.finish - math.max(s.start, state.minute)
    end
  end
  return left
end

function M.pose(state)
  local s = state and state.stress or 0
  return { slump = clamp((s - 3) / 7, 0, 1), speed = 1 - clamp((s - 5) / 5, 0, 1) * 0.3 }
end

function M.summary(state)
  local s = state.stats
  return {
    "Finished on time: " .. s.on_time .. "   Late: " .. s.late .. "   Missed deadlines: " .. s.missed,
    "Days with rest: " .. s.rest_days .. " of " .. state.days .. "   Late nights: " .. s.late_nights,
    "Decisions made: " .. s.decisions .. "   Highest stress: " .. string.format("%.1f", s.peak_stress) .. " / 10",
  }
end

M.evaluate = function(state)
  if state.phase ~= "finished" then return nil, "The semester is not over yet." end
  return state.result
end

-- Keeps the history inside the save's size limit (512 KB): a few full copies,
-- then the details of the results, then one line for each semester. An entry is
-- replaced, never changed, because its checksum is remembered (save/checksum.lua).
local function shorten(history)
  if #history > M.HISTORY_FULL then history[#history - M.HISTORY_FULL].record = nil end
  for i = 1, #history - M.HISTORY_DETAIL do
    local h = history[i]
    if h.scores or h.lessons or h.measures or h.record then
      history[i] = { overall = h.overall, lesson = h.lesson, seed = h.seed, name = h.name, semester = h.semester, unfinished = h.unfinished, phase = h.phase, day = h.day }
    end
  end
end

-- Appends a finished semester to the history: its summary plus, for the most
-- recent ones, a complete copy (the save has a size limit, so older records
-- keep the summary only).
function M.remember(history, old)
  history[#history + 1] = { overall = old.result.overall, lesson = old.result.lessons[1], lessons = copy(old.result.lessons), measures = compare.measures(old),
    seed = old.seed, name = old.profile.name, semester = old.semester or 1, scores = copy(old.result.metrics), record = copy(old) }
  shorten(history)
  return history
end

-- Puts the current semester into the history before it is replaced, so no
-- progress is ever dropped silently. A finished semester is remembered as
-- usual; an unfinished one is kept as "unfinished" with a full copy, and gets
-- no score. Returns the history.
function M.retire(history, st)
  if not st then return history end
  if st.phase == "finished" and st.result then return M.remember(history, st) end
  history[#history + 1] = { unfinished = true, name = st.profile.name, seed = st.seed, phase = st.phase,
    day = st.phase == "locked" and st.day or nil, record = copy(st) }
  shorten(history)
  return history
end

-- True when replacing the story would abandon work in progress: a locked
-- semester that is not finished, or a plan with anything added to it.
function M.in_progress(st)
  if not st then return false end
  if st.phase == "locked" then return true end
  if st.phase == "planning" then
    for _, slot in ipairs(st.plan.slots) do if not slot.fixed then return true end end
  end
  return false
end

-- The same student starts the semester again with a blank plan. A new seed
-- means new hidden effort and new surprises, so a restart cannot be used to
-- learn the answers. Hints from the last finished semester carry over.
function M.restart(st, seed)
  return M.new(st.profile, seed or (st.seed + 7919), { previous = st.previous, semester = st.semester })
end

-- Builds a fresh planning state for the next semester, carrying a short
-- summary of this one so its lessons show up as hints. The finished semester
-- is left as it was.
function M.next_semester(old, seed, focus) -- focus: another hope, if the player chose one
  if old.phase ~= "finished" or not old.result then return nil, "Finish the semester first." end
  local estimates = {}
  for _, item in ipairs(old.baseline.items) do
    if item.kind == "task" then
      local t = M.find_task(old, item.key)
      if t then estimates[item.key] = { estimate = item.estimate, need = t.need, done = t.done, finished = t.status == "done",
        title = item.title }
      if t.helped then estimates[item.key].need = t.need + t.helped end
        if t.unprepared then estimates[item.key].need = estimates[item.key].need - t.unprepared end end
    end
  end
  local happened = {}
  for id in pairs(old.seen) do happened[id] = true end
  local who = {}
  for k, v in pairs(old.profile) do who[k] = v end
  who.focus = focus or who.focus
  local hoped = aspirations.status(old)
  return M.new(who, seed or (old.seed + 1), { semester = (old.semester or 1) + 1, previous = { overall = old.result.overall,
    hope = moments.hope(old).reached or nil, hoped = hoped and hoped.result or nil,
    shapes = old.shapes, bias = old.result.bias, lessons = old.result.lessons, lesson_ids = old.result.lesson_ids, measures = compare.measures(old), estimates = estimates, events = happened } })
end

---------------------------------------------------------------------------
-- Saving
---------------------------------------------------------------------------
local PHASES = { planning = true, locked = true, finished = true }

local function is_number(v) return type(v) == "number" and v == v end

-- Validates a saved story; returns a usable state or nil. A story written by an
-- earlier format is kept verbatim in the save's story archive (never reset
-- silently, never made editable). A confirmed plan can never be unlocked: a
-- baseline always means a locked or finished semester, and a baseline that
-- fails its checksum makes the whole story unreadable instead of editable.
function M.sanitize(raw, issues, data)
  if raw == nil then return nil end
  if type(raw) == "table" and raw.version ~= M.VERSION then
    if data then data.story_archive[#data.story_archive + 1] = { saved_version = raw.version, story = raw } end
    issues[#issues + 1] = "migrated: an earlier hour-based semester was kept as a read-only record"
    return nil
  end
  local ok = type(raw) == "table" and profile_mod.validate(raw.profile) and is_number(raw.day) and is_number(raw.minute)
    and is_number(raw.stress) and type(raw.tasks) == "table" and type(raw.seen) == "table" and type(raw.stats) == "table"
    and is_number(raw.rng) and type(raw.exec) == "table" and type(raw.exec.segments) == "table"
    and type(raw.exec.attended) == "table" and type(raw.exec.events) == "table" and type(raw.need) == "table"
    and type(raw.overlays) == "table"
  if not ok then
    issues[#issues + 1] = "the story could not be read"
    return nil
  end
  if raw.baseline ~= nil then
    if not timetable.verify(raw.baseline) then
      issues[#issues + 1] = "the saved semester plan failed its integrity check, so the story was not loaded"
      return nil
    end
    raw.plan = nil
    if raw.phase ~= "finished" then raw.phase = "locked" end
  else
    if raw.phase ~= "planning" or type(raw.plan) ~= "table" or type(raw.plan.items) ~= "table"
      or type(raw.plan.slots) ~= "table" then
      issues[#issues + 1] = "the story had no readable plan"
      return nil
    end
  end
  if not PHASES[raw.phase] then raw.phase = raw.baseline and "locked" or "planning" end
  raw.finished = raw.phase == "finished"
  if not shapes.get(raw.shape) then raw.shape = nil end
  if type(raw.shapes) ~= "table" then raw.shapes = nil end
  if type(raw.step_need) ~= "table" then raw.step_need = nil end
  for key, list in pairs(raw.step_need or {}) do
    local good = type(list) == "table" and steps.DEF[key] and #list == #steps.DEF[key]
    for _, v in ipairs(good and list or {}) do good = good and is_number(v) end
    if not good then raw.step_need[key] = nil end
  end
  for _, t in ipairs(raw.tasks) do if type(t) == "table" then t.steps = steps.clean(t.steps, { "need", "estimate" }) end end
  for _, item in ipairs((raw.plan or raw.baseline).items) do if type(item) == "table" then item.steps = steps.clean(item.steps, { "estimate", "share" }) end end
  raw.stress = clamp(raw.stress, 0, 10)
  raw.minute = clamp(math.floor(raw.minute), 0, clock.MIDNIGHT)
  raw.days = M.DAYS
  raw.day = clamp(math.floor(raw.day), 1, raw.days)
  raw.log = type(raw.log) == "table" and raw.log or {}
  raw.reviews = type(raw.reviews) == "table" and raw.reviews or {}
  raw.exec.settled = type(raw.exec.settled) == "table" and raw.exec.settled or {}
  raw.exec.choices = type(raw.exec.choices) == "table" and raw.exec.choices or {}
  raw.exec.rested = type(raw.exec.rested) == "table" and raw.exec.rested or {}
  raw.exec.told = type(raw.exec.told) == "table" and raw.exec.told or nil
  raw.exec.offered = type(raw.exec.offered) == "table" and raw.exec.offered or nil
  raw.exec.optional_done = type(raw.exec.optional_done) == "table" and raw.exec.optional_done or {}
  local kept = {}
  for _, m in ipairs(type(raw.exec.moments) == "table" and raw.exec.moments or {}) do
    if type(m) == "table" and moments.get(m.id) and is_number(m.day) then kept[#kept + 1] = m end
  end
  if type(raw.warned) ~= "table" then raw.warned = nil end
  raw.exec.moments = kept
  if type(raw.exec.released) ~= "table" then raw.exec.released = nil end
  if raw.hope ~= nil then
    local h = raw.hope
    if type(h) ~= "table" or h.id ~= raw.profile.focus or not aspirations.list[h.id] or type(h.marks) ~= "table"
      or not (is_number(h.open) and is_number(h.mid) and is_number(h.final) and is_number(h.at) and is_number(h.len)) then raw.hope = nil end
  end
  if not is_number(raw.exec.lost) then raw.exec.lost = nil end
  if not is_number(raw.no_rest) then raw.no_rest = nil end
  if not is_number(raw.stats.no_rest) then raw.stats.no_rest = nil end
  raw.exec.pushed = type(raw.exec.pushed) == "table" and raw.exec.pushed or {}
  raw.event_count = is_number(raw.event_count) and raw.event_count or 0
  raw.wake_delay = is_number(raw.wake_delay) and raw.wake_delay or 0
  raw.next_overlay = is_number(raw.next_overlay) and raw.next_overlay or (#raw.overlays + 1)
  if type(raw.day_event) ~= "table" then raw.day_event = nil end
  if type(raw.decision) ~= "table" then raw.decision = nil end
  if raw.day_event and events.get(raw.day_event.id) and events.get(raw.day_event.id).hope and not raw.hope then raw.day_event = nil end
  if raw.decision and raw.decision.kind == "event" and not (events.get(raw.decision.event) and situation(raw, raw.decision.event).options[1]) then raw.decision = nil end
  if raw.phase == "finished" and type(raw.result) ~= "table" then raw.result = evaluate.evaluate(raw) end
  local d = raw.decision
  if d ~= nil then
    local good = type(d) == "table" and (
      (d.kind == "event" and events.get(d.event) ~= nil) or
      (d.kind == "resume" and type(d.key) == "string") or
      (d.kind == "check" and type(d.key) == "string" and M.find_task(raw, d.key) ~= nil) or
      (d.kind == "continue" and type(d.next) == "table" and is_number(d.at) and is_number(d.next.finish)))
    if not good or raw.phase ~= "locked" then raw.decision = nil end
  end
  if raw.day_event and not (type(raw.day_event) == "table" and events.get(raw.day_event.id) and is_number(raw.day_event.at)) then
    raw.day_event = nil
  end
  return raw
end

return M
