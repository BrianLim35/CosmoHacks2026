-- Feedback on the fictional student's semester: weekly reviews (information
-- only; they never unlock the plan) and the final evaluation of the ORIGINAL
-- plan against what actually happened.
--
-- Fairness: hours lost to unavoidable disruptions are not counted against the
-- plan's adherence, and a deadline an unavoidable event moved earlier counts as
-- met if work finished by the original date. The player's response to an
-- event is scored separately from the event itself.
local plan_mod = require "story.plan"

local M = {}

M.WEIGHTS = {
  estimation = 0.15, adherence = 0.15, important = 0.20, deadlines = 0.15,
  contingency = 0.10, sustainability = 0.15, unexpected = 0.10,
}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function pct(v) return clamp(math.floor(v * 100 + 0.5), 0, 100) end
local function fmt(n) return (n == math.floor(n)) and tostring(math.floor(n)) or string.format("%.1f", n) end

local function execution_task(state, key)
  for _, t in ipairs(state.tasks) do
    if t.key == key and not t.unplanned then return t end
  end
  return nil
end

-- A finished task met its deadline if it was done by the effective date, or by
-- the original date when an unavoidable event had moved it earlier.
local function met_deadline(task)
  if task.status ~= "done" then return false end
  if task.finished_day <= task.due then return true end
  return task.shifted_unavoidable == true and task.finished_day <= task.base_due
end

local function estimation(state)
  local errors, bias, n, notes = 0, 0, 0, {}
  for _, item in ipairs(state.baseline.items) do
    if not item.fixed_day then
      local t = execution_task(state, item.key)
      if t and t.need > 0 then
        local rel = (item.estimate - t.need) / t.need
        errors, bias, n = errors + math.abs(rel), bias + rel, n + 1
        local verdict = math.abs(item.estimate - t.need) < 0.5 and "about right"
          or (item.estimate < t.need and "underestimated" or "overestimated")
        notes[#notes + 1] = item.title .. ": estimated " .. fmt(item.estimate) .. " h, needed " .. fmt(t.need) .. " h (" .. verdict .. ")"
      end
    end
  end
  if n == 0 then return { score = 100, bias = 0, notes = notes, summary = "No estimates to compare." } end
  local mape = errors / n
  local mean_bias = bias / n
  local tendency = mean_bias < -0.1 and "You tended to underestimate. Add a margin next time."
    or (mean_bias > 0.1 and "You tended to overestimate, which left unused time." or "Your estimates were balanced.")
  return { score = pct(1 - mape * 1.5), bias = mean_bias, mean_error = mape, notes = notes, summary = tendency }
end

local function adherence(state)
  local e = state.exec
  local forgiven = math.min(e.missed, e.lost_unavoidable)
  local counted = e.planned_total - forgiven
  local score = counted <= 0 and 100 or pct((e.planned_total - e.missed) / counted)
  score = clamp(score, 0, 100)
  local summary = fmt(e.kept) .. " of " .. fmt(e.planned_total) .. " planned hours were worked on their planned day"
  if e.freed > 0 then summary = summary .. "; " .. fmt(e.freed) .. " h were freed by finishing early" end
  if forgiven > 0 then summary = summary .. "; " .. fmt(forgiven) .. " h of shortfall came from unavoidable disruptions and is not counted against you" end
  return { score = score, summary = summary .. "." }
end

local function important(state)
  local total, got, notes = 0, 0, {}
  for _, item in ipairs(state.baseline.items) do
    if item.important then
      local t = execution_task(state, item.key)
      total = total + 1
      if t and met_deadline(t) then
        got = got + 1
      elseif t and t.status == "done" then
        got = got + 0.5
        notes[#notes + 1] = item.title .. " was finished late."
      else
        notes[#notes + 1] = item.title .. " was not finished."
      end
    end
  end
  if total == 0 then return { score = 100, notes = notes, summary = "No priority items were planned." } end
  return { score = pct(got / total), notes = notes, summary = fmt(got) .. " of " .. total .. " priority items were completed on time." }
end

local function deadlines(state)
  local total, met = 0, 0
  for _, t in ipairs(state.tasks) do
    if not t.fixed_day then
      total = total + 1
      if met_deadline(t) then met = met + 1 end
    end
  end
  if total == 0 then return { score = 100, summary = "No deadlines." } end
  return { score = pct(met / total), summary = met .. " of " .. total .. " deadlines were met." }
end

local function contingency(state)
  local planned = plan_mod.total_buffer(state.baseline)
  local needs = 0
  for _, item in ipairs(state.baseline.items) do
    if not item.fixed_day then
      local t = execution_task(state, item.key)
      if t then needs = needs + math.max(0, t.need - item.estimate) end
    end
  end
  local used = state.exec.buffer_used
  local score, summary
  if needs <= 0 then
    score = planned <= 4 and 100 or 85
    summary = "Estimates were enough; " .. fmt(planned) .. " h of contingency time were reserved."
  else
    score = pct(math.min(1, planned / needs))
    summary = "Tasks overran by " .. fmt(needs) .. " h in total; " .. fmt(planned) .. " h of contingency were reserved and " ..
      fmt(used) .. " h were drawn on."
  end
  return { score = score, summary = summary, planned = planned, needed = needs, used = used }
end

local function sustainability(state)
  local s = state.stats
  local score = 100 - 12 * s.late_nights - 10 * math.max(0, s.peak_stress - 6.5)
  if s.rest_days < state.days / 3 then score = score - 10 end
  return { score = pct(score / 100), summary = s.late_nights .. " late night(s), highest stress " ..
    string.format("%.1f", s.peak_stress) .. "/10, rest on " .. s.rest_days .. " day(s)." }
end

local function unexpected(state)
  local list = state.exec.events
  if #list == 0 then return { score = 100, summary = "No surprises arrived." } end
  local total = 0
  for _, e in ipairs(list) do total = total + e.quality end
  return { score = pct(total / #list), summary = #list .. " event(s). Scored on how you responded, not on the disruption itself." }
end

local LABELS = {
  estimation = "Estimation accuracy", adherence = "Schedule adherence", important = "Important responsibilities",
  deadlines = "Deadline management", contingency = "Contingency time", sustainability = "Sustainable workload",
  unexpected = "Handling surprises",
}
local ORDER = { "estimation", "adherence", "important", "deadlines", "contingency", "sustainability", "unexpected" }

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
  local lessons = {}
  if parts.estimation.bias < -0.1 then lessons[#lessons + 1] = "Multiply your next estimates by about " ..
    string.format("%.1f", 1 + math.min(0.6, -parts.estimation.bias)) .. " and keep that time in the plan." end
  if parts.contingency.needed > parts.contingency.planned then lessons[#lessons + 1] = "Reserve at least " ..
    fmt(math.ceil(parts.contingency.needed)) .. " h of contingency next semester." end
  if state.exec.missed > 0 and parts.adherence.score >= 80 then lessons[#lessons + 1] = "Most of the plan held. The misses were mostly disruption." end
  if state.stats.late_nights >= 2 then lessons[#lessons + 1] = "Late nights were doing the work of a plan. Schedule rest and slack instead." end
  if #lessons == 0 then lessons[#lessons + 1] = "A balanced plan. Keep what worked and adjust the details." end
  return {
    overall = math.floor(overall + 0.5), metrics = metrics, lessons = lessons,
    disruption = { unavoidable_hours = state.exec.lost_unavoidable, events = #state.exec.events },
    bias = parts.estimation.bias,
  }
end

-- Information for a week that just ended. It reads the record and changes nothing.
function M.review(state, week)
  local first, last = (week - 1) * 7 + 1, week * 7
  local planned, kept, missed, buffer = 0, 0, 0, 0
  for day = first, last do
    local d = state.exec.days[day]
    if d then
      planned, kept, missed, buffer = planned + d.planned, kept + d.kept, missed + d.missed, buffer + d.buffer_used
    end
  end
  local lines = {
    "Planned work this week: " .. fmt(planned) .. " h. Worked on the planned day: " .. fmt(kept) .. " h. Missed: " .. fmt(missed) .. " h.",
    "Contingency time used: " .. fmt(buffer) .. " h. Stress now " .. string.format("%.1f", state.stress) .. "/10.",
  }
  local insights = {}
  for _, t in ipairs(state.tasks) do
    if t.status == "done" and not t.fixed_day and t.finished_day >= first and t.finished_day <= last and not t.unplanned then
      local est = plan_mod.find(state.baseline, t.key).estimate
      lines[#lines + 1] = t.title .. ": estimated " .. fmt(est) .. " h, took " .. fmt(t.need) .. " h."
      if t.need > est + 0.5 then insights[#insights + 1] = "Tasks like " .. t.title .. " took longer than planned. Remember this for the next plan." end
    elseif t.status == "overdue" and not t.fixed_day and t.due >= first and t.due <= last then
      lines[#lines + 1] = t.title .. " missed its deadline."
    end
  end
  if missed > 0 then insights[#insights + 1] = "Planned time that is missed does not move by itself; the work waits until you make time." end
  if #insights == 0 then insights[#insights + 1] = "The plan held up this week." end
  lines[#lines + 1] = "The semester timetable is locked. Use what you learn here in your next plan."
  return { week = week, lines = lines, insights = insights }
end

M.met_deadline = met_deadline
return M
