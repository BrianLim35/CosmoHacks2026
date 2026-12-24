-- Shared layout helpers for panel screens. Most screens use the panel on the
-- right; planning and results use a wide one, divided into columns.
local theme = require "ui.theme"

local M = {}

-- Where a screen draws. LEFT, RIGHT, WIDTH, X (middle), TOP and BOTTOM always
-- describe the area in use, so every helper works inside a column too.
local function area(x, width) M.LEFT, M.RIGHT, M.WIDTH, M.X = x - width / 2, x + width / 2, width, x end
area(theme.PANEL_X, theme.PANEL_W - 40)
M.TOP = theme.PANEL_TOP - 62
M.BOTTOM = theme.PANEL_BOTTOM + 30

-- Draws `fn` inside the column that starts at `left`, then puts the area back.
function M.column(left, width, fn, ...)
  local x, w = M.X, M.WIDTH
  area(left + width / 2, width)
  local result = fn(...)
  area(x, w)
  return result
end

-- The wide panel. `raised` leaves room below it for the practice guide.
M.GUIDE_ROOM = 122
function M.wide(raised, fn, ...)
  local bottom = M.BOTTOM
  M.BOTTOM = bottom + (raised and M.GUIDE_ROOM or 0)
  local result = M.column(theme.WIDE_X - theme.WIDE_W / 2 + 20, theme.WIDE_W - 40, fn, ...)
  M.BOTTOM = bottom
  return result
end

-- Steps or views of one screen, beside its title.
function M.tabs(ui, entries, left, width)
  M.row(ui, theme.PANEL_TOP - 28, 34, entries, { gap = 6, left = left, width = width, font = "small" })
end

-- Lays out buttons across the panel at height y; entry.weight sets relative width.
function M.row(ui, y, h, entries, opts)
  opts = opts or {}
  local gap = opts.gap or 8
  local left = opts.left or M.LEFT
  local width = opts.width or M.WIDTH
  local total = 0
  for _, e in ipairs(entries) do total = total + (e.weight or 1) end
  local unit = (width - gap * (#entries - 1)) / total
  local x = left
  for _, e in ipairs(entries) do
    local w = unit * (e.weight or 1)
    if not e.gap then -- a gap only takes up room
      ui:button(x + w / 2, y, w, h, e.label, e.run, { id = e.id, style = e.style, enabled = e.enabled, font = e.font or opts.font,
        hint = e.hint })
    end
    x = x + w + gap
  end
end

-- The row of buttons that ends a panel: right after content that stops at `y`,
-- and never lower than the foot of a full panel.
function M.footer(ui, y, h, entries, opts)
  M.row(ui, math.max(M.BOTTOM + 28 - h / 2 + (opts and opts.drop or 0), y - h / 2 - 12), h, entries, opts)
end

function M.minutes(n)
  local h, m = math.floor(n / 60), n % 60
  if h == 0 then return m .. " min" end
  if m == 0 then return h .. " h" end
  return h .. " h " .. m .. " min"
end

function M.label(ui, y, value, opts)
  opts = opts or {}
  local _, h = ui:text(opts.x or M.LEFT, y, value, { pivot = gui.PIVOT_NW, width = opts.width or M.WIDTH,
    font = opts.font or "body", color = opts.color })
  return h
end

return M
