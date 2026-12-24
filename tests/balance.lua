-- Seeded strategy simulations: different kinds of student play the same
-- semesters (same profile, same seed, so the same hidden effort and the same
-- daily event rolls until their choices diverge) through the public story API,
-- exactly as the interface would. Used by tests/balance_test.lua and by
-- tests/run_balance.py for the full report. Pure Lua, no engine.
local sim = require "story.sim"
local profile = require "story.profile"
local clock = require "story.clock"
local timetable = require "story.timetable"
local content = require "story.content"
local evaluate = require "story.evaluate"
local moments = require "story.moments"
local aspirations = require "story.aspirations"

local M = {}

local function snap(v) return math.floor(v / clock.STEP + 0.5) * clock.STEP end

---------------------------------------------------------------------------
-- Planning styles (applied before the plan is locked)
---------------------------------------------------------------------------
local function set_estimates(s, factor)
  for _, item in ipairs(s.plan.items) do
    if item.kind == "task" then
      local typical
      for _, c in ipairs(content.COURSEWORK) do if c.key == item.key then typical = c.typical end end
      sim.plan_set_estimate(s, item.key, snap((typical or item.estimate) * factor))
    end
  end
end

local function remove_kind(s, kind)
  for i = #s.plan.slots, 1, -1 do
    local item = timetable.find(s.plan, s.plan.slots[i].item)
    if item.kind == kind then table.remove(s.plan.slots, i) end
  end
end

-- adds `key` from start to finish on every day where it fits
local function add_daily(s, key, start, finish, last_day)
  for day = 1, last_day or s.days do sim.plan_add_slot(s, key, day, start, finish) end
end

M.PLANS = {
  quick = function(s) sim.plan_autoplan(s) end,
  careful = function(s) set_estimates(s, 1.3); sim.plan_autoplan(s) end,
  no_buffer = function(s) sim.plan_autoplan(s); remove_kind(s, "buffer") end,
  big_buffer = function(s) sim.plan_autoplan(s); add_daily(s, "buffer", 990, 1080, 12) end,
  generous = function(s) set_estimates(s, 2.0); sim.plan_autoplan(s) end,
  empty = function(s) end,
  -- exploit attempts: token guesses with the days filled by contingency, and
  -- estimates at the maximum
  token = function(s)
    for _, item in ipairs(s.plan.items) do if item.kind == "task" then sim.plan_set_estimate(s, item.key, 15) end end
    sim.plan_autoplan(s)
    for _, start in ipairs({ 540, 720, 840, 960, 1080 }) do add_daily(s, "buffer", start, start + 60, 12) end
  end,
  maximum = function(s)
    for _, item in ipairs(s.plan.items) do if item.kind == "task" then sim.plan_set_estimate(s, item.key, 24 * 60) end end
    sim.plan_autoplan(s)
  end,
  all_buffer = function(s) for start = 480, 1320, 60 do add_daily(s, "buffer", start, start + 60, 13) end end,
  -- the same six hours of contingency, placed well or badly
  buffer_spread = function(s)
    sim.plan_autoplan(s); remove_kind(s, "buffer")
    for _, day in ipairs({ 2, 4, 5, 9, 11, 12 }) do sim.plan_add_slot(s, "buffer", day, 990, 1050) end
  end,
  buffer_after = function(s)
    sim.plan_autoplan(s); remove_kind(s, "buffer")
    sim.plan_add_slot(s, "buffer", 14, 540, 720); sim.plan_add_slot(s, "buffer", 14, 780, 960)
  end,
  recreation = function(s)
    sim.plan_autoplan(s)
    add_daily(s, "exercise", 1080, 1140)
    add_daily(s, "social", 1260, 1350)
  end,
}

---------------------------------------------------------------------------
-- Behaviours while the semester runs
---------------------------------------------------------------------------
-- options for an event: the best-judged response, or the first (accept all)
local function best_event_option(info)
  local best, best_q
  for _, o in ipairs(info.options) do
    if not o.disabled then
      local q = o.q or 0.5
      if not best or q > best_q then best, best_q = o, q end
    end
  end
  return best
end

local function event_option(state, info, style)
  local ev = sim.situation(state, state.decision.event)
  if ev.hope then
    -- style.hope: "big", "small", or nothing to leave it alone this semester
    local first, last
    for _, o in ipairs(info.options) do
      if not o.disabled then first, last = first or o, o end
      if o.id == style.hope and not o.disabled then return o.id end
    end
    return (style.hope and first or last).id
  end
  local options = {}
  for i, o in ipairs(info.options) do options[i] = { id = o.id, disabled = o.disabled, q = sim.judge and (sim.judge(state, ev, ev.options[i])) or ev.options[i].q } end
  if style.accept_all and not info.unavoidable then
    for _, o in ipairs(options) do if not o.disabled then return o.id end end
  end
  if style.decline_all and not info.unavoidable then
    for i = #options, 1, -1 do if not options[i].disabled then return options[i].id end end
  end
  return best_event_option({ options = options }).id
end

-- What the player thinks is left. One who reads the steps carries over how far
-- the finished ones were off.
local function left(t, reads)
  if not (reads and t.steps) then return t.estimate - t.done end
  local took, guessed, ahead = 0, 0, 0
  for _, s in ipairs(t.steps) do
    if s.took then took, guessed = took + s.took, guessed + s.estimate else ahead = ahead + s.estimate end
  end
  if guessed == 0 then return t.estimate - t.done end
  return took + ahead * math.max(0.8, took / guessed) - t.done
end

-- The most urgent open task, or nil.
local function urgent(state, within, avoid, only_short, reads)
  for _, t in ipairs(sim.open_tasks(state)) do
    local covered = false
    if only_short and t.status ~= "overdue" then
      local ahead = 0
      for _, slot in ipairs(state.baseline.slots) do
        if slot.item == t.key and slot.day <= t.due and (slot.day > state.day or (slot.day == state.day and slot.finish > state.minute)) then
          ahead = ahead + slot.finish - slot.start
        end
      end
      covered = ahead > 0 and ahead >= left(t, reads)
    end
    if not covered and t.key ~= avoid and (t.status == "overdue" or t.due - state.day <= within) then return t end
  end
  return nil
end

M.BEHAVIOURS = {
  -- does what the timetable says and uses reserved time for overruns
  follow = { reserve = true },
  -- follows the plan, also fills gaps with urgent work, takes breaks
  diligent = { reserve = true, fill = 2, late = 1320, unplanned = true },
  -- keeps to the timetable, and adds a session only for work whose remaining
  -- slots before the due day no longer cover it
  sensible = { reserve = true, fill = 2, late = 1320, unplanned = true, only_short = true },
  -- the same, and takes a step that ran over as a sign for the rest
  reader = { reserve = true, fill = 4, late = 1320, unplanned = true, only_short = true, reads = true },
  sensible4 = { reserve = true, fill = 4, late = 1320, unplanned = true, only_short = true },
  -- works on anything open whenever possible, skips breaks
  grinder = { reserve = true, fill = 99, late = 1440, unplanned = true, push = true, sacrifice = true },
  -- does everything the moment it is handed out, but stops at 22:00 and rests
  eager = { reserve = true, fill = 99, late = 1320, unplanned = true },
  -- keeps the plan but takes a break whenever nothing is due today
  rester = { reserve = true, rests = true },
  -- ends every day straight away
  skipper = { skip = true },
  -- diligent, but never touches the hardest task (the essay)
  dodger = { reserve = true, fill = 2, late = 1320, unplanned = true, avoid = "essay" },
  -- diligent and says yes to every invitation
  yes = { reserve = true, fill = 2, late = 1320, unplanned = true, accept_all = true },
}

local function decide(state, style)
  local info = sim.decision_info(state)
  local d = state.decision
  local choice
  if info.kind == "event" then
    choice = event_option(state, info, style)
  elseif info.kind == "resume" then
    choice = "resume"
  elseif info.kind == "check" then
    if info.reason == "break" or info.reason == "estimate_break" then choice = style.push and "go" or "rest"
    else choice = "go" end
  else
    local cost = info.cost
    local ok = (cost == "contingency" or cost == "free time") and style.reserve
    if cost == "unplanned time" and style.unplanned and state.minute < (style.late or 1320) then ok = true end
    if cost == "sacrifice" and style.sacrifice then ok = true end
    choice = ok and "go" or "stop"
  end
  local res, err = sim.decide(state, choice)
  if not res then error("decision " .. tostring(choice) .. " refused: " .. tostring(err) .. " (" .. info.kind .. ")") end
  return d
end

local function follow_view(state)
  local v = sim.view(state)
  local act = v.action
  if act.id == "attend" then return sim.attend(state)
  elseif act.id == "work" then return sim.work(state, act.key)
  elseif act.id == "recreation" then return sim.scheduled_rest(state)
  elseif act.id == "skip" then return sim.skip(state, true)
  else return sim.end_day(state, true) end
end

-- One step of play. Returns false when the semester is over.
local function step(state, style, memo)
  if state.phase ~= "locked" then return false end
  if state.decision then decide(state, style); return true end
  if style.skip then assert(sim.end_day(state, true)); return true end
  local v = sim.view(state)
  if style.rests and state.minute < 1320 and v.action.id == "skip" and memo.rest ~= state.day * 2000 + state.minute then
    memo.rest = state.day * 2000 + state.minute
    if sim.rest(state, "breather") then return true end
  end
  local idle = v.action.id == "skip" or v.action.id == "sleep"
  local key = state.day * 2000 + state.minute
  if idle and style.fill and state.minute < (style.late or 1320) and memo.tried ~= key then
    local t = urgent(state, style.fill, style.avoid, style.only_short, style.reads)
    if t then
      memo.tried = key -- try once per minute, then fall back to the timetable
      local res = sim.work(state, t.key)
      if res then return true end
    end
  end
  -- free hours go to what the student hopes for, where it is on offer
  -- (style.seek: always, every other day, or only when it is booked)
  local seek = style.seek or "always"
  if idle and style.hope and state.hope and state.minute < 1320 and (seek == "always" or (seek == "half" and state.day % 2 == 0)) then
    local free = sim.free_until(state)
    for _, m in ipairs(moments.list) do
      if aspirations.counts(state, m.id) and moments.available(state, m) and state.minute + m.minutes <= free then
        if sim.rest(state, m.id, m.place) then return true end
      end
    end
  end
  -- a plan-follower spends contingency blocks on the work that is furthest behind
  if style.reserve and v.objective == "Contingency time" and memo.tried ~= key then
    local t = urgent(state, 99, style.avoid, style.only_short, style.reads)
    if t then
      memo.tried = key
      if sim.work(state, t.key) then return true end
    end
  end
  if style.avoid and v.action.id == "work" and v.action.key == style.avoid then
    local res, err = sim.skip(state, true)
    if not res then error("skip refused: " .. tostring(err)) end
    return true
  end
  local res, err = follow_view(state)
  if not res then error("action refused: " .. tostring(err)) end
  return true
end

---------------------------------------------------------------------------
-- Running
---------------------------------------------------------------------------
M.PROFILES = {
  standard = profile.default(),
  working = (function() local p = profile.default(); p.job = "weekday"; p.care = "some"; return p end)(),
  heavy = (function() local p = profile.default(); p.load = "heavy"; p.commute = "long"; return p end)(),
}

-- One step of play, for tests that meet a situation halfway.
local memos = setmetatable({}, { __mode = "k" })
function M.step(s, behaviour)
  memos[s] = memos[s] or {}
  return step(s, M.BEHAVIOURS[behaviour], memos[s])
end

-- Plays a locked semester to its end.
function M.run(s, behaviour, hope, seek)
  local style, memo = { hope = hope, seek = seek }, {}
  for k, v in pairs(M.BEHAVIOURS[behaviour]) do style[k] = v end
  for _ = 1, 20000 do
    if not step(s, style, memo) then return s end
  end
  error("semester did not finish: " .. behaviour .. " seed " .. s.seed)
end

-- Plays one semester; returns the finished state.
function M.play(plan, behaviour, seed, profile_id, opts)
  local s = assert(sim.new(M.PROFILES[profile_id or "standard"], seed, opts))
  M.PLANS[plan](s)
  assert(sim.confirm_plan(s))
  return M.run(s, behaviour)
end

local function metric(r, id)
  for _, m in ipairs(r.metrics) do if m.id == id then return m.score end end
end

-- Facts about a finished semester.
function M.facts(s)
  local r = s.result
  local t = evaluate.totals(s)
  local on_time, total = 0, 0
  for _, task in ipairs(s.tasks) do
    total = total + 1
    if evaluate.met_deadline(task) then on_time = on_time + 1 end
  end
  return {
    overall = r.overall, on_time = on_time, tasks = total, missed = s.stats.missed,
    missed_commitments = t.missed_obligations, buffer_planned = r.pools.buffer_planned, buffer_used = t.buffer_used,
    peak_stress = s.stats.peak_stress, late_nights = s.stats.late_nights, unplanned = t.unplanned_work,
    worked = t.worked, events = #s.exec.events, metrics = r.metrics,
    score = function(id) return metric(r, id) end,
  }
end

M.SCENARIOS = {
  { name = "careful plan, diligent", plan = "careful", behaviour = "diligent" },
  { name = "quick plan, diligent", plan = "quick", behaviour = "diligent" },
  { name = "quick plan, only follows it", plan = "quick", behaviour = "follow" },
  { name = "no contingency, diligent", plan = "no_buffer", behaviour = "diligent" },
  { name = "lots of contingency, diligent", plan = "big_buffer", behaviour = "diligent" },
  { name = "careful plan, later semester", plan = "careful", behaviour = "diligent", opts = { semester = 2 } },
  { name = "quick plan, follows it, later sem", plan = "quick", behaviour = "follow", opts = { semester = 3 } },
  { name = "6 h contingency before deadlines", plan = "buffer_spread", behaviour = "follow" },
  { name = "6 h contingency after deadlines", plan = "buffer_after", behaviour = "follow" },
  { name = "lots of contingency, follows plan", plan = "big_buffer", behaviour = "follow" },
  { name = "generous estimates, diligent", plan = "generous", behaviour = "diligent" },
  { name = "recreation every day, diligent", plan = "recreation", behaviour = "diligent" },
  { name = "grinds every free minute", plan = "quick", behaviour = "grinder" },
  { name = "says yes to everything", plan = "quick", behaviour = "yes" },
  { name = "empty plan, works unscheduled", plan = "empty", behaviour = "diligent" },
  { name = "skips the hardest task", plan = "quick", behaviour = "dodger" },
  { name = "plans, then does nothing", plan = "quick", behaviour = "skipper" },
  { name = "empty plan, does nothing", plan = "empty", behaviour = "skipper" },
  { name = "keeps to the plan sensibly", plan = "quick", behaviour = "sensible" },
  { name = "sensible, big contingency", plan = "big_buffer", behaviour = "sensible" },
  { name = "exploit: 15 min guesses + buffer", plan = "token", behaviour = "follow" },
  { name = "exploit: maximum estimates", plan = "maximum", behaviour = "sensible" },
  { name = "exploit: nothing but contingency", plan = "all_buffer", behaviour = "follow" },
  { name = "finishes everything early", plan = "quick", behaviour = "eager" },
  { name = "rests whenever free", plan = "quick", behaviour = "rester" },
  { name = "working student, careful", plan = "careful", behaviour = "diligent", profile = "working" },
  { name = "heavy load + commute, careful", plan = "careful", behaviour = "diligent", profile = "heavy" },
}

-- Runs every scenario over seeds first..last. Returns rows of averages.
function M.sweep(first, last, scenarios)
  local rows = {}
  for _, sc in ipairs(scenarios or M.SCENARIOS) do
    local row = { name = sc.name, n = 0, sum = 0, min = 101, max = -1, on_time = 0, tasks = 0, missed = 0,
      missed_c = 0, bplanned = 0, bused = 0, stress = 0, late = 0, unplanned = 0, events = 0, metric = {} }
    for seed = first, last do
      local f = M.facts(M.play(sc.plan, sc.behaviour, seed, sc.profile, sc.opts))
      row.n = row.n + 1
      row.sum = row.sum + f.overall
      row.min, row.max = math.min(row.min, f.overall), math.max(row.max, f.overall)
      row.on_time, row.tasks = row.on_time + f.on_time, row.tasks + f.tasks
      row.missed, row.missed_c = row.missed + f.missed, row.missed_c + f.missed_commitments
      row.bplanned, row.bused = row.bplanned + f.buffer_planned, row.bused + f.buffer_used
      row.stress, row.late = row.stress + f.peak_stress, row.late + f.late_nights
      row.unplanned, row.events = row.unplanned + f.unplanned, row.events + f.events
      for _, m in ipairs(f.metrics) do
        local acc = row.metric[m.id] or { sum = 0, n = 0 }
        if m.score then acc.sum, acc.n = acc.sum + m.score, acc.n + 1 end
        row.metric[m.id] = acc
      end
    end
    row.mean = row.sum / row.n
    rows[#rows + 1] = row
  end
  return rows
end

return M
