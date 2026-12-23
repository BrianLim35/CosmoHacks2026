-- Profile: the fictional student, what their circumstances change, and
-- accessibility options. Nothing here is about the player's real life.
local theme = require "ui.theme"
local layout = require "ui.layout"
local profile = require "story.profile"
local content = require "story.content"
local sim = require "story.sim"

local M = { title = "Profile" }

function M.build(ui, ctx, args)
  local story = ctx.data.story
  local y = layout.TOP
  if story then
    local p = story.profile
    y = y - layout.label(ui, y, p.name, { font = "head" }) - 2
    y = y - layout.label(ui, y, "A fictional student. " .. (story.phase == "locked" and ("Day " .. story.day .. ", " ..
      sim.band(story).label .. ", stress " .. string.format("%.1f", story.stress) .. "/10.") or
      (story.phase == "planning" and "Planning the semester." or "Semester finished.")),
      { font = "small", color = theme.story }) - 6
    for _, f in ipairs(profile.fields) do
      y = y - layout.label(ui, y, f.label .. ": " .. profile.option_label(f.id, p[f.id]), { font = "small" }) - 1
    end
    y = y - 6
    y = y - layout.label(ui, y, "What this changes", { font = "small", color = theme.muted }) - 2
    for _, line in ipairs(content.effects(p)) do
      y = y - layout.label(ui, y, line, { font = "small" }) - 2
    end
  else
    y = y - layout.label(ui, y, "No student yet. Create one from Activities.", { color = theme.muted }) - 8
    layout.row(ui, y - 18, 36, { { label = "Create a student", id = "prof:new", style = "story", run = function() ctx.open("story_setup") end } })
    y = y - 50
  end
  y = y - 8
  layout.row(ui, layout.BOTTOM + 52, 34, {
    { label = ctx.settings.reduced_motion and "Reduced motion: ON" or "Reduced motion: OFF", id = "rm", style = "secondary",
      font = "small", run = ctx.toggle_reduced_motion },
    { label = ctx.data.settings.tips_off and "Tips: OFF" or "Tips: ON", id = "tips", style = "secondary", font = "small",
      run = ctx.toggle_tips },
  })
  layout.label(ui, layout.BOTTOM + 8, "Saved only in this browser. No account, nothing is sent anywhere.",
    { font = "small", color = theme.muted })
end

return M
