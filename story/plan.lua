-- The fictional student's semester plan: an editable draft before the semester
-- starts, and an immutable baseline once the player confirms it.
--
-- The baseline is a deep copy of the confirmed draft plus a checksum. Nothing
-- in the game edits it; the checksum lets a saved game prove that it has not
-- been altered, so saving and loading can never quietly unlock the timetable.
-- What actually happens during the semester is recorded separately (state.exec
-- in story/sim.lua).
--
-- The draft holds, for every piece of work, the player's own ESTIMATE and the
-- hours they allocate on each day, plus contingency (buffer) hours and reserved
-- free hours per day.
local M = {}

M.ALLOC_MAX = 6      -- most hours one item can take in one day
M.ALLOC_STEP = 0.5
M.ESTIMATE_MIN, M.ESTIMATE_MAX = 0.5, 20

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function round_half(v) return math.floor(v * 2 + 0.5) / 2 end

-- Items of the draft are ordered; fixed commitments (job shifts) cannot be
-- re-estimated or moved: they are someone else's schedule.
function M.new_draft(items)
  local draft = { items = {}, buffer = {}, free = {} }
  for _, item in ipairs(items) do
    draft.items[#draft.items + 1] = {
      key = item.key, title = item.title, place = item.place, estimate = item.estimate, due = item.due,
      important = item.important == true, fixed_day = item.fixed_day, alloc = item.alloc or {},
      typical = item.typical, -- {lo, hi} hint shown while estimating
    }
  end
  return draft
end

function M.find(draft, key)
  for _, item in ipairs(draft.items) do
    if item.key == key then return item end
  end
  return nil
end

function M.allocated(item)
  local total = 0
  for _, h in pairs(item.alloc) do total = total + h end
  return total
end

-- Hours committed on a day across every item, buffer and free time.
function M.day_total(draft, day)
  local total = (draft.buffer[day] or 0) + (draft.free[day] or 0)
  for _, item in ipairs(draft.items) do total = total + (item.alloc[day] or 0) end
  return total
end

function M.set_estimate(draft, key, hours)
  local item = M.find(draft, key)
  if not item then return nil, "Unknown task." end
  if item.fixed_day then return nil, "A fixed commitment cannot be re-estimated." end
  item.estimate = clamp(round_half(hours), M.ESTIMATE_MIN, M.ESTIMATE_MAX)
  return true
end

function M.set_alloc(draft, key, day, hours, days)
  local item = M.find(draft, key)
  if not item then return nil, "Unknown task." end
  if item.fixed_day then return nil, "A fixed commitment cannot be moved." end
  if day < 1 or day > days then return nil, "That day is outside the semester." end
  hours = clamp(round_half(hours), 0, M.ALLOC_MAX)
  item.alloc[day] = hours > 0 and hours or nil
  return true
end

function M.set_buffer(draft, day, hours, days)
  if day < 1 or day > days then return nil, "That day is outside the semester." end
  hours = clamp(round_half(hours), 0, M.ALLOC_MAX)
  draft.buffer[day] = hours > 0 and hours or nil
  return true
end

function M.set_free(draft, day, hours, days)
  if day < 1 or day > days then return nil, "That day is outside the semester." end
  hours = clamp(round_half(hours), 0, M.ALLOC_MAX)
  draft.free[day] = hours > 0 and hours or nil
  return true
end

-- Spreads an item's estimate over the days before its due date, filling the
-- earliest days that still have room under `capacity` hours.
function M.autospread(draft, key, capacity, days)
  local item = M.find(draft, key)
  if not item then return nil, "Unknown task." end
  if item.fixed_day then return nil, "A fixed commitment cannot be moved." end
  item.alloc = {}
  local remaining = item.estimate
  local last = math.max(1, math.min(days, item.due - 1))
  -- one pass of 1 h blocks per day, then another, so work spreads out
  for _ = 1, M.ALLOC_MAX * 2 do
    for day = 1, last do
      if remaining <= 0 then break end
      local room = capacity - M.day_total(draft, day)
      local step = math.min(1, remaining, room)
      if step >= M.ALLOC_STEP then
        step = round_half(step)
        item.alloc[day] = (item.alloc[day] or 0) + step
        remaining = remaining - step
      end
    end
    if remaining <= 0 then break end
  end
  return true
end

-- Gentle warnings shown before confirmation. None of them blocks the plan:
-- learning to plan includes making a plan that turns out too tight.
function M.warnings(draft, capacity, days)
  local out = {}
  for _, item in ipairs(draft.items) do
    if not item.fixed_day then
      local allocated = M.allocated(item)
      if allocated < item.estimate - 1e-9 then
        out[#out + 1] = item.title .. ": only " .. allocated .. " of " .. item.estimate .. " h estimated are scheduled."
      end
      for day, h in pairs(item.alloc) do
        if day >= item.due and h > 0 and day > item.due then
          out[#out + 1] = item.title .. ": time is scheduled after its deadline (day " .. item.due .. ")."
          break
        end
      end
    end
  end
  for day = 1, days do
    local total = M.day_total(draft, day)
    if total > capacity + 1e-9 then
      out[#out + 1] = "Day " .. day .. ": " .. total .. " h planned but only about " .. capacity .. " h are usable."
    end
  end
  local buffer = 0
  for _, h in pairs(draft.buffer) do buffer = buffer + h end
  if buffer <= 0 then out[#out + 1] = "No contingency time is reserved. Estimates are often wrong and surprises happen." end
  return out
end

---------------------------------------------------------------------------
-- Baseline
---------------------------------------------------------------------------
local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copy(v) end
  return out
end
M.copy = copy

local function sorted_days(map)
  local days = {}
  for day in pairs(map) do days[#days + 1] = day end
  table.sort(days)
  return days
end

-- A canonical text of the plan, so the same plan always gives the same checksum.
local function canonical(plan)
  local parts = {}
  for _, item in ipairs(plan.items) do
    parts[#parts + 1] = table.concat({ item.key, item.estimate, item.due, item.important and 1 or 0, item.fixed_day or 0 }, ",")
    for _, day in ipairs(sorted_days(item.alloc)) do parts[#parts + 1] = day .. "=" .. item.alloc[day] end
  end
  for _, name in ipairs({ "buffer", "free" }) do
    parts[#parts + 1] = name
    for _, day in ipairs(sorted_days(plan[name])) do parts[#parts + 1] = day .. "=" .. plan[name][day] end
  end
  return table.concat(parts, ";")
end

function M.checksum(plan)
  local text = canonical(plan)
  local h = 5381
  for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
  return h
end

-- The immutable baseline: a copy of the confirmed draft with its checksum.
function M.freeze(draft)
  local baseline = copy(draft)
  baseline.checksum = M.checksum(baseline)
  return baseline
end

function M.verify(baseline)
  if type(baseline) ~= "table" or type(baseline.items) ~= "table" or type(baseline.buffer) ~= "table"
    or type(baseline.free) ~= "table" or type(baseline.checksum) ~= "number" then
    return false
  end
  return M.checksum(baseline) == baseline.checksum
end

function M.planned_on(baseline, key, day)
  local item = M.find(baseline, key)
  return item and item.alloc[day] or 0
end

function M.total_buffer(baseline)
  local total = 0
  for _, h in pairs(baseline.buffer) do total = total + h end
  return total
end

return M
