-- Guessing a piece of work part by part. The player says how long each part
-- will take before seeing what the work took anybody else; the parts together
-- are the first guess. They are a way to think while planning and nothing more:
-- the semester itself knows only the whole piece of work. Pure Lua.
local clock = require "story.clock"

local M = {}

M.MAX = 300 -- the longest a single part can be guessed

-- By title, because the variants of an assignment are done differently.
M.OF = {
  ["Problem set"] = { "Read the questions", "Solve them", "Check and write up" },
  ["Statistics worksheet"] = { "Read up on the method", "Work through the data", "Check and write up" },
  ["Coding exercise"] = { "Understand the task", "Write the code", "Test and fix it" },
  ["Essay draft"] = { "Read and take notes", "Outline", "Write", "Edit" },
  ["Short essay"] = { "Find sources", "Write", "Edit" },
  ["Case study"] = { "Gather the facts", "Analyse", "Write", "Edit" },
  ["Literature review"] = { "Find the sources", "Read them", "Write", "Edit" },
  ["Lab report"] = { "Sort out the data", "Make the figures", "Write", "Edit" },
  ["Field study write-up"] = { "Fill gaps in the notes", "Analyse", "Write", "Edit" },
  ["Data analysis report"] = { "Clean the data", "Analyse it", "Write", "Edit" },
  ["Group project slides"] = { "Agree who does what", "Make your part", "Put it together" },
  ["Group poster"] = { "Agree on the content", "Make your part", "Lay it out" },
  ["Team pitch"] = { "Agree on the story", "Prepare your part", "Rehearse together" },
  ["Revise for quiz"] = { "Go over the notes", "Practise questions", "Fix weak spots" },
  ["Revise for class test"] = { "Go over the notes", "Practise questions", "Fix weak spots" },
  ["Revise for midterm"] = { "Go over the notes", "Practise questions", "Fix weak spots" },
  ["Reading response"] = { "Read the chapters", "Write", "Edit" },
  ["Peer review"] = { "Read the draft", "Write your comments" },
  ["Short talk"] = { "Prepare", "Make the slides", "Rehearse" },
}

M.OF["Design project"] = { "Research", "Design it", "Build it", "Write it up" }
local REVISION = M.OF["Revise for midterm"]

for _, title in ipairs({ "Midterm revision", "Statistics revision", "History revision", "Physics revision" }) do M.OF[title] = REVISION end

function M.titles(item)
  return M.OF[item.title] or { "Prepare", "Do the work", "Check it" }
end

-- Minutes for part i, or nil while it has not been guessed.
function M.get(item, i)
  local v = item.parts and item.parts[i]
  return v and v > 0 and v or nil
end

-- All parts together, and how many have no time yet.
function M.total(item)
  local sum, open = 0, 0
  for i = 1, #M.titles(item) do
    local v = M.get(item, i)
    if v then sum = sum + v else open = open + 1 end
  end
  return sum, open
end

-- Sets one part. Once every part has a time, their sum is the guess.
function M.set(item, i, minutes)
  local titles = M.titles(item)
  if not titles[i] or type(minutes) ~= "number" or minutes ~= minutes then return nil, "That is not a valid estimate." end
  item.parts = item.parts or {}
  for k = 1, #titles do item.parts[k] = item.parts[k] or 0 end
  item.parts[i] = math.max(clock.STEP, math.min(M.MAX, math.floor(minutes / clock.STEP + 0.5) * clock.STEP))
  local sum, open = M.total(item)
  if open == 0 then item.estimate = sum end
  return true
end

-- Parts read from a save: a time (or 0) for each, or none at all.
function M.clean(item)
  if type(item) ~= "table" then return end
  if item.compared ~= true then item.compared = nil end
  local list = item.parts
  if list == nil then return end
  local good = type(list) == "table" and #list == #M.titles(item)
  for _, v in ipairs(good and list or {}) do good = good and type(v) == "number" and v >= 0 and v <= M.MAX end
  if not good then item.parts = nil end
end

return M
