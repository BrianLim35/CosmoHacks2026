-- Situations that can arise during the fictional semester. They are rolled
-- once per day from a seeded random stream and only when the student's
-- circumstances and current work make them plausible. Many days are quiet.
--
--   kind     "optional" (an invitation, can be declined) or "unavoidable"
--            (a disruption: every option includes its cost)
--   target   where in the day it lands: "any_task" (during a planned study
--            slot), "task:<key>" (during that coursework), "free" (free time
--            or the evening), "any" (any non-fixed slot)
--   cooldown days before it can repeat; max times per semester
--
-- Option fields: minutes (time cost, charged once when the option is chosen),
-- stress, insight, q (how good the response was, 0..1, used for the separate
-- "handling surprises" score), need_delta {key, minutes} (the real effort of a
-- task changes), task {key,title,place,minutes,due_in} (new unplanned work),
-- move_due {key, days}, overlay {day_offset, start, finish, title} (a new
-- fixed commitment on a later day).
--
-- The timetable is locked: events change what happens, never the original plan.
local clock = require "story.clock"

local M = {}

-- Did the player answer an earlier situation this way?
local function chose(state, id, option)
  for _, e in ipairs(state.exec.events) do if e.id == id and e.option == option then return true end end
  return false
end

-- Times the student has seen friends so far.
local function friends(state) return require("story.moments").thread(state, "friends") end

local function open_task(state, key)
  for _, t in ipairs(state.tasks) do
    if t.key == key and t.status ~= "done" and state.day >= (t.opens or 1) then return t end
  end
  return nil
end

M.list = {
  {
    id = "extra_shift", kind = "optional", target = "any", weight = 3, cooldown = 6, max = 2,
    when = function(p, state) return p.job ~= "none" and state.day < state.days end,
    title = "Extra shift",
    text = "Jordan messages: \"Someone called in sick. Could you cover a shift tomorrow evening?\"",
    options = {
      { id = "accept", label = "Cover the full shift tomorrow", minutes = 5, q = 0.5, stress = 0.5,
        outcome = "You reply to Jordan. Tomorrow 17:00-21:00 is now a shift on top of your timetable: extra pay, but it clashes with whatever you planned then.",
        overlay = { day_offset = 1, start = 1020, finish = 1260, title = "Extra shift" } },
      { id = "shorten", label = "Offer two hours tomorrow instead", minutes = 5, q = 0.9, insight = 2,
        outcome = "Jordan takes the two hours. Tomorrow 17:00-19:00 is now a shift on top of your timetable.",
        overlay = { day_offset = 1, start = 1020, finish = 1140, title = "Extra shift (short)" } },
      { id = "decline", label = "Decline politely", minutes = 2, q = 0.8, insight = 1,
        outcome = "You explain you have deadlines. Jordan finds someone else." },
    },
  },
  {
    id = "teammate", kind = "optional", target = "task:group", weight = 4, cooldown = 8, max = 1,
    when = function(p, state)
      local t = open_task(state, "group")
      return t ~= nil and state.day < t.due
    end,
    title = "Teammate problem",
    text = "Priya: \"Chris hasn't done his part of the {group} and the deadline is close. Can we sort this out?\"",
    options = {
      { id = "help", label = "Sit with Chris now and plan his part", minutes = 45, q = 0.9, insight = 2,
        outcome = "You spend 45 minutes with Chris planning his part of the {group}. The project is back on track." },
      { id = "message", label = "Send a clear message about who does what", minutes = 15, q = 0.7, insight = 1,
        outcome = "You agree who does what. The extra coordination adds a little to the group project later.",
        need_delta = { key = "group", minutes = 15 } },
      { id = "ignore", label = "Leave it for now", minutes = 0, q = 0.2, stress = 1,
        outcome = "Nothing changes now, but the group will have to redo parts later, and it weighs on you.",
        need_delta = { key = "group", minutes = 45 } },
    },
  },
  {
    id = "dinner", kind = "optional", target = "free", weight = 3, cooldown = 5, max = 2,
    when = function(p, state) return state.day >= 2 end,
    title = "Dinner invitation",
    text = "Mei: \"A few of us are going out for dinner tonight. Want to come?\"",
    options = {
      { id = "go", label = "Go for dinner", minutes = 120, q = 0.8, stress = -1.5,
        outcome = "A good evening with friends. You are back two hours later, more relaxed." },
      { id = "short", label = "Join for dessert only", minutes = 60, q = 0.9, stress = -0.5, insight = 1,
        outcome = "You catch the cake and head back an hour later." },
      { id = "decline", label = "Stay in", minutes = 0, q = 0.7, stress = 0.2,
        outcome = "You send a message and keep your evening." },
    },
  },
  {
    id = "family_call", kind = "unavoidable", target = "any_task", weight = 2, cooldown = 6, max = 2,
    when = function(p, state) return state.day >= 2 end,
    title = "Urgent family call",
    text = "Your phone rings: a family member needs you to sort something out right now. This is not optional.",
    options = {
      { id = "now", label = "Take the call properly", minutes = 40, q = 0.9, stress = 0.5,
        outcome = "You deal with it. It took 40 minutes." },
      { id = "brief", label = "Handle the urgent part, call back later", minutes = 15, q = 0.8,
        outcome = "You sort the urgent part and promise a longer call back tomorrow.",
        task = { key = "call_back", title = "Call back family", place = "home", minutes = 30, due_in = 1 } },
    },
  },
  {
    id = "train_delay", kind = "unavoidable", target = "any_task", weight = 3, cooldown = 6, max = 2,
    when = function(p, state) return p.commute == "long" and state.day >= 2 end,
    title = "Train delay",
    text = "A signal failure leaves you stuck on the train. You lose an hour whatever you do.",
    options = {
      { id = "read", label = "Read notes while you wait", minutes = 60, q = 0.8, stress = 0.5,
        outcome = "The hour is gone, but you stayed productive." },
      { id = "rest", label = "Rest and listen to music", minutes = 60, q = 0.7, stress = -0.5,
        outcome = "You lose the time but arrive calmer." },
    },
  },
  {
    id = "lab_moved", kind = "unavoidable", target = "any", weight = 3, cooldown = 10, max = 1,
    when = function(p, state)
      local t = open_task(state, "lab")
      return t ~= nil and t.due >= state.day + 3
    end,
    title = "Deadline moved earlier",
    text = "Dr Rahman: \"The {lab} deadline moves two days earlier, sorry. Room bookings.\"",
    options = {
      { id = "protect", label = "Accept it and check your plan", minutes = 10, q = 1.0, insight = 2,
        outcome = "You note the new date and check which planned {lab} sessions still come before it. The timetable stays locked; you decide how to use your time.",
        move_due = { key = "lab", days = -2 } },
      { id = "ask", label = "Ask for one day back", minutes = 10, q = 0.8, insight = 1,
        outcome = "Dr Rahman agrees to one day, given the short notice.", move_due = { key = "lab", days = -1 } },
      { id = "accept", label = "Accept it and move on", minutes = 0, q = 0.4, stress = 1,
        outcome = "You accept the new date without checking your plan, and it nags at you.", move_due = { key = "lab", days = -2 } },
    },
  },
  {
    id = "ankle", kind = "unavoidable", target = "any", weight = 1, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 3 end,
    title = "Twisted ankle",
    text = "You twist your ankle and the clinic needs to see you today. About two hours. The visit is not optional.",
    options = {
      { id = "extension", label = "Go, and ask for an extension on the {essay}", minutes = 120, q = 0.9, insight = 2,
        outcome = "The visit takes two hours, and you get two extra days on the {essay}.", move_due = { key = "essay", days = 2 } },
      { id = "rest", label = "Go, then rest properly", minutes = 120, q = 0.9, stress = -1,
        outcome = "The clinic takes two hours. You rest properly afterwards and feel calmer." },
      { id = "carry", label = "Go and carry on regardless", minutes = 120, q = 0.5, stress = 1,
        outcome = "The clinic takes two hours, then you push on, more strained than before." },
    },
  },
  {
    id = "hackathon", kind = "optional", target = "free", weight = 2, cooldown = 10, max = 1,
    when = function(p, state) return state.day <= state.days - 5 end,
    title = "Hackathon invitation",
    text = "Priya: \"We need one more for the hackathon. It's about eight hours over the next three days.\"",
    options = {
      { id = "accept", label = "Join the team", minutes = 10, q = 0.5, insight = 1,
        outcome = "You sign up. The hackathon build is now on your list of work: great for your portfolio, but it takes time.",
        task = { key = "hackathon", title = "Hackathon team build", place = "student", minutes = 480, due_in = 3 } },
      { id = "kickoff", label = "Join the kickoff only", minutes = 10, q = 0.9, insight = 2,
        outcome = "You sign up for the kickoff. Helping plan the idea is now on your list of work.",
        task = { key = "kickoff", title = "Hackathon kickoff", place = "student", minutes = 120, due_in = 2 } },
      { id = "decline", label = "Not this time", minutes = 0, q = 0.8, insight = 1,
        outcome = "Priya understands. There will be other events." },
    },
  },
  {
    id = "internship", kind = "optional", target = "free", weight = 2, cooldown = 10, max = 1,
    when = function(p, state) return p.focus ~= "grades" and state.day <= state.days - 5 end,
    title = "Internship closing soon",
    text = "Mr Okafor: \"A summer internship you'd suit closes in four days. A good application takes about three hours.\"",
    options = {
      { id = "apply", label = "Apply", minutes = 10, q = 0.7, insight = 2,
        outcome = "You decide to apply. The application is now on your list of work.",
        task = { key = "internship", title = "Internship application", place = "career", minutes = 180, due_in = 4 } },
      { id = "later", label = "Wait for the next round", minutes = 0, q = 0.8, insight = 1,
        outcome = "You note the next round in March." },
    },
  },
  {
    id = "chris_returns", kind = "optional", target = "any", weight = 5, cooldown = 14, max = 1,
    when = function(p, state) return open_task(state, "group") ~= nil and (chose(state, "teammate", "help") or chose(state, "teammate", "message")) end,
    title = "Chris returns the favour",
    text = "Chris: \"You were decent about the {group}. I finished my part early. Want me to take some of yours?\"",
    options = {
      { id = "accept", label = "Hand over the last section", minutes = 10, q = 0.9, stress = -0.5, insight = 1,
        outcome = "Ten minutes to explain it, and it is off your list. Sorting things out early paid off.",
        need_delta = { key = "group", minutes = -45 } },
      { id = "review", label = "Swap sections and check each other's", minutes = 45, q = 0.9, stress = -0.5, insight = 2,
        outcome = "You each catch something the other missed. The {group} is in better shape.",
        need_delta = { key = "group", minutes = -60 } },
      { id = "decline", label = "Thank Chris, but finish it yourself", minutes = 0, q = 0.7,
        outcome = "Chris shrugs, smiling. \"Offer stands.\"" },
    },
  },
  {
    id = "mei", kind = "optional", target = "free", weight = 4, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 7 and friends(state) == 0 end,
    title = "Mei drops by",
    text = "Mei is at your door: \"I haven't seen you since the start of term. Are you all right?\"",
    options = {
      { id = "walk", label = "Go for a walk together", minutes = 45, q = 0.9, stress = -1.5, insight = 1,
        outcome = "Once round the campus, slowly. You had not noticed how quiet the last week was." },
      { id = "study", label = "Invite Mei to work alongside you", minutes = 15, q = 0.8, stress = -0.5,
        outcome = "You make tea and clear half the desk. Work feels less lonely with someone else sighing at theirs." },
      { id = "busy", label = "Say you are busy", minutes = 0, q = 0.5, stress = 0.5,
        outcome = "Mei nods. \"Text me, then.\" The room is very quiet afterwards." },
    },
  },
  {
    id = "speaker", kind = "optional", target = "free", weight = 2, cooldown = 14, max = 1,
    when = function(p, state) return p.focus ~= "balance" and state.day >= 3 end,
    title = "Visiting speaker",
    text = "Dr Rahman: \"Someone who does this for a living is speaking tonight. An hour and a half, and there are seats.\"",
    options = {
      { id = "go", label = "Go, and stay for questions", minutes = 90, q = 0.8, insight = 2,
        outcome = "Half of it is over your head. The other half is why you chose this course." },
      { id = "slides", label = "Ask for the slides", minutes = 10, q = 0.8, insight = 1,
        outcome = "Dr Rahman forwards them, with one slide marked \"this one\"." },
      { id = "decline", label = "Keep the evening free", minutes = 0, q = 0.7, outcome = "You keep your evening." },
    },
  },
  {
    id = "interview", kind = "optional", target = "any", weight = 6, cooldown = 14, max = 1,
    when = function(p, state)
      local applied = false
      for _, t in ipairs(state.tasks) do if t.key == "internship" and t.status == "done" then applied = true end end
      return applied and state.day < state.days and clock.weekday(state.day + 1) <= 5
    end,
    title = "Your application worked",
    text = "Mr Okafor: \"They liked your application. Could you do a short call tomorrow at two?\"",
    options = {
      { id = "accept", label = "Take the call tomorrow", minutes = 10, q = 0.9, stress = 0.5, insight = 2,
        outcome = "It is in the diary: tomorrow, 14:00-15:00, on top of your timetable. The hours you spent applying led somewhere.",
        overlay = { day_offset = 1, start = 840, finish = 900, title = "Interview call" } },
      { id = "later", label = "Ask for a date after term", minutes = 10, q = 0.8, insight = 1,
        outcome = "They agree without fuss. One thing fewer this week." },
    },
  },
  {
    id = "laptop", kind = "unavoidable", target = "any_task", weight = 2, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 3 end,
    title = "Laptop trouble",
    text = "Your laptop restarts in the middle of a sentence and begins installing something. It cannot be stopped.",
    options = {
      { id = "library", label = "Borrow a library computer", minutes = 25, q = 0.9, insight = 1,
        outcome = "Twenty-five minutes to walk over, sign in and find your place again." },
      { id = "wait", label = "Wait it out and stretch your legs", minutes = 50, q = 0.7, stress = -0.5,
        outcome = "It takes fifty minutes. You come back with better posture and a biscuit." },
      { id = "stare", label = "Stare at the progress bar", minutes = 50, q = 0.4, stress = 0.5,
        outcome = "It sat at 99% for half an hour. So did you." },
    },
  },
}

local by_id = {}
for _, e in ipairs(M.list) do by_id[e.id] = e end

function M.get(id) return by_id[id] end

-- Events that can happen today: the student's circumstances fit, the repeat
-- limits allow it, and it has not happened recently.
function M.eligible(profile, state)
  local out = {}
  for _, e in ipairs(M.list) do
    local seen = state.seen[e.id]
    local ok = not seen or (seen.count < (e.max or 1) and state.day - seen.last >= (e.cooldown or 5))
    if ok and e.when(profile, state) then out[#out + 1] = e end
  end
  return out
end

return M
