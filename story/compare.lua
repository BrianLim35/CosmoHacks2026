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
    followed = metric(r, "adherence"), margin = metric(r, "contingency"), stress = math.floor(state.stats.peak_stress * 10 + 0.5) / 10 }
end

local function pct(v) return v .. "%" end
local function plain(v) return tostring(v) end

-- Study outside the timetable as a share of the work there was: semesters
-- differ in how much work they hold, so hours alone would compare the wrong thing.
local function outside(m)
  return type(m.unplanned) == "number" and type(m.needed) == "number" and m.needed > 0 and math.floor(100 * m.unplanned / m.needed + 0.5) or nil
end
local function read(m, id)
  if id == "outside" then return outside(m) end
  return type(m[id]) == "number" and m[id] or nil
end

-- key, label, how to print it, smallest change worth naming, +1 when more is
-- better. The overall score is not among them: it depends on the assignments.
local ROWS = {
  { "error", "Guesses off by", pct, 3, -1 },
  { "followed", "Followed the plan", plain, 5, 1 },
  { "outside", "Unplanned study", pct, 5, -1 },
  { "margin", "Contingency score", plain, 5, 1 },
  { "late", "Late or unfinished", plain, 1, -1 },
  { "stress", "Highest stress", plain, 0.5, -1 },
}

-- Rows of { label, before, now, verdict } for the measures both semesters have.
function M.rows(before, now)
  local out = {}
  for _, r in ipairs(ROWS) do
    local a, b = read(before, r[1]), read(now, r[1])
    if a and b then
      local verdict = "similar"
      if math.abs(b - a) >= r[4] then verdict = (b - a) * r[5] > 0 and "better" or "worse" end
      out[#out + 1] = { id = r[1], label = r[2], before = r[3](a), now = r[3](b), verdict = verdict }
    end
  end
  return out
end

-- One of those measures in print, or nil when that semester does not have it.
function M.show(id, measures)
  for _, r in ipairs(ROWS) do
    if r[1] == id then
      local v = read(measures, id)
      return v and r[3](v)
    end
  end
end

-- Which semester of which student an entry of the history was. The place in
-- the list says neither: semesters given up and other students are in it too.
function M.semester_of(h)
  local n = h.semester or (type(h.record) == "table" and (h.record.semester or 1))
  return type(n) == "number" and n or nil
end

-- The semesters this student finished one after the other just before
-- semester `now`, oldest first: { semester, measures }.
function M.finished(history, name, now)
  local out, want = {}, now - 1
  for i = #(history or {}), 1, -1 do
    local h = history[i]
    if type(h) == "table" then
      if want < 1 or h.name ~= name then break end
      if not h.unfinished and M.semester_of(h) == want then
        if type(h.measures) ~= "table" or type(h.measures.error) ~= "number" then break end
        table.insert(out, 1, { semester = want, measures = h.measures })
        want = want - 1
      end
    end
  end
  return out
end

-- How much work the semester before had against this one, as words to put after
-- its score, so two scores are not read as better and worse by themselves.
function M.workload(before, now)
  if type(before) ~= "table" or type(before.needed) ~= "number" or type(now.needed) ~= "number" or before.needed <= 0 then return "" end
  local ratio = now.needed / before.needed
  if ratio > 1.12 then return ", with less work to do" end
  if ratio < 0.88 then return ", with more work to do" end
  return ", with about as much work"
end

-- What several semesters in a row have in common, in one sentence, or nil.
-- list: measures, oldest first. A habit is worth more than a single result.
function M.pattern(list)
  local n = #list
  if n < 2 then return nil end
  local function lean(m)
    if type(m.guessed) ~= "number" or type(m.needed) ~= "number" or m.guessed <= 0 or m.needed <= 0 then return 0 end
    local r = m.needed / m.guessed
    return r >= 1.1 and 1 or (r <= 1 / 1.1 and -1 or 0)
  end
  local way, run = lean(list[n]), 1
  while run < n and lean(list[n - run]) == way do run = run + 1 end
  local function errors(fits)
    for i = 2, n do if not (type(list[i].error) == "number" and type(list[i - 1].error) == "number" and fits(list[i - 1].error, list[i].error)) then return false end end
    return true
  end
  local closer = errors(function(a, b) return a - b >= 3 end)
  if way ~= 0 and run >= 2 then
    return (run == 2 and "Twice" or "Three times") .. " in a row your guesses were too " .. (way > 0 and "low" or "high") ..
      (closer and ", but closer each time." or ". That is a habit you can plan for.")
  end
  if closer and n >= 3 then return "Your guesses got closer every semester." end
  if n >= 3 and errors(function(_, b) return b <= 15 end) and (list[1].error or 99) <= 15 then return "Three semesters of close guesses. That is skill, not luck." end
  -- how the contingency went, twice running
  local a, b = list[n - 1], list[n]
  local function used(m, fits) return type(m.reserved) == "number" and type(m.used) == "number" and m.reserved >= 60 and fits(m.used / m.reserved, m.reserved) end
  local function full(share) return share >= 0.95 end
  local function idle(share, kept) return share <= 0.15 and kept >= 180 end
  if used(a, full) and used(b, full) then return "Twice in a row all of your contingency was used. A little more would find work." end
  if used(a, idle) and used(b, idle) then return "Twice in a row most of your contingency stayed unused. Is it in the right place?" end
  return nil
end

-- The player's own guesses, semester by semester: the last `most` that were
-- finished, as { semester, guessed, needed }, and what they come to together.
-- Facts only: how much to change the next guess is for the player to decide.
function M.notebook(history, most)
  local rows, guessed, needed = {}, 0, 0
  for i, h in ipairs(history or {}) do
    local m = type(h) == "table" and type(h.measures) == "table" and h.measures or {}
    if type(m.guessed) == "number" and type(m.needed) == "number" and m.guessed > 0 and m.needed > 0 then
      rows[#rows + 1] = { semester = M.semester_of(h) or i, name = h.name, guessed = m.guessed, needed = m.needed }
      if #rows > (most or 3) then table.remove(rows, 1) end
    end
  end
  if #rows == 0 then return nil end
  for _, r in ipairs(rows) do guessed, needed = guessed + r.guessed, needed + r.needed end
  local ratio = needed / guessed
  return rows, math.abs(ratio - 1) < 0.08 and "In all: close to your guesses." or
    ("In all: " .. string.format("%.1f", ratio) .. " times your guesses.")
end

-- The same as a number: how many times longer the work took than guessed, over
-- how many semesters. nil without a finished semester.
function M.record(history, most)
  local rows, guessed, needed = M.notebook(history, most), 0, 0
  if not rows then return nil end
  for _, r in ipairs(rows) do guessed, needed = guessed + r.guessed, needed + r.needed end
  return needed / guessed, #rows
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
