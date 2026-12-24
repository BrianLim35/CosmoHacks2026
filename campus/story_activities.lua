-- What a campus place offers in the fictional semester: the Atlas Board opens
-- the semester (create, plan, continue, results); other places offer the
-- activities that belong there. There are no mandatory trips to residents:
-- decisions arrive on their own, inside the Activities panel.
local activities = require "campus.activities"
local sim = require "story.sim"
local clock = require "story.clock"
local content = require "story.content"
local moments = require "story.moments"

activities.register("story", function(place_id, ctx)
  local story = ctx.data.story
  if place_id == "board" then
    if not story then
      return { { label = "Start my semester", hint = "Plan it, then live it", style = "story",
        run = function() ctx.open("story_setup") end } }
    elseif story.phase == "planning" then
      return { { label = "Continue planning the semester", hint = "Nothing is locked yet", style = "story",
        run = function() ctx.open_root("schedule") end } }
    elseif story.phase == "locked" then
      return { { label = "Continue the semester", hint = "Day " .. story.day .. ", " .. clock.fmt(story.minute), style = "story",
        run = function() ctx.open_root("activities") end } }
    end
    return {
      { label = "See the results", hint = "How your plan held up", style = "story",
        run = function() ctx.open_root("performance", { view = "results" }) end },
      { label = "Plan the next semester", style = "secondary", run = ctx.story_next_semester },
    }
  end
  if not story or story.phase ~= "locked" then return nil end
  if story.decision then
    return { { label = "A decision is waiting", hint = "Open Activities", style = "story",
      run = function() ctx.open_root("activities") end } }
  end
  local actions = {}
  local view = sim.view(story)
  local id = view.action and view.action.id
  if (id == "attend" or id == "work" or id == "recreation") and view.place == place_id then
    actions[#actions + 1] = { label = (id == "attend" and "Attend: " or "Start: ") .. view.action.label, hint = "until " .. clock.fmt(view.action.until_minute),
      style = "story", run = function() ctx.story_start_action({}) end }
  end
  local wait = sim.waiting_for(story, place_id)
  if wait then
    actions[#actions + 1] = { label = "Attend: " .. wait.title, hint = "Wait for it: " .. clock.fmt(wait.start) .. "-" .. clock.fmt(wait.finish),
      style = "story", run = function() ctx.story_attend_next(place_id, wait.title) end }
  end
  for _, t in ipairs(sim.open_tasks(story)) do
    if t.place == place_id then
      actions[#actions + 1] = { label = "Work on " .. t.title, hint = clock.hm(t.done) .. " worked, estimated " .. clock.hm(t.estimate),
        style = "story", run = function() ctx.story_work(t.key) end }
    end
  end
  local kinds = {}
  for kind, spec in pairs(content.REST) do if spec.place == place_id then kinds[#kinds + 1] = kind end end
  for _, o in ipairs(content.OPTIONAL) do if o.place == place_id then kinds[#kinds + 1] = o.key end end
  table.sort(kinds)
  for _, kind in ipairs(kinds) do
    local spec = sim.rest_spec(kind)
    actions[#actions + 1] = { label = spec.label .. " (" .. clock.hm(spec.minutes) .. ")", hint = "Lowers stress",
      style = "secondary", run = function() ctx.story_rest(kind, place_id) end }
  end
  for _, e in ipairs(moments.at(story, place_id)) do
    actions[#actions + 1] = { label = e.spec.label .. " (" .. clock.hm(e.spec.minutes) .. ")", hint = e.why or e.spec.hint,
      style = "secondary", disabled = e.why ~= nil, run = function() ctx.story_rest(e.spec.id, place_id) end }
  end
  return actions
end)

return true
