-- Fictional semester content: coursework, fixed commitments derived from the
-- student's circumstances, and optional activities. Data only. Times are in
-- minutes since midnight; effort is in minutes. Real effort is hidden from the
-- player: it is the typical time times a seeded factor within `spread`.
--
-- `opens` is the day the assignment is handed out: it cannot be planned or
-- worked on before then, so the work arrives through the semester the way it
-- does on a real course instead of all being available on day 1.
--
-- The spreads are PROVISIONAL tuning (see docs/minute-clock-semester.md).
local M = {}

M.COURSEWORK = {
  { key = "problem_set", title = "Problem set", place = "lecture", typical = 180, opens = 1, due = 3, important = true,
    spread = { 0.8, 1.3 }, clue = "Problem sets look short, then one hard question eats an evening." },
  { key = "essay", title = "Essay draft", place = "library", typical = 360, opens = 1, due = 6, important = true,
    spread = { 1.0, 1.7 }, clue = "Essays usually run long: reading, outlining, drafting and editing all take time." },
  { key = "lab", title = "Lab report", place = "library", typical = 300, opens = 5, due = 10, important = true,
    spread = { 0.9, 1.5 }, loads = { standard = true, heavy = true },
    clue = "Lab reports depend on getting the data right first." },
  { key = "group", title = "Group project slides", place = "student", typical = 240, opens = 7, due = 12,
    spread = { 0.8, 1.6 }, clue = "Group work always needs coordination time on top of the work itself." },
  { key = "quiz", title = "Revise for quiz", place = "library", typical = 180, opens = 9, due = 13, important = true,
    spread = { 0.7, 1.2 }, loads = { heavy = true }, clue = "Revision feels shorter than it is. Test yourself, don't just reread." },
}

-- From the second semester on, each assignment is drawn from its variants
-- (same key, so events and lessons still apply), its due day may move a day
-- either way, and its typical effort changes, so a plan cannot be replayed
-- from memory. The first semester always uses the entries above.
M.VARIANTS = {
  problem_set = {
    { title = "Statistics worksheet", typical = 150, clue = "Worksheets look routine until one dataset will not behave." },
    { title = "Coding exercise", typical = 210, clue = "Code takes longest when it almost works: debugging is the hidden cost." },
  },
  essay = {
    { title = "Case study", typical = 330, clue = "Case studies need the facts straight before any analysis can start." },
    { title = "Literature review", typical = 390, clue = "Finding and reading the sources usually takes longer than writing." },
  },
  lab = {
    { title = "Field study write-up", typical = 300, clue = "Field notes have gaps; filling them in takes time you did not plan." },
    { title = "Data analysis report", typical = 270, clue = "Cleaning the data often takes as long as analysing it." },
  },
  group = {
    { title = "Group poster", typical = 210, clue = "A poster is quick to lay out and slow to agree on." },
    { title = "Team pitch", typical = 270, clue = "Pitches need rehearsal, and rehearsals need everyone at once." },
  },
  quiz = {
    { title = "Revise for midterm", typical = 240, clue = "A midterm covers more than it seems. Spread revision out." },
  },
}

-- The practice semester (ui/tutorial.lua): two small assignments, one of
-- which always needs longer than the usual guess, so the overrun is met.
M.PRACTICE = {
  days = 3, lectures = { 1, 3 }, event = { day = 2, id = "dinner", minute = 1110 },
  coursework = {
    { key = "problem_set", title = "Problem set", place = "lecture", typical = 120, spread = { 0.75, 1.5 }, opens = 1, due = 2, need = 165,
      important = true, clue = "Problem sets look short, then one hard question eats an evening." },
    { key = "essay", title = "Short essay", place = "library", typical = 120, spread = { 0.75, 1.5 }, opens = 1, due = 3, need = 120,
      important = true, clue = "Two pages. Finding the sources takes as long as writing." },
  },
}

M.OPTIONAL = {
  { key = "exercise", title = "Exercise", place = "rec", minutes = 60, stress = -2 },
  { key = "social", title = "Time with friends", place = "student", minutes = 90, stress = -1.5 },
}

M.REST = {
  breather = { label = "Take a break", minutes = 30, stress = -1, place = nil },
  call_home = { label = "Call someone you trust", minutes = 30, stress = -1, place = "home" },
}

-- Fixed commitments follow from the profile. Each is { key, title, place,
-- days, start, finish }. They cannot be moved or removed by the player.
local LECTURE_DAYS = {
  light = { 1, 4, 8, 11 },
  standard = { 1, 3, 5, 8, 10, 12 },
  heavy = { 1, 2, 3, 4, 8, 9, 10, 11 },
}

function M.fixed_for(profile)
  local out = {
    { key = "lecture", title = "Lecture", place = "lecture", days = LECTURE_DAYS[profile.load], start = 600, finish = 690 },
  }
  if profile.job == "weekend" then
    out[#out + 1] = { key = "shift", title = "Cafe shift", place = "work", days = { 6, 7, 13, 14 }, start = 720, finish = 960 }
  elseif profile.job == "weekday" then
    out[#out + 1] = { key = "shift", title = "Cafe shift", place = "work", days = { 2, 4, 9, 11 }, start = 1020, finish = 1260 }
  end
  if profile.care == "some" then
    out[#out + 1] = { key = "pickup", title = "School pickup", place = "home", days = { 1, 2, 3, 4, 5, 8, 9, 10, 11, 12 },
      start = 930, finish = 975 }
  end
  if profile.commute == "long" then
    local ld = LECTURE_DAYS[profile.load]
    out[#out + 1] = { key = "commute_in", title = "Commute in", place = "home", days = ld, start = 525, finish = 600 }
    out[#out + 1] = { key = "commute_out", title = "Commute home", place = "home", days = ld, start = 690, finish = 765 }
  end
  return out
end

-- One line per circumstance saying what it changed (shown while planning).
function M.effects(profile)
  local lines = {}
  lines[#lines + 1] = #LECTURE_DAYS[profile.load] .. " lectures in the fortnight (" .. profile.load .. " load)."
  if profile.job == "weekend" then lines[#lines + 1] = "Weekend cafe shifts, 12:00-16:00, are fixed."
  elseif profile.job == "weekday" then lines[#lines + 1] = "Weekday cafe shifts, 17:00-21:00, are fixed." end
  if profile.care == "some" then lines[#lines + 1] = "School pickup at 15:30 on weekdays is fixed." end
  if profile.commute == "long" then lines[#lines + 1] = "Long commute: travel around lectures, more delays." end
  local hopes = { grades = "Hopes to finish everything on time, with extra care on two pieces of work.",
    career = "Hopes to take three career steps: clinics, talks, applications.",
    balance = "Hopes to see friends three times and take a rest break on five days." }
  lines[#lines + 1] = hopes[profile.focus]
  return lines
end

return M
