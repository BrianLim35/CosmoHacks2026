-- Things worth doing around the campus when there is time for them. Each one
-- belongs to a place, has opening hours and can only be done a few times, so
-- a free afternoon is a choice between them rather than a button to repeat.
-- None is required and none adds to the score: they spend time, change stress,
-- can make an assignment go a little faster, open later situations
-- (story/events.lua) and count towards what the student hopes for.
--
-- Data and pure rules only; story/sim.lua runs them on the clock.
local clock = require "story.clock"
local compare = require "story.compare"
local aspirations = require "story.aspirations"

local M = {}

local function H(h, m) return h * 60 + (m or 0) end

-- The most urgent unfinished assignment among `keys` with some work in it.
local function under_way(state, keys)
  local best
  for _, t in ipairs(state.tasks) do
    if keys[t.key] and t.status ~= "done" and t.done >= 60 and (not best or t.due < best.due) then best = t end
  end
  return best
end

local DRAFTS = { essay = true, lab = true, group = true }
local PROBLEMS = { problem_set = true, quiz = true }

-- A finished assignment that can still be improved before its deadline.
local function to_polish(state)
  for _, t in ipairs(state.tasks) do
    if t.status == "done" and not t.polished and not t.unplanned and compare.on_time(t)
      and state.day <= t.due then return t end
  end
  return nil
end

-- thread: what it counts towards. rest: a real pause (counts as a rest day).
-- texts: the outcome of the first, second, third time.
M.list = {
  { id = "feedback", place = "library", thread = "study", label = "Show Ms Ortega your draft", minutes = 30, stress = -0.3, max = 2,
    gap = 2, from = H(9), to = H(18), weekdays = true, hint = "May save rework later",
    needs = function(state) return under_way(state, DRAFTS) end, missing = "Bring a draft with an hour of work in it",
    helps = 45, texts = {
      "She circles two paragraphs that repeat each other. The {task} should need less rework now.",
      "\"Better than last time.\" She points out one gap, and how to close it, in the {task}." } },
  { id = "polish", place = "library", thread = "study", label = "Polish finished work", minutes = 60, stress = 0.3, max = 3, gap = 0,
    from = H(8), to = H(22), hint = "Only before its deadline",
    needs = to_polish, missing = "Needs work that is finished and not yet due", polish = true, texts = {
      "You go through the {task} once more, slowly, fix three clumsy places and hand in something you are proud of.",
      "A slow, careful pass over the {task}. It is noticeably better.",
      "By now you know what to look for. The {task} goes in clean." } },
  { id = "office_hour", place = "lecture", thread = "study", label = "Dr Rahman's office hour", minutes = 30, stress = -0.5, max = 2, gap = 2,
    from = H(12), to = H(17), weekdays = true, hint = "May unstick hard questions",
    needs = function(state) return under_way(state, PROBLEMS) end, missing = "Try the problem set or revision for an hour first",
    helps = 45, texts = {
      "He answers with a question, and suddenly the hard part of the {task} makes sense.",
      "You came with better questions this time. The {task} should go faster." } },
  { id = "cv", place = "career", thread = "career", label = "CV clinic with Mr Okafor", minutes = 60, stress = 0, max = 1, gap = 0,
    from = H(9), to = H(17), weekdays = true, hint = "Opens more career steps",
    texts = { "Two pages become one good one. \"Now it says what you did, not what you were near.\"" } },
  { id = "mock", place = "career", thread = "career", label = "Practice interview", minutes = 60, stress = 0.5, max = 1, gap = 0, after = "cv",
    from = H(9), to = H(17), weekdays = true, hint = "Nerve-racking, useful",
    texts = { "The first answer is a mess. The fourth is good. That is what practice is for." } },
  { id = "employers", place = "career", thread = "career", label = "Employer evening", minutes = 90, stress = 0.3, max = 1, gap = 0, after = "cv",
    from = H(17), to = H(20), on = { 4 }, on_text = "Thursdays", hint = "Thursday evenings",
    texts = { "Name badge, sparkling water, one conversation that actually goes somewhere." } },
  { id = "society", place = "student", thread = "friends", label = "Board games society", minutes = 90, stress = -1.5, max = 3, gap = 2, rest = true,
    from = H(17), to = H(22), on = { 2, 4, 6 }, on_text = "Tue, Thu, Sat", hint = "Tue, Thu and Sat evenings",
    texts = { "You lose badly to a first-year with a system. Priya saves you a seat for next time.",
      "They remember your name, and your terrible bluffing face.",
      "Priya asks if you would help run it next term. You belong here now." } },
  { id = "coffee", place = "work", thread = "friends", label = "Coffee with Jordan", minutes = 30, stress = -0.5, max = 3, gap = 3, rest = true,
    from = H(8), to = H(18), hint = "A short, proper pause",
    texts = { "Jordan slides over a mug that is definitely not a small. You talk about nothing much.",
      "\"The usual?\" You have a usual.",
      "Jordan is thinking of applying for a course. You swap advice, for once in the other direction." } },
  { id = "cook", place = "home", thread = "friends", label = "Cook dinner with Sam", minutes = 60, stress = -1, max = 3, gap = 3, rest = true,
    from = H(17), to = H(21), hint = "Evenings at the dorm",
    texts = { "The rice burns. The curry does not. Sam calls that a win.",
      "Sam has bought a second pan. This is getting serious.",
      "Half the corridor turns up for the smell and stays for the meal." } },
  { id = "match", place = "rec", thread = "friends", label = "Five-a-side with Coach Lee", minutes = 90, stress = -2, max = 2, gap = 1, rest = true,
    from = H(9), to = H(19), weekend = true, hint = "Weekends only", missing = "Not on that ankle",
    needs = function(state) local a = state.seen and state.seen.ankle; return not a or state.day - a.last >= 7 end,
    texts = { "You are not good. You are, however, loud, and the team wins by one.",
      "Coach Lee puts you in from the start this time. You sleep like a stone." } },
}

for _, m in ipairs(aspirations.moments) do M.list[#M.list + 1] = m end

local by_id = {}
for _, m in ipairs(M.list) do by_id[m.id] = m end
function M.get(id) return by_id[id] end

local function done_list(state) return state.exec and state.exec.moments or {} end

function M.count(state, id)
  local n, last = 0, nil
  for _, d in ipairs(done_list(state)) do
    if d.id == id then n, last = n + 1, d.day end
  end
  return n, last
end

-- Can this be done now? Returns true, or false and a short reason; nil when it
-- is used up and there is nothing left to say about it.
function M.available(state, m)
  local n, last = M.count(state, m.id)
  if m.max and n >= m.max then return nil end
  if m.hope then
    local open, why = aspirations.open(state, m)
    if not open then
      if why then return false, why end
      return nil
    end
  end
  if m.after then
    local first, day = M.count(state, m.after)
    if first == 0 then return false, "After the " .. (by_id[m.after].label:gsub(" with.*", "")) end
    if day == state.day then return false, "From tomorrow" end
  end
  if last and not m.hope and state.day - last < math.max(1, m.gap) then return false, "Again from day " .. (last + math.max(1, m.gap)) end
  if m.on then
    local today = false
    for _, weekday in ipairs(m.on) do today = today or clock.weekday(state.day) == weekday end
    if not today then return false, m.on_text .. ", " .. clock.fmt(m.from) .. "-" .. clock.fmt(m.to) end
  end
  if m.weekend and not clock.is_weekend(state.day) then return false, "Weekends only" end
  if m.weekdays and clock.is_weekend(state.day) then return false, "Weekdays only" end
  if state.minute < m.from or state.minute + m.minutes > m.to then
    return false, "Open " .. clock.fmt(m.from) .. "-" .. clock.fmt(m.to)
  end
  if m.needs and not m.needs(state) then return false, m.missing end
  return true
end

-- Everything that belongs to a place, open entries first.
function M.at(state, place)
  local open, shut = {}, {}
  for _, m in ipairs(M.list) do
    if m.place == place then
      local ok, why = M.available(state, m)
      if ok then open[#open + 1] = { spec = m }
      elseif ok == false then shut[#shut + 1] = { spec = m, why = why } end
    end
  end
  for _, e in ipairs(shut) do open[#open + 1] = e end
  return open
end

-- Records that it was done and applies what it changes. Returns the outcome.
-- What help saves is never shown as a number: the real effort stays hidden.
function M.complete(state, m, minutes, booked)
  local n = M.count(state, m.id)
  local task = m.needs and m.needs(state)
  if type(task) ~= "table" then task = nil end -- some only ask whether something happened
  if task and m.polish then task.polished = true end
  if task and m.helps then
    local need = math.max(math.min(task.need, task.done + clock.STEP), task.need - m.helps)
    -- remembered, so a sound estimate is not called too high because of the help
    task.helped = (task.helped or 0) + task.need - need
    task.need = need
  end
  state.exec.moments[#state.exec.moments + 1] = { id = m.id, day = state.day, minute = state.minute, minutes = minutes ~= m.minutes and minutes or nil, booked = booked }
  local text = m.texts[math.min(n + 1, #m.texts)]
  local title = task and (task.title:sub(1, 1):lower() .. task.title:sub(2)) or "work"
  return (text:gsub("{task}", function() return title end))
end

---------------------------------------------------------------------------
-- What the student hopes for (the profile's "Hoping for")
---------------------------------------------------------------------------
-- Event choices that count as time with friends or as a career step.
local EVENT_THREAD = {
  ["dinner:go"] = "friends", ["dinner:short"] = "friends", ["mei:walk"] = "friends", ["mei:study"] = "friends",
  ["chris_returns:dinner"] = "friends", ["chris_returns:swap"] = "friends",
  ["speaker:go"] = "career", ["interview:accept"] = "career",
}
local TASK_THREAD = { internship = "career", hackathon = "career", kickoff = "career" }

-- How often the student did something of this kind.
function M.thread(state, thread)
  local n = 0
  for _, d in ipairs(done_list(state)) do
    local m = by_id[d.id]
    if m and m.thread == thread then n = n + 1 end
  end
  for _, e in ipairs(state.exec.events) do
    if EVENT_THREAD[tostring(e.id) .. ":" .. tostring(e.option)] == thread then n = n + 1 end
  end
  for _, t in ipairs(state.tasks) do
    if t.status == "done" and TASK_THREAD[t.key] == thread then n = n + 1 end
  end
  if thread == "friends" then n = n + (state.exec.optional_done.social or 0) end
  return n
end

local function rest_days(state)
  local n = 0
  for _, times in pairs(state.exec.rested) do if type(times) == "number" and times > 0 then n = n + 1 end end
  return n
end

-- The hope as a list of { label, have, want }, and whether all are reached.
function M.hope(state)
  local focus = state.profile.focus
  local parts
  if state.hope then
    local s = aspirations.status(state)
    if not s then return { focus = focus, parts = {}, reached = false, name = aspirations.spec(state).name,
      note = state.hope.scope == "no" and "set aside this semester" or "you decide on day " .. state.hope.open } end
    for _, p in ipairs(s.parts) do p.have = math.min(p.have, p.want) end
    return { focus = focus, parts = s.parts, reached = s.reached, name = s.name, note = s.result }
  end
  if focus == "grades" then
    local on_time, total = 0, 0
    for _, t in ipairs(state.tasks) do
      if not t.unplanned then
        total = total + 1
        if compare.on_time(t) then on_time = on_time + 1 end
      end
    end
    parts = { { label = "on time", have = on_time, want = total }, { label = "extra care", have = M.thread(state, "study"), want = 2 } }
  elseif focus == "career" then
    parts = { { label = "career steps", have = M.thread(state, "career"), want = 3 } }
  else
    parts = { { label = "friends", have = M.thread(state, "friends"), want = 3 },
      { label = "rest breaks", have = rest_days(state), want = 5 } }
  end
  if state.practice then for _, p in ipairs(parts) do p.want = math.min(p.want, 1) end end -- three days hold no more
  local reached = true
  for _, p in ipairs(parts) do
    p.have = math.min(p.have, p.want)
    if p.have < p.want then reached = false end
  end
  return { focus = focus, parts = parts, reached = reached }
end

local HOPE_SHORT = { grades = "good grades", career = "a career start", balance = "balance", build = "balance" }
local HOPE_NAME = { grades = "good grades", career = "a career start", balance = "a balanced life", build = "a balanced life" }

function M.hope_line(state)
  local h = M.hope(state)
  local bits = {}
  if h.note then return "Hope for " .. h.name .. ": " .. h.note:sub(1, 1):lower() .. h.note:sub(2) .. "." end
  for _, p in ipairs(h.parts) do bits[#bits + 1] = p.label .. " " .. (p.time and (clock.hm(math.floor(p.have / 15) * 15) .. " of " .. clock.hm(p.want)) or (p.have .. "/" .. p.want)) end
  return "Hope for " .. (h.name or HOPE_SHORT[h.focus]) .. ": " .. table.concat(bits, ", ") .. (h.reached and ". Reached!" or "")
end

-- Up to five things worth remembering about a finished semester, best first.
function M.highlights(state)
  local out = {}
  local function add(text) if #out < 5 then out[#out + 1] = text end end
<<<<<<< HEAD
  local name, hope = state.profile.name, M.hope(state)
  if hope.name then
    if hope.note and state.hope.out then add(hope.note .. ".") end
  elseif hope.reached then add(name .. " hoped for " .. HOPE_NAME[hope.focus] .. ", and got there.") end
=======
  local hope = M.hope(state)
  if hope.reached then add("You hoped for " .. HOPE_NAME[hope.focus] .. ", and got there.") end
>>>>>>> experiment/semester-shapes
  local on_time, total, biggest = 0, 0, nil
  for _, t in ipairs(state.tasks) do
    total = total + 1
    if t.status == "done" then
      if compare.on_time(t) then on_time = on_time + 1 end
      if not biggest or t.done > biggest.done then biggest = t end
    end
  end
  if total > 0 and on_time == total then add("Every piece of work finished on time (" .. total .. " of " .. total .. ").") end
  if biggest and biggest.done > biggest.estimate + 60 and compare.on_time(biggest) then
    add(biggest.title .. " took " .. clock.hm(biggest.done - biggest.estimate) .. " more than expected, and was still on time.")
  elseif biggest and biggest.done >= 300 then add("You saw the " .. biggest.title:sub(1, 1):lower() .. biggest.title:sub(2) ..
    " through: " .. clock.hm(biggest.done) .. " of work.") end
  if M.count(state, "society") >= 3 then add("You became a regular at board games.") end
  if M.count(state, "match") >= 1 then add("You played five-a-side, loudly.") end
  if M.thread(state, "career") >= 2 then add("You took " .. M.thread(state, "career") .. " steps towards a career.") end
  if M.thread(state, "study") >= 2 then add("You asked for feedback and used it.") end
  if M.thread(state, "friends") >= 4 then add("You made time for friends " .. M.thread(state, "friends") .. " times.") end
  if state.stats.late_nights == 0 and total > 0 and on_time >= 1 then add("No late nights.") end
  if state.stats.peak_stress <= 3.5 and total > 0 and on_time >= 1 then add("You stayed calm from start to finish.") end
  return out
end

aspirations.campus = M
return M
