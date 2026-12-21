-- Real-world progression: skills, campus places, achievements, and the rules.
local theme = require "ui.theme"
local layout = require "ui.layout"
local progress = require "planner.progress"
local locations = require "campus.locations"

local M = { title = "Your progress" }

function M.build(ui, ctx, args)
  local real = ctx.data.real
  local p = real.progress
  local y = layout.TOP
  local level, into, step = progress.character_level(real)
  ui:text(layout.LEFT, y, "Level " .. level, { pivot = gui.PIVOT_NW, font = "head" })
  ui:text(layout.RIGHT, y - 4, into .. " / " .. step .. " XP to next level", { pivot = gui.PIVOT_NE, font = "small", color = theme.muted })
  y = y - 36
  local label_w = 232
  local bar_w = layout.WIDTH - label_w - 70
  for _, skill in ipairs(progress.SKILLS) do
    local xp = p.xp[skill.id] or 0
    ui:text(layout.LEFT, y, skill.label, { pivot = gui.PIVOT_W, font = "small" })
    ui:box(layout.LEFT + label_w + bar_w / 2, y, bar_w, 12, vmath.vector4(0.85, 0.85, 0.82, 1))
    local fill = math.min(1, xp / 200)
    if fill > 0 then ui:box(layout.LEFT + label_w + bar_w * fill / 2, y, bar_w * fill, 12, theme.blue) end
    ui:text(layout.RIGHT, y, xp .. " XP", { pivot = gui.PIVOT_E, font = "small" })
    y = y - 22
  end
  y = y - 4
  local parts = {}
  for _, place in ipairs(locations.list) do
    parts[#parts + 1] = place.name .. " " .. progress.place_level(real, place.id)
  end
  y = y - layout.label(ui, y, "Campus place levels (from days of follow-through): " .. table.concat(parts, ", "),
    { font = "small" }) - 8
  ui:text(layout.LEFT, y, "Achievements", { pivot = gui.PIVOT_NW, font = "small", color = theme.muted })
  y = y - 22
  for _, a in ipairs(progress.ACHIEVEMENTS) do
    local got = p.achievements[a.id]
    ui:text(layout.LEFT, y, ui.fit((got and "[x] " or "[ ] ") .. a.title .. ": " .. a.text, layout.WIDTH, "small"),
      { pivot = gui.PIVOT_NW, font = "small", color = got and theme.green or theme.muted })
    y = y - 19
  end
  y = y - 8
  layout.label(ui, y, "XP never depends on task length; each task counts once; at most " .. progress.DAILY_CAP ..
    " finishes count a day; earned progress is never taken away. Self-reported.", { font = "small", color = theme.muted })
end

return M
