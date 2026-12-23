-- Controls and what the game is.
local theme = require "ui.theme"

local M = { title = "Help" }

local LINES = {
  "MOVE  W A S D or arrow keys, or click the ground to walk there.",
  "CAMERA  Q and E turn the view. Mouse wheel or + / - zoom.",
  "BUILDINGS  Walk to a door and press Enter or F, or click its sign.",
  "MENUS  Number keys 1-5 or the bar below. Tab or arrow keys move focus, Enter selects (with nothing selected, Enter presses the main purple button), Esc goes back, and Esc on the campus opens this menu.",
  "PRACTICE  Esc on the campus, then Practice: three guided days that never touch your real semester.",
  "THE GAME  A made-up student plans a whole semester (Schedule), locks the timetable, then lives it (Activities). " ..
    "Press Start and time runs to the next point that needs you. Performance shows how it went. Everything is fiction.",
  "Estimates are your skill to practise: you are compared with what really happens. Contingency time absorbs overruns.",
  "Buildings offer small activities in your free time: friends, feedback, a mock interview. They are never scored.",
  "All game numbers are illustrative. Your game is saved only in this browser.",
}

function M.build(ui, ctx)
  local left = theme.PANEL_X - theme.PANEL_W / 2 + 20
  local y = theme.PANEL_TOP - 66
  for _, line in ipairs(LINES) do
    local _, h = ui:text(left, y, line, { pivot = gui.PIVOT_NW, width = theme.PANEL_W - 40, font = "small" })
    y = y - h - 10
  end
end

return M
