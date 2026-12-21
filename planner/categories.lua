-- Kinds of real responsibility a student can record. Which campus place holds
-- each category is defined in campus/locations.lua; this table adds labels and
-- defaults. fixed: a compulsory commitment (class, contracted shift) that is not
-- removed without acknowledgement. weekly: repeats by default. rest: protected
-- rest or recovery. academic / career: feed those skills.
local M = {}

M.list = {
  { id = "assignment", label = "Assignment", short = "Assignment", academic = true },
  { id = "study", label = "Study session", short = "Study", academic = true },
  { id = "class", label = "Class", short = "Class", academic = true, fixed = true, weekly = true },
  { id = "deadline", label = "Deadline", short = "Deadline", academic = true },
  { id = "club", label = "Club", short = "Club" },
  { id = "event", label = "Event or hackathon", short = "Event" },
  { id = "career", label = "Career step", short = "Career", career = true },
  { id = "work", label = "Work shift", short = "Work shift", fixed = true, weekly = true },
  { id = "rest", label = "Protected rest", short = "Rest", rest = true },
  { id = "exercise", label = "Exercise", short = "Exercise", rest = true },
  { id = "personal", label = "Personal goal", short = "Personal" },
  { id = "family", label = "Family responsibility", short = "Family" },
}

local by_id = {}
for _, c in ipairs(M.list) do by_id[c.id] = c end

function M.get(id) return by_id[id] end

-- Quick-add suggestions shown alongside custom entry, per category.
M.templates = {
  assignment = { { "Work on assignment", 90 } },
  study = { { "Revision session", 60 }, { "Read lecture notes", 45 } },
  class = { { "Lecture", 60 }, { "Tutorial", 60 } },
  deadline = { { "Submit coursework", 30 } },
  club = { { "Club meeting", 90 } },
  event = { { "Hackathon work session", 120 } },
  career = { { "Update CV", 60 }, { "Draft one application", 90 } },
  work = { { "Cafe shift", 240 } },
  rest = { { "Protected downtime", 60 } },
  exercise = { { "Walk or workout", 45 } },
  personal = { { "Errands", 45 } },
  family = { { "Call home", 30 } },
}

return M
