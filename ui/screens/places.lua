-- Directory of campus places: opens any place directly, without walking.
local theme = require "ui.theme"
local locations = require "campus.locations"

local M = { title = "Places" }

function M.build(ui, ctx)
  local x = theme.PANEL_X
  local top = theme.PANEL_TOP - 62
  ui:text(x - theme.PANEL_W / 2 + 20, top, "Open a place directly; your student walks there.",
    { pivot = gui.PIVOT_NW, font = "small", color = theme.muted })
  local all = {}
  for _, place in ipairs(locations.list) do all[#all + 1] = place end
  all[#all + 1] = locations.board
  for i, place in ipairs(all) do
    local y = top - 52 - (i - 1) * 56
    ui:button(x, y, theme.PANEL_W - 40, 50, place.name, function() ctx.open_place(place.id) end,
      { id = "place:" .. place.id, style = "secondary", hint = place.purpose })
  end
end

return M
