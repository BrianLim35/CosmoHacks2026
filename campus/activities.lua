-- What a player can do at each campus place. Features register a provider;
-- the place panel lists every provider's actions, so places stay data-driven
-- and new features do not edit the panel code.
-- A provider is function(place_id, ctx) returning a list of actions:
--   { label = string, hint = string or nil, style = widget style or nil, run = function() }
local M = {}

local providers = {}

function M.register(name, provider)
  providers[#providers + 1] = { name = name, fn = provider }
end

function M.for_place(place_id, ctx)
  local actions = {}
  for _, provider in ipairs(providers) do
    for _, action in ipairs(provider.fn(place_id, ctx) or {}) do actions[#actions + 1] = action end
  end
  return actions
end

-- The plaza's Atlas Board opens the original semester rehearsal.
M.register("rehearsal", function(place_id, ctx)
  if place_id ~= "board" then return nil end
  return { { label = "Open the semester rehearsal", hint = "The original Opportunity Atlas", run = ctx.open_rehearsal } }
end)

return M
