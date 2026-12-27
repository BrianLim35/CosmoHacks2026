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
local events = require "story.events"
local examples = require "story.examples"
local gives = require "story.gives"

local M = {}

-- Each measure asks a different question, so one mistake is not counted many
-- times: did you plan the work (coverage), did you follow the plan
-- (adherence), did it get done (completion), did you turn up (commitments).
-- A measure with nothing to assess has no score and is left out of the total.
M.WEIGHTS = {
  estimation = 0.25, coverage = 0.10, adherence = 0.10, completion = 0.25,
  commitments = 0.05, contingency = 0.10, sustainability = 0.10, unexpected = 0.05,
}
M.LONG_DAY = 360

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function pct(v) return clamp(math.floor(v * 100 + 0.5), 0, 100) end
local hm = clock.hm

-- A finished task met its deadline if it was done by the effective date, or by
-- the original date when an unavoidable event had moved it earlier.
local met_deadline = require("story.compare").on_time
M.met_deadline = met_deadline

-- The middle of the range that work like this usually takes: the best guess
-- before starting. nil for items saved without a range.
local function quarter(v) return math.ceil(v / 15) * 15 end
function M.middle(item)
  local t = type(item) == "table" and item.typical
  if type(t) ~= "table" or type(t.lo) ~= "number" or type(t.hi) ~= "number" then return nil end
  return math.floor((t.lo + t.hi) / 30 + 0.5) * 15
end

-- Contingency worth reserving when the estimates are fair: half of what the
-- upper end of each range would add. It covers what no estimate can foresee,
-- so hours that a better estimate would have caught are not asked for twice.
function M.fair_reserve(items)
  local sum = 0
  for _, item in ipairs(items) do
    if item.kind == "task" and M.middle(item) then sum = sum + item.typical.hi - M.middle(item) end
  end
  return quarter(sum / 2)
end

local function find_task(state, key)
  for _, t in ipairs(state.tasks) do
    if t.key == key then return t end
  end
  return nil
end

local function totals(state)
  local t = { planned = 0, kept = 0, missed = 0, freed = 0, event_unavoidable = 0, event_voluntary = 0, displaced = 0,
    buffer_used = 0, free_used = 0, obligations = 0, attended = 0, missed_obligations = 0, excused_obligations = 0, overlay = 0,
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
        local row = { key = item.key, title = item.title, estimate = item.estimate, need = t.need + (t.helped or 0) + (t.cut or 0), helped = t.helped, worked = t.done,
          status = status, error = 0,
          gave = t.status == "dropped" and not t.sat and "dropped" or (t.lean and "cut back") or (t.extended and "extended") or nil }
        row.error = math.abs(item.estimate - row.need)
        if status == "skipped" then
          summary.skipped[#summary.skipped + 1] = item.title
        else
          summary.attempted = summary.attempted + 1
          summary.abs_error = summary.abs_error + row.error
          if item.estimate < row.need then summary.under = summary.under + row.error
          else summary.over = summary.over + row.error end
          if status == "unfinished" then summary.unfinished[#summary.unfinished + 1] = item.title end
        end
        row.verdict = row.error < 15 and "about right" or (item.estimate < row.need and "underestimated" or "overestimated")
        rows[#rows + 1] = row
      end
    end
  end
  return rows, summary
end

-- How good one estimate was, 0..1. Judged by proportion, so guessing half and
-- guessing double are the same size of mistake, and nobody can foresee the last
-- few percent: up to about a tenth either way counts as right.
M.GUESS_FREE, M.GUESS_SLOPE = 0.1, 1.8
function M.guess_score(estimate, need)
  if need <= 0 then return 1 end
  if estimate <= 0 then return 0 end
  return clamp(1 - M.GUESS_SLOPE * math.max(0, math.abs(math.log(estimate / need)) - M.GUESS_FREE), 0, 1)
end

local function estimation(state)
  local rows, sum = M.compare(state)
  local got, bias, n, notes = 0, 0, 0, {}
  for _, r in ipairs(rows) do
    if r.status == "skipped" then
      notes[#notes + 1] = r.title .. ": never started, so your estimate (" .. hm(r.estimate) .. ") was not tested."
    else
      -- only attempted work tests an estimate; not doing it is already
      -- counted under work completed
      n = n + 1
      got = got + M.guess_score(r.estimate, r.need)
      bias = bias + (r.estimate - r.need) / r.need
      local obs = r.status == "unfinished" and (" You worked " .. hm(r.worked) .. " of the " .. hm(r.need) .. " it needed.") or ""
      notes[#notes + 1] = r.title .. ": estimated " .. hm(r.estimate) .. ", needed " .. hm(r.need) .. " (" .. r.verdict .. ")." .. obs
    end
  end
  if n == 0 then
    return { score = nil, bias = 0, notes = notes, rows = rows, sum = sum,
      summary = "Not assessed: no task was started, so no estimate was tested." }
  end
  local mean_bias = bias / n
  local tendency
  if sum.abs_error < 60 then tendency = "Your estimates were close."
  elseif sum.under > sum.over * 1.5 then tendency = "You mostly underestimated. Allow more time next time."
  elseif sum.over > sum.under * 1.5 then tendency = "You mostly overestimated."
  else tendency = "You were off in both directions." end
  local summary = "Total error across attempted tasks: " .. hm(sum.abs_error) .. " (under " .. hm(sum.under) .. ", over " ..
    hm(sum.over) .. "). " .. tendency
  if #sum.skipped > 0 then summary = summary .. " Not started: " .. table.concat(sum.skipped, ", ") .. "." end
  return { score = pct(got / n), bias = mean_bias, notes = notes, summary = summary, rows = rows, sum = sum }
end

local function study_planned(state)
  return timetable.total_of_kind(state.baseline, "task")
end

local function coverage(state)
  local want, got, needed, guessed, notes = 0, 0, 0, 0, {}
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      local booked = 0
      for _, slot in ipairs(state.baseline.slots) do
        if slot.item == item.key and slot.day <= item.due then booked = booked + slot.finish - slot.start end
      end
      -- a token guess is not a small assignment: at least the low end of what
      -- such work takes has to be booked
      local least = math.max(item.estimate, item.typical and item.typical.lo or 0)
      local t = find_task(state, item.key)
      guessed = guessed + item.estimate
      needed = needed + (t and t.need + (t.helped or 0) or least)
      want, got = want + least, got + math.min(booked, least)
      if booked < least then
        notes[#notes + 1] = item.title .. ": " .. hm(booked) .. " scheduled before day " .. item.due .. " of " ..
          hm(least) .. (least > item.estimate and " that such work takes at the least." or " estimated.")
      end
    end
  end
  return { score = want == 0 and nil or pct(got / want), notes = notes, want = want, got = got,
    summary = "Your timetable reserved " .. hm(got) .. " of the " .. hm(want) .. (want > guessed and
      (" such work takes at the least (you guessed " .. hm(guessed) .. " in all), before the due days.") or " your estimates asked for, before the due days.") ..
      (needed >= want + 60 and (" The work really took " .. hm(needed) .. ": that shows under estimation.") or "") }
end

-- How much study in reserved time counts as following the plan: what the work
-- took beyond the hours that should have been booked for it, and whatever a
-- disruption, a clash or a missed session left to make up. The rest is study
-- that was never planned, only parked under another name.
local function reserve_allowed(state, t)
  local spent, booked, reserved = {}, {}, {}
  for _, g in ipairs(state.exec.segments) do
    if g.type == "work" then
      spent[g.key] = (spent[g.key] or 0) + g.finish - g.start
      if g.pool ~= "open" then reserved[g.key] = (reserved[g.key] or 0) + g.finish - g.start end
    end
  end
  for _, s in ipairs(state.baseline.slots) do booked[s.item] = true end
  local sum = t.event_unavoidable + t.event_voluntary + t.displaced + t.missed
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" and booked[item.key] then
      sum = sum + math.max(0, (spent[item.key] or 0) - math.max(item.estimate, item.typical and item.typical.lo or 0))
    end
  end
  for _, task in ipairs(state.tasks) do
    if task.unplanned then sum = sum + (reserved[task.key] or 0) end -- work that arrived after the plan was locked
  end
  return sum
end

local function adherence(state)
  local t = totals(state)
  if study_planned(state) == 0 then
    local all = t.buffer_used + t.free_used + t.unplanned_work
    if all <= 0 then return { score = nil, totals = t, summary = "Not assessed: no study time was planned and no work was done." } end
    return { score = 0, totals = t, summary = "No study was planned, so there was no plan to follow: all " .. hm(all) .. " of it was improvised." }
  end
  local target = math.max(0, t.planned - t.freed - t.event_unavoidable - t.breaks)
  local used = t.buffer_used + t.free_used
  local reserve = math.min(used, reserve_allowed(state, t))
  t.unplanned_work = t.unplanned_work + used - reserve
  -- booked work done ahead of its slot was moved, not improvised
  local ahead = math.min(t.freed, t.unplanned_work)
  local followed = t.kept + 0.5 * (t.displaced + t.event_voluntary) + 0.4 * ahead + reserve
  -- time an unavoidable disruption took has to be made up somewhere: doing so
  -- outside the timetable is not held against the plan
  local whole = target + reserve + math.max(0, t.unplanned_work - t.event_unavoidable)
  local score = whole <= 0 and 100 or pct(followed / whole)
  local summary = hm(t.kept) .. " of " .. hm(t.planned) .. " planned study time was worked in its planned slot"
  if t.unplanned_work > 0 then summary = summary .. "; " .. hm(t.unplanned_work) .. " of study happened outside the timetable" end
  if t.freed > 0 then summary = summary .. "; " .. hm(t.freed) .. " of slots were not needed" end
  if t.event_unavoidable > 0 then
    summary = summary .. "; " .. hm(t.event_unavoidable) .. " lost to unavoidable disruptions is not counted against you"
  end
  if t.displaced > 0 then summary = summary .. "; " .. hm(t.displaced) .. " was given up for other things" end
  if t.missed > 0 then summary = summary .. "; " .. hm(t.missed) .. " went unused" end
  -- the days on which life and timetable parted most, so the score has a reason
  local drift = {}
  for day, d in pairs(state.exec.settled) do
    local missed, extra = d.missed or 0, d.unplanned_work or 0
    if missed + extra + (d.displaced or 0) >= 45 then
      local bits = {}
      if extra > 0 then bits[#bits + 1] = hm(extra) .. " of study outside the plan" end
      if missed > 0 then bits[#bits + 1] = hm(missed) .. " of booked study not done" end
      if (d.displaced or 0) > 0 then bits[#bits + 1] = hm(d.displaced) .. " given up for other work" end
      drift[#drift + 1] = { day = day, size = missed + extra + (d.displaced or 0), text = "Day " .. day .. ": " .. table.concat(bits, ", ") .. "." }
    end
  end
  table.sort(drift, function(a, b) if a.size ~= b.size then return a.size > b.size end return a.day < b.day end)
  local notes = {}
  for i = 1, math.min(3, #drift) do notes[i] = drift[i].text end
  return { score = score, summary = summary .. ".", totals = t, notes = notes }
end

local function completion(state)
  local total, got, met, notes, double = 0, 0, 0, {}, {}
  for _, t in ipairs(state.tasks) do
    local w = t.important and 2 or 1
    if t.important then double[#double + 1] = t.title end
    total = total + w
    local credit = gives.credit(t)
    if met_deadline(t) then
      got, met = got + w * credit, met + 1
      if credit < 1 then
        notes[#notes + 1] = t.title .. (t.lean and " was handed in leaner" or " needed an extension") .. ": it counts " .. pct(credit) .. "%."
      end
    elseif t.status == "done" then got = got + 0.5 * w * credit; notes[#notes + 1] = t.title .. " was finished late."
    elseif t.status == "dropped" and not t.sat then notes[#notes + 1] = "You dropped " .. t.title .. ": it scores nothing."
    else notes[#notes + 1] = t.title .. " was not finished." end
  end
  if total == 0 then return { score = nil, summary = "Nothing was due." } end
  return { score = pct(got / total), notes = notes,
    summary = met .. " of " .. #state.tasks .. " pieces of work were finished on time." ..
      (#double > 0 and (" Counting double: " .. table.concat(double, ", ") .. ".") or "") }
end

local function commitments(state)
  local t = totals(state)
  local total = t.obligations - t.excused_obligations
  if total <= 0 then return { score = nil, summary = "No fixed commitments." } end
  return { score = pct(t.attended / total), summary = t.attended .. " of " .. total .. " fixed commitments attended." }
end

-- What a reserve is worth is a question about the plan, so it is answered from
-- the plan: two students who lock the same timetable get the same answer,
-- whether or not anything happened to run over. Each assignment is owed a
-- share (half of what the top of its range adds to the estimate, or to the
-- middle where the estimate is lower: hours a better estimate would have caught
-- are not asked for twice). A block can cover a share only after work on that
-- assignment has started and before it is due, and each hour only once.
M.RESERVE_MIN = 60 -- a little for surprises, even when every estimate is generous
function M.reserve(baseline)
  local tasks, sum, last_due = {}, 0, 0
  for _, item in ipairs(baseline.items) do
    if item.kind == "task" then
      local mid, share = M.middle(item), nil
      if mid then share = math.max(0, item.typical.hi - math.max(mid, item.estimate)) / 2
      else share = item.estimate * 0.1 end
      sum, last_due = sum + share, math.max(last_due, item.due)
      tasks[#tasks + 1] = { key = item.key, due = item.due, share = share }
    end
  end
  table.sort(tasks, function(x, y) if x.due ~= y.due then return x.due < y.due end return x.key < y.key end)
  local first, any = {}, math.huge
  local blocks = {}
  for _, s in ipairs(baseline.slots) do
    local item, at = timetable.find(baseline, s.item), s.day * clock.MIDNIGHT + s.start
    if item and item.kind == "task" then first[item.key] = math.min(first[item.key] or math.huge, at); any = math.min(any, at)
    elseif item and item.kind == "buffer" then blocks[#blocks + 1] = { at = at, day = s.day, len = s.finish - s.start } end
  end
  table.sort(blocks, function(x, y) return x.at < y.at end)
  if sum < M.RESERVE_MIN and #tasks > 0 then
    tasks[#tasks + 1] = { key = "", due = last_due, share = M.RESERVE_MIN - sum }
    first[""], sum = any, M.RESERVE_MIN
  end
  local covered, placed, planned = 0, 0, 0
  for _, b in ipairs(blocks) do
    planned = planned + b.len
    local left, helps = b.len, false
    for _, t in ipairs(tasks) do
      if (first[t.key] or math.huge) < b.at and b.day <= t.due then
        helps = true
        local use = math.min(left, t.share)
        t.share, left, covered = t.share - use, left - use, covered + use
      end
    end
    if helps then placed = placed + b.len end
  end
  return { fair = sum, covered = covered, usable = placed, planned = planned }
end
-- Minutes of contingency that sit where they can help, and all of it.
function M.usable_contingency(baseline)
  local r = M.reserve(baseline)
  return r.usable, r.planned
end

-- Up to this multiple of a fair reserve is caution. Beyond it the hours are
-- taken from rest, friends and other plans for nothing, and the score eases
-- down to a floor. Real overruns and disruptions raise the limit, never lower it.
M.EXCESS_FROM, M.EXCESS_TO, M.EXCESS_FLOOR = 2, 7, 0.4

local function contingency(state)
  local r = M.reserve(state.baseline)
  local overrun, helped = 0, 0
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      local t = find_task(state, item.key)
      if t then overrun = overrun + math.max(0, t.need + (t.cut or 0) - item.estimate); helped = helped + (t.helped or 0) end
    end
  end
  local t = totals(state)
  local out = { planned = r.planned, usable = r.usable, needed = overrun, used = t.buffer_used, fair = r.fair, covered = r.covered }
  if r.fair <= 0 then out.summary = "Not assessed: there was nothing to plan for."; return out end
  local value = r.covered / r.fair
  local ratio = r.planned / math.max(r.fair, overrun + t.event_unavoidable)
  if ratio > M.EXCESS_FROM then
    value = value * (1 - math.min(1, (ratio - M.EXCESS_FROM) / (M.EXCESS_TO - M.EXCESS_FROM)) * (1 - M.EXCESS_FLOOR))
  end
  out.score = pct(value)
  local text = hm(r.planned) .. " reserved; about " .. hm(quarter(r.fair)) .. " in the right places was sensible for this plan."
  if r.planned > r.usable then
    text = text .. " " .. hm(r.planned - r.usable) .. " of it fell where it could not help (after the deadlines, or before the work began)."
  elseif r.planned >= r.fair and r.covered < r.fair * 0.9 then
    text = text .. " Some of it sat too far from the work that needed it."
  end
  if ratio > M.EXCESS_FROM then text = text .. " More than twice what is sensible costs a little: it is time you could have used." end
  text = text .. (overrun > 0 and (" Work ran " .. hm(overrun) .. " over") or " Nothing ran over") .. (helped > 0 and ", after the help you got" or "") ..
    "; " .. hm(t.buffer_used) .. " was used." .. (out.score >= 90 and t.buffer_used < r.fair / 2 and " A reserve of this size costs nothing when it is not needed." or "")
  out.summary = text
  return out
end

local function workload(state)
  local long, pushed = 0, 0
  for _, d in pairs(state.exec.settled) do
    if (d.worked or 0) > M.LONG_DAY then long = long + 1 end
  end
  for _, n in pairs(state.exec.pushed or {}) do pushed = pushed + n end
  return long, pushed
end

local function sustainability(state)
  local s = state.stats
  local long, pushed = workload(state)
  local worked = 0
  for _, d in pairs(state.exec.settled) do worked = worked + (d.worked or 0) end
  if worked == 0 then
    return { score = nil, long = long, pushed = pushed, summary = "Not assessed: no work was done, so there was no workload." }
  end
  local run = s.no_rest or 0 -- busy days in a row without a rest or a light day
  local score = 100 - 10 * s.late_nights - 8 * math.max(0, s.peak_stress - 5) - 8 * long - 6 * pushed - math.min(20, 5 * math.max(0, run - 3))
  -- a calm pace only counts for the share of the semester's work that was
  -- actually done: leaving most of it undone is not a sustainable workload
  local required, done = 0, 0
  for _, item in ipairs(state.baseline.items) do
    if item.kind == "task" then
      local t = find_task(state, item.key)
      if t then required, done = required + t.need + (t.cut or 0), done + math.min(t.done, t.need) end
    end
  end
  local share = required > 0 and done / required or 1
  local summary = long .. " very long study day(s), " .. pushed .. " skipped break(s), " .. s.late_nights ..
    " late night(s). Highest stress " .. string.format("%.1f", s.peak_stress) .. " of 10 at its worst moment; rest on " .. s.rest_days .. " day(s)." ..
    ((state.exec.lost or 0) >= 10 and (" Being tired cost you " .. hm(math.floor(state.exec.lost + 0.5)) .. " of work.") or "")
  if share < 0.95 then
    summary = summary .. " Only " .. math.floor(share * 100 + 0.5) .. "% of the semester's coursework was done, " ..
      "so the pace counts for that share."
  end
  return { score = pct(math.max(0, score) / 100 * share), long = long, pushed = pushed, share = share, summary = summary }
end

-- An event and the option chosen, as the player read them.
local function event_words(state, e)
  local ev = events.get(e.id)
  for _, o in ipairs(ev and ev.options or {}) do
    if o.id == e.option then
      return ev.title, (o.label:gsub("{([%w_]+)}", function(key)
        local t = find_task(state, key)
        return t and t.title:lower() or key
      end))
    end
  end
end
local WHY = { tight = " with so little time to spare", worn = " when you were already worn out", some = " with only some time to spare",
  room = " when there was time to spare" }

local function unexpected(state)
  local list = state.exec.events
  if #list == 0 then return { score = nil, summary = "A quiet semester: nothing unexpected arrived." } end
  local total, unavoidable, optional, notes = 0, 0, 0, {}
  for _, e in ipairs(list) do
    total = total + e.q
    if e.unavoidable then unavoidable = unavoidable + 1 else optional = optional + 1 end
    if e.q < 0.75 and #notes < 4 then
      local title, choice = event_words(state, e)
      if title then notes[#notes + 1] = "Day " .. e.day .. ", " .. title .. ": \"" .. choice .. "\" was not the best fit" .. (WHY[e.why] or "") .. "." end
    end
  end
  return { score = pct(total / #list), summary = unavoidable .. " disruption(s) and " .. optional ..
    " request(s). Scored on how you responded, not on the disruption itself." ..
    (#notes == 0 and total < #list and " Every answer was sound; another would have fitted that day a little better." or ""), notes = notes }
end

local LABELS = {
  estimation = "Estimation accuracy", coverage = "Study time booked", adherence = "Following the plan",
  completion = "Work completed", commitments = "Commitments attended", contingency = "Contingency time",
  sustainability = "Sustainable workload", unexpected = "Handling surprises",
}
local ORDER = { "estimation", "coverage", "adherence", "completion", "commitments", "contingency", "sustainability", "unexpected" }

-- Lessons come from what was recorded, ordered by how likely the mistake is to
-- cause the others and by the points it cost: the first is the one to fix first.
local LESSON_METRIC = { coverage = "coverage", low = "estimation", high = "estimation", luck = "estimation",
  unfinished = "completion", unplanned = "adherence", ahead = "adherence", displaced = "adherence",
  commitments = "commitments", stretch = "sustainability", reserve = "contingency", placement = "contingency", event = "unexpected" }

-- On how many days before its deadline a task had time booked.
local function days_booked(state, task)
  local days, n = {}, 0
  for _, s in ipairs(state.baseline.slots) do
    if s.item == task.key and s.day <= task.due and not days[s.day] then days[s.day], n = true, n + 1 end
  end
  return n
end

local function lessons(state, parts, cost)
  local found = {}
  local function add(weight, id, text) found[#found + 1] = { weight = weight + math.min(30, 3 * (cost[LESSON_METRIC[id]] or 0)), id = id, text = text, n = #found } end
  local t = totals(state)

  if study_planned(state) == 0 then
    add(200, "coverage", "You locked a timetable with no study time. Give every task a slot before its due day.")
  elseif parts.coverage.score and parts.coverage.score < 85 then
    add(72, "coverage", "You scheduled only " .. hm(parts.coverage.got) .. " of the " .. hm(parts.coverage.want) ..
      " the work called for. Put all of it in the timetable before the due days.")
  end

  local rows = {}
  for _, r in ipairs(parts.estimation.rows or {}) do rows[#rows + 1] = r end
  table.sort(rows, function(a, b) if a.error ~= b.error then return a.error > b.error end return a.title < b.title end)
  local told = 0
  for _, r in ipairs(rows) do
    if r.status ~= "skipped" and r.error >= 60 and told < 2 then
      told = told + 1
      local weight = 75 + math.min(20, r.error / 15) - (told - 1) * 25
      -- fair means near the middle of the five times the player was shown, or of
      -- everything such work takes: nobody can do better than that
      local item = timetable.find(state.baseline, r.key)
      local mid, low, high = M.middle(item), nil, nil
      if mid then
        local seen = examples.middle(examples.times(state.seed, item)) or mid
        low, high, mid = math.min(mid, seen) - 15, math.max(mid, seen) + 15, seen
      end
      if r.need > r.estimate then
        local facts = r.title .. ": you guessed " .. hm(r.estimate) .. ", it needed " .. hm(r.need) .. " (" .. hm(r.error) .. " short" .. ((r.helped or 0) > 0 and (", though help saved " .. hm(r.helped)) or "") .. "). "
        if mid and r.estimate >= low then
          -- a fair guess that lost: more hours on every estimate is the wrong lesson
          add(weight - 22, "luck", "Unlucky with " .. facts .. "Your guess was fair. Contingency is for this.")
        else
          add(weight, "low", "You underestimated " .. facts .. (mid and (r.need >= mid + 60 and ("Give each part more time, then check it against the middle of what others needed (" .. hm(mid) .. "); contingency is for the rest.") or
            "Give each part more time, then check it against the middle student.") or ("Allow about " .. hm(r.need) .. " for work like it.")))
        end
      elseif not high or r.estimate > high then
        add(weight - 20, "high", "You overestimated " .. r.title .. " by " .. hm(r.error) .. " (needed " .. hm(r.need) .. ").")
      end
    end
  end

  local unfinished, left = {}, {}
  for _, task in ipairs(state.tasks) do
    if not gives.closed(task) then
      left[#left + 1] = task
      unfinished[#unfinished + 1] = task.title .. " (" .. hm(task.done) .. " worked)"
    end
  end
  if #unfinished > 0 then
    local named = unfinished[1]
    if #unfinished == 2 then named = named .. " and " .. unfinished[2]
    elseif #unfinished > 2 then named = named .. " and " .. (#unfinished - 1) .. " others" end
    local first, advice = left[1], "Start early enough for a second session."
    if first.unplanned then advice = "Work that turns up needs hours of its own: find them the same day, or say no if you can."
    elseif days_booked(state, first) >= 2 then advice = "The booked hours were not enough: go on in contingency or free time before the due day." end
    add(88, "unfinished", "Not finished: " .. named .. ". " .. advice)
  end

  if t.unplanned_work >= 120 then
    -- slots left over because a guess was too high are not work done early
    local spare = 0
    for _, r in ipairs(parts.estimation.rows or {}) do if r.status == "done" then spare = spare + math.max(0, r.estimate - r.need) end end
    local early = t.freed - spare
    if early >= 60 and t.freed >= t.unplanned_work * 0.6 then
      -- the hours were booked, only later: doing them early is a choice, not a gap
      add(50, "ahead", "You worked ahead: " .. hm(early) .. " of booked study was already done when it came round. If that suits you, book it earlier.")
    else
      add(74, "unplanned", hm(t.unplanned_work) .. " of study happened outside your timetable. Book those hours next time.")
    end
  end
  if t.missed_obligations > 0 then add(70, "commitments", "You missed " .. t.missed_obligations .. " fixed commitment(s). Those come first.") end
  local long, pushed = parts.sustainability.long, parts.sustainability.pushed
  if long > 0 or pushed > 0 or state.stats.late_nights >= 2 then
    local bits = {}
    if long > 0 then bits[#bits + 1] = long == 1 and "a very long day" or (long .. " very long days") end
    if pushed > 0 then bits[#bits + 1] = pushed == 1 and "a skipped break" or (pushed .. " skipped breaks") end
    if state.stats.late_nights > 0 then bits[#bits + 1] = state.stats.late_nights == 1 and "a late night" or (state.stats.late_nights .. " late nights") end
    add(64, "stretch", "The work took " .. table.concat(bits, ", ") .. ". Spread it over more days and keep breaks.")
  end
  local reserve
  if parts.contingency.needed and parts.contingency.needed > parts.contingency.planned then
    local fair = quarter(parts.contingency.fair)
    if fair <= 0 then fair = quarter(parts.contingency.needed) end
    if (parts.contingency.usable or 0) < fair then
      reserve = hm(fair)
    end
  end
  if reserve and t.displaced - t.overlay <= 0 then
    add(60, "reserve", "Reserve about " .. reserve .. " of contingency before the deadlines. Better estimates should cover the rest.")
  end
  if parts.contingency.planned - (parts.contingency.usable or 0) >= 60 then
    add(58, "placement", hm(parts.contingency.planned - parts.contingency.usable) ..
      " of contingency sat where it could not help. Put it after work starts and before it is due.")
  end
  local given_up = t.displaced - t.overlay -- an extra shift taken on is a choice, not an overrun
  if given_up > 0 then
    add(66, "displaced", "You gave up " .. hm(given_up) .. " of planned activities to finish overruns. " ..
      (reserve and ("About " .. reserve .. " of contingency would have protected them.") or "Contingency nearer that work would have protected them."))
  end
  for _, e in ipairs(state.exec.events) do
    if e.q < 0.5 then
      local title = event_words(state, e)
      add(40, "event", (title and (title .. ", day " .. e.day) or ("The surprise on day " .. e.day)) .. ": a different answer would have cost less" .. (e.day < state.days and " later" or "") .. (WHY[e.why] or "") .. ".")
      break
    end
  end

  table.sort(found, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.n < b.n end)
  -- what cannot be worked on does not come first while something else can
  for i = 2, #found do
    if found[1].id ~= "luck" and found[1].id ~= "ahead" then break end
    if found[i].id ~= "luck" and found[i].id ~= "ahead" then table.insert(found, 1, table.remove(found, i)); break end
  end
  local out, ids, earlier = {}, {}, {}
  for _, id in ipairs(state.previous and state.previous.lesson_ids or {}) do earlier[id] = true end
  for i = 1, math.min(5, #found) do
    local again = earlier[found[i].id] and found[i].id ~= "luck"
    out[i], ids[i] = (again and "Again: " or "") .. found[i].text, found[i].id
  end
  if #out == 0 then
    -- too small a miss to be a lesson, but the one thing there is to learn from
    local r = rows[1]
    out[1] = "Your plan covered the work and you followed it. " .. (r and r.status ~= "skipped" and r.error >= 30 and
      ("The widest guess was " .. r.title .. ": " .. hm(r.estimate) .. ", and it needed " .. hm(r.need) .. (r.need > r.estimate and ". The margin you left took care of it." or "."))
      or "Keep the margin you left.")
  end
  return out, ids
end

-- What last semester's lessons asked for and this one put right, in words.
local FIXED = { coverage = "all of the work is in your timetable", low = "no big underestimates", high = "no big overestimates",
  unfinished = "everything got finished", unplanned = "study happened where you planned it", commitments = "you kept your commitments",
  stretch = "a steadier pace", reserve = "enough contingency", placement = "contingency where it helps", displaced = "nothing had to be given up" }
local function put_right(state, ids, metrics)
  local now, out, assessed = {}, {}, {}
  for _, id in ipairs(ids) do now[id] = true end
  for _, m in ipairs(metrics) do assessed[m.id] = (m.score or 0) >= 75 end
  for _, id in ipairs(state.previous and state.previous.lesson_ids or {}) do
    if FIXED[id] and not now[id] and assessed[LESSON_METRIC[id]] and #out < 2 then
      out[#out + 1] = FIXED[id]
      now[id] = true -- two tasks can have had the same lesson: say it once
    end
  end
  return #out > 0 and out or nil
end

-- Something to try in one's own week, for the lesson at hand. It is drawn from
-- what the player did, and promises nothing about real life.
local HABIT = {
  coverage = "When work is set, put sittings for all of it in your calendar the same day.",
  low = "Write down how long a piece of work took. Look it up before you guess the next one.",
  high = "Write down how long a piece of work took. Hours you do not need can go to something else.",
  luck = "Even a fair guess can lose. Keep an hour empty before each deadline.",
  unfinished = "Split a big piece into sittings, and put the last one two days before it is due.",
  unplanned = "When you work outside your plan, book the next sitting before you stop.",
  ahead = "If you like to start early, book it early. Then the later days are really free.",
  commitments = "Put what you have promised in the calendar first, and plan the work around it.",
  stretch = "Pick one evening a week that work may not have, and book it like a class.",
  reserve = "Keep an hour or two empty before each deadline. Leave it empty until something runs over.",
  placement = "Keep the empty hour between the first sitting and the deadline. After it, it helps nobody.",
  displaced = "Keep an hour empty next to the big work, so an overrun does not take the evening off you.",
  event = "Before you say yes, look up what that hour was going to be for.",
}
function M.habits(state)
  local out, seen = {}, {}
  for _, id in ipairs(state.result and state.result.lesson_ids or {}) do
    local text = HABIT[id]
    if id == "commitments" and state.profile.commute == "long" then text = "Put what you have promised in the calendar first, with the way there and back." end
    if id == "unfinished" then
      local planned = false
      for _, t in ipairs(state.tasks) do planned = planned or (not gives.closed(t) and not t.unplanned) end
      if not planned then text = "When something new lands on you, put its hours in your calendar before you go on." end
    end
    if text and not seen[text:sub(1, 30)] and #out < 2 then out[#out + 1], seen[text:sub(1, 30)] = text, true end
  end
  if #out == 0 then out[1] = "Guess, book, leave a margin, look back. The same four steps fit on a paper calendar." end
  return out
end

-- Which of the warnings a plan was locked with came true. The words are what
-- happened, not what was warned of.
local function met(state, parts, t)
  local function below(id, score) return parts[id].score ~= nil and parts[id].score < score end
  local late, short, long = false, false, state.stats.late_nights >= 2 or parts.sustainability.long > 0
  for _, task in ipairs(state.tasks) do if not task.unplanned and not M.met_deadline(task) then late = true end end
  for _, r in ipairs(parts.estimation.rows or {}) do if r.need >= r.estimate + 60 then short = true end end
  local scarce = parts.contingency.needed and parts.contingency.needed > (parts.contingency.usable or 0)
  return {
    none = late and "work was late", after = late and "work was late", short = (late or t.unplanned_work >= 120) and "booked study was not enough",
    tight = (late or long) and "the tight days were too tight", low = short and "a low guess ran over",
    reserve = scarce and "contingency ran out", placement = scarce and "contingency was in the wrong place",
    heavy = long and "the full days ran long", stress = state.stats.peak_stress > 3.5 and "stress did climb", busy = below("sustainability", 75) and "there was no room to breathe",
    rest = below("sustainability", 75) and "there was too little rest", night = below("sustainability", 75) and "late hours cost sleep",
  }
end
local function warned(state, parts, t)
  if type(state.warned) ~= "table" then return nil end
  local happened, said, n = met(state, parts, t), {}, 0
  local out = { n = #state.warned, came = {} }
  for _, id in ipairs(state.warned) do
    local words = happened[id]
    if words then
      n = n + 1
      if not said[words] then out.came[#out.came + 1], said[words] = words, true end
    end
  end
  out.hit = n
  return out
end

-- That, in one sentence, or nil for a semester locked before it was kept.
function M.warned_line(result)
  local w = type(result.warned) == "table" and result.warned or nil
  if not w or type(w.n) ~= "number" or type(w.came) ~= "table" then return nil end
  if w.n == 0 then return "You locked a plan without a single warning." end
  local head = "You locked the plan with " .. (w.n == 1 and "a warning. " or (w.n .. " warnings. "))
  if (w.hit or 0) == 0 then return head .. (w.n == 1 and "It did not come true this time." or "None came true this time.") end
  return head .. (w.n == 1 and "It came true: " or ((w.hit == w.n and "All" or w.hit) .. " came true: ")) .. table.concat(w.came, ", ") .. "."
end

-- What was given up when the work no longer fitted: what had been planned,
-- where the time went, and about how many of the 100 points it cost.
local function given_up(state, parts)
  local list = state.exec.gave
  if type(list) ~= "table" or #list == 0 then return nil end
  local total, scored = 0, 0
  for _, t in ipairs(state.tasks) do total = total + (t.important and 2 or 1) end
  for _, id in ipairs(ORDER) do if parts[id].score then scored = scored + M.WEIGHTS[id] end end
  local function task(key) return key and find_task(state, key) end
  local function points(t, credit)
    if total == 0 or scored == 0 then return 0 end
    return math.floor(100 * M.WEIGHTS.completion / scored * (t.important and 2 or 1) / total * (1 - credit) + 0.5)
  end
  local function ended(t)
    if t.status ~= "done" then return "was still not finished" end
    return met_deadline(t) and "was finished on time" or "was finished late"
  end
  local out = {}
  for _, g in ipairs(list) do
    local t, other = task(g.key), task(g.donor)
    if t then
      local cost, text = 0, "Day " .. (g.day or "?") .. ": "
      if g.choice == "drop" or g.choice == "trim" then
        if other then
          cost = points(other, g.choice == "drop" and 0 or gives.LEAN_CREDIT)
          text = text .. "you had planned " .. hm(g.booked or g.moved or 0) .. " more on " .. other.title .. ", and " ..
            (g.choice == "drop" and "dropped it. " or "cut it back. ") .. hm(g.moved or 0) .. " went to " .. t.title .. ", which " .. ended(t) .. "."
        end
      elseif g.choice == "lean" then
        cost = points(t, gives.LEAN_CREDIT)
        text = text .. "you handed in a leaner " .. t.title .. ", saving " .. hm(g.saved or 0) .. ". It " .. ended(t) .. "."
      else
        cost = points(t, gives.EXTENDED_CREDIT)
        text = text .. "you had planned " .. t.title .. " for day " .. (g.was or t.base_due) .. " and asked for more days. It " .. ended(t) .. "."
      end
      -- work that never got done has already lost all of its points
      out[#out + 1] = { text = text, points = cost }
    end
  end
  return #out > 0 and out or nil
end

-- Each exam graded on how much of its revision was done when it was sat.
local GRADES = { { 1, "A" }, { 0.85, "B" }, { 0.7, "C" }, { 0.5, "D" }, { 0, "F" } }
function M.exams(state)
  local out = {}
  for _, t in ipairs(state.tasks) do
    local sitting
    for _, s in ipairs(state.baseline.slots) do
      if s.fixed and s.item == "exam_hall_" .. t.key then sitting = s end
    end
    if sitting then
      local done = 0
      for _, g in ipairs(state.exec.segments) do
        if g.type == "work" and g.key == t.key and (g.day < sitting.day or (g.day == sitting.day and g.finish <= sitting.start)) then
          done = done + g.finish - g.start
        end
      end
      local need = t.need + (t.helped or 0) + (t.cut or 0)
      done = math.min(done, need)
      local missed = (state.exec.attended[sitting.id] or 0) < (sitting.finish - sitting.start) / 2
      local grade = "F"
      for _, g in ipairs(GRADES) do
        if not missed and done >= need * g[1] - 0.5 then grade = g[2]; break end
      end
      local title = timetable.find(state.baseline, sitting.item).title
      local text = title .. ", day " .. sitting.day .. ": grade " .. grade .. ". " ..
        (missed and "You did not sit it." or ("You had revised " .. hm(done) .. " of the " .. hm(need) .. " it took to be ready."))
      out[#out + 1] = { title = title, grade = grade, share = need > 0 and done / need or 1, text = text }
    end
  end
  return #out > 0 and out or nil
end

function M.evaluate(state)
  local parts = {
    estimation = estimation(state), coverage = coverage(state), adherence = adherence(state),
    completion = completion(state), commitments = commitments(state), contingency = contingency(state),
    sustainability = sustainability(state), unexpected = unexpected(state),
  }
  local total, weight, metrics = 0, 0, {}
  for _, id in ipairs(ORDER) do
    local p = parts[id]
    if p.score then total, weight = total + p.score * M.WEIGHTS[id], weight + M.WEIGHTS[id] end
    metrics[#metrics + 1] = { id = id, label = LABELS[id], score = p.score, summary = p.summary, notes = p.notes }
  end
  -- what each measure took off the total, so the biggest loss can be seen
  local cost = {}
  for _, m in ipairs(metrics) do
    if m.score then cost[m.id] = (100 - m.score) * M.WEIGHTS[m.id] / weight; m.cost = math.floor((100 - m.score) * M.WEIGHTS[m.id] / weight * 10 + 0.5) / 10 end
  end
  -- whole points that add up to exactly what is missing from 100
  local missing, list = weight > 0 and 100 - math.floor(total / weight + 0.5) or 0, {}
  for _, m in ipairs(metrics) do
    if m.score then m.lost = math.floor(cost[m.id]); missing = missing - m.lost; list[#list + 1] = m end
  end
  table.sort(list, function(a, b)
    local x, y = cost[a.id] % 1, cost[b.id] % 1
    if x ~= y then return x > y end
    return a.id < b.id
  end)
  for i = 1, math.min(missing, #list) do list[i].lost = list[i].lost + 1 end
  local t = totals(state)
  local told, told_ids = lessons(state, parts, cost)
  return {
    overall = weight > 0 and math.floor(total / weight + 0.5) or 0, metrics = metrics, lessons = told, lesson_ids = told_ids, put_right = put_right(state, told_ids, metrics),
    rows = parts.estimation.rows, estimation = parts.estimation.sum,
    pools = { buffer_planned = parts.contingency.planned, buffer_used = t.buffer_used, free_used = t.free_used,
      displaced = t.displaced, freed = t.freed, unplanned = t.unplanned_work },
    disruption = { unavoidable_minutes = t.event_unavoidable, events = #state.exec.events },
    bias = parts.estimation.bias, gave = given_up(state, parts), exams = M.exams(state), final_week = state.days > 7 and M.review(state, 2) or nil, praise = #told_ids == 0 or nil, warned = warned(state, parts, t),
  }
end

-- Information for a week that just ended. It reads the record and changes nothing.
function M.review(state, week)
  local first, last = (week - 1) * 7 + 1, week * 7
  local sum = { planned = 0, kept = 0, missed = 0, freed = 0, buffer_used = 0, free_used = 0, event_unavoidable = 0,
    event_voluntary = 0, obligations = 0, excused_obligations = 0, attended = 0, missed_obligations = 0, unplanned_work = 0, extra_work = 0, worked = 0 }
  local long, pushed = 0, 0
  for day = first, last do
    local d = state.exec.settled[day]
    if d then
      for k in pairs(sum) do sum[k] = sum[k] + (d[k] or 0) end
      if (d.worked or 0) > M.LONG_DAY then long = long + 1 end
    end
    pushed = pushed + ((state.exec.pushed or {})[day] or 0)
  end
  sum.obligations = sum.obligations - sum.excused_obligations -- a shift somebody else took is not one you owed
  local lines = {
    "Study: " .. hm(sum.kept) .. " of the " .. hm(sum.planned) .. " planned" ..
      (sum.unplanned_work > 0 and (", and outside the timetable " .. hm(sum.unplanned_work)) or "") .. ".",
  }
  -- only what happened: a list of noughts tells nobody anything
  local parts = {}
  local function part(label, minutes) if minutes > 0 then parts[#parts + 1] = label .. " " .. hm(minutes) end end
  part("already done when its slot came", sum.freed)
  part("on work that turned up", sum.extra_work)
  part("planned but not done", sum.missed)
  part("contingency used", sum.buffer_used)
  part("free time given to study", sum.free_used)
  local rest = table.concat(parts, ", ")
  lines[2] = (rest ~= "" and (rest:sub(1, 1):upper() .. rest:sub(2) .. ". ") or "") .. "Commitments " .. sum.attended .. " of " .. sum.obligations .. "."
  local yes, no = 0, 0
  for _, e in ipairs(state.exec.events) do
    local ev, taken = events.get(e.id), nil
    if ev and ev.kind == "optional" and e.day >= first and e.day <= last then
      for _, o in ipairs(ev.options) do if o.id == e.option then taken = events.cost(o) >= 30 end end
      if taken then yes = yes + 1 else no = no + 1 end
    end
  end
  if yes + no > 0 then lines[2] = lines[2] .. " Invitations taken up " .. yes .. " of " .. yes + no .. "." end

  local insights, over, due = {}, {}, false
  local function note(text) insights[#insights + 1] = text end
  for _, t in ipairs(state.tasks) do
    local item = not t.unplanned and timetable.find(state.baseline, t.key) or nil
    local estimate = item and item.estimate or t.estimate
    if t.due >= first and t.due <= last then due = true end
    if t.status == "done" and t.finished_day >= first and t.finished_day <= last then
      lines[#lines + 1] = t.title .. ": " .. (t.unplanned and "expected " or "guessed ") .. hm(estimate) .. ", took " .. hm(t.need) .. ((t.helped or 0) > 0 and " with help" or "") .. "."
      if t.need >= estimate + 60 then over[#over + 1] = t.title .. " took " .. hm(t.need - estimate) .. " longer than " .. (t.unplanned and "expected." or "you estimated.") end
    elseif t.status == "overdue" and t.due >= first and t.due <= last then
      lines[#lines + 1] = t.title .. " missed its deadline (" .. hm(t.done) .. " worked)."
      table.insert(insights, 1, t.title .. " was not finished by day " .. t.due .. ".")
    elseif t.status == "open" and t.done > estimate then
      note(t.title .. " is already past your estimate and not finished.")
    end
  end
  if #over == 1 then note(over[1])
  elseif #over > 1 then note(#over .. " tasks needed at least an hour more than you estimated. The rest may too.") end
  if sum.planned == 0 and (due or sum.worked > 0) then note("No study time was planned this week.") end
  if sum.unplanned_work >= 120 then note(hm(sum.unplanned_work) .. " of study happened outside your timetable.") end
  if sum.missed_obligations > 0 then note("You missed " .. sum.missed_obligations .. " fixed commitment(s).") end
  if long > 0 or pushed > 0 then note("Long stretches: " .. long .. " very long day(s), " .. pushed .. " skipped break(s).") end
  if sum.missed > 0 then note(hm(sum.missed) .. " of planned study went unused; that work does not move by itself.") end
  if #insights == 0 then
    note(sum.planned > 0 and "The plan held up this week." or "Nothing was planned or due this week.")
  end
  return { week = week, lines = lines, insights = insights }
end

return M
