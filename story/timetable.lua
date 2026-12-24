-- The fictional semester timetable: an editable draft before the semester
-- starts, and an immutable baseline after the player confirms it.
--
-- Items are the things that can be scheduled: coursework (task), fixed
-- commitments (fixed), optional activities, contingency (buffer) and free
-- time. Slots place an item on a day between two minutes. The estimate of a
-- task (how long the player thinks it takes) is separate from the minutes they
-- schedule for it.
--
-- The baseline is a deep copy plus a checksum. Nothing edits it; saving and
-- loading can prove it was not altered. What actually happens is recorded
-- elsewhere (story/sim.lua).
local clock = require "story.clock"
local steps = require "story.steps"

local M = {}

M.ESTIMATE_MIN, M.ESTIMATE_MAX = 15, 1200
M.SLOT_MAX = 480

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function snap(v) return math.floor(v / clock.STEP + 0.5) * clock.STEP end

local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copy(v) end
  return out
end
M.copy = copy

function M.new_draft(items)
  local draft = { items = {}, slots = {}, next_id = 1 }
  for _, item in ipairs(items) do
    draft.items[#draft.items + 1] = {
      key = item.key, title = item.title, kind = item.kind, place = item.place, estimate = item.estimate,
      opens = item.opens, due = item.due, important = item.important == true, clue = item.clue, typical = item.typical,
      steps = item.steps,
    }
  end
  draft.items[#draft.items + 1] = { key = "buffer", title = "Contingency", kind = "buffer" }
  draft.items[#draft.items + 1] = { key = "free", title = "Free time", kind = "free" }
  return draft
end

function M.find(plan, key)
  for _, item in ipairs(plan.items) do
    if item.key == key then return item end
  end
  return nil
end

function M.slot_by_id(plan, id)
  for _, s in ipairs(plan.slots) do
    if s.id == id then return s end
  end
  return nil
end

function M.slots_on(plan, day)
  local out = {}
  for _, s in ipairs(plan.slots) do
    if s.day == day then out[#out + 1] = s end
  end
  table.sort(out, function(a, b) return a.start < b.start end)
  return out
end

-- The slot covering `minute` on `day`, or nil.
function M.slot_at(plan, day, minute)
  for _, s in ipairs(plan.slots) do
    if s.day == day and s.start <= minute and minute < s.finish then return s end
  end
  return nil
end

function M.scheduled(plan, key)
  local total = 0
  for _, s in ipairs(plan.slots) do
    if s.item == key then total = total + (s.finish - s.start) end
  end
  return total
end

-- Minutes of study / optional activity (not fixed, contingency or free) on a day.
function M.day_load(plan, day)
  local total = 0
  for _, s in ipairs(plan.slots) do
    if s.day == day then
      local item = M.find(plan, s.item)
      if item and (item.kind == "task" or item.kind == "optional") then total = total + (s.finish - s.start) end
    end
  end
  return total
end

function M.total_of_kind(plan, kind)
  local total = 0
  for _, s in ipairs(plan.slots) do
    local item = M.find(plan, s.item)
    if item and item.kind == kind then total = total + (s.finish - s.start) end
  end
  return total
end

-- Checks a proposed slot. Returns true, or nil and a reason. Overlap is
-- checked against every slot of the day, so no minute is ever booked twice.
function M.check(plan, day, start, finish, days, ignore_id)
  if type(day) ~= "number" or day ~= math.floor(day) or day < 1 or day > days then
    return nil, "That day is outside the semester."
  end
  if not (clock.valid_time(start) and clock.valid_time(finish)) then return nil, "That is not a valid time." end
  if start % clock.STEP ~= 0 or finish % clock.STEP ~= 0 then
    return nil, "Times go in steps of " .. clock.STEP .. " minutes."
  end
  if start < clock.PLAN_FROM or finish > clock.MIDNIGHT then
    return nil, "Plan between " .. clock.fmt(clock.PLAN_FROM) .. " and midnight."
  end
  if finish <= start then return nil, "A slot must end after it starts." end
  if finish - start > M.SLOT_MAX then return nil, "A single slot can be at most " .. clock.hm(M.SLOT_MAX) .. "." end
  for _, s in ipairs(plan.slots) do
    if s.day == day and s.id ~= ignore_id and start < s.finish and s.start < finish then
      local item = M.find(plan, s.item)
      return nil, "That overlaps " .. (item and item.title or "another slot") .. " (" .. clock.fmt(s.start) .. "-" ..
        clock.fmt(s.finish) .. ")."
    end
  end
  return true
end

local function new_slot(plan, key, day, start, finish, extra)
  local slot = { id = "s" .. plan.next_id, item = key, day = day, start = start, finish = finish }
  plan.next_id = plan.next_id + 1
  for k, v in pairs(extra or {}) do slot[k] = v end
  plan.slots[#plan.slots + 1] = slot
  return slot
end

-- The first start from `from` on (or, failing that, earlier) with room for `len` minutes, or nil.
function M.next_free(plan, day, from, len)
  for _, first in ipairs({ from, clock.PLAN_FROM }) do
    for start = first, clock.MIDNIGHT - len, clock.STEP do
      if M.check(plan, day, start, start + len, day) then return start end
    end
  end
  return nil
end

-- Fixed commitments are created only by the game when the profile is chosen.
function M.add_fixed(plan, key, day, start, finish, series)
  return new_slot(plan, key, day, start, finish, { fixed = true, series = series })
end

-- Why an assignment cannot be planned on `day` yet, or nil. Items saved
-- before hand-out days existed have none and are open from day 1.
function M.too_early(item, day)
  if item and (item.opens or 1) > 1 and type(day) == "number" and day < item.opens then
    return item.title .. " is handed out on day " .. item.opens .. "."
  end
  return nil
end

function M.add_slot(plan, key, day, start, finish, days)
  local item = M.find(plan, key)
  if not item then return nil, "Unknown activity." end
  if item.kind == "fixed" then return nil, "Fixed commitments cannot be added or moved." end
  local early = M.too_early(item, day)
  if early then return nil, early end
  local ok, reason = M.check(plan, day, start, finish, days)
  if not ok then return nil, reason end
  return new_slot(plan, key, day, start, finish)
end

-- Adds the same slot on several days, all or none.
function M.add_recurring(plan, key, day_list, start, finish, days)
  local item = M.find(plan, key)
  if not item or item.kind == "fixed" then return nil, "That cannot be repeated." end
  if #day_list == 0 then return nil, "Choose at least one day." end
  for _, day in ipairs(day_list) do
    local early = M.too_early(item, day)
    if early then return nil, early end
    local ok, reason = M.check(plan, day, start, finish, days)
    if not ok then return nil, "Day " .. day .. ": " .. reason end
  end
  local series = "r" .. plan.next_id
  local added = {}
  for _, day in ipairs(day_list) do added[#added + 1] = new_slot(plan, key, day, start, finish, { series = series }) end
  return added
end

function M.remove_slot(plan, id)
  for i, s in ipairs(plan.slots) do
    if s.id == id then
      if s.fixed then return nil, "A fixed commitment cannot be removed." end
      table.remove(plan.slots, i)
      return true
    end
  end
  return nil, "No such slot."
end

function M.remove_series(plan, series)
  local removed = 0
  for i = #plan.slots, 1, -1 do
    if plan.slots[i].series == series and not plan.slots[i].fixed then
      table.remove(plan.slots, i)
      removed = removed + 1
    end
  end
  return removed
end

function M.move_slot(plan, id, day, start, finish, days)
  local s = M.slot_by_id(plan, id)
  if not s then return nil, "No such slot." end
  if s.fixed then return nil, "A fixed commitment cannot be moved." end
  local early = M.too_early(M.find(plan, s.item), day)
  if early then return nil, early end
  local ok, reason = M.check(plan, day, start, finish, days, id)
  if not ok then return nil, reason end
  s.day, s.start, s.finish, s.series = day, start, finish, nil
  return true
end

function M.set_estimate(plan, key, minutes)
  local item = M.find(plan, key)
  if not item then return nil, "Unknown task." end
  if item.kind ~= "task" then return nil, "Only coursework has an estimate." end
  if type(minutes) ~= "number" or minutes ~= minutes then return nil, "That is not a valid estimate." end
  item.estimate = clamp(snap(minutes), item.steps and M.ESTIMATE_MIN * #item.steps or M.ESTIMATE_MIN, M.ESTIMATE_MAX)
  steps.rescale(item)
  return true
end

-- A guess for one step (story/steps.lua); the whole is their sum.
function M.set_step(plan, key, i, minutes)
  local item = M.find(plan, key)
  local s = item and item.steps and item.steps[i]
  if not s or type(minutes) ~= "number" or minutes ~= minutes then return nil, "That is not a valid estimate." end
  local others = item.estimate - s.estimate
  s.estimate = clamp(snap(minutes), M.ESTIMATE_MIN, M.ESTIMATE_MAX - others)
  item.estimate = others + s.estimate
  return true
end

function M.clear_flexible(plan)
  for i = #plan.slots, 1, -1 do
    if not plan.slots[i].fixed then table.remove(plan.slots, i) end
  end
end

-- Warnings shown before confirming. None blocks the plan: learning to plan
-- includes making a plan that turns out too tight. `capacity` is the usable
-- study minutes per day for this student, `reserve` the contingency that covers
-- ordinary overruns (story/evaluate.lua, the same figure the results use).
function M.warnings(plan, days, capacity, reserve)
  local out = {}
  local estimates = 0
  for _, item in ipairs(plan.items) do
    for _, w in ipairs(steps.warnings(plan, item)) do out[#out + 1] = w end -- seen first: they cost whole sessions
  end
  for _, item in ipairs(plan.items) do
    if item.kind == "task" then
      estimates = estimates + item.estimate
      if item.typical and item.estimate <= item.typical.lo then
        out[#out + 1] = item.title .. ": " .. clock.hm(item.estimate) .. (item.estimate < item.typical.lo and " is less than anybody has ever needed." or
          " is about the least it has ever taken.")
      end
      local sched = M.scheduled(plan, item.key)
      if sched <= 0 then
        out[#out + 1] = item.title .. " has no time scheduled."
      elseif sched < item.estimate then
        out[#out + 1] = item.title .. ": only " .. clock.hm(sched) .. " of " .. clock.hm(item.estimate) .. " estimated are scheduled."
      end
      local late
      for _, s in ipairs(plan.slots) do
        if s.item == item.key and s.day > item.due then late = true end
      end
      if late then out[#out + 1] = item.title .. ": time is scheduled after its deadline (day " .. item.due .. ")." end
    end
  end
  for day = 1, days do
    local load = M.day_load(plan, day)
    if load > capacity then
      out[#out + 1] = "Day " .. day .. ": " .. clock.hm(load) .. " of study planned, about " .. clock.hm(capacity) .. " is realistic."
    end
    for _, s in ipairs(M.slots_on(plan, day)) do
      if s.finish > clock.WIND_DOWN and not s.fixed then
        out[#out + 1] = "Day " .. day .. ": a slot runs past " .. clock.fmt(clock.WIND_DOWN) .. ", which means a late night."
        break
      end
    end
  end
  local buffer = M.total_of_kind(plan, "buffer")
  if buffer <= 0 then
    out[#out + 1] = "No contingency time is reserved. Estimates are often wrong and surprises happen."
  elseif buffer < (reserve and reserve * 0.85 or estimates * 0.06) then
    out[#out + 1] = "Contingency is only " .. clock.hm(buffer) .. (reserve and ("; about " .. clock.hm(math.ceil(reserve / 15) * 15) .. " covers ordinary overruns.") or
      ", under a tenth of your estimates.")
  end
  return out
end

-- A starting timetable: each task in blocks of up to 90 minutes, spread over
-- the days between being handed out and the day before it is due (always on
-- the lightest day that still has room, never crammed into the first), a short
-- contingency block right after the day's last study block, and free time in
-- the evening. The player can change all of it.
function M.autoplan(plan, days, capacity)
  M.clear_flexible(plan)
  local order = {}
  for _, item in ipairs(plan.items) do if item.kind == "task" then order[#order + 1] = item end end
  table.sort(order, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.key < b.key end)
  local starts = { 540, 780, 840, 1080, 480, 900, 1140, 1200 }
  -- work with a wait in it is laid out in two parts, each in the days it can be done
  local parts, meeting = {}, steps.meeting(plan)
  for _, item in ipairs(order) do
    local first, last, wait = item.opens or 1, math.max(1, math.min(days, item.due - 1)), nil
    local before = 0
    for _, s in ipairs(item.steps or {}) do if s.wait then wait = s.wait; break end before = before + s.estimate end
    if wait and wait ~= "meeting" then
      parts[#parts + 1] = { item = item, minutes = before, first = first, last = math.max(first, last - math.ceil((item.estimate - before) / 180)) }
      parts[#parts + 1] = { item = item, minutes = item.estimate - before, last = last, after = parts[#parts] }
    elseif wait and meeting then
      parts[#parts + 1] = { item = item, minutes = before, first = first, last = math.max(first, meeting.day - 1) }
      parts[#parts + 1] = { item = item, minutes = item.estimate - before, first = math.min(last, meeting.day + 1), last = last }
    else parts[#parts + 1] = { item = item, minutes = item.estimate, first = first, last = last } end
  end
  for _, part in ipairs(parts) do
    local item, remaining, last = part.item, part.minutes, part.last
    local first = part.first or math.min(last, (part.after.placed or last - 1) + 1)
    while remaining > 0 do
      local block = math.min(90, remaining)
      local best, best_load, best_start
      for day = math.min(first, last), last do
        local load = M.day_load(plan, day)
        if load + block <= capacity and (not best or load < best_load) then
          for _, start in ipairs(starts) do
            if M.check(plan, day, start, start + block, days) then
              best, best_load, best_start = day, load, start
              break
            end
          end
        end
      end
      if not best then break end
      new_slot(plan, item.key, best, best_start, best_start + block)
      part.placed = math.max(part.placed or 0, best)
      remaining = remaining - block
    end
  end
  local final = {}
  for day = 1, days do
    for _, s in ipairs(M.slots_on(plan, day)) do
      local item = M.find(plan, s.item)
      if item and item.kind == "task" then final[s.item] = s.id end
    end
  end
  if meeting then -- having the own part ready matters as much as the deadline
    for day = 1, meeting.day do
      for _, s in ipairs(M.slots_on(plan, day)) do
        if s.item == "group" and (day < meeting.day or s.start < meeting.start) then final.meeting = s.id end
      end
    end
  end
  for day = 1, days do
    -- contingency follows the last session of each task, where an overrun shows
    for _, s in ipairs(M.slots_on(plan, day)) do
      if (final[s.item] == s.id or final.meeting == s.id) and M.check(plan, day, s.finish, s.finish + 30, days) then
        new_slot(plan, "buffer", day, s.finish, s.finish + 30)
      end
    end
    if M.check(plan, day, 1170, 1260, days) then new_slot(plan, "free", day, 1170, 1260) end
  end
  return true
end

---------------------------------------------------------------------------
-- Baseline
---------------------------------------------------------------------------
-- Joins values as text. tostring gives numbers the same text table.concat
-- would, and turns anything a damaged save put there into text that cannot
-- match the checksum, instead of an error.
local function join(values, sep)
  for i = 1, #values do values[i] = tostring(values[i]) end
  return table.concat(values, sep)
end

local function canonical(plan)
  local parts = {}
  for _, item in ipairs(plan.items) do
    local fields = { item.key, item.kind, item.estimate or 0, item.due or 0, item.important and 1 or 0 }
    -- only when present, so timetables locked before hand-out days still match
    if item.opens then fields[#fields + 1] = item.opens end
    for _, s in ipairs(type(item.steps) == "table" and item.steps or {}) do fields[#fields + 1] = type(s) == "table" and s.estimate or "?" end
    parts[#parts + 1] = join(fields, ",")
  end
  local slots = {}
  for _, s in ipairs(plan.slots) do slots[#slots + 1] = s end
  table.sort(slots, function(a, b) if a.day ~= b.day then return a.day < b.day end return a.start < b.start end)
  for _, s in ipairs(slots) do
    parts[#parts + 1] = join({ s.day, s.start, s.finish, s.item, s.fixed and 1 or 0 }, ":")
  end
  return table.concat(parts, ";")
end

function M.checksum(plan)
  local text = canonical(plan)
  local h = 5381
  for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
  return h
end

function M.freeze(draft)
  local baseline = copy(draft)
  baseline.checksum = M.checksum(baseline)
  return baseline
end

function M.verify(baseline)
  if type(baseline) ~= "table" or type(baseline.items) ~= "table" or type(baseline.slots) ~= "table"
    or type(baseline.checksum) ~= "number" then
    return false
  end
  for _, s in ipairs(baseline.slots) do
    if type(s) ~= "table" or type(s.day) ~= "number" or type(s.start) ~= "number" or type(s.finish) ~= "number"
      or type(s.item) ~= "string" then
      return false
    end
  end
  for _, item in ipairs(baseline.items) do
    if type(item) ~= "table" or type(item.key) ~= "string" or type(item.kind) ~= "string" then return false end
  end
  return M.checksum(baseline) == baseline.checksum
end

return M
