-- Small pictures of how a semester went. Each has a caption that says the main
-- thing in words, so nothing is told by the picture alone.
local theme = require "ui.theme"
local layout = require "ui.layout"
local clock = require "story.clock"

local M = {}

local PAPER = vmath.vector4(1, 1, 1, 0.75)
local BUSY, HEAVY = vmath.vector4(0.52, 0.64, 0.82, 1), vmath.vector4(0.86, 0.50, 0.36, 1)
local TRACK = vmath.vector4(0.85, 0.85, 0.82, 1)
local FULL_DAY, HEAVY_DAY = 600, 360 -- minutes: the top of the chart, and where a bar turns warm

-- The end-of-day records so far, oldest first: { day, load, stress }. load is
-- everything the day held: study, lectures and shifts.
function M.records(story)
  local out = {}
  for day = 1, story.days do
    local s = story.exec.settled[day]
    if type(s) == "table" then out[#out + 1] = { day = day, load = s.held and s.worked + s.held + (tonumber(s.hope) or 0) or tonumber(s.load) or 0, stress = tonumber(s.stress) } end
  end
  return out
end

function M.days_caption(records)
  local busiest, tense
  for _, r in ipairs(records) do
    if not busiest or r.load > busiest.load then busiest = r end
    if r.stress and (not tense or r.stress > tense.stress) then tense = r end
  end
  if busiest.load <= 0 then return "No study or commitments yet." end
  local text = "Bars: hours of study and commitments, most on day " .. busiest.day .. " (" .. clock.hm(math.floor(busiest.load + 0.5)) .. ")."
  if busiest.load > HEAVY_DAY then text = text .. " Orange: more than " .. clock.hm(HEAVY_DAY) .. "." end
  if tense then text = text .. " Dots: stress at bedtime, highest " .. string.format("%.1f", tense.stress) .. " of 10 on day " .. tense.day .. "." end
  return text
end

-- Hours and stress day by day. Returns the next y.
function M.days(ui, y, h, story)
  local records = M.records(story)
  if #records == 0 then return y end
  local gap = 3
  local w = (layout.WIDTH - gap * (story.days - 1)) / story.days
  local function middle(day) return layout.LEFT + (day - 1) * (w + gap) + w / 2 end
  for day = 1, story.days do ui:box(middle(day), y - h / 2, w, h, PAPER) end
  for _, r in ipairs(records) do
    local tall = math.max(2, math.min(1, r.load / FULL_DAY) * h)
    ui:box(middle(r.day), y - h + tall / 2, w - 6, tall, r.load > HEAVY_DAY and HEAVY or BUSY)
  end
  for _, r in ipairs(records) do
    if r.stress then ui:box(middle(r.day), y - h + 4 + (h - 8) * r.stress / 10, 7, 7, theme.ink) end
  end
  y = y - h - 4
  return y - layout.label(ui, y, M.days_caption(records), { font = "small", color = theme.muted }) - 4
end

-- How tense the student is, 0 to 10, in ten steps; its right end is at x.
function M.stress(ui, x, y, value)
  local color = value >= 6.5 and theme.red or (value >= 4 and theme.ochre or theme.green)
  for i = 1, 10 do
    ui:box(x - (10 - i) * 12 - 5, y, 10, 12, i <= math.floor(value + 0.5) and color or TRACK)
  end
end

-- Time worked against the player's own estimate, with the mark at the estimate.
function M.progress(ui, y, done, estimate, color)
  local most = math.max(done, estimate, 1)
  ui:box(layout.LEFT + layout.WIDTH / 2, y - 5, layout.WIDTH, 9, TRACK)
  if done > 0 then ui:box(layout.LEFT + layout.WIDTH * done / most / 2, y - 5, math.max(2, layout.WIDTH * done / most), 9, color) end
  if done > estimate then ui:box(layout.LEFT + layout.WIDTH * estimate / most, y - 5, 3, 15, theme.ink) end
  return y - 15
end

return M
