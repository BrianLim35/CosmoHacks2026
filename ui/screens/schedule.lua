-- Schedule: plan the whole semester before it starts (guess, book, then a clear
-- warning that locking is final), and afterwards a read-only view of the locked
-- timetable. It uses the wide panel: the work on the left, the timetable beside
-- it. Everything here is fiction; it never touches the player's real data.
local theme = require "ui.theme"
local layout = require "ui.layout"
local sim = require "story.sim"
local clock = require "story.clock"
local timetable = require "story.timetable"
local compare = require "story.compare"
local tips = require "ui.tips"
local calendar = require "ui.calendar"
local grid = require "ui.grid"
local steps = require "story.steps"
local shapes = require "story.shapes"
local examples = require "story.examples"
local aspirations = require "story.aspirations"
local budget = require "story.budget"
local charts = require "ui.charts"

local M = {}

function M.title(args, ctx)
  local story = ctx.data.story
  if story and story.phase ~= "planning" then return "Locked timetable" end
  return "Plan the semester"
end

function M.wide(args, ctx) return ctx.data.story ~= nil end

local TRACK = vmath.vector4(0.85, 0.85, 0.82, 1)

local function schedulable(plan)
  local out = {}
  for _, item in ipairs(plan.items) do
    if item.kind ~= "fixed" then out[#out + 1] = item end
  end
  return out
end

-- Has the player booked anything yet?
local function started(plan)
  for _, s in ipairs(plan.slots) do if not s.fixed then return true end end
  return false
end

-- "1.5" for an hour and a half, "2" for two: hours where there is little room.
local function short_hours(minutes)
  return (string.format("%.2f", minutes / 60):gsub("0+$", ""):gsub("%.$", ""))
end

-- A value with a button on each side to change it.
local function stepper(ui, left, y, w, id, text, change, font)
  ui:button(left + 17, y, 34, 32, "-", function() change(-1) end, { id = id .. ":-s", style = "secondary", name = id .. ": less" })
  ui:text(left + w / 2, y, text, { font = font or "body" })
  ui:button(left + w - 17, y, 34, 32, "+", function() change(1) end, { id = id .. ":+s", style = "secondary", name = id .. ": more" })
end

-- The three steps, beside the title. A step opens once the one before it is done.
local function step_tabs(ui, ctx, story, args, ready)
  local function go(step) return function() args.step = step; ctx.render() end end
  layout.tabs(ui, {
    { label = "1 Guess", id = "step:estimates", style = args.step == "estimates" and "selected" or "secondary", run = go("estimates") },
    { label = "2 Book the time", id = "step:timetable", style = args.step == "timetable" and "selected" or "secondary", run = go("timetable"), enabled = ready },
    { label = "3 Review and lock", id = "step:confirm", style = args.step == "confirm" and "selected" or "secondary", run = go("confirm"), enabled = ready },
  }, 420, 570)
end

---------------------------------------------------------------------------
-- Step 1: guesses
---------------------------------------------------------------------------
-- What the same work took other people, as bars, with the guess drawn across
-- them. Clicking or dragging on the bars sets the guess. Returns the next y.
local function others(ui, ctx, y, item, times, color, step, args, mine)
  local guess, key = mine and mine.estimate or item.estimate, item.key .. (mine and args.part or "")
  -- the scale only grows while this work is open: a press sets the guess and
  -- the release reads the same spot, so it must still mean the same hours
  args.scale = args.scale or {}
  local most = math.max(guess, args.scale[key] or 0)
  for _, e in ipairs(times) do most = math.max(most, math.ceil(e.minutes * 1.25 / 60) * 60) end
  args.scale[key] = most
  local left, room = layout.LEFT + 70, layout.WIDTH - 70 - 120
  local function at(m) return room * m / most end
  local top = y
  for _, e in ipairs(times) do
    ui:text(layout.LEFT, y - step / 2, e.name, { pivot = gui.PIVOT_W, color = theme.muted })
    ui:box(left + room / 2, y - step / 2, room, step - 10, vmath.vector4(1, 1, 1, 0.55))
    ui:card(left + at(e.minutes) / 2, y - step / 2, at(e.minutes), step - 10, color)
    -- where that time usually goes, step by step
    local part = 0
    for i = 1, mine and 0 or #(item.steps or {}) - 1 do
      part = part + item.steps[i].share
      ui:box(left + at(e.minutes) * part, y - step / 2, 2, step - 10, theme.panel)
    end
    ui:text(layout.RIGHT, y - step / 2, clock.hm(e.minutes), { pivot = gui.PIVOT_E })
    y = y - step
  end
  for hour = 1, math.floor(most / 60) do
    if hour % (most > 600 and 2 or 1) == 0 then ui:text(left + at(hour * 60), y - 9, hour .. " h", { font = "small", color = theme.muted }) end
  end
  local mark = ui:box(left + at(guess), (top + y) / 2, 4, top - y + 10, theme.ink)
  local label = ui:text(left + at(guess), top + 14, "you", { font = "small" })
  local function minutes_at(px) return math.max(15, math.floor((px - left) / room * most / 15 + 0.5) * 15) end
  local function set(px)
    if mine then ctx.story_plan_step(item.key, args.part, minutes_at(px)) else ctx.story_plan_estimate(item.key, minutes_at(px)) end
  end
  ui:spot(left + room / 2, (top + y) / 2, room + 20, top - y, "guess", set, { drop = set, drag = function(px)
    local x = left + at(minutes_at(math.min(px, left + room)))
    gui.set_position(mark, vmath.vector3(x, (top + y) / 2, 0))
    gui.set_position(label, vmath.vector3(x, top + 14, 0))
  end })
  return y - 24, top
end

local function quarter(m) return math.floor(m / 15 + 0.5) * 15 end

local function guess_list(ui, ctx, story, args, tasks)
  local y = layout.TOP
  y = y - layout.label(ui, y, story.profile.name .. "'s work this semester", { color = theme.story }) - 6
  local shape = shapes.get(story.shape)
  if shape and shape.title then
    y = y - layout.label(ui, y + 2, shape.title, { font = "head" }) - 2
    y = y - layout.label(ui, y + 2, shapes.text(shape, story.profile), { font = "small", color = theme.muted }) - 4
  end
  if story.news and (story.semester or 1) > 1 then
    y = y - layout.label(ui, y + 2, (shape and shape.title and "Also: " or "New this time: ") .. table.concat(story.news, "; ") .. ".", { font = "small", color = theme.muted }) - 4
  end
  -- the hope and the notebook share the column with a returning player's work
  local below = story.hope and (story.previous and 170 or 78) or 30
  local tall = math.max(44, math.min(56, (y - layout.BOTTOM - below) / #tasks))
  for _, item in ipairs(tasks) do
    local selected = args.sel == item.key
    ui:button(layout.X, y - tall / 2, layout.WIDTH, tall - 6, "", function() args.sel = item.key; args.part = nil; ctx.render() end,
      { id = "est:" .. item.key, style = selected and "selected" or "secondary", name = item.title .. ", your guess " .. clock.hm(item.estimate) })
    ui:card(layout.LEFT + 14, y - tall / 2, 10, tall - 18, calendar.color(story.plan, item.key))
    ui:text(layout.LEFT + 28, y - tall / 2 + 9, item.title, { pivot = gui.PIVOT_W })
    ui:text(layout.LEFT + 28, y - tall / 2 - 11, ((item.opens or 1) > 1 and ("day " .. item.opens .. " to ") or "due day ") .. item.due ..
      (item.important and ", counts double" or ""),
      { pivot = gui.PIVOT_W, font = "small", color = selected and theme.ink or theme.muted })
    ui:text(layout.RIGHT - 12, y - tall / 2, args.looked[item.key] and short_hours(item.estimate) .. " h" or "?", { pivot = gui.PIVOT_E })
    y = y - tall
  end
  local hope = aspirations.preview(story)
  if hope and y - 74 > layout.BOTTOM - 20 then
    y = y - 10
    y = y - layout.label(ui, y, "And what " .. story.profile.name .. " hopes for", { color = theme.story }) - 6
    ui:button(layout.X, y - 21, layout.WIDTH, 42, aspirations.spec(story).short, function() args.sel = "hope"; ctx.render() end,
      { id = "est:hope", style = args.sel == "hope" and "selected" or "secondary", name = "Hope: " .. hope.title })
    y = y - 48
  end
  -- all of it together, once every piece has been guessed
  local seen = true
  for _, item in ipairs(tasks) do seen = seen and args.looked[item.key] end
  if seen and not ctx.practice() then
    local text, how = budget.sentence(story.plan, sim.LOAD_FREE)
    local total = "In all " .. clock.hm(budget.of(story.plan, story.days).guessed) .. ". " .. text
    if y - math.ceil(#total * theme.char_width.small / layout.WIDTH + 0.6) * theme.line_height.small > layout.BOTTOM - 26 then
      y = y - layout.label(ui, y - 4, total, { font = "small", color = how == "over" and theme.red or (how == "close" and theme.ochre or theme.muted) }) - 4
    end
  end
  -- the player's own record, which is the part that carries over to real work
  local fits = math.min(3, math.floor((y - layout.BOTTOM - 34) / 35))
  local rows, together = compare.notebook(ctx.data.story_history, fits)
  if rows and fits > 0 and not ctx.practice() then
    y = y - 10
    y = y - layout.label(ui, y, "Your own guesses so far", { color = theme.story }) - 3
    local most = 0
    for _, r in ipairs(rows) do most = math.max(most, r.guessed, r.needed) end
    for _, r in ipairs(rows) do
      local from, room = layout.LEFT + 62, layout.WIDTH - 62 - 182
      ui:text(layout.LEFT, y - 16, (r.name and r.name ~= story.profile.name and r.name:sub(1, 6) or "Sem.") .. " " .. r.semester, { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
      ui:box(from + room * r.guessed / most / 2, y - 8, room * r.guessed / most, 9, theme.muted)
      ui:box(from + room * r.needed / most / 2, y - 23, room * r.needed / most, 9, theme.story)
      ui:text(layout.RIGHT, y - 8, clock.hm(quarter(r.guessed)) .. " guessed", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
      ui:text(layout.RIGHT, y - 23, clock.hm(quarter(r.needed)) .. " needed", { pivot = gui.PIVOT_E, font = "small", color = theme.story })
      y = y - 35
    end
    layout.label(ui, y, together, { font = "small" })
  end
end

-- What the student hopes for: the dates and the hours, so they can be planned
-- around. Nothing to guess here, and nothing that must be done.
local function hope_detail(ui, ctx, story)
  local hope, y = aspirations.preview(story), layout.TOP
  y = y - layout.label(ui, y, story.profile.name .. " hopes for " .. hope.title, { font = "head" }) - 8
  if story.previous and story.previous.hoped then
    y = y - layout.label(ui, y, "Last semester: " .. story.previous.hoped .. ".", { color = theme.green }) - 8
  end
  for _, line in ipairs(hope.lines) do y = y - layout.label(ui, y, line, {}) - 8 end
  y = y - layout.label(ui, y, hope.hours .. ".", {}) - 14
  y = y - layout.label(ui, y, "It is not part of the score, and it wants the same hours as everything else. Book time for \"" ..
    aspirations.spec(story).book .. "\" in the next step, or see during the semester what is left over.", { color = theme.story }) - 8
end

local function guess_detail(ui, ctx, story, args, item, onward)
  local plan = story.plan
  local y = layout.TOP
  y = y - layout.label(ui, y, "How long will the " .. item.title:sub(1, 1):lower() .. item.title:sub(2) .. " take?", { font = "head" }) - 4
  y = y - layout.label(ui, y, item.steps and steps.rule(plan, item) or item.clue or "", { color = theme.muted }) - 16
  local mine = item.steps and item.steps[args.part or 0] -- the step being guessed, or nil for the whole
  local times = examples.times(story.seed, item)
  if times and mine then -- the part of it this step usually takes
    for _, e in ipairs(times) do e.minutes = math.max(15, quarter(e.minutes * mine.share)) end
  end
  -- last semester's lessons are about all of the work, so they are said once, with the first piece, and room is kept for the main one
  local first
  for _, other in ipairs(plan.items) do first = first or (other.kind == "task" and other or nil) end
  local lesson = item == first and story.previous and story.previous.lessons[1]
  lesson = lesson and "From last semester: " .. lesson:gsub("^Again: ", "")
  local room = y - layout.BOTTOM
  if lesson then room = room - (math.ceil(#lesson * theme.char_width.small / layout.WIDTH) + 1) * theme.line_height.small - 20 end
  if times then
    y = y - layout.label(ui, y, "What " .. (mine and ("step " .. args.part .. " (" .. mine.title .. ")") or "it") .. " took five made-up students last year:", {}) - 24
    y = others(ui, ctx, y, item, times, calendar.color(plan, item.key), math.max(22, math.min(38, (room - (item.steps and 258 or 210)) / 5)), args, mine)
  end
  y = y - 8
  local function change(by)
    if mine then ctx.story_plan_step(item.key, args.part, mine.estimate + by) else ctx.story_plan_estimate(item.key, item.estimate + by) end
  end
  if item.steps then
    local entries = { { label = "Whole", hint = clock.hm(item.estimate), id = "part:0", style = mine and "secondary" or "selected", font = "small",
      run = function() args.part = nil; ctx.render() end } }
    for i, s in ipairs(item.steps) do
      entries[#entries + 1] = { label = i .. " " .. s.title, hint = clock.hm(s.estimate), id = "part:" .. i, style = args.part == i and "selected" or "secondary",
        font = "small", run = function() args.part = i; ctx.render() end }
    end
    layout.row(ui, y - 16, 40, entries, { gap = 6 })
    y = y - 48
  end
  layout.row(ui, y - 18, 36, {
    { label = "-1h", id = "estimate:-b", style = "secondary", weight = 0.6, run = function() change(-60) end },
    { label = "-15m", id = "estimate:-s", style = "secondary", weight = 0.6, run = function() change(-15) end },
    { gap = true, weight = 1.6 },
    { label = "+15m", id = "estimate:+s", style = "secondary", weight = 0.6, run = function() change(15) end },
    { label = "+1h", id = "estimate:+b", style = "secondary", weight = 0.6, run = function() change(60) end },
  })
  ui:text(layout.X, y - 18, (mine and (mine.title .. ": ") or "Your guess: ") .. clock.hm(mine and mine.estimate or item.estimate), { font = "head" })
  -- one stop for the keyboard: left and right change the guess, Enter moves on
  ui:area(layout.X, y - 18, layout.WIDTH, 44, "guess", item.title .. (mine and (", " .. mine.title) or "") .. ", your guess " .. clock.hm(mine and mine.estimate or item.estimate) ..
    ". Left and right change it, Enter goes on.", {
      left = function() change(-15) end, right = function() change(15) end, less = function() change(-60) end, more = function() change(60) end,
      enter = onward })
  y = y - 48
  local prev = story.previous and story.previous.estimates[item.key]
  if prev then
    local ratio = prev.estimate > 0 and prev.need / prev.estimate or 1
    local lean = math.abs(ratio - 1) < 0.08 and "about right" or
      (ratio > 1 and (math.floor((ratio - 1) * 100 + 0.5) .. "% more than you thought") or
      (math.floor((1 - ratio) * 100 + 0.5) .. "% less than you thought"))
    y = y - layout.label(ui, y, "Last semester" .. (prev.title and prev.title ~= item.title and ("'s " .. prev.title) or "") ..
      ": guessed " .. clock.hm(prev.estimate) .. ", needed " .. clock.hm(prev.need) .. " (" .. lean .. ")." ..
      (prev.finished and "" or (" You finished " .. clock.hm(prev.done) .. " of it.")),
      { font = "small", color = theme.story }) - 4
  end
  -- one result is one roll of the dice: the five are the better guide
  if times then
    local more = 0
    for _, e in ipairs(times) do if e.minutes > (mine and mine.estimate or item.estimate) then more = more + 1 end end
    if more >= 4 then y = y - layout.label(ui, y, (more == 5 and "All" or "Four of the") .. " five needed longer than your guess.", { font = "small" }) - 4 end
  end
  if story.previous then
    for i = 1, lesson and math.min(2, #story.previous.lessons) or 0 do
      local text = i == 1 and lesson or ("Also: " .. story.previous.lessons[i]:gsub("^Again: ", ""))
      local rows = math.ceil(#text * theme.char_width.small / layout.WIDTH) + 1
      if y - rows * theme.line_height.small < layout.BOTTOM + 14 then break end -- only what fits above the button
      y = y - layout.label(ui, y, text, { font = "small", color = theme.story }) - 4
    end
  else
    tips.show(ui, ctx, "plan_estimates", "Your guesses will be compared with what really happens. Drag the dark line, or use the buttons. " ..
      "When to do the work comes next.", y)
  end
end

local function estimates_step(ui, ctx, story, args)
  local tasks = {}
  for _, item in ipairs(story.plan.items) do if item.kind == "task" then tasks[#tasks + 1] = item end end
  args.sel = args.sel or tasks[1].key
  -- every assignment is looked at once before the timetable: guessing is the point
  args.looked = args.looked or {}
  if started(story.plan) then for _, item in ipairs(tasks) do args.looked[item.key] = true end end
  args.looked[args.sel] = true
  local unseen
  for _, item in ipairs(tasks) do unseen = unseen or (not args.looked[item.key] and item) or nil end
  step_tabs(ui, ctx, story, args, not unseen)
  local function onward()
    args.part = nil
    if unseen then args.sel = unseen.key
    else args.step = "timetable"; if ui.keyboard then ui.focus_id = "grid" end end
    ctx.render()
  end
  layout.column(layout.LEFT, 370, guess_list, ui, ctx, story, args, tasks)
  if args.sel == "hope" then layout.column(layout.LEFT + 410, layout.WIDTH - 410, hope_detail, ui, ctx, story)
  else layout.column(layout.LEFT + 410, layout.WIDTH - 410, guess_detail, ui, ctx, story, args, timetable.find(story.plan, args.sel), onward) end
  layout.row(ui, layout.BOTTOM - 6, 38, {
    unseen and { label = "Next guess: " .. unseen.title, id = "plan:next_task", style = "story", run = onward } or
    { label = "Next: book the time", id = "plan:to_timetable", style = "story", run = onward },
  }, { left = layout.LEFT + 410, width = layout.WIDTH - 410 })
end

---------------------------------------------------------------------------
-- Step 2: booking
---------------------------------------------------------------------------
-- Gets the next block ready: a length that fits what is still to be booked (two
-- hours at most), on a day the work is open, at the first free time.
local function prepare(plan, args, item, from)
  local left = item.kind == "task" and item.estimate - timetable.scheduled(plan, item.key) or 0
  args.dur = left > 0 and math.min(120, left) or 60
  if timetable.too_early(item, args.day) or (item.kind == "task" and args.day > item.due) then args.day = item.opens or 1 end
  args.start = timetable.next_free(plan, args.day, from or 540, args.dur) or args.start or 540
end

-- A day with this much study on it is full enough: the next suggestion moves on.
local FULL_DAY = 240
local function next_day(plan, args, item)
  local last = item.kind == "task" and item.due or 14
  for day = args.day, last do
    if not timetable.too_early(item, day) and timetable.day_load(plan, day) < FULL_DAY and
      timetable.next_free(plan, day, day == args.day and args.start or 540, args.dur) then
      if day ~= args.day then args.day, args.start = day, 540 end
      return
    end
  end
end

-- After a block is booked: the same work again while hours are missing, then the
-- next work that needs some. How much contingency to keep is left to the player.
local function after_booking(plan, args, items, item)
  local left = item.kind == "task" and item.estimate - timetable.scheduled(plan, item.key) or nil
  if not left or left > 0 then
    args.dur = left and math.min(args.dur, left) or args.dur
    if left then next_day(plan, args, item) end
    args.start = timetable.next_free(plan, args.day, args.start, args.dur) or args.start
    return
  end
  for i, other in ipairs(items) do
    if other.kind == "task" and timetable.scheduled(plan, other.key) < other.estimate then
      args.item, args.note = i, item.title .. " is booked. Next: " .. other.title .. "."
      prepare(plan, args, other)
      next_day(plan, args, other)
      args.start = timetable.next_free(plan, args.day, args.start, args.dur) or args.start
      return
    end
  end
  args.note = "Every guess is booked. What about contingency?"
  for i, other in ipairs(items) do
    if other.kind == "buffer" then args.item = i; return prepare(plan, args, other) end
  end
end

-- Minutes from `start` to whatever is booked next that day; 0 on something.
local function room_at(plan, day, start, ignore)
  local limit = clock.MIDNIGHT
  for _, s in ipairs(timetable.slots_on(plan, day)) do
    if s.id ~= ignore then
      if s.start <= start and start < s.finish then return 0 end
      if s.start > start then limit = math.min(limit, s.start) end
    end
  end
  return limit - start
end

local function work_list(ui, ctx, story, args, items)
  local plan, y = story.plan, layout.TOP
  local tall = math.min(48, (y - layout.BOTTOM - 40) / #items)
  for i, item in ipairs(items) do
    local chosen, booked = i == args.item, timetable.scheduled(plan, item.key)
    local middle = y - tall / 2
    ui:button(layout.X, middle, layout.WIDTH, tall - 5, "", function()
      args.item, args.selected, args.problem, args.note = i, nil, nil, nil
      prepare(plan, args, item, args.start)
      ctx.render()
    end, { id = "item:" .. item.key, style = chosen and "selected" or "secondary",
      name = item.title .. ", " .. clock.hm(booked) .. (item.kind == "task" and (" of " .. clock.hm(item.estimate)) or "") .. " booked" })
    ui:card(layout.LEFT + 20, middle, 28, tall - 14, calendar.color(plan, item.key))
    ui:text(layout.LEFT + 20, middle, args.signs[item.key], { font = "small", color = theme.on(calendar.color(plan, item.key)) })
    ui:text(layout.LEFT + 42, middle + (tall > 34 and 10 or 0), ui.fit(item.title, layout.WIDTH - 48, "small"), { pivot = gui.PIVOT_W, font = "small" })
    if tall > 34 then
      local muted = chosen and theme.ink or theme.muted
      if item.kind == "task" then
        ui:text(layout.LEFT + 42, middle - 7, short_hours(booked) .. " of " .. short_hours(item.estimate) .. " h, due day " .. item.due, { pivot = gui.PIVOT_W, font = "small", color = muted })
        local w = layout.WIDTH - 16
        ui:box(layout.X, middle - tall / 2 + 5, w, 3, TRACK)
        if booked > 0 then
          local full = math.min(1, booked / item.estimate)
          ui:box(layout.X - w / 2 + w * full / 2, middle - tall / 2 + 5, w * full, 3, full >= 1 and theme.green or theme.blue)
        end
      else
        ui:text(layout.LEFT + 42, middle - 7, (booked > 0 and (clock.hm(booked) .. " booked") or "none booked") .. (item.opens and item.kind == "optional" and (", days " .. item.opens .. " to " .. (story.hope.close or story.hope.final)) or ""), { pivot = gui.PIVOT_W, font = "small", color = muted })
      end
    end
    y = y - tall
  end
  -- what the review will ask about, as far as it fits
  local warnings = sim.plan_warnings(story)
  y = y - 6
  local shown = 0
  for i = 1, #warnings do
    local rows = math.ceil(#warnings[i] * theme.char_width.small / layout.WIDTH + 0.3)
    if y - (rows + (i < #warnings and 1 or 0)) * theme.line_height.small < layout.BOTTOM - 26 then break end
    y = y - layout.label(ui, y, warnings[i], { font = "small", color = theme.red }) - 2
    shown = i
  end
  if #warnings > shown and y - theme.line_height.small >= layout.BOTTOM - 28 then
    layout.label(ui, y, "+" .. (#warnings - shown) .. " notes before you lock it", { font = "small", color = theme.muted })
  end
end

local KEYS_HINT = "Arrows move, Enter books, - and + set the length, Q and E the work, Backspace removes, F reviews."

local function timetable_step(ui, ctx, story, args)
  local plan, days = story.plan, story.days
  args.day = args.day or 1
  local items = schedulable(plan)
  args.item = math.min(args.item or 1, #items)
  if not args.dur then prepare(plan, args, items[args.item]) end
  args.start = args.start or 540
  args.signs = grid.signs(plan)
  local item = items[args.item]
  local picked = args.selected and timetable.slot_by_id(plan, args.selected)
  if not picked then args.selected = nil end

  local function clear() args.problem, args.note = nil, nil end
  local function choose(key) for i, other in ipairs(items) do if other.key == key then args.item = i end end end
  local function add(on, start, length)
    clear()
    args.selected = nil
    args.problem = ctx.story_plan_add(item.key, on, start, start + length)
    if not args.problem then
      args.day, args.start, args.dur = on[1], start, length
      after_booking(plan, args, items, item)
    end
    ctx.render()
  end
  -- Books at a place on the timetable, no longer than the gap there.
  local function book(day, start, length)
    local room = room_at(plan, day, start)
    if room <= 0 then args.problem = "Something is already booked there."; ctx.render(); return end
    add({ day }, start, math.min(length, room))
  end
  local function remove(id)
    clear()
    args.selected = nil
    ctx.story_plan_remove(id)
    ctx.render()
  end
  local function move(slot, day, start, finish)
    clear()
    args.problem = ctx.story_plan_move(slot.id, day, start, finish)
    if not args.problem then args.day, args.start = day, start end
    ctx.render()
  end
  local function turn(by)
    args.item = (args.item - 1 + by) % #items + 1
    clear()
    args.selected = nil
    prepare(plan, args, items[args.item], args.start)
    ctx.render()
  end

  step_tabs(ui, ctx, story, args, true)
  layout.column(layout.LEFT, 290, work_list, ui, ctx, story, args, items)

  local left, width = layout.LEFT + 310, layout.WIDTH - 310
  local foot, strip = layout.BOTTOM - 6, layout.BOTTOM + 38
  local g = grid.new(left, layout.TOP + 10, width, layout.TOP + 10 - (strip + 68), days)
  local ghost = not picked and { day = args.day, start = args.start, finish = math.min(clock.MIDNIGHT, args.start + args.dur) } or nil
  grid.draw(ui, g, plan, { day = args.day, ghost = ghost, selected = args.selected, meter = sim.LOAD_FREE })
  if story.hope and story.hope.id ~= "career" and story.hope.id ~= "balance" then
    grid.mark(ui, g, story.hope.final, story.hope.at, story.hope.at + story.hope.len, args.signs and args.signs.hope)
  end
  local shadow = grid.shadow(ui, g)

  local full = budget.load(plan, args.day) > sim.LOAD_FREE and "Day " .. args.day .. " is fuller than an unhurried day: see the line above it."
  -- one line that says what a click, or a key, would do
  local rest = args.problem or args.note or (ui.keyboard and KEYS_HINT) or
    (picked and "Drag it to move it, or change it below." or full or "Click a free time to book " .. item.title .. ". Drag to choose how long.")
  local line = ui:text(left, strip + 29, ui.fit(rest, width, "small"),
    { pivot = gui.PIVOT_W, font = "small", color = args.problem and theme.red or (args.note and theme.green or theme.muted) })
  local function say(text) gui.set_text(line, ui.fit(text, width, "small")); gui.set_color(line, theme.ink) end

  -- The mouse: where it is, as a day and the start of a block.
  local function place(px, py)
    local day, minute = grid.at(g, px, py)
    if not day then return nil end
    local slot = timetable.slot_at(plan, day, minute)
    if slot then return day, minute, slot end
    local start = grid.snap(minute)
    for _, s in ipairs(timetable.slots_on(plan, day)) do -- a gap that starts between two half hours
      if s.finish > start and s.finish <= minute then start = s.finish end
    end
    return day, start
  end
  local function length_at(day, start) return math.min(args.dur, room_at(plan, day, start)) end
  local function words(what, day, start, length)
    return what .. ": day " .. day .. " " .. clock.weekday_name(day) .. ", " .. clock.fmt(start) .. "-" .. clock.fmt(start + length) .. " (" .. clock.hm(length) .. ")"
  end
  local function hover(px, py)
    local day, start, slot
    if px then day, start, slot = place(px, py) end
    if not day then shadow.hide(); gui.set_text(line, ui.fit(rest, width, "small")); return end
    if slot then
      shadow.hide()
      local what = timetable.find(plan, slot.item)
      return say(words(what.title, day, slot.start, slot.finish - slot.start) .. (slot.fixed and ". Fixed." or ". Click to change it, or drag it."))
    end
    local length = length_at(day, start)
    shadow.show(day, start, start + length)
    say(words(item.title, day, start, length) .. ". Click to book.")
  end
  local function press(px, py)
    local day, start, slot = place(px, py)
    args.drag = nil
    if not day then return end
    clear()
    if slot then
      if slot.fixed then
        args.selected, args.problem = nil, timetable.find(plan, slot.item).title .. " is fixed. It cannot move."
      else
        args.selected, args.day, args.start = slot.id, day, slot.start
        choose(slot.item)
        args.drag = { id = slot.id, grab = start - slot.start, x = px, y = py }
      end
    else
      args.selected, args.day, args.start = nil, day, start
      args.drag = { day = day, from = start, length = length_at(day, start), y = py }
    end
    ctx.render()
  end
  -- Where the block being dragged would go: day, start, length.
  local function dragged(px, py)
    local d = args.drag
    if not d then return nil end
    if not d.id then
      if d.y - py < 10 then return d.day, d.from, d.length end -- a click, not a drag
      local _, minute = grid.at(g, grid.x(g, d.day), math.max(g.top - g.h, py))
      return d.day, d.from, math.max(grid.SNAP, math.min(room_at(plan, d.day, d.from), timetable.SLOT_MAX, math.ceil((minute or clock.MIDNIGHT) / grid.SNAP) * grid.SNAP - d.from))
    end
    local slot = timetable.slot_by_id(plan, d.id)
    if not slot or math.abs(px - d.x) + math.abs(py - d.y) < 8 then return nil end
    local day, minute = grid.at(g, px, py)
    if not day then return nil end
    local length = slot.finish - slot.start
    return day, math.max(clock.PLAN_FROM, math.min(clock.MIDNIGHT - length, grid.snap(minute - d.grab + grid.SNAP / 2))), length, slot
  end
  ui:spot(left + width / 2, g.top - g.h / 2, width, g.h, "calendar", press, {
    hover = hover,
    drag = function(px, py)
      local day, start, length, slot = dragged(px, py)
      if not day then return shadow.hide() end
      shadow.show(day, start, start + length)
      say(words(slot and timetable.find(plan, slot.item).title or item.title, day, start, length))
    end,
    drop = function(px, py)
      local day, start, length, slot = dragged(px, py)
      args.drag = nil
      if not day then return end
      if slot then move(slot, day, start, start + length) else book(day, start, length) end
    end,
  })

  -- The keyboard: a cursor on the timetable, or the chosen block itself.
  local function step_to(dday, dminute)
    clear()
    if not picked then
      args.day = math.max(1, math.min(days, args.day + dday))
      args.start = math.max(clock.PLAN_FROM, math.min(clock.MIDNIGHT - grid.SNAP, dminute == 0 and args.start or grid.snap(args.start + dminute + (dminute < 0 and 15 or 0))))
      return ctx.render()
    end
    local day, start, length = picked.day, picked.start, picked.finish - picked.start
    for _ = 1, 40 do -- over whatever is in the way
      day, start = day + dday, start + dminute
      if day < 1 or day > days or start < clock.PLAN_FROM or start + length > clock.MIDNIGHT then break end
      if timetable.check(plan, day, start, start + length, days, picked.id) then return move(picked, day, start, start + length) end
    end
    args.problem = "There is no room that way."
    ctx.render()
  end
  local function resize(by)
    clear()
    if picked then
      local finish = picked.finish + by
      if finish - picked.start < 15 then finish = picked.start + 15 end
      return move(picked, picked.day, picked.start, finish)
    end
    args.dur = math.max(15, math.min(timetable.SLOT_MAX, args.dur + by))
    ctx.render()
  end
  local under = timetable.slot_at(plan, args.day, args.start)
  -- the keys are read out until one of them has been used
  local function used(keys)
    local out = {}
    for name, fn in pairs(keys) do out[name] = function() args.knows_keys = true; fn() end end
    return out
  end
  ui:area(left + width / 2, g.top - g.h / 2 + 18, width, g.h + 44, "grid", (args.knows_keys and "" or "Timetable. ") .. (picked and "Moving " or "") ..
    words(picked and timetable.find(plan, picked.item).title or item.title, args.day, args.start, picked and picked.finish - picked.start or args.dur) ..
    (under and not picked and (". On " .. timetable.find(plan, under.item).title .. " now") or "") .. "." .. (args.knows_keys and "" or " " .. KEYS_HINT), used({
      left = function() step_to(-1, 0) end, right = function() step_to(1, 0) end,
      up = function() step_to(0, -grid.SNAP) end, down = function() step_to(0, grid.SNAP) end,
      more = function() resize(30) end, less = function() resize(-30) end,
      review = function() args.step = "confirm"; ui.focus_id = "step:confirm"; ctx.render() end,
      previous = function() turn(-1) end, next = function() turn(1) end,
      enter = function()
        if picked then args.selected = nil; prepare(plan, args, item, args.start); return ctx.render() end
        if under and under.fixed then clear(); args.problem = timetable.find(plan, under.item).title .. " is fixed. It cannot move."; return ctx.render() end
        if under then clear(); choose(under.item); args.selected, args.start = under.id, under.start; return ctx.render() end
        book(args.day, args.start, args.dur)
      end,
      remove = function()
        local slot = picked or under
        if slot and not slot.fixed then remove(slot.id) else clear(); args.problem = "There is no block of yours here to remove."; ctx.render() end
      end,
    }))
  ui.alert = args.problem -- read out as well as shown

  -- The same with buttons: the block about to be booked, or the chosen one.
  local day, start, length = args.day, args.start, args.dur
  if picked then day, start, length = picked.day, picked.start, picked.finish - picked.start end
  stepper(ui, left, strip, 168, "day", "Day " .. day .. " " .. clock.weekday_name(day), function(by)
    if picked then return step_to(by, 0) end
    clear()
    args.day = math.max(1, math.min(days, args.day + by))
    args.start = timetable.next_free(plan, args.day, 540, args.dur) or args.start
    ctx.render()
  end, "small")
  stepper(ui, left + 180, strip, 156, "start", clock.fmt(start), function(by)
    if picked then return step_to(0, 15 * by) end
    clear()
    args.start = math.max(clock.PLAN_FROM, math.min(clock.MIDNIGHT - 15, args.start + 15 * by))
    ctx.render()
  end)
  stepper(ui, left + 348, strip, 172, "dur", clock.hm(length), function(by) resize(15 * by) end, "small")
  if picked then
    layout.row(ui, strip, 34, {
      { label = "Remove", id = "rm:" .. picked.id, style = "danger", font = "small", run = function() remove(picked.id) end },
      { label = "Done", id = "pick:done", style = "secondary", font = "small", run = function() args.selected = nil; prepare(plan, args, item, args.start); ctx.render() end },
    }, { gap = 6, left = left + 534, width = width - 534 })
  else
    layout.row(ui, strip, 34, {
      { label = "Book day " .. args.day, id = "add:one", style = "story", font = "small", run = function() add({ args.day }, args.start, args.dur) end },
      { label = "Weekly", id = "add:weekly", style = "secondary", font = "small", weight = 0.7, run = function()
        local on = {}
        for d = args.day, days, 7 do if not timetable.too_early(item, d) then on[#on + 1] = d end end
        add(on, args.start, args.dur) end },
      { label = "Mon-Fri", id = "add:weekdays", style = "secondary", font = "small", weight = 0.75, run = function()
        local on = {}
        for d = 1, days do if clock.weekday(d) <= 5 and not timetable.too_early(item, d) then on[#on + 1] = d end end
        add(on, args.start, args.dur) end },
    }, { gap = 6, left = left + 534, width = width - 534 })
  end
  layout.row(ui, foot, 38, {
    { label = "Back to the guesses", id = "plan:to_estimates", style = "secondary", weight = 0.8, run = function() args.step = "estimates"; ctx.render() end },
    -- asks first when it would throw away blocks placed by hand
    { label = args.sure and "Replace my plan?" or "Quick plan", id = "plan:auto", style = args.sure and "danger" or "secondary", weight = 0.8, run = function()
      if sim.in_progress(story) and not story.plan.quick and not args.sure then args.sure = true; ctx.render(); return end
      -- the block about to be booked is chosen again, clear of the new plan
      clear()
      args.sure, args.dur, args.start, args.selected = nil, nil, nil, nil
      ctx.story_plan_auto()
    end },
    { label = "Review and lock", id = "plan:to_confirm", style = "story", run = function() args.step = "confirm"; ui.focus_id = "step:confirm"; ctx.render() end },
  }, { left = left, width = width })
end

---------------------------------------------------------------------------
-- Step 3: the lock warning
---------------------------------------------------------------------------
local function legend(ui, plan, y)
  local signs = grid.signs(plan)
  for _, item in ipairs(plan.items) do
    local total = 0
    for _, s in ipairs(plan.slots) do if s.item == item.key then total = total + s.finish - s.start end end
    if total > 0 then
      ui:card(layout.LEFT + 12, y - 10, 24, 18, calendar.color(plan, item.key))
      ui:text(layout.LEFT + 12, y - 10, signs[item.key], { font = "small", color = theme.on(calendar.color(plan, item.key)) })
      ui:text(layout.LEFT + 32, y - 10, ui.fit(item.title, layout.WIDTH - 130, "small"), { pivot = gui.PIVOT_W, font = "small" })
      ui:text(layout.RIGHT, y - 10, clock.hm(total), { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
      y = y - 22
    end
  end
  return y - 6
end

local function confirm_side(ui, ctx, story, args)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Once locked, this timetable cannot change until the semester ends.", { color = theme.red }) - 6
  y = y - layout.label(ui, y, "You still decide how to spend each day. Work can run over, and surprises will need answers.", { font = "small" }) - 10
  if story.hope then
    local booked = timetable.scheduled(story.plan, "hope")
    y = y - layout.label(ui, y, aspirations.spec(story).short .. ": " .. (booked > 0 and clock.hm(booked) .. " booked for it." or
      "nothing booked. It gets the hours that are left over."), { font = "small", color = theme.story }) - 8
  end
  local warnings = sim.plan_warnings(story)
  if #warnings > 0 then
    y = y - layout.label(ui, y, "Worth a look first (" .. #warnings .. "):", {}) - 4
    local shown = 0
    for i = 1, #warnings do
      local rows = math.ceil(#warnings[i] * theme.char_width.small / layout.WIDTH + 0.3)
      if y - (rows + 1) * theme.line_height.small < layout.BOTTOM + 20 then break end
      shown = i
      y = y - layout.label(ui, y, "- " .. warnings[i], { font = "small", color = theme.red }) - 3
    end
    if #warnings > shown then y = y - layout.label(ui, y, "and " .. (#warnings - shown) .. " more", { font = "small", color = theme.muted }) end
  else
    y = y - layout.label(ui, y, "Your plan has no warnings.", { color = theme.green }) - 4
  end
  if y - layout.BOTTOM > 22 * 11 then legend(ui, story.plan, y - 10) end
end

local function confirm_step(ui, ctx, story, args)
  step_tabs(ui, ctx, story, args, true)
  local side = 380
  local width = layout.WIDTH - side - 30
  local room = layout.TOP - layout.BOTTOM > 400 and 118 or 0 -- the practice guide leaves none
  local g = grid.new(layout.LEFT, layout.TOP + 10, width, layout.TOP + 10 - (layout.BOTTOM + 50 + room - (room > 0 and 34 or 0)), story.days)
  grid.draw(ui, g, story.plan, { meter = sim.LOAD_FREE })
  if story.hope and story.hope.id ~= "career" and story.hope.id ~= "balance" then
    grid.mark(ui, g, story.hope.final, story.hope.at, story.hope.at + story.hope.len, grid.signs(story.plan).hope)
  end
  if room > 0 then layout.column(layout.LEFT, width, function()
    local b, y = budget.of(story.plan, story.days), g.top - g.h - 30
    y = y - layout.label(ui, y, "Where " .. budget.hours(b.awake) .. " awake go. The line over a day shows how full it is.", { font = "small", color = theme.story }) - 2
    y = charts.budget(ui, y, 14, b) - 2
    local text, how = budget.sentence(story.plan, sim.LOAD_FREE)
    if text then layout.label(ui, y, text, { font = "small", color = how == "over" and theme.red or (how == "close" and theme.ochre or theme.muted) }) end
  end) end
  layout.column(layout.RIGHT - side, side, confirm_side, ui, ctx, story, args)
  layout.row(ui, layout.BOTTOM - 6, 38, {
    { label = "Keep editing", id = "plan:edit", style = "secondary", run = function() args.step = "timetable"; ctx.render() end },
    { label = "Lock it and start", id = "plan:lock", style = "story", run = ctx.story_plan_confirm },
  }, { left = layout.RIGHT - side, width = side })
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

local function day_side(ui, ctx, story, args)
  local plan, day = story.baseline, args.day
  local y = layout.TOP
  y = y - layout.label(ui, y, "Day " .. day .. ", " .. clock.weekday_name(day), { font = "head" }) - 2
  for _, item in ipairs(plan.items) do
    if item.kind == "task" and item.due == day then y = y - layout.label(ui, y, "Due: " .. item.title, { color = theme.red }) - 2 end
  end
  y = y - layout.label(ui, y, day_status(story, day), { font = "small", color = theme.green }) - 10
  local slots = timetable.slots_on(plan, day)
  for _, s in ipairs(slots) do
    local item = timetable.find(plan, s.item)
    ui:card(layout.LEFT + 12, y - 12, 24, 20, calendar.color(plan, s.item))
    ui:text(layout.LEFT + 12, y - 12, args.signs[s.item], { font = "small", color = theme.on(calendar.color(plan, s.item)) })
    ui:text(layout.LEFT + 34, y - 12, ui.fit(clock.fmt(s.start) .. "-" .. clock.fmt(s.finish) .. "  " .. item.title, layout.WIDTH - 36, "small"),
      { pivot = gui.PIVOT_W, font = "small" })
    y = y - 26
  end
  if #slots == 0 then y = y - layout.label(ui, y, "Nothing scheduled.", { font = "small", color = theme.muted }) - 6 end
  for _, o in ipairs(story.overlays) do
    if o.day == day then
      y = y - layout.label(ui, y, "Added later: " .. o.title .. " " .. clock.fmt(o.start) .. "-" .. clock.fmt(o.finish) ..
        " (not part of the original plan).", { font = "small", color = theme.ochre }) - 2
    end
  end
  layout.label(ui, y - 8, "Contingency reserved: " .. clock.hm(timetable.total_of_kind(plan, "buffer")) ..
    ". Free time reserved: " .. clock.hm(timetable.total_of_kind(plan, "free")) .. ".", { font = "small", color = theme.muted })
end

local function locked_view(ui, ctx, story, args)
  args.day = args.day or story.day
  args.signs = grid.signs(story.baseline)
  local side = 340
  local width = layout.WIDTH - side - 30
  local g = grid.new(layout.LEFT, layout.TOP + 10, width, layout.TOP + 10 - layout.BOTTOM, story.days)
  grid.draw(ui, g, story.baseline, { day = args.day, today = story.phase == "locked" and story.day or nil, added = story.overlays })
  local function to(day) args.day = math.max(1, math.min(story.days, day)); ctx.render() end
  ui:spot(layout.LEFT + width / 2, g.top - g.h / 2 + 18, width, g.h + 36, "calendar", function(px) to(math.floor((px - g.left) / g.w) + 1) end)
  ui:area(layout.LEFT + width / 2, g.top - g.h / 2 + 18, width, g.h + 44, "grid", "Locked timetable, day " .. args.day .. ". Left and right change the day.", {
    left = function() to(args.day - 1) end, right = function() to(args.day + 1) end })
  layout.column(layout.RIGHT - side, side, day_side, ui, ctx, story, args)
end

function M.build(ui, ctx, args)
  local story = ctx.data.story
  if not story then
    layout.label(ui, layout.TOP, "No semester yet. Create a student from Activities first.", { color = theme.muted })
    layout.row(ui, layout.BOTTOM + 10, 40, { { label = "Create a student", id = "sch:new", style = "story", run = function() ctx.open("story_setup") end } })
    return
  end
  local guide = ctx.practice and ctx.practice() and true or false
  if story.phase ~= "planning" then return layout.wide(guide, locked_view, ui, ctx, story, args) end
  args.step = args.step or (started(story.plan) and "timetable" or "estimates")
  local steps = { estimates = estimates_step, timetable = timetable_step }
  return layout.wide(guide, steps[args.step] or confirm_step, ui, ctx, story, args)
end

return M
