-- One number that stands for everything in a save. It notices accidental
-- damage that still reads as a valid file, such as a single flipped bit; it is
-- not protection against somebody editing their own save, and needs none.
local M = {}

local PRIME = 2147483647

local function mix(h, text)
  for i = 1, #text do h = (h * 31 + text:byte(i)) % PRIME end
  return h
end

local function word(v)
  if type(v) == "number" then return string.format("n%.14g", v) end
  return type(v):sub(1, 1) .. tostring(v)
end

-- Tables have no order, so the parts are added up; each part carries its own
-- path from the top, so two values cannot trade places unnoticed.
local function walk(t, from)
  local total = 1
  for k, v in pairs(t) do
    local at = mix(from, word(k) .. "/")
    total = (total + (type(v) == "table" and walk(v, at) or mix(at, word(v)) * 7 + 3)) % PRIME
  end
  return total
end

function M.of(t) return walk(t, 17) end

-- The same for a list that only ever grows at its end: entries seen before are
-- not read again, so a long history costs nothing on every save.
local seen = setmetatable({}, { __mode = "k" })
function M.of_list(list)
  local total = 1
  for i, v in ipairs(list) do
    -- an entry that later gives up its full record is read once more
    local s = seen[v]
    if not s or s.record ~= v.record then
      s = { record = v.record, sum = walk(v, 17) }
      seen[v] = s
    end
    total = mix(total, i .. ":" .. s.sum)
  end
  return total
end

return M
