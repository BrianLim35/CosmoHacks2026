-- Experiment: four ways a first timetable can be offered. Which one a build
-- uses is `[atlas] quick_plan` in game.project (A when it is missing).
--   A  everything: coursework, contingency after each last session, evenings
--   B  the hours of coursework and evenings; contingency is left out
--   C  as B, and what is left to decide is named and marked
--   D  no whole plan: a suggestion for one piece of work at a time
local clock = require "story.clock"
local timetable = require "story.timetable"

local M = { MODES = { A = true, B = true, C = true, D = true } }

function M.mode()
  local set = sys and sys.get_config_string and sys.get_config_string("atlas.quick_plan", "A") or "A"
  return M.MODES[set] and set or "A"
end

local function strip(plan)
  for i = #plan.slots, 1, -1 do
    local item = timetable.find(plan, plan.slots[i].item)
    if item and item.kind == "buffer" then table.remove(plan.slots, i) end
  end
end

function M.draft(plan, days, capacity, mode)
  local ok, reason = timetable.autoplan(plan, days, capacity)
  if ok and (mode == "B" or mode == "C") then strip(plan) end
  if ok and mode == "C" then plan.draft = true end -- its questions stay until they are settled
  return ok, reason
end

-- What a rough draft leaves to the student, most important first. Each entry:
-- text, and what to look at (item key or day).
function M.open_decisions(plan, days, capacity, reserve)
  local out = {}
  -- asked until there is some, and once more while it covers less than ordinary overruns
  local spare = timetable.total_of_kind(plan, "buffer")
  if spare == 0 then out[#out + 1] = { text = "How much contingency?", item = "buffer" }
  elseif reserve and spare < reserve * 0.85 then out[#out + 1] = { text = "Contingency " .. clock.hm(spare) .. ". Enough?", item = "buffer" } end
  local heavy, most = nil, 0
  for day = 1, days do
    local load = timetable.day_load(plan, day)
    if load > most then heavy, most = day, load end
  end
  if heavy and most >= math.min(capacity, 180) then
    out[#out + 1] = { text = "Day " .. heavy .. ": " .. clock.hm(most) .. ", too full?", day = heavy }
  end
  for _, item in ipairs(plan.items) do
    if item.kind == "task" then
      local last = 0
      for _, s in ipairs(plan.slots) do if s.item == item.key then last = math.max(last, s.day) end end
      if last >= item.due - 1 and last > 0 then
        out[#out + 1] = { text = item.title:match("^%S+") .. ": ends late?", item = item.key, day = last }
        break
      end
    end
  end
  return out
end

-- D: books what is missing of one piece of work, on its lightest days, and
-- touches nothing else. For contingency: half an hour after a last session.
function M.place(plan, days, capacity, key, add)
  local item = timetable.find(plan, key)
  if not item then return 0 end
  local booked = 0
  if item.kind == "task" then
    local left = item.estimate - timetable.scheduled(plan, key)
    local last = math.max(1, math.min(days, item.due - 1))
    while left > 0 do
      local block, best, load_best, at = math.min(90, left), nil, nil, nil
      for day = math.min(item.opens or 1, last), last do
        local load = timetable.day_load(plan, day)
        if load + block <= capacity and (not best or load < load_best) then
          for _, start in ipairs({ 540, 780, 840, 1080, 480, 900, 1140, 1200 }) do
            if timetable.check(plan, day, start, start + block, days) then best, load_best, at = day, load, start; break end
          end
        end
      end
      if not best then break end
      add(key, best, at, at + block)
      left, booked = left - block, booked + block
    end
  end
  return booked
end

return M
