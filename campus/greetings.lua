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
    if t.place == place and t.status ~= "done" and t.status ~= "dropped" and story.day >= (t.opens or 1) and (not best or t.due < best.due) then best = t end
  end
  return best
end

local function all_done(story)
  for _, t in ipairs(story.tasks) do if t.status ~= "done" and t.status ~= "dropped" then return false end end
  return #story.tasks > 0
end

local function when(story, day)
  local left = day - story.day
  if left < 0 then return "was due on day " .. day end
  return left == 0 and "is due today" or (left == 1 and "is due tomorrow" or "is due on day " .. day)
end

-- Answered within the last two days.
local function lately(story, id, option)
  for _, e in ipairs(story.exec.events) do
    if e.id == id and e.option == option and story.day - e.day <= 2 then return true end
  end
  return false
end

-- Booked study still ahead against what a piece of work was guessed to need.
local function short_of_time(story, t)
  local ahead = 0
  for _, s in ipairs(story.baseline and story.baseline.slots or {}) do
    if s.item == t.key and (s.day > story.day or (s.day == story.day and s.start >= story.minute)) then ahead = ahead + s.finish - s.start end
  end
  return t.estimate - t.done - ahead > 0
end

-- Each place has lines that matter now (`first`), and others that are true at
-- the moment and take turns, so that nobody says the same thing all week.
local LINES = {
  home = function(s, first, turn)
    if s.stress > 6.5 then first("You look worn out. Sit down, I'm making tea.") end
    if s.stats.late_nights > 0 and s.exec.settled[s.day - 1] and s.wake_delay > 0 then first("I heard you come in late. Go easy today.") end
    if moments.count(s, "cook") > 0 then turn("I bought more rice. Just saying.") end
    if all_done(s) then turn("All handed in? Then you have no excuse to skip dinner.") end
    if s.minute < 600 then turn("You are up before the kettle. What is first today?") end
    if s.minute >= 1200 then turn("Leave tomorrow for tomorrow. It is in the timetable, isn't it?") end
    turn("My plan was perfect until Tuesday. How is yours holding up?")
  end,
  library = function(s, first, turn)
    local t = due_here(s, "library")
    if t and t.due - s.day <= 2 then first("The " .. lower(t.title) .. " " .. when(s, t.due) .. ". The window desk is free.") end
    if t and t.done > 0 and short_of_time(s, t) then turn("You are further into the " .. lower(t.title) .. " than your plan allowed for. Where will the rest go?") end
    if moments.count(s, "feedback") > 0 then turn("How did that draft turn out? You had the bones of it.") end
    if t and t.done == 0 then turn("Starting the " .. lower(t.title) .. "? The first hour is the hardest.") end
    turn("An hour here at nine is worth two at midnight. I see both kinds.")
  end,
  lecture = function(s, first, turn)
    local t = due_here(s, "lecture")
    if t and t.due - s.day <= 2 then first("The " .. lower(t.title) .. " " .. when(s, t.due) .. ". Stuck on one question? Start with the next.") end
    if chose(s, "speaker", "go") then turn("You asked a good question the other night.") end
    if all_done(s) then turn("Everything is in. That is rarer than you think.") end
    if t then turn("The " .. lower(t.title) .. " " .. when(s, t.due) .. ". Early questions get longer answers.") end
    turn("Everybody guesses too low the first time. The good ones write down by how much.")
  end,
  student = function(s, first, turn)
    if lately(s, "teammate", "help") then first("Chris told me you helped. That was kind.") end
    local t = due_here(s, "student")
    if t and t.due - s.day <= 2 then first("How is the " .. lower(t.title) .. "? It " .. when(s, t.due) .. ".") end
    if moments.count(s, "society") > 1 then turn("There you are. We kept your seat.") end
    if chose(s, "hackathon", "accept") then turn("Team's glad you joined. No sleep till demo. Joking. Mostly.") end
    if t then turn("How is the " .. lower(t.title) .. "? It " .. when(s, t.due) .. ".") end
    turn("Board games are on Tuesdays, Thursdays and Saturdays. Same table, same arguments.")
  end,
  career = function(s, first, turn)
    if chose(s, "interview", "accept") then first("You got the call. Breathe, then talk about one real thing you did.") end
    if moments.count(s, "mock") > 0 then turn("You are ready for the real thing now.")
    elseif moments.count(s, "cv") > 0 then turn("Good CV. Next step: say it out loud. Practice interview?") end
    if moments.count(s, "employers") == 0 then turn("Employers come on Thursday evenings. One evening, if your week has room for it.") end
  end,
  work = function(s, first, turn)
    if lately(s, "extra_shift", "accept") then first("Thanks for covering that shift. I owe you a coffee.") end
    if s.profile.job == "none" then turn("Not here for a job? The coffee is still good.")
    else turn("Your shifts are up on the wall. The rest of the week is yours to fill.") end
    if moments.count(s, "coffee") > 0 then turn("The usual?") end
  end,
  rec = function(s, first, turn)
    if lately(s, "ankle", "rest") or lately(s, "ankle", "extension") then first("How is the ankle? Gentle today, please.") end
    if s.stress > 6.5 then first("An hour here will do more than an hour there. Trust me.") end
    if moments.count(s, "match") > 0 then turn("You played well. Loudly, but well.") end
    turn("Five-a-side is at the weekend. Weekdays, the pitch is yours.")
  end,
}

function M.line(place, story)
  local fixed = place.npc and place.npc.greeting
  if not story or story.phase ~= "locked" then return fixed end
  local f = LINES[place.id]
  if not f then return fixed end
  local now, others = nil, {}
  f(story, function(text) now = now or text end, function(text) others[#others + 1] = text end)
  if now then return now end
  others[#others + 1] = fixed
  -- another one each day, and again in the afternoon
  return others[(story.day + (story.minute >= 840 and 1 or 0)) % #others + 1]
end

return M
