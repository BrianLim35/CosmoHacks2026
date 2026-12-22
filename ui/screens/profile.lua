-- The player's own planning settings: flexible hours and up to two
-- priorities (the rehearsal's four priorities), plus accessibility options.
local theme = require "ui.theme"
local layout = require "ui.layout"
local content = require "main.content"

local M = { title = "Profile" }

local function has_priority(profile, i)
  for _, p in ipairs(profile.priorities) do if p == i then return true end end
  return false
end

local function toggle_priority(profile, i)
  for k, p in ipairs(profile.priorities) do
    if p == i then table.remove(profile.priorities, k) return end
  end
  if #profile.priorities < 2 then profile.priorities[#profile.priorities + 1] = i end
end

function M.build(ui, ctx, args)
  local profile = ctx.data.real.profile
  local y = layout.TOP
  y = y - layout.label(ui, y, "Your real plan", { font = "head" }) - 8
  y = y - layout.label(ui, y, "Flexible hours per week, after classes, required study, sleep, travel, care and existing work. " ..
    "Used to warn when a day is planned beyond your time.", { font = "small", color = theme.muted }) - 10
  local function change(delta)
    return function()
      profile.weekly_hours = math.max(0, math.min(80, profile.weekly_hours + delta))
      ctx.changed()
    end
  end
  layout.row(ui, y - 18, 34, {
    { label = "-5", id = "h:-5", style = "secondary", run = change(-5) },
    { label = "-1", id = "h:-1", style = "secondary", run = change(-1) },
    { label = profile.weekly_hours .. " h / week", id = "h:value", style = "quiet", enabled = false, run = function() end },
    { label = "+1", id = "h:+1", style = "secondary", run = change(1) },
    { label = "+5", id = "h:+5", style = "secondary", run = change(5) },
  }, { font = "small" })
  y = y - 56
  y = y - layout.label(ui, y, "Two priorities for this term (optional). Tasks can say which one they support.",
    { font = "small", color = theme.muted }) - 8
  local entries = {}
  for i, name in ipairs(content.priorities) do
    entries[#entries + 1] = { label = name, id = "p:" .. i, style = has_priority(profile, i) and "selected" or "secondary",
      run = function() toggle_priority(profile, i); ctx.changed() end }
  end
  layout.row(ui, y - 18, 34, { entries[1], entries[2] }, { font = "small" })
  layout.row(ui, y - 58, 34, { entries[3], entries[4] }, { font = "small" })
  y = y - 96
  y = y - layout.label(ui, y, "Accessibility", { font = "head" }) - 8
  layout.row(ui, y - 18, 36, {
    { label = ctx.settings.reduced_motion and "Reduced motion: ON" or "Reduced motion: OFF", id = "rm",
      style = "secondary", run = ctx.toggle_reduced_motion },
  })
  y = y - 60
  layout.label(ui, y, "Everything is saved only in this browser on this device. There is no account and nothing is " ..
    "sent anywhere. Clearing the browser's site data deletes it.", { font = "small", color = theme.muted })
end

return M
