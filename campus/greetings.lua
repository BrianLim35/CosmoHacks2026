-- What a resident says when the student visits: it follows from what has
-- happened this semester, so the campus reacts to the player. Pure text;
-- nothing here changes the game. Falls back to the fixed greeting.
local moments = require "story.moments"

local M = {}

local function chose(story, id, option)
  for _, e in ipairs(story.exec.events) do if e.id == id and e.option == option then return true end end
  return false
end

local function lower(title) return title:sub(1, 1):lower() .. title:sub(2) end

-- The unfinished work at a place that is due soonest, once handed out.
local function due_here(story, place)
  local best
  for _, t in ipairs(story.tasks) do
    if t.place == place and t.status ~= "done" and story.day >= (t.opens or 1) and (not best or t.due < best.due) then best = t end
  end
  return best
end

local function all_done(story)
  for _, t in ipairs(story.tasks) do if t.status ~= "done" then return false end end
  return #story.tasks > 0
end

local function when(story, day)
  local left = day - story.day
  if left < 0 then return "was due on day " .. day end
  return left == 0 and "is due today" or (left == 1 and "is due tomorrow" or "is due on day " .. day)
end

local LINES = {
  home = function(s)
    if s.stress > 6.5 then return "You look worn out. Sit down, I'm making tea." end
    if s.stats.late_nights > 0 and s.exec.settled[s.day - 1] and s.wake_delay > 0 then return "I heard you come in late. Go easy today." end
    if moments.count(s, "cook") > 0 then return "I bought more rice. Just saying." end
    if all_done(s) then return "All handed in? Then you have no excuse to skip dinner." end
  end,
  library = function(s)
    local t = due_here(s, "library")
    if t and t.due - s.day <= 2 then return "The " .. lower(t.title) .. " " .. when(s, t.due) .. ". The window desk is free." end
    if moments.count(s, "feedback") > 0 then return "How did that draft turn out? You had the bones of it." end
    if t and t.done == 0 then return "Starting the " .. lower(t.title) .. "? The first hour is the hardest." end
  end,
  lecture = function(s)
    local t = due_here(s, "lecture")
    if t then return "The " .. lower(t.title) .. " " .. when(s, t.due) .. ". Stuck on one question? Start with the next." end
    if chose(s, "speaker", "go") then return "You asked a good question the other night." end
    if all_done(s) then return "Everything is in. That is rarer than you think." end
  end,
  student = function(s)
    if moments.count(s, "society") > 1 then return "There you are. We kept your seat." end
    if chose(s, "teammate", "help") then return "Chris told me you helped. That was kind." end
    if chose(s, "hackathon", "accept") then return "Team's glad you joined. No sleep till demo. Joking. Mostly." end
    local t = due_here(s, "student")
    if t then return "How is the " .. lower(t.title) .. "? It " .. when(s, t.due) .. "." end
  end,
  career = function(s)
    if chose(s, "interview", "accept") then return "You got the call. Breathe, then talk about one real thing you did." end
    if moments.count(s, "mock") > 0 then return "You are ready for the real thing now." end
    if moments.count(s, "cv") > 0 then return "Good CV. Next step: say it out loud. Practice interview?" end
  end,
  work = function(s)
    if chose(s, "extra_shift", "accept") then return "Thanks for covering that shift. I owe you a coffee." end
    if s.profile.job == "none" then return "Not here for a job? The coffee is still good." end
    if moments.count(s, "coffee") > 0 then return "The usual?" end
  end,
  rec = function(s)
    if chose(s, "ankle", "rest") or chose(s, "ankle", "extension") then return "How is the ankle? Gentle today, please." end
    if moments.count(s, "match") > 0 then return "You played well. Loudly, but well." end
    if s.stress > 6.5 then return "An hour here will do more than an hour there. Trust me." end
  end,
}

function M.line(place, story)
  local fixed = place.npc and place.npc.greeting
  if not story or story.phase ~= "locked" then return fixed end
  local f = LINES[place.id]
  return f and f(story) or fixed
end

return M
