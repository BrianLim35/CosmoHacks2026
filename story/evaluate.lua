-- Feedback on the fictional student's semester: concise weekly reviews
-- (information only; they never unlock the plan) and the final evaluation of
-- the ORIGINAL plan against what actually happened. All times are minutes.
--
-- Fairness rules:
--  * Time lost to unavoidable disruptions is not counted against adherence, and
--    a deadline an unavoidable event moved earlier counts as met if the work
--    was finished by the original date. The response to an event is scored
--    separately (its `q`) from the disruption itself.
--  * A task that was skipped counts as a full estimation miss rather than being
--    dropped, so skipping can never inflate accuracy. The simulated effort a
--    task needed is shown separately from the work actually observed.
--  * Studying the maximum is not rewarded and reasonable recreation is not
--    penalised: adherence counts only planned study slots.
--
-- Weights and thresholds are PROVISIONAL tuning (docs/minute-clock-semester.md).
local clock = require "story.clock"
local timetable = require "story.timetable"

local M = {}

M.WEIGHTS = {
  estimation = 0.20, adherence = 0.15, important = 0.15, deadlines = 0.15,
  contingency = 0.10, sustainability = 0.15, unexpected = 0.10,
}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function pct(v) return clamp(math.floor(v * 100 + 0.5), 0, 100) end
local hm = clock.hm

-- A finished task met its deadline if it was done by the effective date, or by
-- the original date when an unavoidable event had moved it earlier.
local function met_deadline(task)
  if task.status ~= "done" then return false end
  if task.finished_day <= task.due then return true end
  return task.shifted_unavoidable == true and task.finished_day <= task.base_due
end
M.met_deadline = met_deadline

local function find_task(state, key)
  for _, t in ipairs(state.tasks) do
    if t.key == key then return t end
  end
  return nil
end

local function totals(state)
  local t = { planned = 0, kept = 0, missed = 0, freed = 0, event_unavoidable = 0, event_voluntary = 0, displaced = 0,
    buffer_used = 0, free_used = 0, obligations = 0, attended = 0, missed_obligations = 0, excused_obligations = 0,
    worked = 0, unplanned_work = 0, rec_planned = 0, rec_done = 0, breaks = 0 }
  for _, d in pairs(state.exec.settled) do
    for k in pairs(t) do t[k] = t[k] + (d[k] or 0) end
  end
  return t
end
M.totals = totals

-- Planned coursework against the hidden effort. rows[] has one entry per
-- planned task; the summary counts are over attempted tasks only.
function M.compare(state)
  local rows, summary = {}, { abs_error = 0, under = 0, over = 0, attempted = 0, skipped = {}, unfinished = {} }
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      local t = find_task(state, item.key)
      if t then
        local status = t.status == "done" and "done" or (t.done > 0 and "unfinished" or "skipped")
        local row = { key = item.key, title = item.title, estimate = item.estimate, need = t.need, worked = t.done,
          status = status, error = math.abs(item.estimate - t.need) }
        if status == "skipped" then
          summary.skipped[#summary.skipped + 1] = item.title
        else
          summary.attempted = summary.attempted + 1
          summary.abs_error = summary.abs_error + row.error
          if item.estimate < t.need then summary.under = summary.under + (t.need - item.estimate)
          else summary.over = summary.over + (item.estimate - t.need) end
          if status == "unfinished" then summary.unfinished[#summary.unfinished + 1] = item.title end
        end
        row.verdict = row.error < 15 and "about right" or (item.estimate < t.need and "underestimated" or "overestimated")
        rows[#rows + 1] = row
      end
    end
  end
  return rows, summary
end

local function estimation(state)
  local rows, sum = M.compare(state)
  local rel, bias, n, notes = 0, 0, 0, {}
  for _, r in ipairs(rows) do
    n = n + 1
    local rr = r.need > 0 and r.error / r.need or 0
    if r.status == "skipped" then
      rel = rel + 1 -- never attempted: no accuracy credit
      notes[#notes + 1] = r.title .. ": never started, so your estimate (" .. hm(r.estimate) .. ") was not tested."
    else
      rel = rel + math.min(1, rr)
      bias = bias + (r.estimate - r.need) / r.need
      local obs = r.status == "unfinished" and (" You worked " .. hm(r.worked) .. " of the " .. hm(r.need) .. " it needed.") or ""
      notes[#notes + 1] = r.title .. ": estimated " .. hm(r.estimate) .. ", needed " .. hm(r.need) .. " (" .. r.verdict .. ")." .. obs
    end
  end
  if n == 0 then return { score = 100, bias = 0, notes = notes, summary = "No estimates to compare.", rows = rows, sum = sum } end
  local attempted = n - #sum.skipped
  local mean_bias = attempted > 0 and bias / attempted or 0
  local tendency = mean_bias < -0.1 and "You tended to underestimate. Add a margin next time."
    or (mean_bias > 0.1 and "You tended to overestimate, which left unused time." or "Your estimates were balanced.")
  local summary = "Total error across attempted tasks: " .. hm(sum.abs_error) .. " (under " .. hm(sum.under) .. ", over " ..
    hm(sum.over) .. "). " .. tendency
  if #sum.skipped > 0 then summary = summary .. " Not started: " .. table.concat(sum.skipped, ", ") .. "." end
  return { score = pct(1 - (rel / n) * 1.5), bias = mean_bias, notes = notes, summary = summary, rows = rows, sum = sum }
end

local function adherence(state)
  local t = totals(state)
  local target = t.planned - t.freed - t.event_unavoidable
  local credit = t.kept + 0.5 * t.displaced + 0.5 * t.event_voluntary
  local score = target <= 0 and 100 or pct(credit / target)
  local summary = hm(t.kept) .. " of " .. hm(t.planned) .. " planned study time was worked in its planned slot"
  if t.freed > 0 then summary = summary .. "; finishing early freed " .. hm(t.freed) .. " (not a failure)" end
  if t.event_unavoidable > 0 then
    summary = summary .. "; " .. hm(t.event_unavoidable) .. " lost to unavoidable disruptions is not counted against you"
  end
  if t.displaced > 0 then summary = summary .. "; " .. hm(t.displaced) .. " was given up for other things" end
  if t.missed > 0 then summary = summary .. "; " .. hm(t.missed) .. " went unused" end
  return { score = score, summary = summary .. ".", totals = t }
end

local function important(state)
  local total, got, notes = 0, 0, {}
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" and item.important then
      local t = find_task(state, item.key)
      total = total + 1
      if t and met_deadline(t) then got = got + 1
      elseif t and t.status == "done" then got = got + 0.5; notes[#notes + 1] = item.title .. " was finished late."
      else notes[#notes + 1] = item.title .. " was not finished." end
    end
  end
  local t = totals(state)
  local attend_total = t.obligations - t.excused_obligations
  local attend = attend_total <= 0 and 1 or clamp(t.attended / attend_total, 0, 1)
  if t.missed_obligations > 0 then notes[#notes + 1] = "You missed " .. t.missed_obligations .. " fixed commitment(s)." end
  local priority = total == 0 and 1 or got / total
  return { score = pct(priority * 0.7 + attend * 0.3), notes = notes,
    summary = got .. " of " .. total .. " priority items on time; " .. t.attended .. " of " .. attend_total ..
      " fixed commitments attended." }
end

local function deadlines(state)
  local total, met = 0, 0
  for _, t in ipairs(state.tasks) do
    total = total + 1
    if met_deadline(t) then met = met + 1 end
  end
  if total == 0 then return { score = 100, summary = "No deadlines." } end
  return { score = pct(met / total), summary = met .. " of " .. total .. " deadlines were met." }
end

local function contingency(state)
  local planned = timetable.total_of_kind(state.baseline, "buffer")
  local overrun = 0
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      local t = find_task(state, item.key)
      if t and t.done > 0 then overrun = overrun + math.max(0, math.min(t.need, t.done) - item.estimate) end
    end
  end
  local used = totals(state).buffer_used
  local score, summary
  if overrun <= 0 then
    score = planned <= 240 and 100 or 85
    summary = "Estimates were enough; " .. hm(planned) .. " of contingency were reserved."
  else
    score = pct(math.min(1, planned / overrun))
    summary = "Tasks ran " .. hm(overrun) .. " over their estimates; " .. hm(planned) .. " of contingency were reserved and " ..
      hm(used) .. " were drawn on."
  end
  return { score = score, summary = summary, planned = planned, needed = overrun, used = used }
end

local function sustainability(state)
  local s = state.stats
  local score = 100 - 12 * s.late_nights - 10 * math.max(0, s.peak_stress - 6.5)
  if s.rest_days < state.days / 4 then score = score - 10 end
  return { score = pct(score / 100), summary = s.late_nights .. " late night(s), highest stress " ..
    string.format("%.1f", s.peak_stress) .. "/10, rest or recreation on " .. s.rest_days .. " day(s)." }
end

local function unexpected(state)
  local list = state.exec.events
  if #list == 0 then return { score = 100, summary = "A quiet semester: nothing unexpected arrived." } end
  local total, unavoidable, optional = 0, 0, 0
  for _, e in ipairs(list) do
    total = total + e.q
    if e.unavoidable then unavoidable = unavoidable + 1 else optional = optional + 1 end
  end
  return { score = pct(total / #list), summary = unavoidable .. " disruption(s) and " .. optional ..
    " invitation(s). Scored on how you responded, not on the disruption itself." }
end

local LABELS = {
  estimation = "Estimation accuracy", adherence = "Schedule adherence", important = "Important responsibilities",
  deadlines = "Deadline management", contingency = "Contingency time", sustainability = "Sustainable workload",
  unexpected = "Handling surprises",
}
local ORDER = { "estimation", "adherence", "important", "deadlines", "contingency", "sustainability", "unexpected" }

-- Lessons come from what was recorded: the estimates, the decisions the player
-- made at overruns and in events, and the pools of time that ran out.
local function lessons(state, parts)
  local out = {}
  if parts.estimation.bias < -0.1 then
    out[#out + 1] = "You underestimated. Multiply your next estimates by about " ..
      string.format("%.1f", 1 + math.min(0.6, -parts.estimation.bias)) .. " and keep that time in the plan."
  elseif parts.estimation.bias > 0.2 then
    out[#out + 1] = "You overestimated, which left unused time. Tighten your estimates a little."
  end
  if parts.contingency.needed > parts.contingency.planned then
    out[#out + 1] = "Reserve at least " .. hm(math.ceil(parts.contingency.needed / 15) * 15) .. " of contingency next semester."
  end
  local sacrificed, stopped = 0, 0
  for _, c in ipairs(state.exec.choices) do
    if c.kind == "continue" and c.option == "go" then sacrificed = sacrificed + 1 end
    if c.kind == "continue" and c.option == "stop" then stopped = stopped + 1 end
  end
  local t = totals(state)
  if t.displaced > 0 then
    out[#out + 1] = "You gave up " .. hm(t.displaced) .. " of planned activities to finish overruns. More contingency would have protected them."
  end
  for _, e in ipairs(state.exec.events) do
    if e.q < 0.5 then
      out[#out + 1] = "When something unexpected arrived on day " .. e.day .. ", a calmer response would have cost less later."
      break
    end
  end
  local skipped = parts.estimation.sum and parts.estimation.sum.skipped or {}
  if #skipped > 0 then out[#out + 1] = "You never started " .. table.concat(skipped, ", ") .. ". Plan the work you will really do." end
  if t.missed_obligations > 0 then out[#out + 1] = "Fixed commitments come first: you missed " .. t.missed_obligations .. "." end
  if state.stats.late_nights >= 2 then out[#out + 1] = "Late nights were doing the work of a plan. Schedule rest and slack instead." end
  if t.missed > 0 and parts.adherence.score >= 80 then out[#out + 1] = "Most of the plan held. The misses were mostly disruption." end
  if #out == 0 then out[#out + 1] = "A balanced plan. Keep what worked and adjust the details." end
  return out
end

function M.evaluate(state)
  local parts = {
    estimation = estimation(state), adherence = adherence(state), important = important(state),
    deadlines = deadlines(state), contingency = contingency(state), sustainability = sustainability(state),
    unexpected = unexpected(state),
  }
  local overall, metrics = 0, {}
  for _, id in ipairs(ORDER) do
    local p = parts[id]
    overall = overall + p.score * M.WEIGHTS[id]
    metrics[#metrics + 1] = { id = id, label = LABELS[id], score = p.score, summary = p.summary, notes = p.notes }
  end
  local t = totals(state)
  local final_week = M.review(state, 2)
  return {
    overall = math.floor(overall + 0.5), metrics = metrics, lessons = lessons(state, parts),
    rows = parts.estimation.rows, estimation = parts.estimation.sum,
    pools = { buffer_planned = parts.contingency.planned, buffer_used = t.buffer_used, free_used = t.free_used,
      displaced = t.displaced, freed = t.freed },
    disruption = { unavoidable_minutes = t.event_unavoidable, events = #state.exec.events },
    bias = parts.estimation.bias, final_week = final_week,
  }
end

-- Information for a week that just ended. It reads the record and changes nothing.
function M.review(state, week)
  local first, last = (week - 1) * 7 + 1, week * 7
  local planned, kept, missed, freed, buffer, free, lost = 0, 0, 0, 0, 0, 0, 0
  local obligations, attended = 0, 0
  for day = first, last do
    local d = state.exec.settled[day]
    if d then
      planned, kept, missed, freed = planned + d.planned, kept + d.kept, missed + d.missed, freed + d.freed
      buffer, free, lost = buffer + d.buffer_used, free + d.free_used, lost + d.event_unavoidable + d.event_voluntary
      obligations, attended = obligations + d.obligations, attended + d.attended
    end
  end
  local lines = {
    "Planned study " .. hm(planned) .. "; worked in its slot " .. hm(kept) .. "; went unused " .. hm(missed) ..
      "; freed by finishing early " .. hm(freed) .. ".",
    "Contingency used " .. hm(buffer) .. ", free time used for work " .. hm(free) .. ", lost to events " .. hm(lost) ..
      ". Commitments attended " .. attended .. " of " .. obligations .. ".",
  }
  local insights = {}
  for _, t in ipairs(state.tasks) do
    if t.status == "done" and t.finished_day >= first and t.finished_day <= last and not t.unplanned then
      local item = timetable.find(state.baseline, t.key)
      lines[#lines + 1] = t.title .. ": estimated " .. hm(item.estimate) .. ", took " .. hm(t.need) .. "."
      if t.need > item.estimate + 15 then insights[#insights + 1] = "Work like " .. t.title .. " took longer than estimated. Remember this for the next plan." end
    elseif t.status == "overdue" and t.due >= first and t.due <= last then
      lines[#lines + 1] = t.title .. " missed its deadline (" .. hm(t.done) .. " worked)."
    end
  end
  if missed > 0 then insights[#insights + 1] = "Planned time that goes unused does not move by itself; the work waits until you make time." end
  if #insights == 0 then insights[#insights + 1] = "The plan held up this week." end
  return { week = week, lines = lines, insights = insights }
end

return M
