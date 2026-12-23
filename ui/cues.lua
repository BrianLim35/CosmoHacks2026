-- Which short sound, if any, a passage of time deserves. Sound only repeats
-- what the panel already says, so playing muted loses nothing.
local M = {}

function M.tasks_done(state)
  local n = 0
  for _, t in pairs(state.tasks or {}) do if t.status == "done" then n = n + 1 end end
  return n
end

-- done_before: tasks_done() before the time passed
function M.after(state, done_before)
  if state.phase == "finished" then return "results" end
  if state.decision and state.decision.kind == "event" then return "surprise" end
  if M.tasks_done(state) > done_before then return "done" end
  return nil
end

return M
