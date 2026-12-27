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
local shapes = require "story.shapes"
local tips = require "ui.tips"
local calendar = require "ui.calendar"
local grid = require "ui.grid"
local examples = require "story.examples"
local budget = require "story.budget"
local parts = require "story.parts"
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

local function quarter(m) return math.floor(m / 15 + 0.5) * 15 end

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
-- First the parts, from the player's own head: nothing on this view says what
-- anybody else needed. Then the comparison, where the guess can still change.
local PART_SCALE = parts.MAX -- minutes a part's bar is wide

-- What the player's own past says, or nil. It is the first thing to go by.
local function own_record(ctx)
  if ctx.practice() then return nil end
  local ratio, n = compare.record(ctx.data.story_history, 3)
  if not ratio then return nil end
  local over = n == 1 and "last time" or ("over your last " .. n .. " semesters")
  local off = math.floor(math.abs(ratio - 1) * 100 + 0.5)
  if off < 8 then return "Your own record: " .. over .. ", your guesses were about right in all.", ratio end
  return "Your own record: " .. over .. ", work took " .. off .. "% " .. (ratio > 1 and "longer" or "less") .. " than you guessed.", ratio
end

local function parts_detail(ui, ctx, story, args, item, onward)
  local y = layout.TOP
  y = y - layout.label(ui, y, "How long will the " .. item.title:sub(1, 1):lower() .. item.title:sub(2) .. " take?", { font = "head" }) - 4
  y = y - layout.label(ui, y, item.clue or "", { color = theme.muted }) - 10
  y = y - layout.label(ui, y, "Think it through part by part. Click a bar, or use the buttons.", {}) - 8
  local titles, color = parts.titles(item), calendar.color(story.plan, item.key)
  local tall = math.max(36, math.min(46, (y - layout.BOTTOM - 130) / #titles))
  local left, room = layout.LEFT + 236, layout.WIDTH - 236 - 220
  for i, title in ipairs(titles) do
    local value, middle = parts.get(item, i), y - tall / 2
    local function set(minutes) ctx.story_plan_part(item.key, i, math.max(clock.STEP, minutes)) end
    local function change(by) set(value and value + by or 30) end
    local function next_part()
      if i < #titles then ui.focus_id = "part:" .. (i + 1); ctx.render() else onward() end
    end
    ui:text(layout.LEFT, middle, ui.fit(i .. " " .. title, 230, "small"), { pivot = gui.PIVOT_W, font = "small" })
    ui:box(left + room / 2, middle, room, 18, vmath.vector4(1, 1, 1, 0.75))
    if value then ui:card(left + room * value / PART_SCALE / 2, middle, room * value / PART_SCALE, 18, color) end
    for hour = 1, 4 do ui:box(left + room * hour * 60 / PART_SCALE, middle, 1, 18, theme.muted) end
    ui:spot(left + room / 2, middle, room, tall - 4, "part:" .. i, function(px) set(math.floor((px - left) / room * PART_SCALE / 15 + 0.5) * 15) end)
    ui:area(left + room / 2, middle, room + 4, tall - 6, "part:" .. i, title .. ", " .. (value and clock.hm(value) or "no time yet") ..
      ". Left and right change it, Enter goes on.", {
        left = function() change(-15) end, right = function() change(15) end, less = function() change(-60) end, more = function() change(60) end,
        enter = next_part })
    stepper(ui, layout.RIGHT - 210, middle, 210, "part:" .. i, value and clock.hm(value) or "?", function(by) change(15 * by) end, "small")
    y = y - tall
  end
  local sum, open = parts.total(item)
  y = y - 8
  ui:text(layout.LEFT, y - 14, "Your guess: " .. (sum > 0 and clock.hm(sum) or "?") .. (sum > 0 and open > 0 and " so far" or ""), { pivot = gui.PIVOT_W, font = "head" })
  y = y - 40
  -- the player's own past, before anybody else's
  local function note(text, rows_left)
    local rows = math.ceil(#text * theme.char_width.small / layout.WIDTH) + (rows_left or 0)
    if y - rows * theme.line_height.small < layout.BOTTOM + 16 then return end
    y = y - layout.label(ui, y, text, { font = "small", color = theme.story }) - 4
  end
  local first
  for _, other in ipairs(story.plan.items) do first = first or (other.kind == "task" and other or nil) end
  local lessons = item == first and story.previous and story.previous.lessons or {}
  local record = own_record(ctx)
  if record then note(record) end
  if lessons[1] then note("From last semester: " .. lessons[1]:gsub("^Again: ", "")) end
  local prev = story.previous and story.previous.estimates[item.key]
  if prev then
    note("Last semester" .. (prev.title and prev.title ~= item.title and ("'s " .. prev.title) or "") .. ": guessed " .. clock.hm(prev.estimate) ..
      ", needed " .. clock.hm(prev.need) .. "." .. (prev.finished and "" or (" You finished " .. clock.hm(prev.done) .. " of it.")))
  end
  if lessons[2] then note("Also: " .. lessons[2]:gsub("^Again: ", "")) end
  if not story.previous then
    tips.show(ui, ctx, "plan_estimates", "Your own guess comes first. Then you see what the same work took others, and can change it.", y)
  end
end

-- What the same work took other people, as bars, with the guess drawn across
-- them. Clicking or dragging on the bars sets the guess. Returns the next y.
local function others(ui, ctx, y, item, times, color, step, args)
  -- the scale only grows while this work is open: a press sets the guess and
  -- the release reads the same spot, so it must still mean the same hours
  args.scale = args.scale or {}
  local most = math.max(item.estimate, args.scale[item.key] or 0)
  for _, e in ipairs(times) do most = math.max(most, math.ceil(e.minutes * 1.25 / 60) * 60) end
  args.scale[item.key] = most
  local left, room = layout.LEFT + 70, layout.WIDTH - 70 - 120
  local function at(m) return room * m / most end
  local top = y
  for _, e in ipairs(times) do
    ui:text(layout.LEFT, y - step / 2, e.name, { pivot = gui.PIVOT_W, color = theme.muted })
    ui:box(left + room / 2, y - step / 2, room, step - 10, vmath.vector4(1, 1, 1, 0.55))
    ui:card(left + at(e.minutes) / 2, y - step / 2, at(e.minutes), step - 10, color)
    ui:text(layout.RIGHT, y - step / 2, clock.hm(e.minutes), { pivot = gui.PIVOT_E })
    y = y - step
  end
  for hour = 1, math.floor(most / 60) do
    if hour % (most > 600 and 2 or 1) == 0 then ui:text(left + at(hour * 60), y - 9, hour .. " h", { font = "small", color = theme.muted }) end
  end
  local mark = ui:box(left + at(item.estimate), (top + y) / 2, 4, top - y + 10, theme.ink)
  local label = ui:text(left + at(item.estimate), top + 14, "you", { font = "small" })
  local function minutes_at(px) return math.max(15, math.floor((px - left) / room * most / 15 + 0.5) * 15) end
  local function set(px) ctx.story_plan_estimate(item.key, minutes_at(px)) end
  ui:spot(left + room / 2, (top + y) / 2, room + 20, top - y, "guess", set, { drop = set, drag = function(px)
    local x = left + at(minutes_at(math.min(px, left + room)))
    gui.set_position(mark, vmath.vector3(x, (top + y) / 2, 0))
    gui.set_position(label, vmath.vector3(x, top + 14, 0))
  end })
  return y - 24, top
end

local function guess_list(ui, ctx, story, args, tasks)
  local y = layout.TOP
  y = y - layout.label(ui, y, "Your work this semester", { color = theme.story }) - 6
  local shape = shapes.get(story.shape)
  if shape and shape.title then
    y = y - layout.label(ui, y + 2, shape.title, { font = "head" }) - 2
    y = y - layout.label(ui, y + 2, shapes.text(shape, story.profile), { font = "small", color = theme.muted }) - 4
  end
  if story.news and (story.semester or 1) > 1 then
    y = y - layout.label(ui, y + 2, (shape and shape.title and "Also: " or "New this time: ") .. table.concat(story.news, "; ") .. ".", { font = "small", color = theme.muted }) - 4
  end
  local tall = math.min(56, (y - layout.BOTTOM - 30) / #tasks)
  for _, item in ipairs(tasks) do
    local selected = args.sel == item.key
    ui:button(layout.X, y - tall / 2, layout.WIDTH, tall - 6, "", function() args.sel, args.parts = item.key, nil; ctx.render() end,
      { id = "est:" .. item.key, style = selected and "selected" or "secondary", name = item.title .. (args.looked[item.key] and ", your guess " .. clock.hm(item.estimate) or ", not guessed yet") })
    ui:card(layout.LEFT + 14, y - tall / 2, 10, tall - 18, calendar.color(story.plan, item.key))
    ui:text(layout.LEFT + 28, y - tall / 2 + 9, item.title, { pivot = gui.PIVOT_W })
    ui:text(layout.LEFT + 28, y - tall / 2 - 11, ((item.opens or 1) > 1 and ("day " .. item.opens .. " to ") or "due day ") .. item.due ..
      (item.important and ", counts double" or ""),
      { pivot = gui.PIVOT_W, font = "small", color = selected and theme.ink or theme.muted })
    ui:text(layout.RIGHT - 12, y - tall / 2, args.looked[item.key] and short_hours(item.estimate) .. " h" or "?", { pivot = gui.PIVOT_E })
    y = y - tall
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
      ui:text(layout.LEFT, y - 16, "Sem." .. " " .. r.semester, { pivot = gui.PIVOT_W, font = "small", color = theme.muted })
      ui:box(from + room * r.guessed / most / 2, y - 8, room * r.guessed / most, 9, theme.muted)
      ui:box(from + room * r.needed / most / 2, y - 23, room * r.needed / most, 9, theme.story)
      ui:text(layout.RIGHT, y - 8, clock.hm(quarter(r.guessed)) .. " guessed", { pivot = gui.PIVOT_E, font = "small", color = theme.muted })
      ui:text(layout.RIGHT, y - 23, clock.hm(quarter(r.needed)) .. " needed", { pivot = gui.PIVOT_E, font = "small", color = theme.story })
      y = y - 35
    end
    layout.label(ui, y, together, { font = "small" })
  end
end

local function guess_detail(ui, ctx, story, args, item, onward)
  local plan = story.plan
  local y = layout.TOP
  y = y - layout.label(ui, y, "How long will the " .. item.title:sub(1, 1):lower() .. item.title:sub(2) .. " take?", { font = "head" }) - 4
  local sum, open = parts.total(item)
  if sum > 0 and open == 0 then
    local ratio = select(2, own_record(ctx))
    local usual = ratio and math.abs(ratio - 1) >= 0.08 and quarter(sum * ratio)
    y = y - layout.label(ui, y, "Your parts came to " .. clock.hm(sum) .. "." .. (usual and (" If your own record holds, that means about " .. clock.hm(usual) .. ".") or ""),
      { color = theme.story }) - 6
  end
  y = y - 10
  local times = examples.times(story.seed, item)
  if times then
    y = y - layout.label(ui, y, "Now compare. What it took five made-up students last year:", {}) - 24
    y = others(ui, ctx, y, item, times, calendar.color(plan, item.key), math.max(22, math.min(38, (y - layout.BOTTOM - 180) / 5)), args)
  end
  y = y - 8
  local function change(by) ctx.story_plan_estimate(item.key, item.estimate + by) end
  layout.row(ui, y - 18, 36, {
    { label = "-1h", id = "estimate:-b", style = "secondary", weight = 0.6, run = function() change(-60) end },
    { label = "-15m", id = "estimate:-s", style = "secondary", weight = 0.6, run = function() change(-15) end },
    { gap = true, weight = 1.6 },
    { label = "+15m", id = "estimate:+s", style = "secondary", weight = 0.6, run = function() change(15) end },
    { label = "+1h", id = "estimate:+b", style = "secondary", weight = 0.6, run = function() change(60) end },
  })
  ui:text(layout.X, y - 18, "Your guess: " .. clock.hm(item.estimate), { font = "head" })
  -- one stop for the keyboard: left and right change the guess, Enter moves on
  ui:area(layout.X, y - 18, layout.WIDTH, 44, "guess", item.title .. ", your guess " .. clock.hm(item.estimate) ..
    ". Left and right change it, Enter goes on.", {
      left = function() change(-15) end, right = function() change(15) end, less = function() change(-60) end, more = function() change(60) end,
      enter = onward })
  y = y - 48
  -- one result is one roll of the dice: the five are the better guide
  if times then
    local more = 0
    for _, e in ipairs(times) do if e.minutes > item.estimate then more = more + 1 end end
    y = y - layout.label(ui, y, more == 5 and "All five needed longer than your guess." or (more == 0 and "None of the five needed longer than your guess." or
      (more .. " of the five needed longer than your guess.")), { font = "small" }) - 4
  end
  if y - theme.line_height.small > layout.BOTTOM + 14 then layout.label(ui, y, "Keep it if you have a reason to, or drag the dark line to change it.", { font = "small", color = theme.muted }) end
end

local function estimates_step(ui, ctx, story, args)
  local tasks = {}
  for _, item in ipairs(story.plan.items) do if item.kind == "task" then tasks[#tasks + 1] = item end end
  -- every assignment is guessed and compared once before the timetable: guessing is the point
  args.looked = args.looked or {}
  local begun = started(story.plan)
  for _, item in ipairs(tasks) do if begun or item.compared then args.looked[item.key] = true end end
  local unseen
  for _, item in ipairs(tasks) do unseen = unseen or (not args.looked[item.key] and item) or nil end
  args.sel = args.sel or (unseen or tasks[1]).key
  local item = timetable.find(story.plan, args.sel)
  local thinking = not args.looked[item.key] or args.parts == item.key
  step_tabs(ui, ctx, story, args, not unseen)
  local function onward()
    if thinking then
      for i = 1, #parts.titles(item) do
        if not parts.get(item, i) then ui.focus_id = "part:" .. i; return ctx.render() end
      end
      args.parts = nil
      ctx.story_plan_compare(item.key)
      if ui.keyboard then ui.focus_id = "guess" end
    elseif unseen then
      args.sel, args.parts = unseen.key, nil
      if ui.keyboard then ui.focus_id = "part:1" end
    else args.step = "timetable"; if ui.keyboard then ui.focus_id = "grid" end end
    ctx.render()
  end
  layout.column(layout.LEFT, 370, guess_list, ui, ctx, story, args, tasks)
  layout.column(layout.LEFT + 410, layout.WIDTH - 410, thinking and parts_detail or guess_detail, ui, ctx, story, args, item, onward)
  local ready = select(2, parts.total(item)) == 0
  layout.row(ui, layout.BOTTOM - 6, 38, thinking and {
    { label = ready and "Compare with other students" or "Give every part a time first", id = "plan:compare", style = "story", enabled = ready, run = onward },
  } or {
    { label = "Back to the parts", id = "plan:parts", style = "secondary", weight = 0.55, run = function() args.parts = item.key; ctx.render() end },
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
  if item.kind == "task" and (timetable.too_early(item, args.day) or args.day > item.due) then args.day = item.opens or 1 end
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
        ui:text(layout.LEFT + 42, middle - 7, booked > 0 and (clock.hm(booked) .. " booked") or "none booked", { pivot = gui.PIVOT_W, font = "small", color = muted })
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
  local outlook = not ctx.practice() and sim.forecast(story) or nil
  local g = grid.new(left, layout.TOP + 10, width, layout.TOP + 10 - (strip + 68 + (outlook and grid.STRESS_ROOM or 0)), days)
  local ghost = not picked and { day = args.day, start = args.start, finish = math.min(clock.MIDNIGHT, args.start + args.dur) } or nil
  grid.draw(ui, g, plan, { day = args.day, ghost = ghost, selected = args.selected, meter = sim.LOAD_FREE, stress = outlook, bands = sim.BANDS })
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
  local g = grid.new(layout.LEFT, layout.TOP + 10, width, layout.TOP + 10 - (layout.BOTTOM + 50 + room - (room > 0 and 34 - grid.STRESS_ROOM or 0)), story.days)
  grid.draw(ui, g, story.plan, { meter = sim.LOAD_FREE, stress = room > 0 and sim.forecast(story) or nil, bands = sim.BANDS })
  if room > 0 then layout.column(layout.LEFT, width, function()
    local b, y = budget.of(story.plan, story.days), g.top - g.h - 30 - grid.STRESS_ROOM
    y = y - layout.label(ui, y, "Where " .. budget.hours(b.awake) .. " awake go. Under each day: stress if all goes to plan.", { font = "small", color = theme.story }) - 2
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
    layout.label(ui, layout.TOP, "No semester yet. Say a little about yourself first.", { color = theme.muted })
    layout.row(ui, layout.BOTTOM + 10, 40, { { label = "Start my semester", id = "sch:new", style = "story", run = function() ctx.open("story_setup") end } })
    return
  end
  local guide = ctx.practice and ctx.practice() and true or false
  if story.phase ~= "planning" then return layout.wide(guide, locked_view, ui, ctx, story, args) end
  args.step = args.step or (started(story.plan) and "timetable" or "estimates")
  local steps = { estimates = estimates_step, timetable = timetable_step }
  return layout.wide(guide, steps[args.step] or confirm_step, ui, ctx, story, args)
end

return M
