-- The pause menu (Esc on the campus): help and settings live here, out of the
-- way of the game.
local theme = require "ui.theme"
local layout = require "ui.layout"

local M = { title = "Paused" }

function M.build(ui, ctx, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "The semester is paused: no time passes while you are in a menu.", { font = "small", color = theme.muted }) - 12
  local function row(label, id, style, run)
    ui:button(theme.PANEL_X, y - 22, layout.WIDTH, 44, label, run, { id = id, style = style })
    y = y - 54
  end
  row("Back to the campus", "pause:resume", "story", ctx.close)
  if ctx.practice() then row("Leave practice", "pause:practice", "secondary", ctx.practice_end)
  else row("Practice semester (3 days, with a guide)", "pause:practice", "secondary", ctx.practice_start) end
  row("Help and controls", "pause:help", "secondary", function() ctx.open("help") end)
  if ctx.data.story then
    row("Restart or change about you (Profile)", "pause:student", "secondary", function() ctx.open_root("profile") end)
  end
  row(ctx.settings.reduced_motion and "Reduced motion: ON (tap to turn off)" or "Reduced motion: OFF (tap to turn on)",
    "pause:rm", "secondary", ctx.toggle_reduced_motion)
  row(ctx.data.settings.sound_off and "Sound is off (tap to turn on)" or "Sound is on (tap to turn off)",
    "pause:sound", "secondary", ctx.toggle_sound)
  row(ctx.data.settings.tips_off and "Tips are off (tap to turn on)" or "Tips are on (tap to turn off)",
    "pause:tips", "secondary", ctx.toggle_tips)
  row("Replay the tips", "pause:replay", "secondary", ctx.replay_tips)
end

return M
