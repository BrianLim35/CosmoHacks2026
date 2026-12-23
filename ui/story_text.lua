-- Plain-language descriptions of what just happened in the fictional semester
-- (pure text, no engine calls). Used by the Activities panel and toasts.
local clock = require "story.clock"
local sim = require "story.sim"

local M = {}

local function task_title(state, key)
  local t = key and sim.find_task(state, key)
  return t and t.title or "the activity"
end

-- One or two sentences about the last action, from state.last.
function M.describe_last(state)
  local l = state.last
  if not l then return nil end
  local span = l.from and l.to and (clock.fmt(l.from) .. "-" .. clock.fmt(l.to)) or ""
  local active = (l.active or 0) > 0 and (" " .. clock.hm(l.active) .. " of active work.") or ""
  local r = l.reason
  if r == "complete" then
    return span .. ": finished " .. task_title(state, l.key) .. "." .. active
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
    return span .. ": something came up." .. active
  elseif r == "event_done" then
    local spent = (l.to or 0) - (l.from or 0)
    return (l.outcome or "Dealt with it.") .. (spent > 0 and (" (" .. clock.hm(spent) .. ", now " .. clock.fmt(l.to) .. ".)")
      or "")
  elseif r == "midnight" then
    return span .. ": it is midnight. Time to sleep." .. active
  elseif r == "next_block" then
    return "Skipped ahead to " .. clock.fmt(l.to) .. "."
  elseif r == "done" then
    return span .. ": done."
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

return M
