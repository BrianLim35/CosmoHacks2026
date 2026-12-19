local content = require "main.content"
local M = {}
local function has(state, id) return state.chosen[id] == true end
function M.new()
  return {round=0, chosen={}, priorities={}, cap=20, energy=8, selected=nil, message="Choose two priorities to begin."}
end
function M.hours(s)
  local n=0
  for _,card in ipairs(content.cards) do if has(s,card.id) then n=n+card.hours end end
  return n
end
function M.energy(s)
  local n=8
  for _,card in ipairs(content.cards) do if has(s,card.id) then n=n-card.energy end end
  return math.max(0, math.min(10,n))
end
function M.available(s,card)
  if s.round < card.round or has(s,card.id) then return false end
  return not card.requires or has(s,card.requires)
end
function M.choose(s,card)
  if not M.available(s,card) then return false end
  if M.hours(s)+card.hours > s.cap then
    s.message="That would exceed the weekly time available. Drop a commitment first."
    return false
  end
  s.chosen[card.id]=true
  s.message=card.title.." added. "..card.benefit.."."
  return true
end
function M.drop(s,card)
  if not has(s,card.id) then return end
  s.chosen[card.id]=nil
  -- Dependent routes must also close when their foundation is removed.
  for _,other in ipairs(content.cards) do
    if other.requires==card.id and has(s,other.id) then M.drop(s,other) end
  end
  s.message=card.title.." released; those hours are free again."
end
function M.advance(s)
  if s.round>=3 then return end
  s.round=s.round+1
  s.cap=content.events[s.round].cap
  s.selected=nil
  s.message=content.events[s.round].title..": "..content.events[s.round].text
end
function M.overloaded(s) return M.hours(s)>s.cap end
return M
