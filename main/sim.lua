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

-- An intention is not treated as an action. This review explains where a
-- selected priority has (or has not) received time in the example week.
local priority_actions = {
  {"study","group"},
  {"club","volunteer","mentor","showcase"},
  {"portfolio","network","internship"},
  {"rest"},
}
local gap_explanations = {
  "No study block or study group was chosen. Existing coursework may cover this, but this plan does not show how.",
  "No club or community activity was chosen. This plan leaves belonging to existing relationships or open time.",
  "No career exploration action was chosen. The plan does not yet reserve time to investigate options.",
  "No downtime block was protected. Open hours may help, but they are not reserved for rest.",
}
local gap_actions = {
  "Check existing coursework time; add or revise a study block if needed.",
  "Try one low-pressure social or community activity before committing weekly.",
  "Set aside time for one career conversation or role search.",
  "Reserve a realistic downtime block in your calendar.",
}
function M.review(s)
  local review={priorities={}, tradeoffs={}, next_action=nil}
  local card_by_id={}
  for _,card in ipairs(content.cards) do card_by_id[card.id]=card end
  for i,name in ipairs(content.priorities) do
    if s.priorities[i] then
      local matched={}
      local hours=0
      for _,id in ipairs(priority_actions[i]) do
        if has(s,id) then
          local card=card_by_id[id]
          matched[#matched+1]=card.title
          hours=hours+card.hours
        end
      end
      local supported=#matched>0
      local detail=supported and (table.concat(matched,", ").." reserve "..hours.." h in this example week.") or gap_explanations[i]
      review.priorities[#review.priorities+1]={name=name,supported=supported,detail=detail}
      if not supported and not review.next_action then review.next_action=gap_actions[i] end
    end
  end
  local remaining=s.cap-M.hours(s)
  if remaining==0 then
    review.tradeoffs[#review.tradeoffs+1]="All flexible hours are allocated. A new commitment needs a release or a different schedule."
  else
    review.tradeoffs[#review.tradeoffs+1]=remaining.." flexible hours remain unallocated; keep some buffer for unpredictable work."
  end
  for i,_ in ipairs(content.priorities) do
    if s.priorities[i] then
      for _,id in ipairs(priority_actions[i]) do
        local card=card_by_id[id]
        if not has(s,id) and #review.tradeoffs<3 then
          local reason
          if card.requires and not has(s,card.requires) then
            reason=card.title.." stayed closed because "..card_by_id[card.requires].title.." was not chosen."
          elseif M.hours(s)+card.hours>s.cap then
            reason=card.title.." would exceed this week's time by "..(M.hours(s)+card.hours-s.cap).." h."
          else
            reason=card.title.." remained possible but was not selected."
          end
          review.tradeoffs[#review.tradeoffs+1]=reason
        end
      end
    end
  end
  if not review.next_action then
    review.next_action="Check the actual time and dates of one chosen commitment before agreeing to it."
  end
  return review
end
return M
