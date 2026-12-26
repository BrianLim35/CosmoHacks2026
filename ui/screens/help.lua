-- Controls and what the game is.
local theme = require "ui.theme"

local M = { title = "Help" }

local LINES = {
  "MOVE  W A S D or arrow keys, or click the ground to walk there.",
  "CAMERA  Q and E turn the view. Mouse wheel or + / - zoom.",
  "BUILDINGS  Walk to a door and press Enter or F, or click its sign.",
  "MENUS  Keys 1-5 or the bar below. Tab or arrows move focus, Enter selects (or presses the purple button), Esc goes back.",
  "PRACTICE  Esc on the campus, then Practice: three guided days that never touch your real semester.",
  "THE GAME  You plan your own semester (Schedule), lock the timetable, then live it (Activities). " ..
    "Time runs only when you press Start. Performance shows how it went.",
  "FAST FORWARD  T or the button below: your plan plays by itself and stops for every choice.",
  "Your estimates are compared with what really happens. Contingency time absorbs overruns.",
  "Buildings offer small activities in free time. They are never scored.",
  "You play as yourself; the coursework, people and surprises are invented, and all numbers are illustrative. Your game is saved only in this browser.",
}

function M.build(ui, ctx)
  local left = theme.PANEL_X - theme.PANEL_W / 2 + 20
  local y = theme.PANEL_TOP - 66
  for _, line in ipairs(LINES) do
    local _, h = ui:text(left, y, line, { pivot = gui.PIVOT_NW, width = theme.PANEL_W - 40, font = "small" })
    y = y - h - 8
  end
end

return M
