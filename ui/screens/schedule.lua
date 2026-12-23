-- Schedule: plan the whole semester before it starts (estimates, then a day by
-- day timetable with start and end times, then a clear warning that confirming
-- locks it), and afterwards a read-only view of the locked timetable.
-- Everything here is fiction; it never touches the player's real data.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local clock = require "story.clock"
local timetable = require "story.timetable"
local content = require "story.content"
local tips = require "ui.tips"
local calendar = require "ui.calendar"
local examples = require "story.examples"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  if story and story.phase ~= "planning" then return "Locked timetable" end
  local at = args and args.step or "estimates"
  return at == "confirm" and "Plan, 3 of 3: lock" or (at == "timetable" and "Plan, 2 of 3: book it" or "Plan, 1 of 3: guess")
end

local PAGE = 4

local function schedulable(plan)
  local out = {}
  for _, item in ipairs(plan.items) do
    if item.kind ~= "fixed" then out[#out + 1] = item end
  end
  return out
end

local function step_row(ui, y, id, value_text, on_change, big, small)
  ui:text(theme.PANEL_X, y, value_text, { font = "body", color = theme.ink })
  layout.row(ui, y, 28, {
    { label = "-" .. big.label, id = id .. ":-b", style = "secondary", font = "small", weight = 0.65, run = function() on_change(-big.step) end },
    { label = "-" .. small.label, id = id .. ":-s", style = "secondary", font = "small", weight = 0.7, run = function() on_change(-small.step) end },
    { gap = true, weight = 2.0 },
    { label = "+" .. small.label, id = id .. ":+s", style = "secondary", font = "small", weight = 0.7, run = function() on_change(small.step) end },
    { label = "+" .. big.label, id = id .. ":+b", style = "secondary", font = "small", weight = 0.7, run = function() on_change(big.step) end },
  }, { gap = 4 })
end

---------------------------------------------------------------------------
-- Step 1: estimates
---------------------------------------------------------------------------
-- What the same work took other people, as bars, with the guess drawn across
-- them. Returns the next y.
local function others(ui, y, item, times, color, step)
  local most = item.estimate
  for _, e in ipairs(times) do most = math.max(most, e.minutes) end
  local left, room = layout.LEFT + 62, layout.WIDTH - 62 - 108
  local function at(m) return room * m / most end
  local top = y
  for _, e in ipairs(times) do
    ui:text(layout.LEFT, y - 8, e.name, { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
    ui:card(left + at(e.minutes) / 2, y - 8, at(e.minutes), step - 5, color)
    ui:text(layout.RIGHT, y - 8, clock.hm(e.minutes), { pivot = gui.PIVOT_E, font = "small" })
    y = y - step
  end
  ui:box(left + at(item.estimate), (top + y) / 2, 3, top - y + 6, theme.ink)
  return y - 6
end

local function estimates_step(ui, ctx, story, args)
  local plan = story.plan
  local y = layout.TOP
  y = y - layout.label(ui, y, story.profile.name .. "'s semester. How many hours of focused work will each task take?",
    { font = "small", color = theme.story }) - 4
  if story.news and (story.semester or 1) > 1 then
    y = y - layout.label(ui, y + 2, "New this time: " .. table.concat(story.news, "; ") .. ".", { font = "small" }) - 2
  end
  local tasks = {}
  for _, item in ipairs(plan.items) do if item.kind == "task" then tasks[#tasks + 1] = item end end
  args.sel = args.sel or tasks[1].key
  -- every range is looked at once before the timetable: guessing is the point
  args.looked = args.looked or {}
  args.looked[args.sel] = true
  local unseen
  local tall = #tasks > 5 and 22 or (story.previous and 25 or 30) -- later semesters have more to show below
  for _, item in ipairs(tasks) do unseen = unseen or (not args.looked[item.key] and item) or nil end
  for _, item in ipairs(tasks) do
    local selected = args.sel == item.key
    ui:button(theme.PANEL_X, y - tall / 2, layout.WIDTH, tall,
      item.title .. "  " .. clock.hm(item.estimate) .. "  " ..
        ((item.opens or 1) > 1 and ("opens " .. item.opens .. ", due " .. item.due) or ("due day " .. item.due)),
      function() args.sel = item.key; ctx.render() end,
      { id = "est:" .. item.key, style = selected and "selected" or "secondary", font = "small" })
    y = y - tall - 4
  end
  local item = timetable.find(plan, args.sel)
  if item then
    y = y - 4
    -- in a later semester the room goes to last time's figures and lessons
    if not story.previous then
      y = y - layout.label(ui, y, item.clue or "", { font = "small", color = theme.muted }) - 2
    end
    local times = examples.times(story.seed, item)
    if times then
      y = y - layout.label(ui, y, "What it took five made-up students last year:", { font = "small" }) - 2
      y = others(ui, y, item, times, calendar.color(plan, item.key), (story.previous or not ctx.data.settings.tips_off) and 16 or 22)
    end
    local prev = story.previous and story.previous.estimates[item.key]
    if prev then
      local ratio = prev.estimate > 0 and prev.need / prev.estimate or 1
      local lean = math.abs(ratio - 1) < 0.08 and "about right" or
        (ratio > 1 and (math.floor((ratio - 1) * 100 + 0.5) .. "% more than you thought") or
        (math.floor((1 - ratio) * 100 + 0.5) .. "% less than you thought"))
      y = y - layout.label(ui, y, "Last semester" .. (prev.title and prev.title ~= item.title and ("'s " .. prev.title) or "") ..
        ": guessed " .. clock.hm(prev.estimate) .. ", needed " .. clock.hm(prev.need) .. " (" .. lean .. ")." ..
        (prev.finished and "" or (" You finished " .. clock.hm(prev.done) .. " of it.")),
        { font = "small", color = theme.story }) - 2
    end
    -- one result is one roll of the dice: the range is the better guide
    if prev and times then
      local more = 0
      for _, e in ipairs(times) do if e.minutes > item.estimate then more = more + 1 end end
      if more >= 4 and y > layout.BOTTOM + 85 then y = y - layout.label(ui, y, (more == 5 and "All" or "Four of the") .. " five needed longer than your guess.", { font = "small" }) - 2 end
    end
    y = y - 6
    step_row(ui, y - 14, "estimate", "You: " .. clock.hm(item.estimate), function(delta)
      ctx.story_plan_estimate(item.key, item.estimate + delta)
    end, { label = "1h", step = 60 }, { label = "15m", step = 15 })
    y = y - 38
  end
  if story.previous then
    if y < layout.BOTTOM + 90 then y = nil else
    for i = 1, math.min(2, #story.previous.lessons) do
      local text = (i == 1 and "To work on: " or "- ") .. story.previous.lessons[i]
      -- only what fits above the button
      local rows = math.ceil(#text * theme.char_width.small / layout.WIDTH) + 1
      if y - rows * theme.line_height.small < layout.BOTTOM + 30 then break end
      y = y - layout.label(ui, y, text, { font = "small", color = theme.story }) - 2
    end
    end
  else
    tips.show(ui, ctx, "plan_estimates", "Step 1. Your estimates will be compared with what really happens. " ..
      "Estimating is separate from scheduling.", y)
  end
  layout.row(ui, layout.BOTTOM + 10, 40, {
    unseen and { label = "Next guess: " .. unseen.title, id = "plan:next_task", style = "story", run = function() args.sel = unseen.key; ctx.render() end } or
    { label = "Next: build the timetable", id = "plan:to_timetable", style = "story", run = function() args.step = "timetable"; ctx.render() end },
  })
end

---------------------------------------------------------------------------
-- Step 2: the timetable, one day at a time
---------------------------------------------------------------------------
local function day_selector(ui, ctx, story, args, plan_for_days)
  local entries = {}
  for day = 1, story.days do
    local mark = story.phase ~= "planning" and day == story.day
    entries[#entries + 1] = { label = tostring(day), id = "day:" .. day, font = "small",
      style = day == args.day and "selected" or (mark and "story" or "secondary"),
      run = function()
        args.day, args.page, args.problem, args.note, args.picked = day, 0, nil, nil, nil
        -- a new day starts from its first free time, not from an overlap
        if story.phase == "planning" then args.start = timetable.next_free(story.plan, day, 540, args.dur or 60) or args.start end
        ctx.render()
      end }
  end
  layout.row(ui, layout.TOP - 14, 28, entries, { gap = 2, font = "small" })
end

local function slot_label(plan, s)
  local item = timetable.find(plan, s.item)
  return clock.fmt(s.start) .. "-" .. clock.fmt(s.finish) .. "  " .. (item and item.title or s.item)
end

local function due_line(story, plan, day)
  local due = {}
  for _, item in ipairs(plan.items) do
    if item.kind == "task" and item.due == day then due[#due + 1] = item.title end
  end
  return "Day " .. day .. ", " .. clock.weekday_name(day) .. (#due > 0 and ("   Due: " .. table.concat(due, ", ")) or "")
end

local function slot_list(ui, ctx, story, args, plan, y, editable)
  local slots = timetable.slots_on(plan, args.day)
  local PAGE = editable and (tips.wanted(ctx, "plan_timetable") and 2 or 3) or PAGE -- leaves room for the tip and the notes
  local pages = math.max(1, math.ceil(#slots / PAGE))
  args.page = math.min(args.page or 0, pages - 1)
  local first = args.page * PAGE
  for i = first + 1, math.min(#slots, first + PAGE) do
    local s = slots[i]
    local item = timetable.find(plan, s.item)
    local color = s.fixed and theme.muted or (item.kind == "task" and theme.story or theme.ink)
    ui:box(layout.LEFT + 5, y - 11, 10, 16, calendar.color(plan, s.item))
    ui:text(layout.LEFT + 18, y - 11, ui.fit(slot_label(plan, s) .. (s.fixed and "  (fixed)" or ""), layout.WIDTH - 58, "small"),
      { pivot = gui.PIVOT_W, font = "small", color = color })
    if editable and not s.fixed then
      ui:button(layout.RIGHT - 14, y - 11, 28, 20, "x", function() args.problem = nil; ctx.story_plan_remove(s.id) end,
        { id = "rm:" .. s.id, style = "secondary", font = "small" })
    end
    y = y - 24
  end
  if #slots == 0 then
    ui:text(layout.LEFT, y - 11, "Nothing scheduled.", { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
    y = y - 24
  end
  if pages > 1 then
    ui:button(layout.RIGHT - 80, y - 9, 80, 18, "< " .. (args.page + 1) .. "/" .. pages .. " >", function()
      args.page = (args.page + 1) % pages; ctx.render() end, { id = "page", style = "quiet", font = "small" })
  end
  return y - (pages > 1 and 18 or 0)
end

-- Gets the next block ready: a length that fits what is still to be booked (two
-- hours at most), on a day the work is open, at the first free time.
local function prepare(plan, args, item, from)
  local left = item.kind == "task" and item.estimate - timetable.scheduled(plan, item.key) or 0
  args.dur = left > 0 and math.min(120, left) or 60
  if item.kind == "task" and (timetable.too_early(item, args.day) or args.day > item.due) then args.day, args.page = item.opens or 1, 0 end
  args.start = timetable.next_free(plan, args.day, from or 540, args.dur) or args.start or 540
end

-- After a block is booked: the same work again while hours are missing, then the
-- next work that needs some. How much contingency to keep is left to the player.
local function after_booking(plan, args, items, item)
  local left = item.kind == "task" and item.estimate - timetable.scheduled(plan, item.key) or nil
  if not left or left > 0 then
    args.dur = left and math.min(args.dur, left) or args.dur
    args.start = timetable.next_free(plan, args.day, args.start, args.dur) or args.start
    return
  end
  for i, other in ipairs(items) do
    if other.kind == "task" and timetable.scheduled(plan, other.key) < other.estimate then
      args.item, args.note = i, item.title .. " is booked. Next: " .. other.title .. "."
      return prepare(plan, args, other)
    end
  end
  args.note = "Every guess is booked. What about contingency?"
  for i, other in ipairs(items) do
    if other.kind == "buffer" then args.item = i; return prepare(plan, args, other) end
  end
end

local function timetable_step(ui, ctx, story, args)
  local plan = story.plan
  args.day = args.day or 1
  local items = schedulable(plan)
  args.item = math.min(args.item or 1, #items)
  if not args.dur then prepare(plan, args, items[args.item]) end
  args.start = args.start or timetable.next_free(plan, args.day, 540, args.dur) or 540
  day_selector(ui, ctx, story, args)
  local add
  local function pick(day, minute)
    args.problem, args.note = nil, nil
    local start = math.floor(minute / 30) * 30
    local near = args.picked and day == args.day and minute >= args.start - 30 and minute <= args.start + args.dur + 30
    if near then add({ day }); return end -- the second click books it
    args.day, args.page = day, 0
    local s = timetable.slot_at(plan, day, minute)
    if s and not s.fixed then
      for i, other in ipairs(items) do if other.key == s.item then args.item = i end end
    end
    args.start = timetable.next_free(plan, day, math.max(clock.PLAN_FROM, start), args.dur) or args.start
    args.picked = true
    ctx.render()
  end
  local y = calendar.draw(ui, plan, story.days, layout.TOP - 34, tips.wanted(ctx, "plan_timetable") and 64 or 90,
    { day = args.day, ghost = { start = args.start, finish = args.start + args.dur }, pick = pick })
  y = y - layout.label(ui, y, due_line(story, plan, args.day), { font = "small", color = theme.story }) - 4
  local item = items[args.item]
  local sched = timetable.scheduled(plan, item.key)
  local info = item.kind == "task" and (clock.hm(sched) .. " of " .. clock.hm(item.estimate)):gsub("(h %d+) min", "%1") or
    (clock.hm(sched) .. " booked")
  local function turn(by) return function() 
    args.item = (args.item - 1 + by) % #items + 1
    args.problem, args.note, args.picked = nil, nil, nil
    prepare(plan, args, items[args.item], args.start)
    ctx.render()
  end end
  layout.row(ui, y - 15, 30, {
    { label = "<", id = "item:prev", style = "secondary", weight = 0.1, run = turn(-1) },
    { label = item.title .. ": " .. info, id = "item", style = "primary", font = "small", run = turn(1) },
    { label = ">", id = "item:next", style = "secondary", weight = 0.1, run = turn(1) },
  }, { gap = 4 })
  y = y - 36
  step_row(ui, y - 12, "start", "starts " .. clock.fmt(args.start), function(d)
    args.start = math.max(clock.PLAN_FROM, math.min(1425, args.start + d)); args.problem = nil; ctx.render() end,
    { label = "1h", step = 60 }, { label = "15m", step = 15 })
  y = y - 32
  step_row(ui, y - 12, "dur", clock.hm(args.dur) .. " to " .. clock.fmt(args.start + args.dur), function(d)
    args.dur = math.max(15, math.min(timetable.SLOT_MAX, args.dur + d)); args.problem = nil; ctx.render() end,
    { label = "1h", step = 60 }, { label = "15m", step = 15 })
  y = y - 34
  add = function(days)
    args.note, args.picked = nil, nil
    args.problem = ctx.story_plan_add(item.key, days, args.start, args.start + args.dur)
    if not args.problem then after_booking(plan, args, items, item) end
    ctx.render()
  end
  layout.row(ui, y - 14, 30, {
    { label = "Add to day " .. args.day, id = "add:one", style = "story", font = "small", run = function() add({ args.day }) end },
    { label = "Weekly", id = "add:weekly", style = "secondary", font = "small", weight = 0.6, run = function()
      local days = {}
      for d = args.day, story.days, 7 do if not timetable.too_early(item, d) then days[#days + 1] = d end end
      add(days) end },
    { label = "Mon-Fri", id = "add:weekdays", style = "secondary", font = "small", weight = 0.6, run = function()
      local days = {}
      for d = 1, story.days do if clock.weekday(d) <= 5 and not timetable.too_early(item, d) then days[#days + 1] = d end end
      add(days) end },
  }, { gap = 4 })
  y = y - 38
  if args.problem then y = y - layout.label(ui, y, args.problem, { font = "small", color = theme.red }) - 4
  elseif args.note then y = y - layout.label(ui, y, args.note, { font = "small", color = theme.green }) - 4 end
  y = slot_list(ui, ctx, story, args, plan, y, true) - 4
  local after_tip = tips.show(ui, ctx, "plan_timetable", "Step 2. Pick a day and a time, then add a block. Or click a time in the picture " ..
    "above, and click it again to book. Leave some contingency after hard work.", y)
  local warnings = after_tip == y and sim.plan_warnings(story) or {}
  local shown = 0
  for i = 1, math.min(2, #warnings) do
    -- stops above the bottom buttons, with a line left for the count
    local rows = math.ceil(#warnings[i] * theme.char_width.small / layout.WIDTH + 0.2)
    if y - (rows + (i < #warnings and 1 or 0)) * theme.line_height.small < layout.BOTTOM + 14 then break end
    y = y - layout.label(ui, y, warnings[i], { font = "small", color = theme.red }) - 1
    shown = i
  end
  if #warnings > shown then layout.label(ui, y, "+" .. (#warnings - shown) .. " more notes before you lock it", { font = "small", color = theme.muted }) end
  layout.row(ui, layout.BOTTOM - 6, 36, {
    { label = "Back", id = "plan:to_estimates", style = "secondary", weight = 0.5, font = "small", run = function() args.step = "estimates"; ctx.render() end },
    -- asks first when it would throw away blocks placed by hand
    { label = args.sure and "Replace my plan?" or "Quick plan", id = "plan:auto", style = args.sure and "danger" or "secondary", font = "small", run = function()
      if sim.in_progress(story) and not story.plan.quick and not args.sure then args.sure = true; ctx.render(); return end
      -- the block about to be booked is chosen again, clear of the new plan
      args.sure, args.problem, args.note, args.dur, args.start, args.picked = nil, nil, nil, nil, nil, nil
      ctx.story_plan_auto()
    end },
    { label = "Review and lock", id = "plan:to_confirm", style = "story", font = "small", run = function() args.step = "confirm"; ctx.render() end },
  }, { gap = 4 })
end

---------------------------------------------------------------------------
-- Step 3: the lock warning
---------------------------------------------------------------------------
local function confirm_step(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Lock the semester", { font = "head", color = theme.story }) - 8
  y = calendar.draw(ui, story.plan, story.days, y, 130, { numbers = true }) - 2
  y = calendar.legend(ui, y) - 6
  y = y - layout.label(ui, y, "Once locked, this timetable cannot change until the semester ends.", { color = theme.red }) - 6
  y = y - layout.label(ui, y, "You still decide how to spend each day: work can run over, you can stop early, and " ..
    "surprises will need answers.", { font = "small" }) - 8
  local warnings = sim.plan_warnings(story)
  if #warnings > 0 then
    y = y - layout.label(ui, y, "Before you lock it (" .. #warnings .. "):", { font = "small", color = theme.muted }) - 2
    local shown = 0
    for i = 1, math.min(5, #warnings) do
      if y < layout.BOTTOM + 105 then break end
      shown = i
      y = y - layout.label(ui, y, warnings[i], { font = "small", color = theme.red }) - 1
    end
    if #warnings > shown then y = y - layout.label(ui, y, "and " .. (#warnings - shown) .. " more like these", { font = "small", color = theme.muted }) end
  else
    y = y - layout.label(ui, y, "Your plan has no warnings.", { font = "small", color = theme.green }) - 2
  end
  layout.footer(ui, y - 4, 40, {
    { label = "Keep editing", id = "plan:edit", style = "secondary", run = function() args.step = "timetable"; ctx.render() end },
    { label = "Lock it and start", id = "plan:lock", style = "story", run = ctx.story_plan_confirm },
  })
end

---------------------------------------------------------------------------
-- After locking: read-only
---------------------------------------------------------------------------
local function day_status(story, day)
  local d = story.exec.settled[day]
  if d then
    local text = "Done. Planned study " .. clock.hm(d.planned) .. ", worked in its slot " .. clock.hm(d.kept)
    if d.freed > 0 then text = text .. ", freed " .. clock.hm(d.freed) end
    if d.missed > 0 then text = text .. ", unused " .. clock.hm(d.missed) end
    if d.obligations > 0 then text = text .. ". Commitments " .. d.attended .. "/" .. d.obligations .. "." end
    return text
  end
  if day == story.day and story.phase == "locked" then return "Today." end
  return "Still ahead."
end

local function locked_view(ui, ctx, story, args)
  args.day = args.day or story.day
  day_selector(ui, ctx, story, args)
  local y = layout.TOP - 36
  y = calendar.draw(ui, story.baseline, story.days, y + 2, 96, { day = args.day, today = story.phase == "locked" and story.day or nil }) - 2
  y = calendar.legend(ui, y) - 4
  y = y - layout.label(ui, y, due_line(story, story.baseline, args.day), { font = "small", color = theme.story }) - 2
  y = slot_list(ui, ctx, story, args, story.baseline, y, false)
  y = y - 6
  y = y - layout.label(ui, y, day_status(story, args.day), { font = "small", color = theme.green }) - 4
  for _, o in ipairs(story.overlays) do
    if o.day == args.day then
      y = y - layout.label(ui, y, "Added during the semester: " .. o.title .. " " .. clock.fmt(o.start) .. "-" .. clock.fmt(o.finish) ..
        " (not part of the original plan).", { font = "small", color = theme.ochre }) - 2
    end
  end
  y = y - layout.label(ui, y, "Contingency reserved: " .. clock.hm(timetable.total_of_kind(story.baseline, "buffer")) ..
    ". Free time reserved: " .. clock.hm(timetable.total_of_kind(story.baseline, "free")) .. ".", { font = "small", color = theme.muted })
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then
    layout.label(ui, layout.TOP, "No semester yet. Create a student from Activities first.", { color = theme.muted })
    layout.row(ui, layout.BOTTOM + 10, 40, { { label = "Create a student", id = "sch:new", style = "story", run = function() ctx.open("story_setup") end } })
    return
  end
  if story.phase ~= "planning" then return locked_view(ui, ctx, story, args) end
  args.step = args.step or "estimates"
  if args.step == "estimates" then return estimates_step(ui, ctx, story, args) end
  if args.step == "timetable" then return timetable_step(ui, ctx, story, args) end
  return confirm_step(ui, ctx, story, args)
end

return M
