-- PROTOTYPE (branch experiment/assignment-steps). Big assignments fall into
-- steps that follow each other. Two of the steps have to wait for something
-- outside the student: comments on a draft come back the next morning, and a
-- group project is put together only after the team has met. Both are known
-- while planning. Working on the assignment works on its current step, so there
-- is nothing extra to press. What a step really took is known when it is done,
-- long before the whole assignment is: an early sign that a guess is off.
--
-- item.steps  (timetable): { title, share, wait, estimate }, the player's guesses
-- task.steps  (running):   { title, wait, need, estimate, day, minute }
-- The last step's need is whatever is left, so events that change the whole
-- task's effort need to know nothing about steps.
local clock = require "story.clock"

local M = {}

M.DEF = {
  essay = { { title = "Research", share = 0.35 }, { title = "Write", share = 0.45 }, { title = "Revise", share = 0.20, wait = "comments" } },
  project = { { title = "Plan", share = 0.15 }, { title = "First version", share = 0.45 }, { title = "Finish", share = 0.40, wait = "feedback" } },
  group = { { title = "Own part", share = 0.55 }, { title = "Put together", share = 0.45, wait = "meeting" } },
}
M.RULE = {
  comments = "Comments on the draft come back the morning after it is done. Only then can you revise.",
  feedback = "Feedback on the first version comes the morning after it is done. Only then can you finish.",
  meeting = "It is put together after the team meets. Come without your own part, and that takes 45 min longer.",
}
M.UNPREPARED = 45
M.MEETING = 60 -- minutes

local function snap(v) return math.floor(v / clock.STEP + 0.5) * clock.STEP end

-- Splits `total` by weights into quarters of an hour, each at least one.
function M.split(total, weights)
  local sum, out, used = 0, {}, 0
  for _, w in ipairs(weights) do sum = sum + w end
  for i = 1, #weights - 1 do
    out[i] = math.max(clock.STEP, math.min(snap(total * weights[i] / sum), total - used - clock.STEP * (#weights - i)))
    used = used + out[i]
  end
  out[#weights] = total - used
  return out
end

-- The steps of an item for planning, with first guesses, or nil.
function M.for_item(key, estimate)
  local def = M.DEF[key]
  if not def then return nil end
  local shares, out = {}, {}
  for i, d in ipairs(def) do shares[i] = d.share end
  local guess = M.split(estimate, shares)
  for i, d in ipairs(def) do out[i] = { title = d.title, share = d.share, wait = d.wait, estimate = guess[i] } end
  return out
end

-- Real minutes of each step: the usual share, a fifth more or less. draw() gives 0..1.
function M.needs(key, need, draw)
  local w = {}
  for i, d in ipairs(M.DEF[key] or {}) do w[i] = d.share * (0.8 + 0.4 * draw()) end
  return #w > 0 and M.split(need, w) or nil
end

function M.for_task(item, needs)
  if not (item.steps and needs) then return nil end
  local out = {}
  for i, s in ipairs(item.steps) do out[i] = { title = s.title, wait = s.wait, estimate = s.estimate, need = needs[i] } end
  return out
end

-- A changed guess for the whole keeps the proportions between the steps.
function M.rescale(item)
  if not item.steps then return end
  local w = {}
  for i, s in ipairs(item.steps) do w[i] = s.estimate end
  for i, e in ipairs(M.split(item.estimate, w)) do item.steps[i].estimate = e end
end

-- How far the task is when step i is done.
local function finish_of(task, i)
  local n, sum = #task.steps, 0
  if i == n then return task.need end
  for k = 1, i do sum = sum + task.steps[k].need end
  return math.min(sum, task.need - clock.STEP * (n - i))
end
M.finish_of = finish_of

function M.current(task)
  if not task.steps then return nil end
  for i = 1, #task.steps do if task.done < finish_of(task, i) then return i end end
  return #task.steps
end

-- The rule as it applies to this plan, with the day of the meeting.
function M.rule(plan, item)
  local wait = item.steps[#item.steps].wait
  local m = wait == "meeting" and M.meeting(plan)
  return m and M.RULE.meeting:gsub("the team meets", "the team meets on day " .. m.day .. ", " .. clock.fmt(m.start), 1) or M.RULE[wait]
end

local function meeting(plan)
  for _, s in ipairs(plan.slots) do if s.item == "meeting" then return s end end
end
M.meeting = meeting

-- Why the task cannot be worked on right now, or nil.
function M.waiting(state, task)
  if not task.steps or task.status == "done" then return nil end
  local i = M.current(task)
  local s, before = task.steps[i], task.steps[i - 1]
  if not (s.wait and before and task.done >= finish_of(task, i - 1)) then return nil end
  if s.wait ~= "meeting" then
    if (before.day or 0) >= state.day then return (s.wait == "comments" and "the comments on your draft come" or "feedback on the first version comes") .. " tomorrow morning" end
  elseif not task.met then
    local m = state.baseline and meeting(state.baseline)
    if m and (state.day < m.day or (state.day == m.day and state.minute < m.finish)) then
      return "the team meets on day " .. m.day .. " at " .. clock.fmt(m.start)
    end
  end
  return nil
end

-- The furthest the task can get before it has to wait.
function M.limit(task)
  if not task.steps then return task.need end
  local n = #task.steps
  for i = M.current(task), n - 1 do
    if task.steps[i + 1].wait and not (task.steps[i + 1].wait == "meeting" and task.met) then return finish_of(task, i) end
  end
  return task.need
end

-- Notes the steps that are done by now; returns the last one newly done.
function M.reach(state, task)
  local new
  for i, s in ipairs(task.steps or {}) do
    if not s.day and task.done >= finish_of(task, i) then
      s.day, s.minute, s.took = state.day, state.minute, finish_of(task, i) - (i > 1 and finish_of(task, i - 1) or 0)
      new = i
    end
  end
  return new
end

-- Steps read from a save: complete, or left out.
function M.clean(list, fields)
  if type(list) ~= "table" or #list == 0 then return nil end
  for _, s in ipairs(list) do
    if type(s) ~= "table" or type(s.title) ~= "string" then return nil end
    for _, f in ipairs(fields) do if type(s[f]) ~= "number" then return nil end end
    for _, f in ipairs({ "day", "minute", "took" }) do if type(s[f]) ~= "number" then s[f] = nil end end
  end
  return list
end

-- A meeting that went by without the student counts as soon as it is over.
function M.settle(state, task)
  local m = task and task.steps and not task.met and state.baseline and meeting(state.baseline)
  if m and (state.day > m.day or (state.day == m.day and state.minute >= m.finish)) then return M.meet(state, task, false) end
end

-- What a meeting without the own part still costs, or nil.
function M.regret(task)
  if not task.unprepared or task.status == "done" then return nil end
  return (task.met == "absent" and "the team met without you" or "your part was not ready for the meeting") .. ", so it takes " .. clock.hm(task.unprepared) .. " longer"
end

-- The team has met, or the hour has passed without the student.
function M.meet(state, task, there)
  if not task or not task.steps or task.met then return nil end
  local ready = task.done >= finish_of(task, 1)
  task.met = there and (ready and "ready" or "unready") or "absent"
  if task.status == "done" then return "The slides were finished already. A short meeting." end
  if there and ready then return "Your part was ready, so the pieces fit. Now they can be put together." end
  -- kept apart from the work itself: it says nothing about the guess
  task.need, task.unprepared = task.need + M.UNPREPARED, M.UNPREPARED
  return (there and "Your part was not ready, so the team could only talk about it." or "The team met without you.") ..
    " Putting it together will take " .. clock.hm(M.UNPREPARED) .. " longer."
end

-- Booked minutes from day `first` to day `last` that fell into a wait: the hours
-- were there, but there was nothing to do in them yet.
M.WAIT = { comments = "the comments on your draft", feedback = "feedback on the first version", meeting = "the team meeting" }
function M.waste(state, task, first, last)
  if not task.steps then return 0 end
  local n, sum = #task.steps, 0
  local before, wait = task.steps[n - 1], task.steps[n].wait
  if not (wait and before.day) then return 0, wait end
  local m = wait == "meeting" and meeting(state.baseline)
  for _, s in ipairs(state.baseline.slots) do
    if s.item == task.key and s.day >= (first or 1) and s.day <= (last or state.days) then
      local from = s.day > before.day and s.start or (s.day == before.day and math.max(s.start, before.minute) or s.finish)
      local waits = wait ~= "meeting" and s.day == before.day or (m and (s.day < m.day or (s.day == m.day and s.start < m.start)))
      if waits then sum = sum + math.max(0, s.finish - from) end
    end
  end
  return sum, wait
end

-- What the player's own guesses say will go wrong with the waiting, in words.
function M.warnings(plan, item)
  if not item.steps then return {} end
  local slots, out = {}, {}
  for _, s in ipairs(plan.slots) do if s.item == item.key then slots[#slots + 1] = s end end
  table.sort(slots, function(a, b) if a.day ~= b.day then return a.day < b.day end return a.start < b.start end)
  local first = 0 -- the guess for everything before the wait
  for i, s in ipairs(item.steps) do if s.wait then break end first = first + s.estimate end
  local m = meeting(plan)
  if item.steps[#item.steps].wait == "meeting" and m then
    local before = 0
    for _, s in ipairs(slots) do if s.day < m.day or (s.day == m.day and s.start < m.start) then before = before + s.finish - s.start end end
    if before < first then
      out[1] = item.title .. ": " .. (before > 0 and ("only " .. clock.hm(before)) or "nothing") .. " booked before the team meets on day " .. m.day ..
        ". Your own part needs " .. clock.hm(first) .. " by your guess."
    elseif #slots > 0 and slots[#slots].day <= m.day and (slots[#slots].day < m.day or slots[#slots].start < m.start) then
      out[1] = item.title .. ": nothing booked after the team meets on day " .. m.day .. ". Putting it together needs " .. clock.hm(item.estimate - first) .. " by your guess."
    elseif before > first then
      out[1] = item.title .. ": " .. clock.hm(before - first) .. " too much before the team meets on day " .. m.day .. ". That time will be left over."
    end
    return out
  end
  local total, day, lost = 0, nil, 0
  for _, s in ipairs(slots) do
    local len = s.finish - s.start
    if day then if s.day == day then lost = lost + len end
    else
      total = total + len
      if total >= first then day = s.day; lost = total - first end
    end
  end
  if lost > 0 then
    out[1] = item.title .. ": the " .. (item.steps[#item.steps].wait == "comments" and "draft" or "first version") .. " is done on day " .. day .. " by your guess, and " .. clock.hm(lost) .. " booked that day would have to wait for the comments."
  end
  return out
end

return M
