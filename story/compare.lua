-- What changed between two semesters, measured the same way both times. The
-- overall score mixes eight things and the assignments change, so these
-- figures say more about whether planning got better. Pure Lua.
local M = {}

-- The same rule as the score: a deadline an event moved earlier counts from
-- its original date.
local function on_time(t)
  if t.status ~= "done" then return false end
  return (t.finished_day or 0) <= t.due or (t.shifted_unavoidable == true and (t.finished_day or 0) <= (t.base_due or t.due))
end
M.on_time = on_time

local function metric(result, id)
  for _, m in ipairs(result.metrics or {}) do if m.id == id then return m.score end end
end

-- Plain numbers about a finished semester; small enough to carry in a save.
function M.measures(state)
  local r, need, guessed, late = state.result, 0, 0, 0
  for _, row in ipairs(r.rows or {}) do
    if row.status ~= "skipped" then need, guessed = need + row.need, guessed + (row.estimate or 0) end
  end
  for _, t in ipairs(state.tasks) do
    if not on_time(t) then late = late + 1 end
  end
  local e = r.estimation or { abs_error = 0, under = 0, over = 0 }
  return { overall = r.overall, error = need > 0 and math.floor(100 * e.abs_error / need + 0.5) or nil,
    guessed = guessed, needed = need, under = e.under, over = e.over, unplanned = r.pools and r.pools.unplanned or 0, late = late,
    reserved = r.pools and r.pools.buffer_planned or 0, used = r.pools and r.pools.buffer_used or 0,
    followed = metric(r, "adherence"), stress = math.floor(state.stats.peak_stress * 10 + 0.5) / 10 }
end

local function pct(v) return v .. "%" end
local function hours(v) return string.format("%.1f h", v / 60) end
local function plain(v) return tostring(v) end

-- key, label, how to print it, smallest change worth naming, +1 when more is better
local ROWS = {
  { "error", "Estimates off by", pct, 3, -1 },
  { "followed", "Followed the plan", plain, 5, 1 },
  { "unplanned", "Unplanned study", hours, 60, -1 },
  { "late", "Late or unfinished", plain, 1, -1 },
  { "stress", "Highest stress", plain, 0.5, -1 },
  { "overall", "Overall score", plain, 3, 1 },
}

-- Rows of { label, before, now, verdict } for the measures both semesters have.
function M.rows(before, now)
  local out = {}
  for _, r in ipairs(ROWS) do
    local a, b = before[r[1]], now[r[1]]
    if type(a) == "number" and type(b) == "number" then
      local verdict = "similar"
      if math.abs(b - a) >= r[4] then verdict = (b - a) * r[5] > 0 and "better" or "worse" end
      out[#out + 1] = { id = r[1], label = r[2], before = r[3](a), now = r[3](b), verdict = verdict }
    end
  end
  return out
end

-- The player's own guesses, semester by semester: the last `most` that were
-- finished, as { semester, guessed, needed }, and what they come to together.
-- Facts only: how much to change the next guess is for the player to decide.
function M.notebook(history, most)
  local rows, guessed, needed = {}, 0, 0
  for i, h in ipairs(history or {}) do
    local m = type(h) == "table" and type(h.measures) == "table" and h.measures or {}
    if type(m.guessed) == "number" and type(m.needed) == "number" and m.guessed > 0 and m.needed > 0 then
      rows[#rows + 1] = { semester = i, guessed = m.guessed, needed = m.needed }
      if #rows > (most or 3) then table.remove(rows, 1) end
    end
  end
  if #rows == 0 then return nil end
  for _, r in ipairs(rows) do guessed, needed = guessed + r.guessed, needed + r.needed end
  local ratio = needed / guessed
  return rows, math.abs(ratio - 1) < 0.08 and "In all: close to your guesses." or
    ("In all: " .. string.format("%.1f", ratio) .. " times your guesses.")
end

-- One sentence for the results screen, or nil without an earlier semester.
function M.headline(before, now)
  if type(before) ~= "table" or type(before.error) ~= "number" or type(now.error) ~= "number" then return nil end
  local d = before.error - now.error
  local text = "Your estimates were off by " .. now.error .. "%; last semester it was " .. before.error .. "%"
  if d >= 3 then return text .. ". Closer.", "better" end
  if d <= -3 then return text .. ". Further off.", "worse" end
  return text .. ".", "similar"
end

return M
