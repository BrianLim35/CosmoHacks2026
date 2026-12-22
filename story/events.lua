-- Impromptu events for the fictional fortnight. Each is delivered by a campus
-- resident at a place, depends on the fictional profile, and offers choices.
--
-- Effects (applied by story/sim.lua):
--   hours      hours gained (+) or lost (-) today
--   stress     change in stress (0-10 scale)
--   condition  { id, label, hours = per-day change, days = n } is TEMPORARY:
--              it ends by itself after n days.
--              { id, label, hours, persistent = true, resolve = {...} } is
--              PERSISTENT: it stays until the player resolves it.
--   task       a new story task { key, title, place, hours, due = days from today }
--   move_due   { key = task key, days = +n / -n }
--   insight    story insight points (never real XP)
--
-- Unlike the original semester rehearsal, whose surprise deductions are
-- cumulative by design (main/sim.lua, unchanged), story-mode effects state how
-- long they last. See docs/story-mode.md.
--
-- unavoidable = true: every option includes the unavoidable cost; only how to
-- respond to it is a choice. The semester timetable is locked: events change
-- what happens (hours, deadlines, extra work), never the original plan. Medical care is never optional.
local M = {}

M.list = {
  {
    id = "extra_shift", place = "work", weight = 3,
    when = function(p) return p.job ~= "none" end,
    title = "Extra shift",
    text = "Jordan: \"Someone called in sick. Could you cover four extra hours tomorrow?\"",
    options = {
      { id = "accept", label = "Accept the full shift", outcome = "You cover the shift. Extra pay, but tomorrow is tight.",
        effects = { condition = { id = "extra_shift", label = "Extra shift", hours = -4, days = 1 }, stress = 0.5 } },
      { id = "shorten", label = "Offer two hours instead", outcome = "Jordan takes two hours. A fair middle ground.",
        effects = { condition = { id = "short_shift", label = "Short extra shift", hours = -2, days = 1 }, insight = 2 } },
      { id = "decline", label = "Decline politely", outcome = "You explain you have deadlines. Jordan finds someone else.",
        effects = { insight = 2 } },
    },
  },
  {
    id = "sibling_pickup", place = "home", weight = 3,
    when = function(p) return p.care ~= "none" end,
    title = "Family needs a hand",
    text = "Sam: \"Your mum called. Can you pick your little brother up from school for the next three days?\"",
    options = {
      { id = "accept", label = "Do all three pickups", outcome = "Family comes first this week. You lose time each day.",
        effects = { condition = { id = "pickups", label = "School pickups", hours = -1.5, days = 3 }, stress = 0.5 } },
      { id = "negotiate", label = "Share it with an aunt", outcome = "Your aunt takes two days. You do one.",
        effects = { condition = { id = "pickup", label = "School pickup", hours = -1.5, days = 1 }, insight = 2 } },
      { id = "replan", label = "Do them and ask for more time on the essay", outcome = "You do the pickups and ask your tutor for two more days on the essay. Your timetable stays as planned.",
        effects = { condition = { id = "pickups", label = "School pickups", hours = -1.5, days = 3 },
          move_due = { key = "essay", days = 2 }, insight = 3 } },
    },
  },
  {
    id = "train_delay", place = "lecture", weight = 3, unavoidable = true,
    when = function(p) return p.commute == "long" end,
    title = "Train delay",
    text = "Dr Rahman: \"Half the class is stuck behind a signal failure. The lecture is recorded.\" You lose two hours.",
    options = {
      { id = "read", label = "Read notes on the train", outcome = "You claw back an hour while waiting.",
        effects = { hours = -1, stress = 0.5 } },
      { id = "rest", label = "Rest and listen to music", outcome = "You lose the time but arrive calmer.",
        effects = { hours = -2, stress = -0.5 } },
    },
  },
  {
    id = "hackathon", place = "student", weight = 2,
    when = function() return true end,
    title = "Hackathon invitation",
    text = "Priya: \"We need one more for the hackathon. It's about eight hours over the next three days.\"",
    options = {
      { id = "accept", label = "Join the team", outcome = "You are in. Great for your portfolio, but it takes time.",
        effects = { task = { key = "hackathon", title = "Hackathon team build", place = "student", hours = 8, due = 3 }, insight = 1 } },
      { id = "shorten", label = "Join the kickoff only", outcome = "You help plan the idea for two hours.",
        effects = { task = { key = "kickoff", title = "Hackathon kickoff", place = "student", hours = 2, due = 2 }, insight = 2 } },
      { id = "decline", label = "Not this time", outcome = "Priya understands. There will be other events.",
        effects = { insight = 1 } },
    },
  },
  {
    id = "lab_moved", place = "lecture", weight = 3, unavoidable = true,
    when = function(p) return p.load ~= "light" end,
    title = "Deadline moved earlier",
    text = "Dr Rahman: \"The lab report deadline moves two days earlier, sorry. Room bookings.\"",
    options = {
      { id = "replan", label = "Protect lab time in the next few days", outcome = "You give lab work your best hours. The planned timetable stays as it was.",
        effects = { move_due = { key = "lab", days = -2 }, insight = 3 } },
      { id = "ask", label = "Ask for one day back", outcome = "Dr Rahman agrees to one day, given the short notice.",
        effects = { move_due = { key = "lab", days = -1 }, insight = 2 } },
      { id = "late", label = "Accept it and expect late nights", outcome = "You accept the new date and expect late nights.",
        effects = { move_due = { key = "lab", days = -2 }, stress = 1 } },
    },
  },
  {
    id = "ankle", place = "rec", weight = 1, unavoidable = true,
    when = function() return true end,
    title = "Twisted ankle",
    text = "Coach Lee: \"That ankle needs looking at. Go to the clinic today; it'll take about three hours.\" " ..
      "The clinic visit is not optional.",
    options = {
      { id = "extension", label = "Go, and ask for an extension", outcome = "The clinic visit goes fine. You get two extra days on the essay.",
        effects = { hours = -3, move_due = { key = "essay", days = 2 }, insight = 3 } },
      { id = "replan", label = "Go, then catch up tomorrow", outcome = "You go to the clinic and catch up on today's work tomorrow.",
        effects = { hours = -3, insight = 2 } },
      { id = "rest", label = "Go, then rest properly", outcome = "Clinic, then an early night. Your body thanks you.",
        effects = { hours = -3, stress = -1, insight = 2 } },
    },
  },
  {
    id = "internship", place = "career", weight = 2,
    when = function(p) return p.focus ~= "grades" end,
    title = "Internship closing soon",
    text = "Mr Okafor: \"A summer internship you'd suit closes in four days. A good application takes about three hours.\"",
    options = {
      { id = "apply", label = "Plan to apply", outcome = "You add the application to your plan.",
        effects = { task = { key = "internship", title = "Internship application", place = "career", hours = 3, due = 4 }, insight = 2 } },
      { id = "later", label = "Wait for the next round", outcome = "You note the next round in March.",
        effects = { insight = 1 } },
    },
  },
  {
    id = "birthday", place = "student", weight = 2,
    when = function() return true end,
    title = "Birthday dinner",
    text = "Priya: \"It's Mei's birthday. Dinner tonight, about two hours?\"",
    options = {
      { id = "go", label = "Go for dinner", outcome = "A good evening with friends.", effects = { hours = -2, stress = -1.5 } },
      { id = "short", label = "Join for dessert only", outcome = "You catch the cake and head back.", effects = { hours = -1, stress = -0.5, insight = 1 } },
      { id = "skip", label = "Stay in and study", outcome = "You send a message and keep working.", effects = { stress = 0.5 } },
    },
  },
  {
    id = "noisy_flat", place = "home", weight = 2,
    when = function(p) return p.commute == "campus" end,
    title = "Noisy neighbour",
    text = "Sam: \"The room next door has had music on until 2am all week. Are you sleeping?\"",
    options = {
      { id = "talk", label = "Talk to them now (30 min)", outcome = "They had no idea. Quiet hours agreed.",
        effects = { hours = -0.5, insight = 2 } },
      { id = "ignore", label = "Put up with it", outcome = "You lose sleep each night until it is sorted.",
        effects = { condition = { id = "noise", label = "Poor sleep (noise)", hours = -1, persistent = true,
          resolve = { place = "home", label = "Talk to the neighbour", hours = 0.5 } }, stress = 0.5 } },
    },
  },
}

local by_id = {}
for _, e in ipairs(M.list) do by_id[e.id] = e end

function M.get(id) return by_id[id] end

function M.eligible(profile, state)
  local out = {}
  for _, e in ipairs(M.list) do
    if not state.seen[e.id] and e.when(profile, state) then out[#out + 1] = e end
  end
  return out
end

return M
