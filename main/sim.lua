local content = require "main.content"
local scenarios = require "main.scenarios"
local M = {}
local session_counter=0
local function has(state, id) return state.chosen[id] == true end
function M.new()
  session_counter=session_counter+1
  local seed=((os.time()+session_counter*7919)%2147483646)+1
  return {round=0, chosen={}, when={}, hours_override={}, priorities={}, base_cap=20, before_event_cap=20, cap=20, energy_setting=2, selected=nil, message="Choose two priorities to begin.", seed=seed, rng=seed, current_event=nil, event_history={}, surprise_loss=0, schedule={}, fixed_slots={}}
end
local function next_random(s)
  s.rng=(s.rng*16807)%2147483647
  return s.rng/2147483647
end
local function event_eligible(s,event)
  if event.id=="shift" and not (s.chosen and has(s,"job")) then return false end
  for _,previous in ipairs(s.event_history or {}) do
    if previous.id==event.id then return false end
  end
  return true
end
local function draw_event(s)
  local total=0
  for _,event in ipairs(scenarios.events) do
    if event_eligible(s,event) then total=total+1 end
  end
  local pick=next_random(s)*total
  for _,event in ipairs(scenarios.events) do
    if event_eligible(s,event) then
      pick=pick-1
      if pick<0 then
        local hours=event.min+math.floor(next_random(s)*(event.max-event.min+1))
        return {id=event.id,title=event.title,description=event.description,min=event.min,max=event.max,hours=hours}
      end
    end
  end
end
function M.baseline_cap(s)
  return s.before_event_cap
end
function M.recovery(s)
  local best
  for _,card in ipairs(content.cards) do
    if has(s,card.id) and card.cadence~="once" and card.id~="job" and card.id~="rest" and not (card.priority and s.priorities[card.priority]) then
      if not best or M.card_hours(s,card)>M.card_hours(s,best) then best=card end
    end
  end
  if best then return "If optional, shorten or pause "..best.title.."; check its real schedule first." end
  if M.hours(s)==0 then return "No optional hours are planned. Keep a buffer and verify fixed obligations." end
  return "Compare real dates and priorities. Shorten a chosen activity only if that is feasible; keep fixed duties intact."
end
function M.stress_test(s)
  local sample={rng=(s.seed+s.round*7919)%2147483646+1,chosen=s.chosen}
  local baseline=M.baseline_cap(s)
  local planned=M.hours(s)
  local over=0
  local lowest,highest=math.huge,-math.huge
  for _=1,100 do
    local loss=draw_event(sample).hours
    local left=math.max(0,baseline-loss)-planned
    lowest=math.min(lowest,left)
    highest=math.max(highest,left)
    if left<0 then over=over+1 end
  end
  return {over=over,lowest=lowest,highest=highest,baseline=baseline,planned=planned,recovery=M.recovery(s)}
end
function M.card_hours(s,card)
  return s.hours_override[card.id] or card.hours
end
function M.active(s,card)
  return has(s,card.id) and (card.cadence~="once" or s.when[card.id]==s.round)
end
function M.hours(s)
  local n=0
  for _,card in ipairs(content.cards) do if M.active(s,card) then n=n+M.card_hours(s,card) end end
  return n
end
function M.effort(s)
  local n=0
  for _,card in ipairs(content.cards) do
    if M.active(s,card) and card.energy>0 then
      n=n+math.max(1,math.floor(card.energy*M.card_hours(s,card)/card.hours+0.5))
    end
  end
  return n
end
function M.effort_status(s)
  local tolerance=({2,4,6})[s.energy_setting]
  local load=M.effort(s)
  if load>tolerance then return "HEAVY", "Estimated effort is above the level you selected; consider reducing or trying commitments first." end
  if load==tolerance then return "FULL", "Estimated effort reaches the level you selected; leave room to recover." end
  return "ROOM", "Estimated effort is below the level you selected; check how it feels in practice."
end
function M.set_hours(s,delta)
  s.base_cap=math.max(0,math.min(40,s.base_cap+delta))
  s.before_event_cap=s.base_cap
  s.cap=s.base_cap
end
function M.adjust_card_hours(s,card,delta)
  if has(s,card.id) and card.cadence=="once" and s.when[card.id]<s.round then
    s.message="That one-time activity already happened; its estimate is now history."
    return
  end
  local old=M.card_hours(s,card)
  local value=math.max(card.min_hours or 1,math.min(card.hours+6,old+delta))
  s.hours_override[card.id]=value
  s.message=card.title.." is now estimated at "..value.." h "..(card.cadence=="once" and "once." or "each week.").." Confirm the real duration."
end
function M.available(s,card)
  if s.round < card.round or has(s,card.id) then return false end
  return not card.requires or has(s,card.requires)
end
function M.choose(s,card)
  if not M.available(s,card) then return false end
  if M.hours(s)+M.card_hours(s,card) > s.cap then
    s.message="That exceeds this week's flexible hours. Revise an estimate or release a commitment first."
    return false
  end
  s.chosen[card.id]=true
  s.when[card.id]=s.round
  s.message=card.title.." added. "..card.benefit.."."
  return true
end
function M.drop(s,card)
  if not has(s,card.id) then return end
  if card.cadence=="once" and s.when[card.id]<s.round then
    s.message="That one-time activity already happened in an earlier chapter."
    return
  end
  s.chosen[card.id]=nil
  s.when[card.id]=nil
  s.schedule[card.id]=nil
  -- Dependent routes must also close when their foundation is removed.
  for _,other in ipairs(content.cards) do
    if other.requires==card.id and has(s,other.id) then M.drop(s,other) end
  end
  s.message=card.title.." released; those hours are free again."
end
function M.advance(s)
  if s.round>=3 then return end
  local hours_entering=s.cap
  s.round=s.round+1
  s.surprise_loss=0
  s.current_event=nil
  s.before_event_cap=hours_entering
  s.selected=nil
  s.message=content.events[s.round].title..": "..content.events[s.round].text.." Available this week: "..s.cap.." h."
  if s.round>1 then
    s.current_event=draw_event(s)
    s.surprise_loss=s.current_event.hours
    s.cap=math.max(0,hours_entering-s.surprise_loss)
    s.event_history[#s.event_history+1]={id=s.current_event.id,title=s.current_event.title,hours=s.surprise_loss,round=s.round}
    s.message=s.current_event.title.." uses "..s.surprise_loss.." h. "..hours_entering.." h became "..s.cap.." h; revise if crowded."
  end
end
function M.overloaded(s) return M.hours(s)>s.cap end

local days={"Mon","Tue","Wed","Thu","Fri","Sat","Sun"}
local windows={"09-12","13-16","18-21"}
function M.slot_label(slot)
  local day=math.floor((slot-1)/3)+1
  local window=(slot-1)%3+1
  return days[day].." "..windows[window]
end
function M.slot_day(day) return days[day] end
function M.slot_window(window) return windows[window] end
function M.toggle_slot(s,id,slot)
  if not s.chosen[id] then return end
  s.schedule[id]=s.schedule[id] or {}
  s.schedule[id][slot]=not s.schedule[id][slot] or nil
end
function M.toggle_fixed_slot(s,slot)
  s.fixed_slots[slot]=not s.fixed_slots[slot] or nil
end
function M.schedule_report(s)
  local occupancy={}
  local missing_hours,active_count,marked_count=0,0,0
  for _,card in ipairs(content.cards) do
    if M.active(s,card) then
      active_count=active_count+1
      local marked=0
      for slot in pairs(s.schedule[card.id] or {}) do
        marked=marked+1
        occupancy[slot]=occupancy[slot] or {}
        occupancy[slot][#occupancy[slot]+1]=card.title
      end
      marked_count=marked_count+marked
      missing_hours=missing_hours+math.max(0,M.card_hours(s,card)-marked*3)
    end
  end
  local conflicts,fixed_count={},0
  for slot=1,21 do
    local users=occupancy[slot] or {}
    if s.fixed_slots[slot] then fixed_count=fixed_count+1 end
    if #users>1 or (s.fixed_slots[slot] and #users>0) then
      conflicts[#conflicts+1]={slot=slot,label=M.slot_label(slot),users=users,fixed=s.fixed_slots[slot]==true}
    end
  end
  return {conflicts=conflicts,occupancy=occupancy,missing_hours=missing_hours,active_count=active_count,marked_count=marked_count,fixed_count=fixed_count}
end

-- An intention is not treated as an action. This review explains where a
-- selected priority has (or has not) received time in the example week.
local priority_actions = {
  {"study","group"},
  {"club","volunteer","mentor","showcase"},
  {"portfolio","network","internship"},
  {"rest"},
}
local gap_explanations = {
  "No extra study block or study group was chosen. Existing coursework may be enough, but this plan does not check it.",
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
      local weekly_hours=0
      for _,id in ipairs(priority_actions[i]) do
        if has(s,id) then
          local card=card_by_id[id]
          matched[#matched+1]=card.title..(card.cadence=="once" and " (one-time)" or " (weekly)")
          if card.cadence~="once" then weekly_hours=weekly_hours+M.card_hours(s,card) end
        end
      end
      local supported=#matched>0
      local detail=supported and (table.concat(matched,", ").."; "..weekly_hours.." h recur each week.") or gap_explanations[i]
      review.priorities[#review.priorities+1]={name=name,supported=supported,detail=detail}
      if not supported and not review.next_action then review.next_action=gap_actions[i] end
    end
  end
  local remaining=s.cap-M.hours(s)
  local event_prefix=#s.event_history>0 and ("Surprises have used "..(s.base_cap-s.cap).." h of the starting estimate. ") or ""
  if remaining==0 then
    review.tradeoffs[#review.tradeoffs+1]=event_prefix.."All flexible hours are allocated; adding a commitment needs a change."
  else
    review.tradeoffs[#review.tradeoffs+1]=event_prefix..remaining.." flexible hours remain unallocated; keep some buffer."
  end
  local effort_status=M.effort_status(s)
  if effort_status=="HEAVY" or effort_status=="FULL" then
    review.tradeoffs[#review.tradeoffs+1]="Effort looks "..effort_status:lower().." for your selected tolerance; try commitments before promising more."
  end
  for i,_ in ipairs(content.priorities) do
    if s.priorities[i] then
      for _,id in ipairs(priority_actions[i]) do
        local card=card_by_id[id]
        if not has(s,id) and #review.tradeoffs<3 then
          local reason
          if card.requires and not has(s,card.requires) then
            reason=card.title.." stayed closed because "..card_by_id[card.requires].title.." was not chosen."
          elseif M.hours(s)+M.card_hours(s,card)>s.cap then
            reason=card.title.." would exceed this week's time by "..(M.hours(s)+M.card_hours(s,card)-s.cap).." h."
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
function M.plan_text(s)
  local lines={"THE OPPORTUNITY ATLAS - semester plan", "Scenario draft: check real dates, durations, and obligations before committing.", ""}
  local priorities={}
  for i,name in ipairs(content.priorities) do if s.priorities[i] then priorities[#priorities+1]=name end end
  lines[#lines+1]="Priorities: "..table.concat(priorities, ", ")
  lines[#lines+1]="Flexible time: "..M.hours(s).." / "..s.cap.." h in this example week ("..(s.cap-M.hours(s)).." h unallocated)."
  lines[#lines+1]="Starting estimate: "..s.base_cap.." h; surprise reductions to date: "..(s.base_cap-s.cap).." h."
  lines[#lines+1]="Effort check: "..M.effort_status(s)
  lines[#lines+1]=""
  lines[#lines+1]="Ongoing weekly commitments:"
  local weekly=0
  for _,card in ipairs(content.cards) do
    if s.chosen[card.id] and card.cadence~="once" then
      weekly=weekly+1
      lines[#lines+1]="- "..card.title..": "..M.card_hours(s,card).." h/week"
    end
  end
  if weekly==0 then lines[#lines+1]="- None selected" end
  lines[#lines+1]="One-time actions:"
  local once=0
  for _,card in ipairs(content.cards) do
    if s.chosen[card.id] and card.cadence=="once" then
      once=once+1
      lines[#lines+1]="- "..card.title..": "..M.card_hours(s,card).." h in "..content.rounds[s.when[card.id]]
    end
  end
  if once==0 then lines[#lines+1]="- None selected" end
  lines[#lines+1]=""
  lines[#lines+1]="Time-window check (example week; each window is 3 h):"
  for _,card in ipairs(content.cards) do
    if M.active(s,card) then
      local slots={}
      for slot=1,21 do if s.schedule[card.id] and s.schedule[card.id][slot] then slots[#slots+1]=M.slot_label(slot) end end
      lines[#lines+1]="- "..card.title..": "..(#slots>0 and table.concat(slots, ", ") or "no window marked")
    end
  end
  local report=M.schedule_report(s)
  lines[#lines+1]="Blocked windows marked for fixed duties: "..report.fixed_count..". These were already excluded from flexible hours."
  lines[#lines+1]="Time-window conflicts: "..#report.conflicts.."; commitment hours still without a window: "..report.missing_hours.." h."
  for _,conflict in ipairs(report.conflicts) do lines[#lines+1]="- Conflict at "..conflict.label..": "..table.concat(conflict.users, ", ")..(conflict.fixed and " plus fixed duty" or "") end
  lines[#lines+1]=""
  local review=M.review(s)
  for _,item in ipairs(review.priorities) do lines[#lines+1]=item.name..": "..item.detail end
  lines[#lines+1]="Tradeoffs:"
  for _,item in ipairs(review.tradeoffs) do lines[#lines+1]="- "..item end
  lines[#lines+1]="Next action: "..review.next_action
  lines[#lines+1]="Backup: if a week becomes crowded, revisit an optional commitment."
  return table.concat(lines,"\n")
end
return M
