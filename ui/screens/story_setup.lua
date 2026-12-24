-- Set up a fictional student for story mode. Everything here is made up;
-- nothing is copied from, or written to, the player's real plan.
local theme = require "ui.theme"
local layout = require "ui.layout"
local profile = require "story.profile"
local clock = require "story.clock"

local M = { title = "Create a student", keeps_input = true }
local content = require "story.content"
local sim = require "story.sim"
local budget = require "story.budget"
local charts = require "ui.charts"

function M.build(ui, ctx, args)
  local d = args.draft
  if not d then
    d = profile.default()
    d.model = { value = d.name }
    args.draft = d
  end
  local y = layout.TOP
  y = y - layout.label(ui, y, "Choose a made-up student's life. It decides what is fixed in the timetable " ..
    "and what can go wrong. Nothing here is about you.", { font = "small", color = theme.story }) - 10
  ui:text(layout.LEFT, y - 16, "First name", { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
  ui:field(theme.PANEL_X + 50, y - 16, layout.WIDTH - 100, 32, d.model, { id = "story_name", name = "First name", max = profile.NAME_MAX })
  y = y - 44
  for _, field in ipairs(profile.fields) do
    ui:text(layout.LEFT, y - 14, field.label, { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
    local entries = {}
    for _, option in ipairs(field.options) do
      entries[#entries + 1] = { label = option.label, id = field.id .. ":" .. option.id,
        style = d[field.id] == option.id and "selected" or "secondary",
        run = function() d[field.id] = option.id; ctx.render() end }
    end
    layout.row(ui, y - 14, 30, entries, { font = "small", gap = 4, left = layout.LEFT + 130, width = layout.WIDTH - 130 })
    y = y - 40
  end
  -- what this life takes out of the fortnight before anything is planned
  local sizes = sim.sizes(d)
  y = charts.budget(ui, y - 2, 12, sizes.budget, { "Coursework, about", sizes.work }) - 2
  y = y - layout.label(ui, y, "Fixed: " .. clock.hm(sizes.budget.fixed) .. " of " .. budget.hours(sizes.budget.awake) .. " awake. About " ..
    budget.hours(sizes.steady) .. " of study fit around it at an unhurried pace.", { font = "small" }) - 1
  y = y - layout.label(ui, y, content.hope(d), { font = "small", color = theme.muted }) - 1
  if d.error then y = y - layout.label(ui, y, d.error, { font = "small", color = theme.red }) end
  layout.footer(ui, y, 40, {
    { label = "Plan the semester", id = "story:start", style = "story", run = function()
      d.name = d.model.value
      local ok, reason = ctx.story_start(d)
      if not ok then d.error = reason; ctx.render() end
    end },
    { label = "Cancel", id = "story:cancel", style = "secondary", run = ctx.back },
  })
end

return M
