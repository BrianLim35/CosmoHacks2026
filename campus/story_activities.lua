-- Story-mode (fictional) actions at campus places: the resident with news,
-- recovery that belongs to a place, sorting out lasting problems, and
-- working on the fictional coursework that lives here.
local activities = require "campus.activities"
local sim = require "story.sim"

activities.register("story", function(place_id, ctx)
  local story = ctx.data.story
  if place_id == "board" then
    if story and not story.finished then
      return { { label = "Story: " .. story.profile.name .. "'s semester", hint = "Fictional. " .. (story.phase == "planning" and "Plan it" or ("Day " .. story.day)),
        style = "story", run = function() ctx.open(story.phase == "planning" and "story_plan" or "story") end } }
    end
    return { { label = "Story mode (fictional)", hint = "Plan and live a made-up semester", style = "story",
      run = function() ctx.open(story and "story" or "story_setup") end } }
  end
  if not story or story.phase ~= "locked" then return nil end
  local actions = {}
  local pending = sim.pending_event(story)
  if pending and pending.place == place_id then
    actions[#actions + 1] = { label = "Story: hear the news", hint = pending.title, style = "story",
      run = function() ctx.open("story_event", { event = pending.id }) end }
  end
  for kind, r in pairs(sim.RECOVERY) do
    if r.place == place_id then
      actions[#actions + 1] = { label = "Story: " .. r.label .. " (" .. r.hours .. " h)", hint = "Stress " .. r.stress,
        style = "story", run = function() ctx.story_recover(kind, place_id) end }
    end
  end
  for _, c in ipairs(sim.active_conditions(story)) do
    if c.persistent and c.resolve.place == place_id then
      actions[#actions + 1] = { label = "Story: " .. c.resolve.label, hint = "Ends: " .. c.label, style = "story",
        run = function() ctx.story_resolve(c.id, place_id) end }
    end
  end
  for _, t in ipairs(sim.open_tasks(story, place_id)) do
    actions[#actions + 1] = { label = "Story: work on " .. t.title .. " (1 h)", hint = "worked " .. t.done .. " h of ~" .. t.estimate .. " h planned",
      style = "story", run = function() ctx.story_work(t.id, 1) end }
  end
  return actions
end)

return true
