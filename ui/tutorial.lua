-- The practice semester's guide: one short card at a time, moved on by what
-- the player does, never by pressing "next". Pure rules and text; the campus
-- GUI draws the card and keeps practice apart from the real save.
local M = {}

M.DAYS = 3

-- s: { story, screen, args, visited, moved }. target: the button to point at.
M.STEPS = {
  { id = "walk", title = "Your campus", text = "Walk with W A S D or click the ground; Q and E turn the view. " ..
      "Go to the Atlas Board in the middle and press F. (Or press 3.)",
    done = function(s) return s.screen ~= nil or s.story ~= nil end },
  { id = "create", title = "A student to plan for", text = "Their course load, job and home life decide what is already in the diary. " ..
      "Pick anything: this is practice.", target = { "act:new", "action:board:1", "story:start" },
    done = function(s) return s.story ~= nil end },
  { id = "estimate", title = "Guess first", text = "How long will each assignment take? What others needed is a hint, not the answer. " ..
      "You find out how good your guess was by doing the work.", target = { "plan:next_task", "plan:to_timetable" },
    done = function(s) return s.story and (s.story.phase ~= "planning" or (s.args and s.args.step ~= nil and s.args.step ~= "estimates")) end },
  { id = "plan", title = "Book the time", text = "Quick plan books the study hours, some contingency (yellow) for work that " ..
      "runs over, and free evenings (green). Or add blocks yourself.", target = { "plan:auto" },
    done = function(s) return s.story and (s.story.phase ~= "planning" or M.has_study(s.story.plan)) end },
  { id = "lock", title = "Then it is locked", text = "Look it over, then lock it. From then on it cannot change, and it is what " ..
      "your planning is measured against.", target = { "plan:lock", "plan:to_confirm" },
    done = function(s) return s.story and s.story.phase ~= "planning" end },
  { id = "live", title = "Live the plan", text = "Start does the next thing. Follow keeps going until it needs you. " ..
      "Hours pass in a second, and nothing happens while you think.", target = { "act:follow", "act:start" },
    done = function(s) return s.story and (s.story.decision ~= nil or s.story.day > 1 or s.story.phase == "finished") end },
  { id = "decide", title = "Not to plan", text = "Work runs over and surprises arrive. No answer is always right: " ..
      "it depends on the time and energy left. Each choice says what it costs.",
    when = function(s) return s.story and s.story.decision ~= nil end,
    done = function(s) return s.story and s.story.decision == nil end },
  { id = "visit", early = true, title = "Free time on campus", text = "Press 1 for the campus. A number on a sign counts things to do there now: " ..
      "help with work, friends, career steps. Look inside one building.", target = { "nav:campus" },
    when = function(s) return s.story and s.story.phase == "locked" and s.story.decision == nil end,
    done = function(s) return s.visited or (s.story and s.story.phase == "finished") end },
  { id = "finish", title = "See it through", text = "Press 3 and carry on to the end of day 3. Friends and rest are good uses of time " ..
      "you have to spare; each choice tells you how much that is.", target = { "act:follow", "act:start", "nav:activities" },
    done = function(s) return s.story and s.story.phase == "finished" end },
  { id = "results", title = "How the plan held up", text = "Each bar compares the plan with what really happened. It scores the " ..
      "planning, not the student. A real semester is 14 days, and its lessons follow you into the next.",
    target = { "perf:next" }, done = function() return false end },
}

function M.has_study(plan)
  -- every assignment has some time, so the guide does not hurry on after one block
  local booked = {}
  for _, slot in ipairs(plan.slots) do booked[slot.item] = true end
  for _, item in ipairs(plan.items) do if item.kind == "task" and not booked[item.key] then return false end end
  return true
end

function M.new() return { seen = {} } end

-- The step to show now, with its number, or nil. Finished steps stay finished.
-- A step with a condition is shown when it applies and otherwise passed over.
function M.current(progress, s)
  for i, step in ipairs(M.STEPS) do
    if not progress.seen[step.id] then
      local applies = not step.when or step.when(s)
      if progress.shown == step.id or not step.when or step.early then
        if step.done(s) then progress.seen[step.id] = true end
      end
      if not progress.seen[step.id] and applies then
        progress.shown = step.id
        -- a surprise may come after a later step: the count never runs back
        progress.count = math.max(progress.count or 0, i)
        return step, progress.count
      end
    end
  end
  return nil
end

return M
