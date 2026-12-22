-- A story event told by a campus resident, with its choices. After choosing,
-- the outcome and its effects are shown.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local events = require "story.events"
local locations = require "campus.locations"

local M = {}

function M.title(args)
  local event = events.get(args.event)
  return event and event.title or "Story"
end

local function describe(effects, story)
  local parts = {}
  if effects.hours then parts[#parts + 1] = (effects.hours > 0 and "+" or "") .. effects.hours .. " h today" end
  if effects.condition then
    local c = effects.condition
    parts[#parts + 1] = c.hours .. " h a day " .. (c.persistent and "until sorted" or ("for " .. c.days .. " day(s)"))
  end
  if effects.stress then parts[#parts + 1] = "stress " .. (effects.stress > 0 and "+" or "") .. effects.stress end
  if effects.task then parts[#parts + 1] = "new task: " .. effects.task.hours .. " h" end
  if effects.move_due then
    local d = effects.move_due.days
    parts[#parts + 1] = "deadline " .. (d > 0 and ("+" .. d) or tostring(d)) .. " day(s)"
  end
  if #parts == 0 then return "no time cost" end
  return table.concat(parts, ", ")
end

function M.build(ui, ctx, args)
  local event = events.get(args.event)
  local place = locations.get(event.place)
  local y = layout.TOP
  y = y - layout.label(ui, y, "STORY (FICTIONAL)  |  " .. place.npc.name .. ", " .. place.name,
    { font = "small", color = theme.story }) - 8
  y = y - layout.label(ui, y, event.text) - 12
  if args.outcome then
    y = y - layout.label(ui, y, args.outcome.outcome, { color = theme.story }) - 6
    layout.label(ui, y, "Effect: " .. describe(args.outcome.effects), { font = "small", color = theme.muted })
    layout.row(ui, layout.BOTTOM + 10, 40, {
      { label = "Continue", id = "event:continue", style = "story", run = function() ctx.open_root("story") end },
    })
    return
  end
  if event.unavoidable then
    y = y - layout.label(ui, y, "This cannot be avoided. Choose how to replan around it.",
      { font = "small", color = theme.red }) - 8
  end
  for _, option in ipairs(event.options) do
    ui:button(theme.PANEL_X, y - 26, layout.WIDTH, 52, option.label, function()
      args.outcome = ctx.story_choose(option.id)
      ctx.render()
    end, { id = "opt:" .. option.id, style = "story", hint = describe(option.effects) })
    y = y - 60
  end
  layout.label(ui, y - 4, "Decide later: walk away; it waits until the end of the day.", { font = "small", color = theme.muted })
end

return M
