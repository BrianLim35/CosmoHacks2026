-- Plain-language descriptions of what just happened in the fictional semester
-- (pure text, no engine calls). Used by the Activities panel and toasts.
local clock = require "story.clock"
local sim = require "story.sim"
local moments = require "story.moments"
local steps = require "story.steps"

local M = {}

local function task_title(state, key)
  local t = key and sim.find_task(state, key)
  return t and t.title or "the activity"
end

-- What finishing a task says about the estimate and the deadline: the moment
-- the hidden effort becomes visible is the moment to learn from it.
local function finished_text(state, key)
  local t = key and sim.find_task(state, key)
  if not t then return "finished the activity." end
  local extra = t.unprepared or 0
  local diff = t.done - extra - t.estimate
  local verdict
  if math.abs(diff) < 15 then verdict = t.unplanned and "as long as expected" or "right on your estimate"
  elseif diff > 0 then verdict = clock.hm(diff) .. " more than " .. (t.unplanned and "expected" or "you estimated")
  else verdict = clock.hm(-diff) .. " less than " .. (t.unplanned and "expected" or "you estimated") end
  local due = require("story.compare").on_time(t) and "on time" or "late"
  return "finished " .. t.title .. " (" .. due .. "): " .. clock.hm(t.done) .. " in all" .. (extra > 0 and (", " .. clock.hm(extra) .. " of it for the meeting you were not ready for") or "") .. ((t.helped or 0) > 0 and ", with help," or ",") .. " " .. verdict .. "."
end

local describe

-- A finished step of a big assignment, against the player's guess for it: the
-- first sign of how the whole guess is doing.
local function step_text(state, key, i)
  local t = sim.find_task(state, key)
  local s = t and t.steps and t.steps[i]
  if not s or not s.took or t.status == "done" then return nil end
  local diff = s.took - s.estimate
  return s.title .. " of the " .. t.title:sub(1, 1):lower() .. t.title:sub(2) .. " done: " .. clock.hm(s.took) ..
    (math.abs(diff) < 15 and ", as you guessed." or (", " .. clock.hm(math.abs(diff)) .. (diff > 0 and " more" or " less") .. " than you guessed."))
end

-- One or two sentences about the last action, from state.last.
function M.describe_last(state)
  local l = state.last
  if not l then return nil end
  local text = describe(state, l)
  local f = l.follow
  if f and #f.steps > 0 and l.to then
    local done = #f.steps > 3 and (table.concat(f.steps, ", ", 1, 3) .. " and " .. (#f.steps - 3) .. " more") or
      table.concat(f.steps, ", ")
    -- a task finished along the way keeps its moment of feedback
    local news = {}
    for _, key in ipairs(f.finished or {}) do
      if not (l.reason == "complete" and l.key == key) then
        local t = finished_text(state, key)
        news[#news + 1] = t:sub(1, 1):upper() .. t:sub(2)
      end
    end
    for _, n in ipairs(f.news or {}) do
      if not (l.key == n.key and l.steps) then news[#news + 1] = step_text(state, n.key, n.step) end
    end
    -- several quiet days at once read as days, not as a span of one clock
    local span = (f.from_day and f.from_day < state.day) and ("from day " .. f.from_day .. " to day " .. state.day) or
      (f.from == l.to and "at " .. clock.fmt(l.to) or clock.fmt(f.from) .. "-" .. clock.fmt(l.to))
    return "Followed the plan " .. span .. " (" .. done .. "). " ..
      (#news > 0 and (table.concat(news, " ") .. " ") or "") .. (text or "")
  end
  return text
end

-- When the week made an answer clearly wise or clearly costly, say why once.
local function verdict(state)
  local e = state.exec.events[#state.exec.events]
  if not e or not e.why then return "" end
  if e.q < 0.5 then
    return e.why == "tight" and " It cost more time than you had to spare." or (e.why == "worn" and " You were worn out already." or "")
  end
  if e.q >= 0.9 and e.why == "tight" then return " With so little time to spare, a sensible answer." end
  return ""
end

describe = function(state, l)
  local text = M.describe_action(state, l)
  local said = l.steps and step_text(state, l.key, l.steps[#l.steps])
  if l.reason == "step" then
    local t = sim.find_task(state, l.key)
    return (said or "") .. " " .. (t and steps.waiting(state, t) or "the rest has to wait"):gsub("^%l", string.upper) .. "."
  end
  return said and ((text or "") .. " " .. said) or text
end

function M.describe_action(state, l)
  local span = l.from and l.to and (l.from == l.to and clock.fmt(l.to) or clock.fmt(l.from) .. "-" .. clock.fmt(l.to)) or ""
  local active = (l.active or 0) > 0 and (" " .. clock.hm(l.active) .. " of active work.") or ""
  if (l.tired or 0) >= 5 then
    active = " " .. clock.hm(l.active) .. " at the desk, but tired: it moved the work on by " .. clock.hm(math.floor(l.active - l.tired + 0.5)) .. "."
  end
  local r = l.reason
  if r == "complete" then
    return span .. ": " .. finished_text(state, l.key)
  elseif r == "scheduled_end" and l.type == "fixed" then
    return l.outcome or (span .. ": you were there.")
  elseif r == "scheduled_end" then
    return span .. ": reached the end of the planned time." .. active
  elseif r == "session_end" then
    return span .. ": planned session over. " .. task_title(state, l.key) .. " has more sessions planned." .. active
  elseif r == "commitment" then
    local b = l.block
    return span .. ": stopped for " .. (b and b.title or "a commitment") .. "." .. active
  elseif r == "decision" then
    return span .. ": a decision is needed before any more time is spent." .. active
  elseif r == "event" then
    return (l.outcome and (l.outcome .. " Then something came up.") or (span .. ": something came up.")) .. active
  elseif r == "event_done" then
    local spent = (l.to or 0) - (l.from or 0)
    return (l.outcome or "Dealt with it.") .. verdict(state) .. (spent > 0 and (" (" .. clock.hm(spent) .. ", now " .. clock.fmt(l.to) .. ".)")
      or "")
  elseif r == "midnight" then
    return span .. ": it is midnight. Time to sleep." .. active
  elseif r == "behind" then
    local t = sim.find_task(state, l.key)
    if not t then return nil end
    local left = t.estimate - t.done
    return t.title .. (t.due == state.day and " is due today" or " is due on day " .. t.due) .. " and is not finished" ..
      (left > 0 and (": " .. clock.hm(left) .. " to go by your estimate") or ", past your estimate") ..
      ". Work on it now, or press Follow again to leave it."
  elseif r == "offer" then
    local m = moments.get(l.moment)
    if not m then return nil end
    return "Free until " .. clock.fmt(sim.free_until(state)) .. ". Open now: " .. m.label .. ", which counts towards what " .. state.profile.name .. " hopes for."
  elseif r == "next_block" then
    return "Skipped ahead to " .. clock.fmt(l.to) .. "."
  elseif r == "done" then
    return l.outcome and (l.outcome .. " (Now " .. clock.fmt(l.to) .. ".)") or (span .. ": done.")
  elseif r == "stopped" then
    return "You stopped at " .. clock.fmt(l.to or state.minute) .. "."
  elseif r == "new_day" then
    local notes = l.notes and #l.notes > 0 and (" " .. table.concat(l.notes, ". ") .. ".") or ""
    return "A new day begins." .. notes
  elseif r == "semester_over" then
    return "The semester is over."
  end
  return nil
end

-- "in 1 h 20 min" / "now"
function M.until_text(minutes)
  if minutes <= 0 then return "now" end
  return "in " .. clock.hm(minutes)
end

-- One line about an open task for choosing between several: how urgent it is,
-- what is left by the player's own guess and what the
-- timetable still holds for it. The second result is true when that is short.
function M.outlook(story, t)
  local o = sim.outlook(story, t)
  local when = t.status == "overdue" and "overdue" or (o.days <= 0 and "due today") or (o.days == 1 and "due tomorrow") or ("due day " .. t.due)
  local text = when
  if o.past then text = text .. ". Past your guess" else text = text .. ". " .. clock.hm(o.left) .. " to go" end
  text = text .. (o.booked > 0 and (", " .. clock.hm(o.booked) .. " booked") or ", none booked")
  return text, t.status == "overdue" or o.past or o.booked + 30 <= o.left
end

return M
