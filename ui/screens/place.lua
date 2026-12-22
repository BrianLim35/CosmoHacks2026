-- One campus place: what it is for, its resident, and the actions features
-- have registered for it (campus/activities.lua).
local theme = require "ui.theme"
local locations = require "campus.locations"
local activities = require "campus.activities"

local M = {}

function M.title(args)
  local place = locations.get(args.id)
  return place and place.name or "Place"
end

function M.build(ui, ctx, args)
  local place = locations.get(args.id)
  local x, left = theme.PANEL_X, theme.PANEL_X - theme.PANEL_W / 2 + 20
  local width = theme.PANEL_W - 40
  local y = theme.PANEL_TOP - 66
  local _, h = ui:text(left, y, place.purpose, { pivot = gui.PIVOT_NW, width = width, color = theme.muted })
  y = y - h - 16
  if place.npc then
    ui:box(x, y - 34, width, 76, theme.panel_alt)
    ui:text(left + 12, y - 8, place.npc.name .. ", " .. place.npc.role, { pivot = gui.PIVOT_NW, font = "small" })
    ui:text(left + 12, y - 30, '"' .. place.npc.greeting .. '"', { pivot = gui.PIVOT_NW, font = "small",
      width = width - 24, color = theme.muted })
    y = y - 90
  end
  local actions = activities.for_place(place.id, ctx)
  if #actions == 0 then
    ui:text(left, y - 10, "Nothing to do here yet.", { pivot = gui.PIVOT_NW, color = theme.muted })
  end
  for i, action in ipairs(actions) do
    local by = y - 30 - (i - 1) * 60
    if by < theme.PANEL_BOTTOM + 40 then break end
    ui:button(x, by, width, 52, action.label, action.run,
      { id = "action:" .. place.id .. ":" .. i, style = action.style or "primary", hint = action.hint })
  end
end

return M
