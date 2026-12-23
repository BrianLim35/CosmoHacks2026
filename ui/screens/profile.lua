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
    y = y - 10
    local confirm = args.confirm
    if ctx.practice() then
      layout.label(ui, y, "This is a practice student. Nothing here is saved.", { font = "small", color = theme.muted })
      layout.row(ui, y - 48, 36, { { label = "Leave practice", id = "prof:practice", style = "secondary", font = "small", run = ctx.practice_end } })
      y = y - 76
      confirm = nil
    else
    if confirm then
      -- abandoning work in progress always asks first, in the game itself
      y = y - layout.label(ui, y, confirm.text, { font = "small", color = theme.red }) - 6
      y = y - 44
      layout.row(ui, y + 26, 36, {
        { label = confirm.yes, id = "prof:confirm", style = "danger", run = function() args.confirm = nil; confirm.run() end },
        { label = "Keep playing", id = "prof:cancel", style = "secondary", run = function() args.confirm = nil; ctx.render() end },
      })
    else
      local function guarded(yes, run)
        return function()
          if not sim.in_progress(story) then run(); return end
          local where = story.phase == "locked" and ("day " .. story.day .. " of the semester") or "a timetable in progress"
          args.confirm = { yes = yes, run = run, text = "Leave " .. p.name .. "'s semester (" .. where .. ")? It is kept in " ..
            "Performance as unfinished, with no score, and cannot be resumed." }
          ctx.render()
        end
      end
      local entries = {}
      -- a finished semester continues with "Next semester" instead
      if story.phase ~= "finished" then
        entries[1] = { label = "Restart semester", id = "prof:restart", style = "secondary", font = "small",
          run = guarded("Restart semester", ctx.story_restart) }
      end
      entries[#entries + 1] = { label = "New student", id = "prof:new", style = "secondary", font = "small",
        run = guarded("Create a new student", function() ctx.open("story_setup") end) }
      layout.row(ui, y - 18, 36, entries)
      y = y - 44
    end
    end
  else
    y = y - layout.label(ui, y, "No student yet. Create one from Activities.", { color = theme.muted }) - 8
    layout.row(ui, y - 18, 36, { { label = "Create a student", id = "prof:new", style = "story", run = function() ctx.open("story_setup") end } })
    y = y - 50
  end
  layout.footer(ui, y, 34, {
    { label = ctx.settings.reduced_motion and "Motion: reduced" or "Motion: full", id = "rm", style = "secondary",
      font = "small", run = ctx.toggle_reduced_motion },
    { label = ctx.data.settings.tips_off and "Tips: OFF" or "Tips: ON", id = "tips", style = "secondary", font = "small",
      run = ctx.toggle_tips },
    { label = ctx.data.settings.sound_off and "Sound: OFF" or "Sound: ON", id = "sound", style = "secondary", font = "small",
      run = ctx.toggle_sound },
  }, { drop = 44 })
  layout.label(ui, math.max(layout.BOTTOM + 8, y - 56), "Saved only in this browser. No account, nothing is sent anywhere.",
    { font = "small", color = theme.muted })
end

return M
