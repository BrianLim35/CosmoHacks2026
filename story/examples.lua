-- What the same kind of work took five fictional students last year. This is
-- what a planner really has to go on: not a known range, but other people's
-- times, some quick and some slow. The five are spread evenly over what the
-- work can take (one from each fifth of it, at random inside the fifth), so
-- their middle is a fair guess whatever the seed, and they come from their own
-- random sequence, so they say nothing about how long it will take this time.
local clock = require "story.clock"

local M = {}

M.NAMES = { "Amira", "Ben", "Chidi", "Dana", "Elif" }

-- Returns { { name, minutes }, ... } from quickest to slowest, or nil for an
-- item saved without a range.
function M.times(seed, item)
  local t = item and item.typical
  if type(t) ~= "table" or type(t.lo) ~= "number" or type(t.hi) ~= "number" then return nil end
  local h, text = 5381, "examples:" .. seed .. ":" .. item.key
  for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483629 end
  local function draw() h = (h * 16807 + 11) % 2147483647; return h / 2147483647 end
  draw(); draw()
  local names = {}
  for i, n in ipairs(M.NAMES) do names[i] = n end
  for i = #names, 2, -1 do
    local j = 1 + math.floor(draw() * i)
    names[i], names[j] = names[j], names[i]
  end
  local out, n = {}, #names
  for i = 1, n do
    local v = t.lo + (i - 1 + draw()) / n * (t.hi - t.lo)
    out[i] = { name = names[i], minutes = math.floor(v / 15 + 0.5) * 15 }
  end
  return out
end

-- The one in the middle: as many were quicker as were slower.
function M.middle(times) return times and times[math.ceil(#times / 2)].minutes or nil end

-- "4 h 30 min, 5 h, 6 h 15 min, 7 h and 8 h"
function M.text(times)
  local bits = {}
  for i, e in ipairs(times) do bits[i] = clock.hm(e.minutes) end
  return table.concat(bits, ", ", 1, #bits - 1) .. " and " .. bits[#bits]
end

return M
