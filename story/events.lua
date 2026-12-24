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
-- stress, need_delta {key, minutes} (the real effort of a task changes; key
-- "current" is the work that was interrupted), task {key,title,place,minutes,
-- due_in} (new unplanned work), move_due {key, days}, overlay {day_offset,
-- start, finish, title, helps} (a new fixed commitment on a later day; going to
-- it takes `helps.minutes` off the work `helps.key`), progress
-- (minutes of the interrupted work this gets done), release (the key of a
-- fixed commitment whose next session somebody else takes).
--
-- How good a response was (`q`, 0..1, for the separate "handling surprises"
-- score) depends on the day, not on the option: the same yes is generous in a
-- quiet week and reckless the night before a deadline. q is a number, or
-- { room, tight, worn, some = }: what it is worth with plenty of time to spare,
-- when the option costs more than the time to spare, and when stress is high.
-- `some` is for time that would just about stretch to it, and is halfway
-- between the first two unless given: usually that is when the modest answer
-- is the right one. The player sees the same facts (sim.room) before choosing.
--
-- `times` marks a situation that asks for a time: its options are the same thing
-- at different hours, so the answer is worth less where it lands on something
-- the player had booked (sim.judge). Hours that are already promised are not on
-- offer.
--
-- The timetable is locked: events change what happens, never the original plan.
local clock = require "story.clock"
local aspirations = require "story.aspirations"

local M = {}

-- Did the player answer an earlier situation this way?
local function chose(state, id, option)
  for _, e in ipairs(state.exec.events) do if e.id == id and e.option == option then return true end end
  return false
end

-- Is any fixed commitment booked tomorrow between these minutes?
local function busy_tomorrow(state, start, finish)
  for _, s in ipairs(state.baseline and state.baseline.slots or {}) do
    if s.fixed and s.day == state.day + 1 and s.start < finish and s.finish > start then return true end
  end
  return false
end

-- The next session of a fixed commitment from tomorrow on, or nil.
function M.next_fixed(state, key)
  local best
  for _, s in ipairs(state.baseline and state.baseline.slots or {}) do
    if s.fixed and s.item == key and s.day > state.day and not (state.exec.released or {})[s.id] and (not best or s.day < best.day) then best = s end
  end
  return best
end

-- Times the student has seen friends so far.
local function friends(state) return require("story.moments").thread(state, "friends") end

local function open_task(state, key)
  for _, t in ipairs(state.tasks) do
    if t.key == key and t.status ~= "done" and state.day >= (t.opens or 1) then return t end
  end
  return nil
end

-- Work a workshop would help with: open, and still a good way from its deadline.
function M.workshop_for(state)
  for _, key in ipairs({ "essay", "lab" }) do
    local t = open_task(state, key)
    if t and t.due >= state.day + 2 then return t end
  end
  return nil
end
local WORKSHOP = { key = "workshop", minutes = 75 }
local function workshop(day_offset, start)
  return { day_offset = day_offset, start = start, finish = start + 60, title = "Library workshop", helps = WORKSHOP,
    story = "An hour of search tricks you wish you had known a year ago. The next piece of work will go faster." }
end
local function meeting(day_offset, start)
  return { day_offset = day_offset, start = start, finish = start + 60, title = "Group meeting", helps = { key = "group", minutes = 45 },
    story = "Everybody came, everybody knew what they had promised. An hour well spent." }
end

M.list = {
  {
    id = "extra_shift", kind = "optional", target = "any", weight = 3, cooldown = 6, max = 2,
    when = function(p, state) return p.job ~= "none" and state.day < state.days and not busy_tomorrow(state, 1020, 1260) end,
    title = "Extra shift",
    text = "Jordan messages: \"Someone called in sick. Could you cover a shift tomorrow evening?\"",
    options = {
      { id = "accept", label = "Cover the full shift tomorrow", minutes = 5, q = { 1, 0.3, 0.3, some = 0.6 }, stress = 0.5,
        note = "Jordan will owe you one", outcome = "You reply to Jordan. Tomorrow 17:00-21:00 is now a shift on top of your timetable, whatever you had planned then. \"I owe you one,\" says Jordan, and means it.",
        overlay = { day_offset = 1, start = 1020, finish = 1260, title = "Extra shift" } },
      { id = "shorten", label = "Offer two hours tomorrow instead", minutes = 5, q = { 0.9, 0.5, 0.5, some = 1 },
        outcome = "Jordan takes the two hours. Tomorrow 17:00-19:00 is now a shift on top of your timetable.",
        overlay = { day_offset = 1, start = 1020, finish = 1140, title = "Extra shift (short)" } },
      { id = "decline", label = "Decline politely", minutes = 2, q = { 0.85, 1, 1 },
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
      { id = "help", label = "Sit with Chris now and plan his part", minutes = 45, q = { 1, 0.7, 0.8, some = 0.9 },
        need_delta = { key = "group", minutes = -30 },
        outcome = "You spend 45 minutes with Chris planning his part of the {group}. He leaves with a list, and there is less for you to patch up later." },
      { id = "message", label = "Send a clear message about who does what", minutes = 15, q = { 0.8, 1, 1, some = 1 },
        outcome = "You agree who does what. The extra coordination adds a little to the group project later.",
        need_delta = { key = "group", minutes = 15 } },
      { id = "ignore", label = "Leave it for now", minutes = 0, q = { 0.3, 0.6, 0.5 }, stress = 1,
        outcome = "Nothing changes now, but the group will have to redo parts later, and it weighs on you.",
        need_delta = { key = "group", minutes = 45 } },
    },
  },
  {
    id = "meet_when", kind = "optional", target = "any", weight = 5, cooldown = 14, max = 1, times = true,
    when = function(p, state)
      local t = open_task(state, "group")
      -- where the team's meeting is in the timetable already, nobody asks for another
      for _, item in ipairs(state.baseline.items) do if item.key == "meeting" then return false end end
      return t ~= nil and state.day + 2 <= t.due and t.done == 0
    end,
    title = "When can you meet?",
    text = "Priya: \"One hour together on the {group} and we all save time. Everyone else is easy. Which one suits you?\"",
    options = {
      { id = "morning", label = "Tomorrow, 09:00", minutes = 5, q = { 1, 0.9, 0.9 }, overlay = meeting(1, 540),
        outcome = "Tomorrow at nine it is. It goes on top of your timetable." },
      { id = "evening", label = "Tomorrow, 17:30", minutes = 5, q = { 1, 0.9, 0.9 }, overlay = meeting(1, 1050),
        outcome = "Tomorrow at half past five it is. It goes on top of your timetable." },
      { id = "noon", label = "The day after, 12:00", minutes = 5, q = { 1, 0.9, 0.9 }, overlay = meeting(2, 720),
        outcome = "The day after tomorrow at noon it is. It goes on top of your timetable." },
      { id = "without", label = "Meet without me, I will send my part", minutes = 5, q = { 0.6, 0.8, 0.8 }, need_delta = { key = "group", minutes = 30 },
        outcome = "They meet without you. Fitting your part to what they decided will take a little longer." },
    },
  },
  {
    id = "workshop", kind = "optional", target = "any", weight = 3, cooldown = 14, max = 1, times = true,
    when = function(p, state) return state.day >= 2 and M.workshop_for(state) ~= nil end,
    title = "One workshop, three dates",
    text = "A notice at the library: \"Find sources in half the time. One hour, given three times this week. Sign up for one.\"",
    options = {
      { id = "first", label = "Tomorrow, 16:30", minutes = 5, q = { 1, 0.7, 0.8, some = 0.95 }, overlay = workshop(1, 990),
        outcome = "Your name is on the list for tomorrow. It goes on top of your timetable." },
      { id = "second", label = "In two days, 11:45", minutes = 5, q = { 1, 0.7, 0.8, some = 0.95 }, overlay = workshop(2, 705),
        outcome = "Your name is on the list for the day after tomorrow. It goes on top of your timetable." },
      { id = "third", label = "In two days, 18:15", minutes = 5, q = { 1, 0.7, 0.8, some = 0.95 }, overlay = workshop(2, 1095),
        outcome = "Your name is on the list for the evening after tomorrow. It goes on top of your timetable." },
      { id = "decline", label = "Not this time", minutes = 0, q = { 0.75, 1, 1, some = 0.9 }, outcome = "You will find your sources the way you always have." },
    },
  },
  {
    id = "form", kind = "unavoidable", target = "any", weight = 2, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 2 and state.day <= state.days - 5 end,
    title = "A form to hand in",
    text = "The housing office wants a form for next year's room within four days. It takes about forty-five minutes whenever you do it.",
    options = {
      { id = "now", label = "Fill it in now", minutes = 45, q = { 1, 0.6, 0.8, some = 0.85 },
        outcome = "Three pages, one signature, done. Nothing left to remember." },
      { id = "later", label = "Put it on your list", minutes = 5, q = { 0.85, 1, 0.9, some = 1 },
        outcome = "It is on your list of work now, with a date. It will not remind you.",
        task = { key = "form", title = "Housing form", place = "home", minutes = 45, due_in = 4 } },
      { id = "extra", label = "Ask for another week", minutes = 20, q = { 0.5, 0.8, 0.7 },
        outcome = "Twenty minutes in a queue for a yes. The form can wait until term is over." },
    },
  },
  {
    id = "dinner", kind = "optional", target = "free", weight = 3, cooldown = 5, max = 2,
    when = function(p, state) return state.day >= 2 end,
    title = "Dinner invitation",
    text = "Mei: \"A few of us are going out for dinner tonight. Want to come?\"",
    options = {
      { id = "go", label = "Go for dinner", minutes = 120, q = { 1, 0.4, 0.9, some = 0.75 }, stress = -1.5,
        outcome = "A good evening with friends. You are back two hours later, more relaxed." },
      { id = "short", label = "Join for dessert only", minutes = 60, q = { 0.9, 0.7, 0.9, some = 1 }, stress = -0.7,
        outcome = "You catch the cake and head back an hour later." },
      { id = "decline", label = "Stay in", minutes = 0, q = { 0.8, 1, 0.7 }, stress = 0.2,
        outcome = "You send a message and keep your evening." },
    },
  },
  {
    id = "family_call", kind = "unavoidable", target = "any_task", weight = 2, cooldown = 6, max = 2,
    when = function(p, state) return state.day >= 2 end,
    title = "Urgent family call",
    text = "Your phone rings: a family member needs you to sort something out right now. This is not optional.",
    options = {
      { id = "now", label = "Take the call properly", minutes = 40, q = { 1, 0.7, 0.9 },
        outcome = "You deal with it, all of it. It took 40 minutes, and nothing is left hanging." },
      { id = "brief", label = "Handle the urgent part, call back later", minutes = 15, q = { 0.8, 1, 0.8 }, stress = 0.5,
        outcome = "You sort the urgent part and promise a longer call back tomorrow.",
        task = { key = "call_back", title = "Call back family", place = "home", minutes = 30, due_in = 1 } },
    },
  },
  {
    id = "train_delay", kind = "unavoidable", target = "any_task", weight = 3, cooldown = 6, max = 2,
    when = function(p, state) return p.commute == "long" and state.day >= 2 end,
    title = "Train delay",
    text = "A signal failure stops the trains just when you need one. You lose an hour whatever you do.",
    options = {
      { id = "read", label = "Read notes while you wait", minutes = 60, q = { 0.9, 1, 0.6, some = 1 }, stress = 0.5, progress = 20,
        outcome = "The hour is gone, but twenty minutes of the work got done standing up." },
      { id = "rest", label = "Rest and listen to music", minutes = 60, q = { 1, 0.7, 1 }, stress = -0.5,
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
      { id = "protect", label = "Accept it and check your plan", minutes = 10, q = { 1, 0.7, 0.8 },
        outcome = "You note the new date and check which planned {lab} sessions still come before it. The timetable stays locked; you decide how to use your time.",
        move_due = { key = "lab", days = -2 } },
      { id = "ask", label = "Go and ask for one day back", minutes = 45, q = { 0.7, 1, 1, some = 0.9 },
        outcome = "It takes a queue and an awkward five minutes. Dr Rahman agrees to one day, given the short notice.", move_due = { key = "lab", days = -1 } },
      { id = "accept", label = "Accept it and move on", minutes = 0, q = { 0.4, 0.3, 0.3 }, stress = 1,
        outcome = "You accept the new date without checking your plan, and it nags at you.", move_due = { key = "lab", days = -2 } },
    },
  },
  {
    id = "ankle", kind = "unavoidable", target = "any", weight = 1, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 3 end,
    title = "Twisted ankle",
    text = "You twist your ankle and the clinic needs to see you today. The visit is not optional; how you do it is up to you.",
    options = {
      { id = "extension", label = "Go, and get more time for the {essay}", minutes = 135, q = { 0.8, 1, 0.9 },
        outcome = "Two hours, a form, and a signature. You get two extra days on the {essay}.", move_due = { key = "essay", days = 2 } },
      { id = "rest", label = "Go, then rest properly", minutes = 180, q = { 1, 0.6, 1 }, stress = -1.5,
        outcome = "Two hours at the clinic, then an hour with your foot on a chair and nothing to do. You needed it." },
      { id = "carry", label = "Get it strapped up and hurry back", minutes = 75, q = { 0.7, 0.9, 0.3 }, stress = 1,
        outcome = "Strapped up and out again in a little over an hour. It throbs while you work." },
    },
  },
  {
    id = "hackathon", kind = "optional", target = "free", weight = 2, cooldown = 10, max = 1,
    when = function(p, state) return state.day <= state.days - 5 and not (state.hope and state.hope.id == "build") end,
    title = "Hackathon invitation",
    text = "Priya: \"We need one more for the hackathon. It's about eight hours over the next three days.\"",
    options = {
      { id = "accept", label = "Join the team", minutes = 10, q = { 1, 0.2, 0.2, some = 0.5 },
        outcome = "You sign up. The hackathon build is now on your list of work: great for your portfolio, but it takes time.",
        task = { key = "hackathon", title = "Hackathon team build", place = "student", minutes = 480, due_in = 3 } },
      { id = "kickoff", label = "Join the kickoff only", minutes = 10, q = { 0.9, 0.5, 0.5, some = 1 },
        outcome = "You sign up for the kickoff. Helping plan the idea is now on your list of work.",
        task = { key = "kickoff", title = "Hackathon kickoff", place = "student", minutes = 120, due_in = 2 } },
      { id = "decline", label = "Not this time", minutes = 0, q = { 0.8, 1, 1 },
        outcome = "Priya understands. There will be other events." },
    },
  },
  {
    id = "internship", kind = "optional", target = "free", weight = 2, cooldown = 10, max = 1,
    when = function(p, state) return p.focus ~= "grades" and state.day <= state.days - 5 and not (state.hope and state.hope.id == "career") end,
    title = "Internship closing soon",
    text = "Mr Okafor: \"A summer internship you'd suit closes in four days. A good application takes about three hours.\"",
    options = {
      { id = "apply", label = "Apply", minutes = 10, q = { 1, 0.4, 0.5, some = 0.95 }, note = "May lead to an interview",
        outcome = "You decide to apply. The application is now on your list of work.",
        task = { key = "internship", title = "Internship application", place = "career", minutes = 180, due_in = 4 } },
      { id = "later", label = "Wait for the next round", minutes = 0, q = { 0.75, 1, 0.9 },
        outcome = "You note the next round in March." },
    },
  },
  {
    id = "chris_returns", kind = "optional", target = "free", weight = 6, cooldown = 14, max = 1,
    when = function(p, state) return chose(state, "teammate", "help") or chose(state, "teammate", "message") end,
    title = "Chris returns the favour",
    text = "Chris: \"You were decent about the slides when I was behind. Dinner is on me tonight. Or, if you are busy, tell me what I can do.\"",
    options = {
      { id = "dinner", label = "Let Chris buy dinner", minutes = 90, q = { 1, 0.5, 1 }, stress = -2,
        outcome = "Noodles, and a long story about how he fell behind. Sorting things out early made a friend." },
      { id = "swap", label = "Swap notes for half an hour", minutes = 30, q = { 0.9, 1, 0.9, some = 1 }, stress = -0.5,
        outcome = "You each explain what the other missed. Half an hour, and you both leave lighter." },
      { id = "decline", label = "Say it was nothing", minutes = 0, q = { 0.7, 0.9, 0.7 },
        outcome = "Chris shrugs, smiling. \"Offer stands.\"" },
    },
  },
  {
    id = "mei", kind = "optional", target = "free", weight = 4, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 7 and friends(state) == 0 end,
    title = "Mei drops by",
    text = "Mei is at your door: \"I haven't seen you since the start of term. Are you all right?\"",
    options = {
      { id = "walk", label = "Go for a walk together", minutes = 45, q = { 1, 0.7, 1, some = 0.9 }, stress = -1.5,
        outcome = "Once round the campus, slowly. You had not noticed how quiet the last week was." },
      { id = "study", label = "Invite Mei to work alongside you", minutes = 15, q = { 0.9, 1, 0.8, some = 1 }, stress = -0.5,
        outcome = "You make tea and clear half the desk. Work feels less lonely with someone else sighing at theirs." },
      { id = "busy", label = "Say you are busy", minutes = 0, q = { 0.4, 0.8, 0.3 }, stress = 0.5,
        outcome = "Mei nods. \"Text me, then.\" The room is very quiet afterwards." },
    },
  },
  {
    id = "speaker", kind = "optional", target = "free", weight = 2, cooldown = 14, max = 1,
    when = function(p, state) return p.focus ~= "balance" and state.day >= 3 end,
    title = "Visiting speaker",
    text = "Dr Rahman: \"Someone who does this for a living is speaking tonight. An hour and a half, and there are seats.\"",
    options = {
      { id = "go", label = "Go, and stay for questions", minutes = 90, q = { 1, 0.4, 0.6 }, step = "career", note = "Counts as a career step",
        outcome = "Half of it is over your head. The other half is why you chose this course." },
      { id = "slides", label = "Ask for the slides", minutes = 10, q = { 0.8, 1, 0.9, some = 0.95 },
        outcome = "Dr Rahman forwards them, with one slide marked \"this one\"." },
      { id = "decline", label = "Keep the evening free", minutes = 0, q = { 0.75, 0.9, 1 }, outcome = "You keep your evening." },
    },
  },
  {
    id = "interview", kind = "optional", target = "any", weight = 6, cooldown = 14, max = 1,
    when = function(p, state)
      local applied = false
      for _, t in ipairs(state.tasks) do if t.key == "internship" and t.status == "done" then applied = true end end
      return applied and state.day < state.days and clock.weekday(state.day + 1) <= 5 and not busy_tomorrow(state, 840, 900)
    end,
    title = "Your application worked",
    text = "Mr Okafor: \"They liked your application. Could you do a short call tomorrow at two?\"",
    options = {
      { id = "accept", label = "Take the call tomorrow", minutes = 10, q = { 1, 0.8, 0.8 }, stress = 0.5, step = "career", note = "Counts as a career step",
        outcome = "It is in the diary: tomorrow, 14:00-15:00, on top of your timetable. Read their website before then: that takes time too.",
        task = { key = "prepare", title = "Prepare for the call", place = "career", minutes = 45, due_in = 1 },
        overlay = { day_offset = 1, start = 840, finish = 900, title = "Interview call",
          story = "Twenty minutes of questions, and one you answer really well. \"We will be in touch\", and this time it sounds as if they mean it." } },
      { id = "later", label = "Ask for a date after term", minutes = 10, q = { 0.8, 1, 1 },
        outcome = "They agree without fuss. One thing fewer this week." },
    },
  },
  {
    id = "laptop", kind = "unavoidable", target = "any_task", weight = 2, cooldown = 14, max = 1,
    when = function(p, state) return state.day >= 3 end,
    title = "Laptop trouble",
    text = "Your laptop restarts in the middle of a sentence and begins installing something. It cannot be stopped.",
    options = {
      { id = "library", label = "Borrow a library computer", minutes = 25, q = { 1, 0.9, 0.9, some = 1 },
        outcome = "Twenty-five minutes to walk over, sign in and find your place again." },
      { id = "wait", label = "Wait it out and stretch your legs", minutes = 50, q = { 0.9, 0.5, 1 }, stress = -0.5,
        outcome = "It takes fifty minutes. You come back with better posture and a biscuit." },
      { id = "paper", label = "Carry on by hand, type it up later", minutes = 5, q = { 0.7, 1, 0.5 }, stress = 0.3,
        need_delta = { key = "current", minutes = 30 },
        outcome = "Your handwriting has not improved since school. It all has to be typed up later." },
    },
  },
  {
    id = "jordan_owes", kind = "optional", target = "any", weight = 9, cooldown = 14, max = 1,
    when = function(p, state) return chose(state, "extra_shift", "accept") and M.next_fixed(state, "shift") ~= nil end,
    title = "Jordan pays you back",
    text = "Jordan: \"You saved me the other day. Shall I take your next cafe shift?\"",
    options = {
      { id = "take", label = "Yes please, take my next shift", minutes = 2, q = { 0.9, 1, 1, some = 1 }, release = "shift",
        outcome = "Jordan writes it on the rota in pen. That shift is no longer yours, and the hours are." },
      { id = "coffee", label = "Keep the shift, have a coffee instead", minutes = 30, q = { 1, 0.6, 0.6 }, stress = -1.5,
        outcome = "Half an hour, on the house, and the good biscuits from the back." },
    },
  },
  {
    id = "study_group", kind = "optional", target = "free", weight = 3, cooldown = 14, max = 1,
    when = function(p, state)
      local t = open_task(state, "lab") or open_task(state, "quiz") or open_task(state, "essay")
      return state.day >= 3 and t ~= nil and state.day < t.due and t.done >= 30
    end,
    title = "Study group tonight",
    text = "Priya: \"Four of us are meeting to go through the hard bits together. Bring what you have so far.\"",
    options = {
      { id = "join", label = "Join for the evening", minutes = 90, q = { 1, 0.8, 0.8 }, stress = -0.7, progress = 60,
        outcome = "It is louder than the library and slower than working alone, but an hour of the work is done and nobody feels stuck by themselves." },
      { id = "notes", label = "Swap one page of notes and go", minutes = 20, q = { 0.8, 1, 0.9, some = 1 }, progress = 15,
        outcome = "One page for one page. Fair trade, and you keep your evening." },
      { id = "decline", label = "Work alone this time", minutes = 0, q = { 0.75, 0.8, 0.9 }, outcome = "You know how you work best. Priya sends a thumbs up." },
    },
  },
  {
    id = "early_pickup", kind = "unavoidable", target = "any", weight = 3, cooldown = 7, max = 1,
    when = function(p, state) return p.care == "some" and state.day >= 3 and clock.weekday(state.day) <= 5 end,
    title = "School calls",
    text = "\"Nothing serious, but could somebody come now?\" Somebody is you.",
    options = {
      { id = "go", label = "Go yourself", minutes = 75, q = { 1, 0.7, 0.9 }, stress = -0.3,
        outcome = "A temperature that is gone by the second cartoon. An hour and a quarter, and a drawing for your wall." },
      { id = "neighbour", label = "Ask the neighbour, and return the favour", minutes = 10, q = { 0.8, 1, 0.9, some = 1 },
        outcome = "Mrs Lim is there in five minutes. She does have some shelves that need putting up.",
        task = { key = "shelves", title = "Mrs Lim's shelves", place = "home", minutes = 60, due_in = 4 } },
    },
  },
  {
    id = "first_year", kind = "optional", target = "free", weight = 4, cooldown = 14, max = 1,
    when = function(p, state) return (state.semester or 1) >= 2 and state.day >= 3 end,
    title = "Somebody asks you",
    text = "A first-year stops you on the path. \"You did all this last semester, right? How did you plan it?\"",
    options = {
      { id = "show", label = "Show them your timetable, mistakes and all", minutes = 45, q = { 1, 0.6, 0.9 }, stress = -1,
        outcome = "You explain what contingency is for with a story from your own first semester. It sounds almost wise." },
      { id = "tip", label = "Give them your one best tip", minutes = 5, q = { 0.85, 1, 0.9, some = 1 }, stress = -0.3,
        outcome = "\"Whatever you think it takes, look at what it took other people.\" They write it down." },
      { id = "rush", label = "Say you have to run", minutes = 0, q = { 0.5, 0.8, 0.6 }, outcome = "They nod, and look at their own very full bag." },
    },
  },
}

local by_id = {}
for _, e in ipairs(M.list) do by_id[e.id] = e end

-- Also knows the decisions of an aspiration, by title only; the whole of one
-- comes from aspirations.situation, since it depends on the semester.
function M.get(id) return by_id[id] or aspirations.beat(id) end

-- Time to spare is plenty when it is this many times the cost, and leaves this much.
M.PLENTY, M.MARGIN = 3, 240

-- What choosing an option costs in time, now and later.
function M.cost(o)
  return (o.minutes or 0) + (o.task and o.task.minutes or 0) + (o.overlay and o.overlay.finish - o.overlay.start or 0) +
    math.max(0, o.need_delta and o.need_delta.minutes or 0)
end

-- How well an option answers the situation, 0..1, and why: "worn", "tight",
-- "some" or "room". `room` is the time to spare (sim.room; nil when nothing is due) and
-- `worn` whether the student is overloaded. An option that costs next to
-- nothing is judged by what the largest one would have cost.
function M.judge(ev, option, room, worn)
  local why = "room"
  if worn then why = "worn"
  elseif room then
    local cost = M.cost(option)
    if cost < 30 then
      for _, o in ipairs(ev.options) do cost = math.max(cost, M.cost(o)) end
    end
    if cost > room then why = "tight" elseif room < math.max(cost * M.PLENTY, cost + M.MARGIN) then why = "some" end
  end
  local q = option.q or 0.5
  if type(q) == "table" then
    if why == "some" then q = q.some or (q[1] + q[2]) / 2 else q = q[why == "room" and 1 or (why == "tight" and 2 or 3)] end
  end
  return q, why
end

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
