-- Short, skippable, replayable guidance shown inside panels. Which tips were
-- seen is kept in the save's settings (never in the real or story records).
local theme = require "ui.theme"
local layout = require "ui.layout"

local M = {}

-- Draws the tip with "Got it" and "Skip tips" and returns the next y. Does
-- nothing when tips are off or this one was already seen.
function M.wanted(ctx, id)
  local s = ctx.data.settings
  if ctx.practice and ctx.practice() then return false end -- the practice guide speaks instead
  return not (s.tips_off or (s.tips_seen and s.tips_seen[id]))
end

-- Room kept for the panel's bottom row. A tip that does not fit waits.
local FLOOR = layout.BOTTOM + 34

function M.show(ui, ctx, id, text, y)
  if not M.wanted(ctx, id) then return y end
  local lines = math.ceil(#text * 9.4 / (layout.WIDTH - 20))
  if y - lines * theme.line_height.small - 50 < FLOOR then return y end
  local _, h = ui:text(layout.LEFT + 10, y - 8, text, { pivot = gui.PIVOT_NW, width = layout.WIDTH - 20, font = "small",
    color = theme.ink })
  local box_h = h + 50
  local node = ui:card(theme.PANEL_X, y - box_h / 2, layout.WIDTH, box_h, theme.panel_alt)
  gui.move_below(node, ui.nodes[#ui.nodes - 1])
  ui:button(layout.LEFT + 70, y - h - 30, 120, 26, "Got it", function() ctx.tip_seen(id) end,
    { id = "tip:ok:" .. id, style = "story", font = "small" })
  ui:button(layout.LEFT + 210, y - h - 30, 130, 26, "Skip tips", ctx.tips_off,
    { id = "tip:off:" .. id, style = "secondary", font = "small" })
  return y - box_h - 8
end

return M
