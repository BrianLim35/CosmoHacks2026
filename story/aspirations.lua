-- PROTOTYPE. What the student hopes for, as something that takes time and has
-- to be fitted in. Each aspiration is an invitation, some preparation that can
-- be booked before the timetable is locked, one decision halfway, and a last
-- evening whose outcome follows from what the player visibly did. Nothing is
-- drawn at random after the dates are set, and nothing here enters the
-- planning score: it only competes for the same hours.
--
--   grades   the extra question: finish a piece early, then go further with it
--   career   the internship: a window that closes, then an interview to place
--   build    demo night: choose how much to take on, and notice if it is too much
--   balance  games night: small promises to other people, kept in time
--
-- Dates, texts and pure rules; story/sim.lua runs them on the clock. Kept in
-- state.hope = { id, open, close, mid, final, at, len, marks, scope, out }.
local clock = require "story.clock"
local compare = require "story.compare"

local M = {}

M.KEY = "hope" -- the item on the timetable
M.campus = nil -- story/moments.lua, which fills this in (the two need each other)

local function H(h, m) return h * 60 + (m or 0) end

---------------------------------------------------------------------------
-- What has been done
---------------------------------------------------------------------------
local function own(state, id) return state.hope ~= nil and state.hope.id == id and state.hope.scope ~= nil and state.hope.scope ~= "no" end

-- Minutes spent on a campus moment, and how many times it was done. `today`
-- counts only this day. Building alone gets less done than with the team, and
-- the team is there when the time was booked ahead (`worth`).
M.ALONE = 0.7
function M.spent(state, id, today)
  local minutes, times = 0, 0
  for _, d in ipairs(state.exec.moments) do
    if d.id == id and (not today or d.day == state.day) then minutes, times = minutes + (d.minutes or 60), times + 1 end
  end
  return minutes, times
end
function M.worth(state, id)
  local n = 0
  for _, d in ipairs(state.exec.moments) do
    if d.id == id then n = n + (d.minutes or 60) * ((id == "hope_build" and not d.booked) and M.ALONE or 1) end
  end
  return math.floor(n + 0.5)
end
-- Enough of one thing for one day: it cannot all be done the night before.
M.A_DAY = 120
local function times(state, id) local _, n = M.spent(state, id); return n end

local function task(state, key)
  for _, t in ipairs(state.tasks) do if t.key == key then return t end end
end
local function lower(s) return s:sub(1, 1):lower() .. s:sub(2) end

---------------------------------------------------------------------------
-- Things to do for it. `flex`: any length counts, up to `limit` minutes.
---------------------------------------------------------------------------
local function between(state, first, last) return state.day >= first and state.day <= last end

M.moments = {
  { id = "hope_form", hope = "career", place = "career", label = "Work on the application", minutes = 60, flex = true, limit = 240, stress = 0.2,
    from = H(8), to = H(22), hint = "For the internship",
    when = function(state) return between(state, state.hope.open, state.hope.close) end,
    texts = { "The easy boxes are filled in. The question \"why you?\" is still empty.", "A first statement. It says \"passionate\" twice; both go.",
      "Now it sounds like a person wrote it, and that person is you.", "One last read, out loud. It is as good as you can make it." } },
  { id = "hope_build", hope = "build", place = "student", label = "Build with the team", minutes = 60, flex = true, limit = 600, stress = 0.2,
    from = H(8), to = H(22), hint = "Alone; booked ahead, the team is there",
    when = function(state) return between(state, state.hope.open, state.hope.final) end,
    texts = { "Priya draws boxes on the whiteboard. One of them has your name in it.", "Your part talks to Mei's part for the first time. It says \"error\", but it says it.",
      "Something on the screen moves when you press the button. Everybody cheers at a rectangle.", "You throw away half of yesterday and it gets better.",
      "It starts to look like the drawing on the whiteboard." } },
  { id = "hope_question", hope = "grades", place = "library", label = "Work on the extra question", minutes = 60, flex = true, limit = 180, stress = 0.3,
    from = H(8), to = H(22), hint = "For Dr Rahman's prize",
    when = function(state) return between(state, state.hope.open, state.hope.final - 1) end,
    texts = { "Nobody has a neat answer to this one. That is rather the point.", "You find the paper everybody quotes, and the page where it goes wrong.",
      "Two pages of your own. You would defend every line of them." } },
  { id = "hope_room", hope = "balance", place = "student", label = "Book the common room", minutes = 30, max = 1, stress = 0,
    from = H(9), to = H(18), hint = "Weekdays, for games night", weekdays = true,
    when = function(state) return state.hope.scope == "big" and state.day < state.hope.final end,
    texts = { "There is a form. There is always a form. The common room is yours." } },
  { id = "hope_invite", hope = "balance", place = "home", label = "Ask people along", minutes = 30, max = 3, stress = -0.3,
    from = H(9), to = H(22), hint = "For games night; three days' notice", once_a_day = true,
    when = function(state) return state.day <= state.hope.final end,
    texts = { "Sam knows everybody on the corridor. Four of them say yes.", "Mei brings two people from her course into it.", "Even Chris says he will come, \"if there are crisps\"." } },
  { id = "hope_food", hope = "balance", place = "home", label = "Shop and cook ahead", minutes = 60, max = 1, stress = 0,
    from = H(9), to = H(21), hint = "In the two days before", missing = "Only in the two days before",
    when = function(state) return between(state, state.hope.final - 2, state.hope.final) end,
    texts = { "Two bags, one pan big enough for a small army, and crisps for Chris." } },
}

local mine = {}
for _, m in ipairs(M.moments) do mine[m.id] = m end
-- Campus moments anybody can do that also help.
local ALSO = { career = { "cv", "mock", "employers" }, grades = { "polish", "feedback", "office_hour" }, build = {}, balance = { "society", "cook", "coffee" } }
local also = {}
for id, list in pairs(ALSO) do also[id] = {}; for _, k in ipairs(list) do also[id][k] = true end end

-- Is this one of the aspiration's own moments, and open at the moment? Returns
-- nil when it is none, true, or false with a reason (nil: say nothing).
function M.open(state, m)
  if not m.hope then return nil end
  if not own(state, m.hope) or state.hope.out then return false end
  if not m.when(state) then return false, m.missing end
  local minutes, n = M.spent(state, m.id)
  if m.id == "hope_build" and state.hope.need and M.worth(state, m.id) >= state.hope.need then return false, "Finished: nothing left to build" end
  if m.flex and minutes >= M.limit(state, m) then return false, "Finished: as long as it needs to be" end
  if m.flex and M.spent(state, m.id, true) >= M.A_DAY then return false, "Enough for one day" end
  if m.id == "hope_build" and state.baseline then -- not alone in the morning when the team meets in the evening
    for _, s in ipairs(state.baseline.slots) do
      if s.item == M.KEY and s.day == state.day and s.start > state.minute then return false, "The team meets at " .. clock.fmt(s.start) .. " today" end
    end
  end
  if m.once_a_day then
    for _, d in ipairs(state.exec.moments) do if d.id == m.id and d.day == state.day then return false, "Again tomorrow" end end
  end
  return n < (m.max or 99)
end

-- How much longer a piece of open length can go on, today and in all.
-- Building stops when everything is built, a short application at its length.
function M.limit(state, m) return m.id == "hope_form" and state.hope.scope == "small" and 120 or m.limit end
function M.left(state, m)
  local left = math.min(M.limit(state, m) - M.spent(state, m.id), M.A_DAY - M.spent(state, m.id, true))
  if m.id == "hope_build" and state.hope.need then
    left = math.min(left, math.ceil((state.hope.need - M.worth(state, m.id)) / 15) * 15)
  end
  return left
end

-- Does time spent on this belong to the aspiration?
function M.counts(state, id)
  return state.hope ~= nil and (mine[id] ~= nil and mine[id].hope == state.hope.id or (also[state.hope.id] or {})[id] == true)
end

---------------------------------------------------------------------------
-- The four of them
---------------------------------------------------------------------------
local function hours(m) return clock.hm(math.floor(m / 15) * 15) end

local function on_time_piece(state)
  local t = state.hope.piece and task(state, state.hope.piece)
  return t and compare.on_time(t) and t or nil
end

M.list = {
  career = {
    name = "a summer internship", short = "Internship", book = "Internship application", hours = "Good applications took others about 4 hours, plus practice",
    preview = function(h) return { "Applications open on day " .. h.open .. " and close on day " .. h.close .. ". If yours is good enough, an interview follows between day 11 and day 13, at a time you choose.",
      "Two hours a day at most, and they tire you like study. The CV clinic and the practice interview at the Career Centre (weekdays, 9:00 to 17:00) help too." } end,
    parts = function(state, scope)
      return { { label = "application", have = M.spent(state, "hope_form"), want = scope == "small" and 120 or 240, time = true },
        { label = "practice", have = math.min(1, times(state, "mock")) + math.min(1, times(state, "cv")) + math.min(1, times(state, "employers")),
          want = scope == "small" and 1 or 2 } }
    end,
    -- the short version aims for the reserve list and says so
    small = "good",
    outcome = function(state, level)
      if level == "top" then return "They stop asking questions and start explaining where your desk would be. The internship is yours." end
      if level == "good" and state.hope.scope == "small" then return "Short, and good for its length. You are first on the reserve list, which is what you came for." end
      if level == "good" then return "A good conversation, and an honest answer: somebody else was better prepared. You are first on the reserve list, and they mean it." end
      return "They are kind about it. You had not expected the question about teamwork, and now you know it is coming."
    end,
    -- it can end before anybody meets them
    ended = function(h) return not h.placed and (h.marks.withdrew and "Withdrew from the internship" or "Missed the internship deadline") or nil end,
    reserve = "A place on the reserve list", won = "Got the internship", tried = "Applied for the internship",
  },
  build = {
    name = "something to show at demo night", short = "Demo night", book = "Hackathon build", hours = "Small ideas took others 4 hours each, big ones 8",
    preview = function(h) return { "On day " .. h.open .. " Priya's team chooses an idea, small or big. Demo night is on day " .. h.final .. ", " .. clock.fmt(h.at) .. ". Whatever works by then is what you show.",
      "Two hours a day at most, and they tire you like study. The team works around the hours you book now; at other times you build alone, and an hour gets you as far as 40 minutes with them." } end,
    parts = function(state) return { { label = "built", have = M.worth(state, "hope_build"), want = state.hope.need, time = true } } end,
    small = "top",
    outcome = function(state, level)
      local marks = state.hope.marks
      if level == "top" and marks.more then return "It works, and so does the extra feature nobody else thought of. People queue to try it. Somebody films it." end
      if level == "top" and state.hope.scope == "big" then return "It works, all of it, in front of sixty people. Somebody asks if they can use it. Priya cannot stop grinning." end
      if level == "top" then return "Small, and it works the first time. The big idea at the next table crashes twice. \"Next time we do more,\" says Priya. \"But we finished.\"" end
      if level == "good" then return "Part of it runs and the rest is a slide. People clap for both. About " ..
        clock.hm(math.ceil((state.hope.need - M.worth(state, "hope_build")) / 15) * 15) .. " more would have finished it." end
      return "There is nothing that runs, so you show the whiteboard. The idea gets a laugh and a lot of questions."
    end,
    reserve = "Half a demo, honestly shown", won = "Showed something that works at demo night", tried = "Took a drawing to demo night",
  },
  grades = {
    name = "Dr Rahman's prize", short = "The prize", book = "Extra question", hours = "The extra question took others about 3 hours",
    preview = function(h) return { "On day " .. h.open .. " Dr Rahman asks who wants to enter a piece of coursework for the prize. It has to be on time, and there is an extra question to answer. Prize evening is on day " .. h.final .. ", " .. clock.fmt(h.at) .. ".",
      "A piece finished early can still be polished in the library. The question tires you like study." } end,
    parts = function(state)
      local t = state.hope.piece and task(state, state.hope.piece)
      local rewritten = state.hope.marks.revised and 60 or 0 -- stands in for polishing, or else for an hour of the question
      return { { label = "on time", have = on_time_piece(state) and 1 or 0, want = 1 },
        { label = "polished", have = t and (t.polished or rewritten > 0) and 1 or 0, want = 1 },
        { label = "extra question", have = M.spent(state, "hope_question") + (t and t.polished and rewritten or 0), want = 180, time = true } }
    end,
    small = "top",
    needs = function(state) return on_time_piece(state) ~= nil end,
    outcome = function(state, level)
      local t = on_time_piece(state)
      if not t then return "Only pieces handed in on time were read. You listen to the winners, and recognise a question you had half answered." end
      if level == "top" then return "Dr Rahman reads out one paragraph and does not say whose it is. Then he does. The prize for the " .. lower(t.title) .. " is yours." end
      if level == "good" then return "A commendation for the " .. lower(t.title) .. ", and a note in the margin: \"This last thought deserved another page.\"" end
      return "The " .. lower(t.title) .. " was sound. The prize went to people who took the extra question further."
    end,
    reserve = "A commendation from Dr Rahman", won = "Won Dr Rahman's prize", tried = "Entered for Dr Rahman's prize",
  },
  balance = {
    name = "a games night with friends", short = "Games night", book = "Games night", hours = "Asking people, a room and food: about 2 to 3 hours in all",
    preview = function(h) return { "On day " .. h.open .. " Sam wants to host an evening before the end of term, around day " .. h.final .. ". It needs people, food and perhaps a room, each at its own time.",
      "Ask people at least three days ahead, or many will be busy. Evenings with friends before then help too." } end,
    parts = function(state, scope)
      local big = scope ~= "small"
      local out = { { label = "people asked", have = M.invited(state), want = big and 3 or 2 },
        { label = "food", have = times(state, "hope_food"), want = 1 },
        { label = "time with friends", have = M.campus.thread(state, "friends"), want = big and 2 or 1 } }
      if big then table.insert(out, 2, { label = "room", have = times(state, "hope_room"), want = 1 }) end
      return out
    end,
    small = "top",
    outcome = function(state, level)
      if level == "top" and state.hope.scope == "big" then return "Fourteen people, one table, three arguments about rules. At midnight Priya is still explaining why she did not cheat." end
      if level == "top" then return "Six of you around a table for four. Sam's curry, your terrible bluffing, and nobody looks at a phone." end
      if level == "good" then return "Fewer than you hoped, and nobody wants to leave. \"Same again next term,\" says Mei." end
      return "You and Sam, a pack of cards and too few chairs filled. You laugh about it, and agree on who asks people next time."
    end,
    reserve = "A small games night", won = "Hosted a games night people will remember", tried = "Tried to host a games night",
  },
}

-- People asked in good time: two days' notice counts, later is a maybe (half).
function M.invited(state)
  local n = 0
  for _, d in ipairs(state.exec.moments) do
    if d.id == "hope_invite" then n = n + (d.day <= state.hope.final - 3 and 1 or 0.5) end
  end
  return math.floor(n)
end

function M.spec(state) return state.hope and M.list[state.hope.id] or nil end

-- How it will end, from the same targets the player is shown and nothing else:
-- all of them is the best ending, about two thirds the middle one. A small
-- version has smaller targets, and `small` says what they lead to.
local GOOD = 0.6
local function share(parts)
  local got, all = 0, 0
  for _, p in ipairs(parts) do
    local unit = p.time and 60 or 1
    got, all = got + math.min(p.have, p.want) / unit, all + p.want / unit
  end
  return got / math.max(all, 0.01)
end
function M.level(state)
  local spec, scope = M.spec(state), state.hope.scope
  if spec.needs and not spec.needs(state) then return "try" end
  local got = share(spec.parts(state, scope))
  if scope == "small" then
    if got >= 1 then return spec.small end
    return got >= GOOD and spec.small == "top" and "good" or "try"
  end
  return got >= 1 and "top" or (got >= GOOD and "good" or "try")
end

---------------------------------------------------------------------------
-- Dates: seeded, clear of the fixed commitments, and known while planning
---------------------------------------------------------------------------
local function clear(state, day, start, len)
  local plan = state.baseline or state.plan
  for _, s in ipairs(plan.slots) do
    if s.fixed and s.day == day and s.start < start + len and s.finish > start then return false end
  end
  for _, o in ipairs(state.overlays) do if o.day == day and o.start < start + len and o.finish > start then return false end end
  return true
end
local function first_clear(state, days, starts, len)
  for _, start in ipairs(starts) do
    for _, day in ipairs(days) do if clear(state, day, start, len) then return day, start end end
  end
  return days[1], starts[1]
end

-- `roll(n)` returns 1..n from the aspiration's own sequence of draws.
function M.new(state, roll)
  if not M.list[state.profile.focus] then return nil end
  local h = { id = state.profile.focus, marks = {}, open = 1 + roll(2) }
  if h.id == "career" then
    h.close = 6 + roll(2)
    h.mid = h.close + 1
    h.final, h.at, h.len = 12, H(14), 60
  else
    local days = { grades = { 13, 12, 14 }, build = { 11, 12, 10, 13 }, balance = { 12, 13, 11 } }
    local list = days[h.id]
    if roll(2) == 2 then list[1], list[2] = list[2], list[1] end
    h.len = h.id == "balance" and 180 or (h.id == "build" and 120 or 60)
    h.final, h.at = first_clear(state, list, { H(18), H(17), H(19), H(16) }, h.len)
    h.mid = h.final - (h.id == "build" and 4 or 5)
  end
  return h
end

-- The timetable entry to book for it.
function M.item(state)
  local spec, h = M.spec(state), state.hope
  if not spec then return nil end
  -- hours outside these could not be used for it
  local closes = h.id == "career" and h.close or (h.id == "grades" and h.final - 1 or (h.id == "balance" and h.final + 1 or h.final))
  return { key = M.KEY, title = spec.book, kind = "optional", place = nil, estimate = 60, opens = h.open, closes = closes,
    from = h.id == "balance" and H(9) or H(8), to = H(22) }
end

function M.preview(state)
  local spec = M.spec(state)
  return spec and { title = spec.name, lines = spec.preview(state.hope), hours = spec.hours } or nil
end

---------------------------------------------------------------------------
-- The two decisions on the way. Built when they are asked, from the dates.
---------------------------------------------------------------------------
local WEEKDAY = clock.weekday_name

local function finale(state, title, day, start, len)
  return { day_offset = day - state.day, start = start, finish = start + len, title = title, hope = true }
end

-- Its evening, moved to another hour if something was promised for that one.
local function evening(state)
  local h = state.hope
  if not clear(state, h.final, h.at, h.len) then
    for _, at in ipairs({ H(18), H(17), H(19), H(16) }) do if clear(state, h.final, at, h.len) then h.at = at; break end end
  end
  return h.at
end

local BEATS = {
  career_open = { title = "The internship opens", build = function(state)
    return "Mr Okafor: \"The internship is open until day " .. state.hope.close .. ". Most people spend about four hours on it, and practise twice. A short version can still put you on the reserve list.\"",
      { { id = "big", label = "Go for it properly", minutes = 10, scope = "big", note = "About 4 h by day " .. state.hope.close .. ", and two practice steps. Aims for the internship",
          outcome = "You take the folder. The application is yours to fit in before day " .. state.hope.close .. "." },
        { id = "small", label = "Aim for a short version", minutes = 10, scope = "small", note = "About 2 h by day " .. state.hope.close .. ", and one practice step. Aims for the reserve list",
          outcome = "Two good hours, then. You mark day " .. state.hope.close .. " on the folder." },
        { id = "no", label = "Not this semester", minutes = 0, scope = "no", note = "Keeps those hours free", outcome = "Mr Okafor nods. \"It opens every term.\"" } }
  end },
  career_mid = { title = "An answer from the internship", build = function(state)
    if M.spent(state, "hope_form") < 105 then
      return "Mr Okafor: \"They closed the list, and yours was not far enough along. It happens to busy people. Shall we look at it together, so the next one is half done?\"",
        { { id = "learn", label = "Go through it with him", minutes = 30, mark = "learned", out = "try", outcome = "Half an hour, three crossed-out sentences and one good one. The next application starts from here." },
          { id = "leave", label = "Leave it for now", minutes = 0, out = "try", outcome = "You put the folder away. It will keep." } }
    end
    local options, seen = {}, 0
    for _, try in ipairs({ { 11, H(10) }, { 11, H(14) }, { 12, H(10) }, { 12, H(14) }, { 13, H(10) }, { 12, H(16) } }) do
      if seen < 2 and try[1] > state.day and clear(state, try[1], try[2], 60) and (seen == 0 or options[1].overlay.day_offset ~= try[1] - state.day) then
        seen = seen + 1
        options[seen] = { id = "slot" .. seen, label = "Day " .. try[1] .. ", " .. WEEKDAY(try[1]) .. " at " .. clock.fmt(try[2]), minutes = 5,
          overlay = finale(state, "Internship interview", try[1], try[2], 60),
          outcome = "It is in the diary, on top of your timetable. There is still time for a practice interview." }
      end
    end
    options[#options + 1] = { id = "no", label = "Withdraw, the term is full enough", minutes = 0, out = "try", mark = "withdrew",
      outcome = "You thank them and say so plainly. They keep your name." }
    return "Mr Okafor: \"They want to meet you! An hour, on campus. Which one suits you?\"", options
  end },
  build_open = { title = "Priya has an idea", build = function(state)
    local h = state.hope
    local night = finale(state, "Demo night", h.final, evening(state), h.len)
    return "Priya: \"Demo night is on day " .. h.final .. ". There is a small idea, about four hours each. And there is the big one. Eight each, at least.\"",
      { { id = "big", label = "The big one", minutes = 15, scope = "big", need = 480, overlay = night, note = "About 8 h by day " .. h.final, outcome = "Priya draws it across the whole whiteboard. It is glorious. It is a lot." },
        { id = "small", label = "The small one, finished", minutes = 15, scope = "small", need = 240, overlay = night, note = "About 4 h by day " .. h.final, outcome = "\"Small and finished,\" says Priya, and writes it at the top of the board." },
        { id = "no", label = "Not this semester", minutes = 0, scope = "no", note = "Keeps those hours free", outcome = "Priya finds somebody. You promise to come and clap." } }
  end },
  build_mid = { title = "Halfway to demo night", build = function(state)
    local h = state.hope
    local done = M.worth(state, "hope_build")
    if done < h.need * 0.5 then
      local less = math.max(180, math.ceil((done + 60) / 15) * 15)
      return "Priya: \"We are behind. " .. hours(done) .. " of about " .. hours(h.need) .. " each. Honest question: what do we do?\"",
        { { id = "cut", label = "Cut it down to what matters", minutes = 30, need = math.min(h.need, less), mark = "cut", note = "About " .. hours(math.max(0, math.min(h.need, less) - done)) .. " left to do",
            outcome = "Half the whiteboard is wiped clean. What is left could actually be finished." },
          { id = "chris", label = "Ask Chris to take a part", minutes = 45, need = math.max(180, h.need - 120), note = "Saves you about two hours", outcome = "It takes a while to explain, and then Chris takes two hours of it off your hands." },
          { id = "push", label = "Keep the whole idea", minutes = 0, note = "About " .. hours(h.need - done) .. " left to do", outcome = "\"All right,\" says Priya, and does not quite look at the calendar." } }
    end
    return "Priya: \"We are on track! " .. hours(done) .. " in. There is one more thing we could add. Or we could just make it solid.\"",
      { { id = "solid", label = "Make it solid", minutes = 10, mark = "solid", outcome = "Nobody ever regretted the boring choice the night before." },
        { id = "more", label = "Add the extra feature", minutes = 10, need = h.need + 120, mark = "more", note = "About 2 h more. If it is not done in time, part of the demo will not run", outcome = "Everybody's eyes light up. The to-do list gets longer again." } }
  end },
  grades_open = { title = "Dr Rahman's extra question", build = function(state)
    local options = {}
    for _, key in ipairs({ "essay", "lab", "group" }) do
      local t = task(state, key)
      if t and #options < 2 and t.status ~= "done" and t.due < state.hope.final and t.due > state.day then
        options[#options + 1] = { id = key, label = "Enter the " .. lower(t.title) .. " (due day " .. t.due .. ")", minutes = 10, scope = "big", piece = key,
          note = "On time, polished, plus about 3 h of your own", outcome = "Dr Rahman writes your name on a list that is shorter than you expected." }
      end
    end
    options[#options + 1] = { id = "no", label = "Not this semester", minutes = 0, scope = "no", note = "Keeps those hours free", outcome = "\"Another time,\" says Dr Rahman, and sounds as if he means it." }
    return "Dr Rahman: \"One piece of your coursework can go in for the prize. It must be on time, and there is a question at the end that nobody has to answer. Prize evening is day " .. state.hope.final .. ".\"", options
  end },
  grades_mid = { title = "A note from Dr Rahman", build = function(state)
    local t = task(state, state.hope.piece)
    if t and compare.on_time(t) then
      return "Dr Rahman: \"I have read your " .. lower(t.title) .. ". One paragraph is nearly very good. You may still change it, if you have the time.\"",
        { { id = "revise", label = "Rewrite the paragraph now", minutes = 60, mark = "revised", note = t.polished and "Counts as an hour of the extra question" or "Counts as polishing it", outcome = "An hour for eleven lines. They are the best eleven lines in it." },
          { id = "keep", label = "Leave it as it is", minutes = 0, outcome = "It says what you meant. You let it stand." } }
    end
    local options = {}
    for _, key in ipairs({ "lab", "group" }) do
      local o = task(state, key)
      if o and key ~= state.hope.piece and #options < 1 and o.status ~= "overdue" and o.due >= state.day and o.due < state.hope.final then
        options[1] = { id = "switch", label = "Enter the " .. lower(o.title) .. " instead", minutes = 10, piece = key, mark = "switched", note = "Due day " .. o.due,
          outcome = "He crosses out one title and writes another. A second chance, with a date on it." }
      end
    end
    options[#options + 1] = { id = "keep", label = t and t.status ~= "done" and t.due >= state.day and "Stay with it" or "Leave it at that", minutes = 0, outcome = "You thank him for asking." }
    return "Dr Rahman: \"The " .. (t and lower(t.title) or "piece") .. " is not with me yet. Do you still want to enter it?\"", options
  end },
  balance_open = { title = "Sam wants to host", build = function(state)
    return "Sam: \"One evening before everybody disappears. The common room and half the corridor? Or just our table? Somebody has to do it, and it is us.\"",
      { { id = "big", label = "The common room", minutes = 10, scope = "big", note = "A room, three rounds of asking and food: about 3 h", outcome = "Sam is already making a list. Your name is next to most of it." },
        { id = "small", label = "Just our table", minutes = 10, scope = "small", note = "Two rounds of asking and food: about 2 h", outcome = "\"Six people and one pan,\" says Sam. \"That we can do.\"" },
        { id = "no", label = "Not this semester", minutes = 0, scope = "no", note = "Keeps those hours free", outcome = "Sam shrugs. \"Next term, then. I am not doing it alone.\"" } }
  end },
  balance_mid = { title = "Which evening?", build = function(state)
    local h, options = state.hope, {}
    for _, day in ipairs({ h.final - 1, h.final, h.final + 1 }) do
      if day > state.day and day <= state.days and clear(state, day, h.at, h.len) then
        options[#options + 1] = { id = "day" .. day, label = "Day " .. day .. ", " .. WEEKDAY(day) .. " from " .. clock.fmt(h.at), minutes = 5, final = day,
          overlay = finale(state, "Games night", day, h.at, h.len), outcome = "Sam sends it round before anybody can change their mind." }
      end
    end
    options[#options + 1] = { id = "off", label = "Call it off", minutes = 0, out = "try", outcome = "Sam understands. The list goes on the fridge, for next term." }
    return "Sam: \"People are asking which evening. They will keep it free, so it has to be one we can keep.\"", options
  end },
}

local PREFIX = "hope_"
-- The bare entry (its title), for ids of this module; nil for everything else.
function M.beat(id)
  local b = type(id) == "string" and id:sub(1, #PREFIX) == PREFIX and BEATS[id:sub(#PREFIX + 1)]
  return b and { id = id, title = b.title, kind = "optional", hope = true, options = {} } or nil
end

-- The whole situation as it stands: text, and options in the form that
-- story/events.lua describes.
function M.situation(state, id)
  local ev = M.beat(id)
  if not ev or not state.hope then return nil end
  ev.text, ev.options = BEATS[id:sub(#PREFIX + 1)].build(state)
  return ev
end

-- The decision that is due today, or nil. One that did not come up in time is
-- asked the next day.
function M.due(state)
  local h = state.hope
  if not h or h.out then return nil end
  local seen = state.seen
  if state.day >= h.open and not h.scope and state.day <= h.open + 3 and not seen[PREFIX .. h.id .. "_open"] then return PREFIX .. h.id .. "_open" end
  if h.scope and h.scope ~= "no" and not seen[PREFIX .. h.id .. "_mid"] then
    local day = h.mid
    if h.id == "grades" then
      local t = task(state, h.piece)
      day = t and t.due + 1 or h.mid
    end
    if state.day >= day and state.day < h.final then return PREFIX .. h.id .. "_mid" end
  end
  return nil
end

-- A minute today at which it can be asked: the first that is not at a commitment.
function M.ask_at(state)
  for at = H(8, 30), H(21), 30 do if clear(state, state.day, at, 30) then return at end end
  return H(21)
end

-- What a choice changes here (sim.lua applies time, overlays and stress).
function M.choose(state, option)
  local h = state.hope
  h.scope = option.scope or h.scope
  h.need = option.need or h.need
  h.piece = option.piece or h.piece
  h.final = option.final or h.final
  if option.mark then h.marks[option.mark] = state.day end
  if option.overlay then h.final, h.at = state.day + option.overlay.day_offset, option.overlay.start; h.placed = true end
  if option.out then h.out = option.out end
  -- the prize evening is known from the start
  if h.id == "grades" and option.scope == "big" then return { overlay = finale(state, "Prize evening", h.final, evening(state), h.len) } end
end

---------------------------------------------------------------------------
-- Doing it
---------------------------------------------------------------------------
-- What booked time for it goes to now, or nil: whatever is open and fits,
-- one-off steps first, then the long piece. `available(m)` is the campus rule.
function M.step(state, room, available)
  if not state.hope or state.hope.out or not state.hope.scope or state.hope.scope == "no" then return nil end
  local moments = M.campus
  local long
  local function good(m) return m and available(state, m) == true end
  for _, m in ipairs(M.moments) do
    if m.hope == state.hope.id then
      if m.flex then long = m elseif good(m) and m.minutes <= room then return m end
    end
  end
  for _, id in ipairs(state.hope.id == "career" and ALSO.career or {}) do
    local m = moments.get(id)
    if good(m) and m.minutes <= room and (id ~= "mock" or M.spent(state, "hope_form") >= 120) then return m end
  end
  if long and good(long) and room >= 15 then return long end
  if state.hope.id == "grades" or state.hope.id == "balance" then
    for _, id in ipairs(ALSO[state.hope.id]) do
      local m = moments.get(id)
      if good(m) and m.minutes <= room then return m end
    end
  end
  return nil
end

-- The last evening is over: what came of it. Told once, kept in state.hope.out.
function M.finish(state)
  state.hope.out = M.level(state)
  return M.spec(state).outcome(state, state.hope.out)
end

-- What it is called afterwards.
local OUT = { top = "won", good = "reserve", try = "tried" }

-- Parts for the progress line, whether it was reached, and one line for later.
function M.status(state)
  local h, spec = state.hope, M.spec(state)
  if not spec or not h.scope or h.scope == "no" then return nil end
  return { name = spec.name, short = spec.short, parts = spec.parts(state, h.scope), reached = h.out == "top", out = h.out,
    result = h.out and (spec.ended and spec.ended(h) or (h.out == "top" and h.marks.more and "Showed more than anybody expected at demo night") or spec[OUT[h.out]]) or nil }
end

-- Where its hours came from, by what the locked timetable said at the time.
function M.hours(state)
  local out = { total = 0, booked = 0, free = 0, buffer = 0, study = 0 }
  for _, g in ipairs(state.exec.segments) do
    if g.type == "rest" and M.counts(state, g.key) then
      local n = g.finish - g.start
      local pool = g.pool == "own" and "booked" or (g.pool == "buffer" and "buffer" or (g.pool == "displaced" and "study" or "free"))
      out.total, out[pool] = out.total + n, out[pool] + n
    end
  end
  return out
end

-- The reflection after the semester: how it ended, where the time came from,
-- and the one thing about planning worth taking along.
function M.reflect(state)
  local s = M.status(state)
  if not s then return nil end
  local h, h2, lines = M.hours(state), state.hope, {}
  if h.total > 0 then
    local bits = {}
    if h.booked > 0 then bits[#bits + 1] = clock.hm(h.booked) .. " booked before the semester" end
    if h.free > 0 then bits[#bits + 1] = clock.hm(h.free) .. " found in free time" end
    if h.buffer > 0 then bits[#bits + 1] = clock.hm(h.buffer) .. " out of contingency" end
    if h.study > 0 then bits[#bits + 1] = clock.hm(h.study) .. " instead of something planned" end
    lines[#lines + 1] = "It took " .. clock.hm(h.total) .. ": " .. table.concat(bits, ", ") .. "."
  else lines[#lines + 1] = "It got no time of its own this semester." end
  local late = 0
  for _, t in ipairs(state.tasks) do if not t.unplanned and not compare.on_time(t) then late = late + 1 end end
  if s.out == "top" and late > 0 then lines[#lines + 1] = "Something gave way for it: " .. late .. (late == 1 and " assignment was" or " assignments were") .. " late or unfinished. Worth it? Only you can say."
  elseif s.out == "top" and h.booked * 2 >= h.total then lines[#lines + 1] = "The hours were there because you had booked them. That is what a plan is for."
  elseif s.out == "top" then lines[#lines + 1] = "You found the hours as you went along. A fuller semester might not have them to spare; booked hours are there either way."
  elseif s.out == "good" and h2.scope == "small" and h2.id == "career" then lines[#lines + 1] = "You set a smaller goal and met it. That is planning too."
  elseif state.hope.marks.cut then lines[#lines + 1] = "Cutting it down halfway was sound. Choosing the smaller version at the start would have saved more."
  elseif h.booked == 0 then lines[#lines + 1] = "None of it was booked ahead. Next time, put its hours on the timetable before you lock it."
  elseif state.hope.marks.missed then lines[#lines + 1] = "You were somewhere else on day " .. h2.final .. " at " .. clock.fmt(h2.at) .. ". Two promises for one hour: one of them is lost."
  elseif late == 0 then lines[#lines + 1] = "Your coursework was safe, so there was room for a little more of this."
  else lines[#lines + 1] = "Coursework and this wanted the same hours. A smaller version is a choice too." end
  return { title = s.result or ("Hoped for " .. s.name), lines = lines, out = s.out }
end

return M
