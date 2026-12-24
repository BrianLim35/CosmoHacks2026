-- PROTOTYPE (branch experiment/semester-shapes). From the second semester on a
-- fortnight has a shape of its own, told before planning. Each asks for a
-- different planning skill with about the same hours of work, so a plan that
-- suited the last semester does not simply fit this one.
--
-- coursework: like content.COURSEWORK (loads: only for these course loads).
-- fixed: commitments with the days and the starts to try, first that is free.
local M = {}

local function set(list) local out = {}; for _, v in ipairs(list) do out[v] = true end return out end
local FULL, HEAVY = set({ "standard", "heavy" }), set({ "heavy" })

local PROBLEMS = { key = "problem_set", title = "Problem set", place = "lecture", typical = 150, opens = 1, due = 4, important = true,
  spread = { 0.8, 1.3 }, clue = "Problem sets look short, then one hard question eats an evening." }
local READING = { key = "reading", title = "Reading response", place = "library", typical = 90, opens = 3, due = 7, spread = { 0.7, 1.6 },
  clue = "The page you have to write is short. The chapters behind it are not." }

local function exam(n, subject, minutes, day, loads)
  return { key = "exam" .. n, title = subject .. " revision", place = "library", typical = minutes, opens = 1, due = day - 1, important = true, loads = loads,
    spread = { 0.8, 1.4 }, clue = "Old exam papers show what you do not know yet. Leave time to act on that." },
    { key = "exam_hall" .. n, title = subject .. " exam", place = "lecture", days = { day }, starts = { 780, 540, 870, 960, 480 }, minutes = 90, loads = loads }
end
local stats, stats_hall = exam(1, "Statistics", 390, 11)
local history, history_hall = exam(2, "History", 360, 12)
local physics, physics_hall = exam(3, "Physics", 330, 13, FULL)

M.LIST = {
  { id = "mixed" }, -- the semester the game has always had, with its variations
  { id = "exams", essay = "reading", title = "Exam fortnight", skill = "starting early",
    text = "Exams on days 11, 12 and 13, and all of the revision can start on day 1.",
    light = "Exams on days 11 and 12, and all of the revision can start on day 1.",
    coursework = { stats, history, physics, READING,
      { key = "lab", title = "Lab report", place = "library", typical = 240, opens = 4, due = 9, important = true, spread = { 0.9, 1.5 }, loads = HEAVY,
        clue = "Lab reports depend on getting the data right first." } },
    fixed = { stats_hall, history_hall, physics_hall } },
  { id = "project", essay = "talk", title = "Project semester", skill = "breaking big work down",
    text = "One big project fills most of the fortnight. Its last part waits for feedback on the first version.",
    coursework = { PROBLEMS,
      { key = "project", title = "Design project", place = "student", typical = 660, opens = 2, due = 13, important = true, spread = { 0.85, 1.5 },
        clue = "Nobody can guess twelve hours in one go. Guess the steps." },
      { key = "reading", title = "Reading response", place = "library", typical = 120, opens = 3, due = 7, spread = { 0.7, 1.6 }, loads = FULL, clue = READING.clue },
      { key = "talk", title = "Short talk", place = "lecture", typical = 165, opens = 8, due = 11, spread = { 0.8, 1.7 },
        clue = "Five minutes of talking, and every minute wants rehearsing twice." },
      { key = "lab", title = "Lab report", place = "library", typical = 240, opens = 4, due = 10, important = true, spread = { 0.9, 1.5 }, loads = HEAVY,
        clue = "Lab reports depend on getting the data right first." } } },
  { id = "days", title = "Full timetable", skill = "using short gaps",
    text = "A lab course takes three hours on four days, in the best working hours. Less coursework, but the free time comes in pieces.",
    coursework = { PROBLEMS,
      { key = "essay", title = "Essay draft", place = "library", typical = 300, opens = 1, due = 6, important = true, spread = { 1.0, 1.7 },
        clue = "Essays usually run long: reading, outlining, drafting and editing all take time." },
      { key = "lab", title = "Lab report", place = "library", typical = 240, opens = 5, due = 10, important = true, spread = { 0.9, 1.5 }, loads = FULL,
        clue = "Lab reports depend on getting the data right first." },
      { key = "group", title = "Group poster", place = "student", typical = 180, opens = 7, due = 12, spread = { 0.8, 1.6 },
        clue = "A poster is quick to lay out and slow to agree on." },
      { key = "quiz", title = "Revise for quiz", place = "library", typical = 150, opens = 9, due = 13, important = true, spread = { 0.7, 1.2 }, loads = HEAVY,
        clue = "Revision feels shorter than it is. Test yourself, don't just reread." } },
    fixed = { { key = "practical", title = "Lab course", place = "lecture", days = { 2, 4, 5, 9 }, starts = { 540, 780, 990, 720 }, minutes = 180 } } },
  { id = "play", title = "The student play", skill = "working ahead of a busy week",
    text = "{name} is in the student play. Rehearsals take the afternoons of the second week, and the show is on day 12.",
    coursework = { PROBLEMS,
      { key = "essay", title = "Case study", place = "library", typical = 300, opens = 1, due = 9, important = true, spread = { 1.0, 1.7 },
        clue = "Case studies need the facts straight before any analysis can start." },
      { key = "lab", title = "Data analysis report", place = "library", typical = 240, opens = 3, due = 12, important = true, spread = { 0.9, 1.5 }, loads = FULL,
        clue = "Cleaning the data often takes as long as analysing it." },
      READING,
      { key = "quiz", title = "Revise for quiz", place = "library", typical = 180, opens = 5, due = 13, important = true, spread = { 0.7, 1.2 }, loads = HEAVY,
        clue = "Revision feels shorter than it is. Test yourself, don't just reread." } },
    fixed = { { key = "rehearsal", title = "Rehearsal", place = "student", days = { 5, 8, 9, 10, 11 }, starts = { 780, 840, 720, 1080, 1110, 600, 540, 1200 }, minutes = 180 },
      { key = "show", title = "The show", place = "student", days = { 12 }, starts = { 1080, 1110, 1170, 780, 720, 840, 660, 600, 540, 480 }, minutes = 210 } } },
}

function M.get(id)
  for _, s in ipairs(M.LIST) do if s.id == id then return s end end
  return nil
end

-- The shape of a new semester: one this student has not had yet, and never the
-- same twice running. seen: ids, oldest first. pick(n) gives 1..n.
function M.choose(pick, seen)
  local had, open = { mixed = true }, {}
  for _, id in ipairs(seen or {}) do had[id] = true end
  for _, s in ipairs(M.LIST) do if not had[s.id] then open[#open + 1] = s end end
  if #open == 0 then for _, s in ipairs(M.LIST) do if s.id ~= seen[#seen] then open[#open + 1] = s end end end
  return open[pick(#open)]
end
-- What to remember for choosing the next one; starts over when all have been.
function M.remember(seen, id)
  local out = {}
  for _, s in ipairs(#(seen or {}) < #M.LIST - 1 and seen or {}) do out[#out + 1] = s end
  if id and id ~= "mixed" then out[#out + 1] = id end
  return out
end

function M.text(shape, profile)
  return ((profile.load == "light" and shape.light or shape.text):gsub("{name}", profile.name))
end

return M
