-- One campus place: what it is for, its resident, and the actions features
-- have registered for it (campus/activities.lua).
local theme = require "ui.theme"
local locations = require "campus.locations"
local activities = require "campus.activities"
local greetings = require "campus.greetings"
local sim = require "story.sim"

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
    ui:text(left + 12, y - 30, '"' .. greetings.line(place, ctx.data.story) .. '"', { pivot = gui.PIVOT_NW, font = "small",
      width = width - 24, color = theme.muted })
    y = y - 90
  end
  local actions = activities.for_place(place.id, ctx)
  if #actions == 0 then
    local story = ctx.data.story
    local here = story and sim.at_place(story, place.id) or {}
    local text = #here > 0 and ("On your timetable here: " .. table.concat(here, ", ") .. ". Nothing to start right now.")
      or (story and "Nothing on your timetable happens here this semester." or "Create a student at the Atlas Board to begin.")
    ui:text(left, y - 10, text, { pivot = gui.PIVOT_NW, width = width, color = theme.muted })
  end
  for i, action in ipairs(actions) do
    local by = y - 26 - (i - 1) * 53
    if by < theme.PANEL_BOTTOM + 30 then break end
    ui:button(x, by, width, 46, action.label, action.run, { id = "action:" .. place.id .. ":" .. i,
      style = action.style or "primary", hint = action.hint, enabled = not action.disabled })
  end
end

return M
