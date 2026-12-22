-- Fictional semester content: coursework, fixed commitments derived from the
-- student's circumstances, and optional activities. Data only. Times are in
-- minutes since midnight; effort is in minutes. Real effort is hidden from the
-- player: it is the typical time times a seeded factor within `spread`.
--
-- The spreads are PROVISIONAL tuning (see docs/minute-clock-semester.md).
local M = {}

M.COURSEWORK = {
  { key = "problem_set", title = "Problem set", place = "lecture", typical = 180, due = 3, important = true,
    spread = { 0.8, 1.3 }, clue = "Problem sets look short, then one hard question eats an evening." },
  { key = "essay", title = "Essay draft", place = "library", typical = 360, due = 6, important = true,
    spread = { 1.0, 1.7 }, clue = "Essays usually run long: reading, outlining, drafting and editing all take time." },
  { key = "lab", title = "Lab report", place = "library", typical = 300, due = 10, important = true,
    spread = { 0.9, 1.5 }, loads = { standard = true, heavy = true },
    clue = "Lab reports depend on getting the data right first." },
  { key = "group", title = "Group project slides", place = "student", typical = 240, due = 12,
    spread = { 0.8, 1.6 }, clue = "Group work always needs coordination time on top of the work itself." },
  { key = "quiz", title = "Revise for quiz", place = "library", typical = 180, due = 13, important = true,
    spread = { 0.7, 1.2 }, loads = { heavy = true }, clue = "Revision feels shorter than it is. Test yourself, don't just reread." },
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
  lines[#lines + 1] = "Lectures: " .. #LECTURE_DAYS[profile.load] .. " in the fortnight (" .. profile.load .. " course load)."
  if profile.job == "weekend" then lines[#lines + 1] = "Weekend cafe shifts, 12:00-16:00, are already in your timetable."
  elseif profile.job == "weekday" then lines[#lines + 1] = "Weekday cafe shifts, 17:00-21:00, are already in your timetable." end
  if profile.care == "some" then lines[#lines + 1] = "School pickup at 15:30 on weekdays is a fixed commitment." end
  if profile.commute == "long" then lines[#lines + 1] = "A long commute adds travel time around each lecture, and delays are more likely." end
  if profile.focus == "career" then lines[#lines + 1] = "Career focus: expect career invitations." end
  if profile.focus == "balance" then lines[#lines + 1] = "Balance focus: rest and friends matter in your results." end
  return lines
end

return M
