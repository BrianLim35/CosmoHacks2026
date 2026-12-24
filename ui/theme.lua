-- Colours, fonts and layout constants for the campus interface. Colours follow
-- the rehearsal GUI (main/atlas.gui_script). State is always written as text as
-- well, never shown by colour alone.
local M = {}

M.W, M.H = 1280, 720

M.ink = vmath.vector4(0.09, 0.18, 0.29, 1)
M.muted = vmath.vector4(0.33, 0.41, 0.46, 1)
M.panel = vmath.vector4(1.00, 0.97, 0.90, 1)
M.panel_alt = vmath.vector4(0.94, 0.91, 0.84, 1)
M.bar = vmath.vector4(0.07, 0.16, 0.27, 0.94)
M.blue = vmath.vector4(0.14, 0.37, 0.88, 1)
M.amber = vmath.vector4(0.98, 0.73, 0.34, 1)
M.ochre = vmath.vector4(0.55, 0.35, 0.02, 1)  -- amber, dark enough to read as text on a panel
M.red = vmath.vector4(0.74, 0.23, 0.19, 1)
M.green = vmath.vector4(0.15, 0.50, 0.30, 1)
M.white = vmath.vector4(1, 1, 1, 1)
M.focus = vmath.vector4(0.98, 0.73, 0.34, 1)
M.shade = vmath.vector4(0, 0, 0, 0.35)
M.disabled = vmath.vector4(0.80, 0.80, 0.78, 1)
M.field = vmath.vector4(1, 1, 1, 1)
M.real = vmath.vector4(0.14, 0.37, 0.88, 1)    -- "your real plan" mode colour
M.story = vmath.vector4(0.55, 0.30, 0.70, 1)   -- fictional story mode colour

-- Dark or light letters, whichever read better on a colour.
local function light(c)
  local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
  return 0.2126 * f(c.x) + 0.7152 * f(c.y) + 0.0722 * f(c.z)
end
function M.contrast(a, b)
  local x, y = light(a), light(b)
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end
function M.on(color) return M.contrast(M.white, color) >= M.contrast(M.ink, color) and M.white or M.ink end

M.fonts = { small = "small", body = "body", head = "head", title = "title" }
-- Approximate glyph advance per font (monospace Vera Bold) for layout maths.
M.char_width = { small = 9.0, body = 10.2, head = 13.2, title = 20.4 }
M.line_height = { small = 19, body = 22, head = 28, title = 40 }

M.NAV_HEIGHT = 58
M.TOP_HEIGHT = 50
M.PANEL_X, M.PANEL_W = 1000, 500  -- right-hand panel centre and width
M.PANEL_TOP, M.PANEL_BOTTOM = 650, 72
M.WIDE_X, M.WIDE_W = 640, 1240    -- planning and results use the whole width

return M
