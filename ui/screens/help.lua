-- Controls and an honest description of what the game is.
local theme = require "ui.theme"

local M = { title = "Help" }

local LINES = {
  "MOVE  W A S D or arrow keys. Or click the ground to walk there.",
  "CAMERA  Q and E turn the view.",
  "ENTER A PLACE  Walk to a door and press Enter or F, or click its sign.",
  "MENUS  Number keys or the bar below. Tab or Up/Down moves focus, Enter selects, Esc goes back one step.",
  "",
  "YOUR REAL PLAN (blue): your own tasks. Today, Week, Progress and Profile. Finishing real tasks grows the campus.",
  "STORY (FICTIONAL) (purple): a made-up student's semester: plan it, lock the plan, then live it with surprises and stress. It never changes your real plan.",
  "REHEARSAL: the original Opportunity Atlas semester rehearsal, unchanged.",
  "All game numbers are illustrative. Progress is self-reported and is not checked.",
}

function M.build(ui, ctx)
  local left = theme.PANEL_X - theme.PANEL_W / 2 + 20
  local y = theme.PANEL_TOP - 66
  for _, line in ipairs(LINES) do
    local _, h = ui:text(left, y, line, { pivot = gui.PIVOT_NW, width = theme.PANEL_W - 40, font = "small" })
    y = y - h - 10
  end
  ui:button(theme.PANEL_X, y - 30, 280, 46, ctx.settings.reduced_motion and "Reduced motion: ON" or "Reduced motion: OFF",
    ctx.toggle_reduced_motion, { id = "reduced_motion", style = "secondary" })
end

return M
