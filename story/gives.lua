-- "What gives?": when a piece of work no longer fits the time booked for it,
-- the player chooses what gives way. Booked time can move to the work that
-- needs it, but the locked timetable is never edited: the review still shows
-- what was planned, and every cut costs points under Work completed. Pure Lua.
local clock = require "story.clock"
local timetable = require "story.timetable"

local M = {}

M.ON = true
M.SHORT = 60        -- minutes missing before it is worth asking
M.WITHIN = 3        -- and only this close to the deadline
M.MOST = 3          -- questions in one semester
M.EXTRA_DAYS = 2    -- an extension
M.LEAN = 0.25       -- share of the work left that a leaner version saves
M.LEAN_CREDIT, M.EXTENDED_CREDIT = 0.7, 0.85

local function quarter(v) return math.floor(v / 15 + 0.5) * 15 end

-- Which task a booked slot is for now.
function M.item(state, slot)
  local swaps = state.exec and state.exec.swaps
  return swaps and swaps[slot.id] or slot.item
end

-- What a booked slot's task is, including work that turned up after the lock
-- and has since been given a slot.
function M.plan_item(state, slot)
  local key = M.item(state, slot)
  local found = timetable.find(state.baseline, key)
  if found then return found end
  for _, t in ipairs(state.tasks) do
    if t.key == key then return { key = key, kind = "task", title = t.title, place = t.place } end
  end
end

-- Finished or given up: no more time is wanted for it.
function M.closed(t) return t.status == "done" or t.status == "dropped" end

-- What a finished task counts for.
function M.credit(t)
  return (t.lean and M.LEAN_CREDIT or 1) * (t.extended and M.EXTENDED_CREDIT or 1)
end

local function find(state, key)
  for _, t in ipairs(state.tasks) do if t.key == key then return t end end
end

local function left(t) return math.max(0, t.estimate - t.done) end

-- Booked slots for a task from now until the end of day `last`, earliest first.
local function ahead(state, key, last)
  local out = {}
  for _, s in ipairs(state.baseline.slots) do
    if not s.fixed and M.item(state, s) == key and s.day <= last
      and (s.day > state.day or (s.day == state.day and s.start >= state.minute)) then out[#out + 1] = s end
  end
  table.sort(out, function(a, b) if a.day ~= b.day then return a.day < b.day end return a.start < b.start end)
  return out
end

local function minutes(slots)
  local n = 0
  for _, s in ipairs(slots) do n = n + s.finish - s.start end
  return n
end

-- How much of a task's work the booked time does not cover, by the player's guess.
function M.missing(state, t) return left(t) - minutes(ahead(state, t.key, t.due)) end

-- Work the player booked or began: a question about work that piled up.
local function started(state, t)
  if t.done > 0 then return true end
  for _, s in ipairs(state.baseline.slots) do if s.item == t.key then return true end end
  return false
end

-- The most urgent task that no longer fits and has not been asked about.
function M.pick(state)
  if not M.ON or state.practice or state.phase ~= "locked" then return nil end
  local asked, n = state.exec.asked or {}, 0
  for _ in pairs(asked) do n = n + 1 end
  if n >= M.MOST then return nil end
  local best
  for _, t in ipairs(state.tasks) do
    if t.status == "open" and not asked[t.key] and state.day >= (t.opens or 1) and t.due >= state.day
      and t.due - state.day <= M.WITHIN and started(state, t) and M.missing(state, t) >= M.SHORT
      and (not best or t.due < best.due or (t.due == best.due and t.id < best.id)) then best = t end
  end
  return best
end

-- Another task whose booked time could be handed over before `task` is due:
-- one that counts once before one that counts double, then the latest due.
local function donor(state, task)
  local best, slots
  for _, t in ipairs(state.tasks) do
    if t.key ~= task.key and t.status == "open" and left(t) > 0 then
      local list = ahead(state, t.key, task.due)
      if #list > 0 and (not best or (best.important and not t.important)
        or (not best.important == not t.important and t.due > best.due)) then best, slots = t, list end
    end
  end
  return best, slots
end

-- The slots a cut-back donor gives up: its last ones, up to a third of the
-- work it has left.
local function trimmed(t, slots)
  local out, n = {}, 0
  for i = #slots, 1, -1 do
    local len = slots[i].finish - slots[i].start
    if n + len <= left(t) / 3 + 15 then out[#out + 1], n = slots[i], n + len end
  end
  return out, n
end

local function double(t) return t.important and " (counts double)" or "" end

-- { key, title, text, options = { { id, label, consequence, disabled } } }
function M.info(state, key)
  local t = find(state, key)
  if not t then return nil end
  local booked = minutes(ahead(state, key, t.due))
  local when = t.due == state.day and "today" or (t.due == state.day + 1 and "tomorrow" or ("on day " .. t.due))
  local out = { key = key, options = {}, title = "What gives?",
    text = t.title .. double(t) .. " is due " .. when .. ". By your guess it needs " .. clock.hm(left(t)) ..
      " more, and " .. (booked > 0 and ("only " .. clock.hm(booked) .. " is booked.") or "no time is booked.") ..
      " Something has to give." }
  local function option(id, label, consequence, disabled)
    out.options[#out.options + 1] = { id = id, label = label, consequence = consequence, disabled = disabled }
  end
  local other, slots = donor(state, t)
  if other then
    local part, moved = trimmed(other, slots)
    if moved > 0 then
      option("trim", "Cut back " .. other.title .. double(other), "Move " .. clock.hm(moved) .. " of its time here. It then counts " ..
        math.floor(M.LEAN_CREDIT * 100) .. "%.")
    end
    option("drop", "Drop " .. other.title .. double(other), "Move " .. clock.hm(minutes(slots)) .. " of its time here. It scores nothing.")
  end
  local save = quarter(left(t) * M.LEAN)
  if save > 0 and not t.lean then
    option("lean", t.exam and "Revise only the main topics" or ("Hand in a leaner " .. t.title), "About " .. clock.hm(save) .. " less to do. It then counts " ..
      math.floor(M.LEAN_CREDIT * 100) .. "%.")
  end
  local used = state.exec.extension
  option("extend", "Ask for " .. M.EXTRA_DAYS .. " more days", "Once a semester. It then counts " .. math.floor(M.EXTENDED_CREDIT * 100) .. "%.",
    t.exam and "An exam date does not move." or used and "You have already had an extension this semester." or (t.due >= state.days and "The semester ends first.") or nil)
  option("keep", "Keep everything", "No points are given up. Find the time yourself.")
  return out
end

local function cut(t, by)
  local need = math.max(math.min(t.need, t.done + clock.STEP), t.need - by)
  t.cut = (t.cut or 0) + t.need - need
  t.need = need
  t.estimate = math.max(t.done, t.estimate - by)
  t.lean = true
end

-- Carries out one choice. Returns what to tell the player, or nil and why not.
function M.apply(state, key, id)
  local info = M.info(state, key)
  if not info then return nil, "Nothing to decide." end
  local chosen
  for _, o in ipairs(info.options) do if o.id == id then chosen = o end end
  if not chosen then return nil, "Unknown choice." end
  if chosen.disabled then return nil, chosen.disabled end
  local t = find(state, key)
  local record = { day = state.day, choice = id, key = key, title = t.title }
  state.exec.asked = state.exec.asked or {}
  state.exec.asked[key] = true
  local said
  if id == "drop" or id == "trim" then
    local other, slots = donor(state, t)
    record.donor, record.donor_title = other.key, other.title
    record.booked = minutes(ahead(state, other.key, state.days))
    if id == "trim" then
      local part, moved = trimmed(other, slots)
      slots = part
      cut(other, moved)
    else
      other.status, other.finished_day, other.finished_minute = "dropped", state.day, state.minute
    end
    record.moved = minutes(slots)
    state.exec.swaps = state.exec.swaps or {}
    for _, s in ipairs(slots) do state.exec.swaps[s.id] = key end
    said = (id == "drop" and ("You dropped " .. other.title) or ("You cut back " .. other.title)) .. ": " ..
      clock.hm(record.moved) .. " now goes to " .. t.title .. "."
  elseif id == "lean" then
    local save = quarter(left(t) * M.LEAN)
    record.saved = save
    cut(t, save)
    said = "You will hand in a leaner " .. t.title .. "."
  elseif id == "extend" then
    record.was = t.due
    t.due, t.extended = math.min(state.days, t.due + M.EXTRA_DAYS), true
    state.exec.extension = true
    said = t.title .. " is now due on day " .. t.due .. "."
  else
    said = "You kept everything. " .. t.title .. " still needs time you have not booked."
  end
  if id ~= "keep" then
    state.exec.gave = state.exec.gave or {}
    state.exec.gave[#state.exec.gave + 1] = record
  end
  return said
end

return M
