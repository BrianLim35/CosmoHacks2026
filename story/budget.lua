-- Where the hours of a semester go, and what a plan asks of them. Read from the
-- timetable alone: the player's own guesses and bookings, never the hidden
-- effort. Pure Lua.
--
-- Two measures, and they are not the same:
--   awake    07:00 to midnight, every day. Each minute belongs to one part.
--   steady   what the days hold before they add to stress, called "an
--            unhurried pace" on the screens: the rule the
--            semester itself runs on (sim.LOAD_FREE hours a day, where an hour
--            of class, work or travel weighs half an hour of study).
local clock = require "story.clock"
local timetable = require "story.timetable"

local M = {}

M.PARTS = {
  { id = "class", label = "Classes" }, { id = "travel", label = "Travel" }, { id = "job", label = "Job" },
  { id = "family", label = "Family" }, { id = "other", label = "Other commitments" }, { id = "study", label = "Study" },
  { id = "active", label = "Exercise and friends" }, { id = "spare", label = "Contingency" }, { id = "free", label = "Free time" },
}
M.FIXED = { "class", "travel", "job", "family", "other" }
local OF = { lecture = "class", shift = "job", pickup = "family", commute_in = "travel", commute_out = "travel", practical = "class" }
local KIND = { task = "study", optional = "active", buffer = "spare", free = "free" }

-- Which part of the budget a piece of the timetable belongs to.
function M.part_of(item) return KIND[item.kind] or OF[item.key] or item.part or (item.key:find("^exam_hall") and "class") or "other" end

-- Minutes per part, all of the fixed ones together, what is awake and what of
-- that is not booked for anything.
function M.of(plan, days)
  local out = { fixed = 0, booked = 0, awake = days * (clock.MIDNIGHT - clock.WAKE) }
  for _, p in ipairs(M.PARTS) do out[p.id] = 0 end
  for _, s in ipairs(plan.slots) do
    local item, len = timetable.find(plan, s.item), s.finish - s.start
    if item then
      local id = M.part_of(item)
      out[id], out.booked = out[id] + len, out.booked + len
      if item.kind == "fixed" then out.fixed = out.fixed + len end
      out.awake = out.awake + math.max(0, math.min(s.finish, clock.WAKE) - s.start) -- up before seven
    end
  end
  out.open = out.awake - out.booked
  out.guessed = 0
  for _, item in ipairs(plan.items) do if item.kind == "task" then out.guessed = out.guessed + item.estimate end end
  return out
end

-- What a day already holds: study, and half of every fixed commitment.
function M.held(plan, day)
  local n = 0
  for _, s in ipairs(plan.slots) do if s.day == day and s.fixed then n = n + (s.finish - s.start) / 2 end end
  return n
end
function M.load(plan, day)
  local n = M.held(plan, day)
  for _, s in ipairs(plan.slots) do
    if s.day == day and timetable.find(plan, s.item).kind == "task" then n = n + s.finish - s.start end
  end
  return n
end

-- Minutes of study the days `from`..`to` hold at a steady pace.
function M.steady(plan, from, to, per_day)
  local n = 0
  for day = from, to do n = n + math.max(0, per_day - M.held(plan, day)) end
  return n
end

-- The stretch of days where the guesses come closest to filling (or overfill)
-- what the days hold: all the work that has to be done inside it, against the
-- hours there. { from, to, need, have, tasks }, or nil without any work.
function M.tightest(plan, per_day)
  local tasks, best = {}, nil
  for _, item in ipairs(plan.items) do if item.kind == "task" then tasks[#tasks + 1] = item end end
  for _, a in ipairs(tasks) do
    for _, b in ipairs(tasks) do
      local from, to = a.opens or 1, b.due
      if from <= to then
        local inside, need = {}, 0
        for _, t in ipairs(tasks) do
          if (t.opens or 1) >= from and t.due <= to then inside[#inside + 1], need = t, need + t.estimate end
        end
        local have = M.steady(plan, from, to, per_day)
        local share = need / math.max(have, 1)
        if need > 0 and (not best or share > best.share + 1e-9 or (math.abs(share - best.share) < 1e-9 and to - from < best.to - best.from)) then
          best = { from = from, to = to, need = need, have = have, share = share, tasks = inside }
        end
      end
    end
  end
  return best
end

local function hours(minutes) return clock.hm(math.floor(minutes / 30 + 0.5) * 30) end
M.hours = hours

function M.days(from, to) return from == to and ("day " .. from) or ("days " .. from .. " to " .. to) end

-- The tightest stretch in one sentence, and how it stands: "over", "close" or "fine".
function M.sentence(plan, per_day)
  local t = M.tightest(plan, per_day)
  if not t then return nil end
  local when, need, have = M.days(t.from, t.to), clock.hm(t.need), M.hours(t.have)
  if t.need > t.have then return "Too tight: " .. when .. ". Your guesses take " .. need .. ", and about " .. have .. " fit at an unhurried pace.", "over" end
  if t.share >= 0.8 then return "Tightest: " .. when .. ". Your guesses take " .. need .. " of the " .. have .. " that fit at an unhurried pace.", "close" end
  return "There is room. Even in " .. when .. ", the tightest, your guesses take " .. need .. " of the " .. have .. " that fit at an unhurried pace.", "fine"
end

-- Stress at the end of every day if the timetable goes exactly to plan, by the
-- rules the semester runs on (sim.end_day). Surprises, overruns and missed work
-- are not in it. rules: start, free, hour, most, light, night, light_night,
-- rest_to, after, no_rest, rest, late, and relief (stress by activity).
function M.forecast(plan, days, rules)
  local out, stress, run = {}, rules.start, 0
  local function change(by) stress = math.max(0, math.min(10, stress + by)) end
  for day = 1, days do
    local kept, rested, late, load = 0, false, false, M.load(plan, day)
    for _, s in ipairs(plan.slots) do
      if s.day == day then
        local item, len = timetable.find(plan, s.item), s.finish - s.start
        if item.kind == "optional" then rested = true; change(rules.relief[item.key] or 0) end
        if item.kind == "free" then kept = kept + len end
        if (item.kind == "task" or item.kind == "optional") and s.finish > clock.WIND_DOWN then late = true end
      end
    end
    rested = rested or kept >= rules.rest
    if late then change(rules.late) end
    if load > rules.free then change(math.min(rules.most, (load - rules.free) / 60 * rules.hour)) end
    run = (rested or load <= rules.light) and 0 or run + 1
    if run > rules.after then change(rules.no_rest) end
    if not late and stress > rules.rest_to then change(-math.min(stress - rules.rest_to, load <= rules.light and rules.light_night or rules.night)) end
    out[day] = stress
  end
  return out
end

-- The highest day of a forecast: its stress and which day.
function M.peak(forecast)
  local most, at = -1, 1
  for day, v in ipairs(forecast) do if v > most + 1e-9 then most, at = v, day end end
  return most, at
end

-- "2", "2 and 4", "2, 4 and 9"
local function list(values, most)
  local out = {}
  for i = 1, math.min(#values, most or #values) do out[i] = tostring(values[i]) end
  if #values > #out then return table.concat(out, ", ") .. " and " .. (#values - #out) .. " more" end
  return #out < 2 and (out[1] or "") or (table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out])
end

---------------------------------------------------------------------------
-- What is worth a second look before locking. Nothing here stops the player:
-- making a plan that turns out too tight is part of learning to plan.
---------------------------------------------------------------------------
-- rules: capacity (study minutes a day that are realistic for this student),
-- steady (LOAD_FREE), light (a day up to this counts as a light one), run (how
-- many days without a light day or a rest are free of charge), rest (minutes of
-- free time that count as one), reserve { fair, planned, usable }.
-- Returns { id, text, key, days } with what costs most first.
function M.warnings(plan, days, rules)
  local out = {}
  local function add(weight, id, text, more)
    local w = more or {}
    w.id, w.text, w.weight, w.n = id, text, weight, #out
    out[#out + 1] = w
  end
  local hm = clock.hm
  for _, item in ipairs(plan.items) do
    if item.kind == "task" then
      if item.typical and item.estimate <= item.typical.lo then
        add(70, "low", item.title .. ": " .. hm(item.estimate) .. (item.estimate < item.typical.lo and " is less than anybody has ever needed." or
          " is about the least it has ever taken."), { key = item.key })
      end
      local sched, late, last = timetable.scheduled(plan, item.key), false, false
      if sched <= 0 then add(100, "none", item.title .. " has no time scheduled.", { key = item.key })
      elseif sched < item.estimate then
        add(90, "short", item.title .. ": only " .. hm(sched) .. " of " .. hm(item.estimate) .. " estimated are scheduled.", { key = item.key })
      end
      for _, s in ipairs(plan.slots) do if s.item == item.key and s.day > item.due then late = true end end
      if late then add(95, "after", item.title .. ": time is scheduled after its deadline (day " .. item.due .. ").", { key = item.key }) end
    end
  end

  local heavy, busy, night = {}, {}, {}
  for day = 1, days do
    local study = timetable.day_load(plan, day)
    if study > rules.capacity then heavy[#heavy + 1] = day
    elseif M.load(plan, day) >= rules.steady + 120 and study > 0 then busy[#busy + 1] = day end
    for _, s in ipairs(plan.slots) do
      if s.day == day and s.finish > clock.WIND_DOWN and not s.fixed then night[#night + 1] = day; break end
    end
  end
  if #heavy == 1 then
    add(80, "heavy", "Day " .. heavy[1] .. ": " .. hm(timetable.day_load(plan, heavy[1])) .. " of study planned, about " .. hm(rules.capacity) .. " is realistic.", { days = heavy })
  elseif #heavy > 1 then
    add(80, "heavy", "Days " .. list(heavy, 4) .. ": more study than the " .. hm(rules.capacity) .. " a day that is realistic.", { days = heavy })
  end
  if #busy == 1 then
    local held = M.held(plan, busy[1]) * 2
    add(62, "busy", "Day " .. busy[1] .. ": " .. hm(timetable.day_load(plan, busy[1])) .. " of study" .. (held > 0 and (" on top of " .. hm(held) .. " of commitments") or "") .. ". Such a day adds stress.", { days = busy })
  elseif #busy > 1 then add(62, "busy", "Days " .. list(busy, 4) .. " are very full, with study and commitments together. Such days add stress.", { days = busy }) end

  local tight = M.tightest(plan, rules.steady)
  if tight and tight.need > tight.have then
    add(85, "tight", M.days(tight.from, tight.to):gsub("^d", "D") .. ": " .. (#tight.tasks == 1 and tight.tasks[1].title or (#tight.tasks .. " assignments")) ..
      (#tight.tasks == 1 and " needs " or " need ") .. hm(tight.need) .. " by your guesses, and about " .. hours(tight.have) .. " fit at an unhurried pace.",
      { days = { tight.from, tight.to } })
  end

  -- days in a row that give nothing back: neither light nor with an hour of free time kept
  local run, from, worst, start = 0, 1, 0, 1
  for day = 1, days do
    local free = 0
    for _, s in ipairs(plan.slots) do if s.day == day and s.item == "free" then free = free + s.finish - s.start end end
    if free >= rules.rest or M.load(plan, day) <= rules.light then run, from = 0, day + 1 else run = run + 1 end
    if run > worst then worst, start = run, from end
  end
  if worst > rules.run then
    add(60, "rest", M.days(start, start + worst - 1):gsub("^d", "D") .. ": no light day and no free hour booked. After " .. rules.run .. " such days stress builds up.",
      { days = { start, start + worst - 1 } })
  end

  local peak, at = M.peak(rules.forecast or {})
  if peak > (rules.calm or 10) then
    add(64, "stress", "Stress climbs to " .. string.format("%.1f", peak) .. " by day " .. at .. ", even if all goes to plan. Lighten the days before it, or book exercise, friends or a free hour.", { days = { at } })
  end

  local r = rules.reserve
  if r.planned <= 0 then
    add(75, "reserve", "No contingency time is reserved. Estimates are often wrong and surprises happen.")
  elseif r.planned < r.fair * 0.85 then
    add(56, "reserve", "Contingency is only " .. hm(r.planned) .. "; about " .. hm(math.ceil(r.fair / 15) * 15) .. " covers ordinary overruns.")
  end
  if r.planned > 0 and r.planned - r.usable >= 30 then
    add(58, "placement", hm(r.planned - r.usable) .. " of contingency cannot help: it comes before the work starts or after it is due.")
  end
  if #night > 0 then
    add(50, "night", (#night == 1 and ("Day " .. night[1] .. ": a slot runs") or ("Days " .. list(night, 4) .. ": slots run")) .. " past " .. clock.fmt(clock.WIND_DOWN) .. ", which means a late night.", { days = night })
  end
  table.sort(out, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.n < b.n end)
  return out
end

return M
