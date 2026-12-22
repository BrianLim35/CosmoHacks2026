-- Calendar dates as ISO strings ("2026-12-22"). Arithmetic uses day numbers
-- from the civil-calendar algorithm, so it is exact and independent of time
-- zones. Only today() reads the clock, and tests can override it.
local M = {}

local WEEKDAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local override

-- Days since 1970-01-01 for a proleptic Gregorian date.
local function days_from_civil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

local function civil_from_days(z)
  z = z + 719468
  local era = math.floor(z / 146097)
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local y = yoe + era * 400
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local d = doy - math.floor((153 * mp + 2) / 5) + 1
  local m = mp < 10 and mp + 3 or mp - 9
  if m <= 2 then y = y + 1 end
  return y, m, d
end

function M.parse(iso)
  if type(iso) ~= "string" then return nil end
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if not y then return nil end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
  local n = days_from_civil(y, m, d)
  local cy, cm, cd = civil_from_days(n)
  if cy ~= y or cm ~= m or cd ~= d then return nil end -- e.g. 2026-02-30
  return n
end

function M.valid(iso) return M.parse(iso) ~= nil end

function M.from_number(n)
  local y, m, d = civil_from_days(n)
  return string.format("%04d-%02d-%02d", y, m, d)
end

function M.today()
  if override then return override end
  local t = os.date("*t")
  return string.format("%04d-%02d-%02d", t.year, t.month, t.day)
end

-- Tests (and the demonstration week) can pin "today".
function M.set_today(iso)
  if iso ~= nil and not M.valid(iso) then error("dates.set_today: invalid date " .. tostring(iso)) end
  override = iso
end

function M.add(iso, days) return M.from_number(M.parse(iso) + days) end

-- Whole days from a to b (positive when b is later).
function M.diff(a, b) return M.parse(b) - M.parse(a) end

-- 1 = Monday ... 7 = Sunday.
function M.weekday(iso) return (M.parse(iso) + 3) % 7 + 1 end

function M.week_start(iso) return M.add(iso, 1 - M.weekday(iso)) end

function M.weekday_name(iso) return WEEKDAYS[M.weekday(iso)] end

function M.short(iso)
  local y, m, d = civil_from_days(M.parse(iso))
  return WEEKDAYS[M.weekday(iso)] .. " " .. d .. " " .. MONTHS[m]
end

-- Friendly label relative to today: "Today", "Tomorrow", "Yesterday", "Fri 26 Dec".
function M.label(iso, today)
  today = today or M.today()
  local delta = M.diff(today, iso)
  if delta == 0 then return "Today" end
  if delta == 1 then return "Tomorrow" end
  if delta == -1 then return "Yesterday" end
  return M.short(iso)
end

return M
