-- Simulated time of day for the fictional semester. One clock only: integer
-- minutes since midnight, plus the day number. Pure Lua, no rendering.
local M = {}

M.WAKE = 420        -- 07:00, the student wakes
M.WIND_DOWN = 1380  -- 23:00, working later counts as a late night
M.MIDNIGHT = 1440   -- the day ends here
M.PLAN_FROM = 360   -- earliest minute a timetable slot may start (06:00)
M.STEP = 15         -- timetable granularity in minutes

local WEEKDAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

function M.fmt(minute)
  minute = math.floor(minute)
  return string.format("%02d:%02d", math.floor(minute / 60), minute % 60)
end

-- "2 h 30 min", "45 min", "3 h"
function M.hm(minutes)
  minutes = math.floor(minutes + 0.5)
  local h, m = math.floor(minutes / 60), minutes % 60
  if h == 0 then return m .. " min" end
  if m == 0 then return h .. " h" end
  return h .. " h " .. m .. " min"
end

function M.hours(minutes)
  local h = minutes / 60
  return (h == math.floor(h)) and tostring(math.floor(h)) or string.format("%.1f", h)
end

-- Seconds of screen transition for an activity of `minutes`: short, capped at
-- one second whatever the duration, and none with reduced motion.
function M.transition_seconds(minutes, reduced)
  if reduced then return 0 end
  return math.min(1.0, 0.3 + (minutes / 600) * 0.7)
end

function M.weekday(day) return (day - 1) % 7 + 1 end
function M.weekday_name(day) return WEEKDAYS[M.weekday(day)] end
function M.is_weekend(day) return M.weekday(day) >= 6 end

function M.valid_time(minute)
  return type(minute) == "number" and minute == math.floor(minute) and minute >= 0 and minute <= M.MIDNIGHT
end

function M.daypart(minute)
  if minute < 300 then return "night" end
  if minute < 720 then return "morning" end
  if minute < 1020 then return "afternoon" end
  if minute < 1260 then return "evening" end
  return "night"
end

-- Scene tint and distant haze by time of day, as {r,g,b} multipliers (1 = the
-- baked daytime colours). Interpolated so the light changes smoothly.
local KEYS = {
  { 0,    { 0.38, 0.42, 0.62 }, { 0.10, 0.12, 0.24 } },
  { 360,  { 0.62, 0.62, 0.80 }, { 0.45, 0.50, 0.70 } },
  { 420,  { 1.00, 0.92, 0.82 }, { 0.92, 0.84, 0.80 } }, -- a clear early start: the first thing a player sees
  { 600,  { 1.00, 1.00, 1.00 }, { 0.67, 0.85, 0.95 } },
  { 960,  { 1.00, 0.97, 0.88 }, { 0.72, 0.84, 0.92 } },
  { 1110, { 1.00, 0.78, 0.60 }, { 0.95, 0.66, 0.50 } },
  { 1230, { 0.62, 0.58, 0.80 }, { 0.30, 0.28, 0.48 } },
  { 1440, { 0.38, 0.42, 0.62 }, { 0.10, 0.12, 0.24 } },
}

-- How far lamps and windows show, 0 by day to 1 at night.
function M.glow(minute)
  minute = minute % M.MIDNIGHT
  if minute < 360 or minute >= 1230 then return 1 end
  if minute < 480 then return (480 - minute) / 120 end
  if minute < 1020 then return 0 end
  return (minute - 1020) / 210
end

function M.light(minute)
  minute = math.max(0, math.min(M.MIDNIGHT, minute))
  for i = 2, #KEYS do
    local a, b = KEYS[i - 1], KEYS[i]
    if minute <= b[1] then
      local f = (minute - a[1]) / (b[1] - a[1])
      local tint, haze = {}, {}
      for c = 1, 3 do
        tint[c] = a[2][c] + (b[2][c] - a[2][c]) * f
        haze[c] = a[3][c] + (b[3][c] - a[3][c]) * f
      end
      return tint, haze
    end
  end
  return KEYS[#KEYS][2], KEYS[#KEYS][3]
end

return M
