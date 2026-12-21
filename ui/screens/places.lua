-- Directory of campus places: opens any place directly, without walking.
local theme = require "ui.theme"
local locations = require "campus.locations"

local M = { title = "Places" }

function M.build(ui, ctx)
  local x, top = theme.PANEL_X, theme.PANEL_TOP - 70
  ui:text(x, top + 28, "Open any place directly. Your student walks there in the background.",
    { font = "small", width = theme.PANEL_W - 40, color = theme.muted })
  local all = {}
  for _, place in ipairs(locations.list) do all[#all + 1] = place end
  all[#all + 1] = locations.board
  for i, place in ipairs(all) do
    local y = top - 22 - (i - 1) * 62
    ui:button(x, y, theme.PANEL_W - 40, 54, place.name, function() ctx.open_place(place.id) end,
      { id = "place:" .. place.id, style = "secondary", hint = place.purpose })
  end
end

return M
